import AppKit
import Combine
import Foundation
import SwiftUI
import TopSwitchCore

@MainActor
final class AppState: ObservableObject {
    let settings: TopSwitchSettings
    let launchAtLogin: LaunchAtLoginManager

    @Published var isAccessibilityTrusted: Bool = false
    @Published var isEventTapRunning: Bool = false

    var onOpenSettingsWindow: (() -> Void)?
    var onOpenPermissionOnboarding: (() -> Void)?
    var onQuit: (() -> Void)?

    init(settings: TopSwitchSettings, launchAtLogin: LaunchAtLoginManager) {
        self.settings = settings
        self.launchAtLogin = launchAtLogin
    }

    func openSettingsWindow() {
        onOpenSettingsWindow?()
    }

    func openPermissionOnboarding() {
        onOpenPermissionOnboarding?()
    }

    func quitApp() {
        onQuit?()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = TopSwitchSettings()
    private lazy var launchAtLogin = LaunchAtLoginManager()
    private lazy var appState = AppState(settings: settings, launchAtLogin: launchAtLogin)
    private lazy var eventTapService = EventTapService(settings: settings)
    private let permissionOnboarding = PermissionOnboardingController()

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var hotKeyMonitor: GlobalHotKeyMonitor?
    private var permissionTimer: Timer?
    private var pendingOpenSettingsAfterAuth: Bool = false
    private var cancellables = Set<AnyCancellable>()
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMainMenu()
        configureCallbacks()
        setupPopover()
        syncStatusItemVisibility(hide: settings.hideStatusBarIcon)
        syncGlobalHotKey(enabled: settings.enableSettingsHotKey)
        observeSystemChanges()

        refreshMenuBarRegions()
        let trusted = startEventTapOrPollPermissions()
        updateStatusIconAppearance()

        let requestedSettings = CommandLine.arguments.contains("--open-settings")
        if !trusted {
            pendingOpenSettingsAfterAuth = requestedSettings
            permissionOnboarding.showWelcome()
        } else if requestedSettings {
            showSettingsWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !EventTapService.isAccessibilityTrusted() {
            permissionOnboarding.showWelcome()
        } else {
            showSettingsWindow()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        permissionTimer = nil
        permissionOnboarding.closeAll()
        hotKeyMonitor?.stop()
        hotKeyMonitor = nil
        eventTapService.stop()

        if let screenObserver = screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let spaceObserver = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            NSMenuItem(
                title: "打开设置…",
                action: #selector(menuOpenSettingsWindow),
                keyEquivalent: ","
            )
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: "退出 TopSwitch",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(
            NSMenuItem(
                title: "关闭窗口",
                action: #selector(NSWindow.performClose(_:)),
                keyEquivalent: "w"
            )
        )
        windowMenu.addItem(
            NSMenuItem(
                title: "最小化",
                action: #selector(NSWindow.performMiniaturize(_:)),
                keyEquivalent: "m"
            )
        )
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func configureCallbacks() {
        permissionOnboarding.onCompletedAuthorization = { [weak self] in
            guard let self = self else { return }
            if self.pendingOpenSettingsAfterAuth {
                self.pendingOpenSettingsAfterAuth = false
                self.showSettingsWindow()
            }
        }

        appState.onOpenSettingsWindow = { [weak self] in
            self?.showSettingsWindow()
        }

        appState.onOpenPermissionOnboarding = { [weak self] in
            guard let self = self else { return }
            if self.popover.isShown {
                self.popover.performClose(nil)
            }
            self.permissionOnboarding.showWelcome()
        }

        appState.onQuit = {
            NSApp.terminate(nil)
        }

        settings.$isEnabled
            .sink { [weak self] _ in
                self?.updateStatusIconAppearance()
            }
            .store(in: &cancellables)

        settings.$hideStatusBarIcon
            .dropFirst()
            .sink { [weak self] hide in
                self?.syncStatusItemVisibility(hide: hide)
            }
            .store(in: &cancellables)

        settings.$enableSettingsHotKey
            .dropFirst()
            .sink { [weak self] enabled in
                self?.syncGlobalHotKey(enabled: enabled)
            }
            .store(in: &cancellables)
    }

    private func syncStatusItemVisibility(hide: Bool) {
        if hide {
            if popover.isShown {
                popover.performClose(nil)
            }
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
        } else {
            if statusItem == nil {
                setupStatusItem()
            }
            updateStatusIconAppearance()
        }
    }

    private func syncGlobalHotKey(enabled: Bool) {
        if enabled {
            if hotKeyMonitor == nil {
                hotKeyMonitor = GlobalHotKeyMonitor { [weak self] in
                    Task { @MainActor in
                        self?.showSettingsWindow()
                    }
                }
            }
            hotKeyMonitor?.start()
        } else {
            hotKeyMonitor?.stop()
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = makeStatusBarTemplateIcon()
            button.imagePosition = .imageOnly
            button.toolTip = "TopSwitch — 顶部菜单栏滚轮/手势切换桌面"
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    /// 矢量绘制极简开放式状态栏模板图标（顶部状态栏胶囊 + 下方 ‹ • › 切屏意象）
    private func makeStatusBarTemplateIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            // 1. 顶部菜单栏极简圆角胶囊
            let barRect = NSRect(x: 2.0, y: 12.8, width: 14.0, height: 2.2)
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.1, yRadius: 1.1)
            barPath.fill()

            // 2. 下方左右切屏尖角 ‹ ›
            let chevrons = NSBezierPath()
            chevrons.lineWidth = 1.55
            chevrons.lineCapStyle = .round
            chevrons.lineJoinStyle = .round

            // 左尖角 ‹
            chevrons.move(to: NSPoint(x: 6.0, y: 9.3))
            chevrons.line(to: NSPoint(x: 3.3, y: 6.6))
            chevrons.line(to: NSPoint(x: 6.0, y: 3.9))

            // 右尖角 ›
            chevrons.move(to: NSPoint(x: 12.0, y: 9.3))
            chevrons.line(to: NSPoint(x: 14.7, y: 6.6))
            chevrons.line(to: NSPoint(x: 12.0, y: 3.9))
            chevrons.stroke()

            // 3. 中心桌面圆点 •
            let dotRect = NSRect(x: 9.0 - 1.05, y: 6.6 - 1.05, width: 2.1, height: 2.1)
            NSBezierPath(ovalIn: dotRect).fill()

            return true
        }
        image.isTemplate = true
        return image
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: SettingsPopoverView(
                appState: appState,
                settings: settings,
                launchAtLogin: launchAtLogin
            )
        )
    }

    func showSettingsWindow() {
        if popover.isShown {
            popover.performClose(nil)
        }

        refreshMenuBarRegions()
        pollAccessibilityStatus()
        launchAtLogin.refreshStatus()

        if settingsWindow == nil {
            let hostingController = NSHostingController(
                rootView: SettingsWindowView(
                    appState: appState,
                    settings: settings,
                    launchAtLogin: launchAtLogin
                )
            )
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 600),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "TopSwitch 设置"
            window.titlebarSeparatorStyle = .automatic
            window.isMovableByWindowBackground = false
            window.isReleasedWhenClosed = false
            window.contentViewController = hostingController
            window.center()
            self.settingsWindow = window
        }

        guard let window = settingsWindow else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func observeSystemChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMenuBarRegions()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMenuBarRegions()
            }
        }
    }

    private func refreshMenuBarRegions() {
        let regions = MenuBarHitTester.currentScreenRegions()
        eventTapService.updateMenuBarRegions(regions)
    }

    @discardableResult
    private func startEventTapOrPollPermissions() -> Bool {
        let trusted = EventTapService.isAccessibilityTrusted()
        appState.isAccessibilityTrusted = trusted

        if trusted {
            let started = eventTapService.start()
            appState.isEventTapRunning = started
            if started {
                permissionTimer?.invalidate()
                permissionTimer = nil
            } else {
                ensurePermissionPollingTimer()
            }
        } else {
            appState.isEventTapRunning = false
            ensurePermissionPollingTimer()
        }

        updateStatusIconAppearance()
        return trusted
    }

    private func ensurePermissionPollingTimer() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollAccessibilityStatus()
            }
        }
    }

    private func pollAccessibilityStatus() {
        let trusted = EventTapService.isAccessibilityTrusted()
        appState.isAccessibilityTrusted = trusted
        if trusted {
            refreshMenuBarRegions()
            let started = eventTapService.start()
            appState.isEventTapRunning = started
            if started {
                permissionTimer?.invalidate()
                permissionTimer = nil
            }
            permissionOnboarding.handleAuthorizationGranted()
        } else {
            appState.isEventTapRunning = false
        }
        updateStatusIconAppearance()
    }

    private func updateStatusIconAppearance() {
        guard let button = statusItem?.button else { return }
        let active = appState.isAccessibilityTrusted && settings.isEnabled && appState.isEventTapRunning
        button.appearsDisabled = !active
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            if popover.isShown {
                popover.performClose(sender)
            }
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            refreshMenuBarRegions()
            pollAccessibilityStatus()
            launchAtLogin.refreshStatus()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showContextMenu() {
        guard let item = statusItem, let button = item.button else { return }
        let menu = NSMenu()

        let settingsItem = NSMenuItem(title: "打开设置窗口…", action: #selector(menuOpenSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let toggleTitle = settings.isEnabled ? "暂停状态栏切屏" : "启用状态栏切屏"
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(menuToggleEnabled), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        if !appState.isAccessibilityTrusted {
            let permItem = NSMenuItem(title: "完成辅助功能授权…", action: #selector(menuOpenAccessibility), keyEquivalent: "")
            permItem.target = self
            menu.addItem(permItem)
            menu.addItem(.separator())
        }

        let quitItem = NSMenuItem(title: "退出 TopSwitch", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        button.performClick(nil)
        item.menu = nil
    }

    @objc private func menuOpenSettingsWindow() {
        showSettingsWindow()
    }

    @objc private func menuToggleEnabled() {
        settings.isEnabled.toggle()
    }

    @objc private func menuOpenAccessibility() {
        appState.openPermissionOnboarding()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
