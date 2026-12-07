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
    private static let reopenExistingInstanceNotification = Notification.Name("com.topswitch.app.reopenExistingInstance")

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
    private var wakeRecoveryWorkItems: [DispatchWorkItem] = []
    private var cancellables = Set<AnyCancellable>()
    private var screenObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var reopenDistributedObserver: NSObjectProtocol?
    private var terminatedAsDuplicate: Bool = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例硬守卫：禁止同时运行多个 TopSwitch（避免不同签名实例并发挂钩子或互相重置 TCC 权限）
        let bundleID = Bundle.main.bundleIdentifier ?? "com.topswitch.app"
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let existingInstances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }
        if !existingInstances.isEmpty {
            terminatedAsDuplicate = true
            DistributedNotificationCenter.default().postNotificationName(
                Self.reopenExistingInstanceNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            NSApp.terminate(nil)
            return
        }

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
        handleReopenRequest()
        return true
    }

    private func handleReopenRequest() {
        if !EventTapService.isAccessibilityTrusted() {
            permissionOnboarding.showWelcome()
        } else {
            showSettingsWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if terminatedAsDuplicate {
            return
        }
        cancelWakeRecoveryWorkItems()
        permissionTimer?.invalidate()
        permissionTimer = nil
        permissionOnboarding.closeAll()
        hotKeyMonitor?.stop()
        hotKeyMonitor = nil
        eventTapService.stop()

        if let screenObserver = screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        if let reopenObserver = reopenDistributedObserver {
            DistributedNotificationCenter.default().removeObserver(reopenObserver)
            reopenDistributedObserver = nil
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

        eventTapService.onAccessibilityRevoked = { [weak self] in
            Task { @MainActor in
                guard let self = self else { return }
                self.appState.isAccessibilityTrusted = false
                self.appState.isEventTapRunning = false
                self.ensurePermissionPollingTimer()
                self.updateStatusIconAppearance()
            }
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

    /// 矢量绘制 macOS 标准模板状态栏图标（饱满线条与视觉配重：顶部横条 + 宽体镂空滚轮胶囊 + 左右圆点与尖角）
    private func makeStatusBarTemplateIcon() -> NSImage {
        let size = NSSize(width: 24, height: 19)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else {
                return false
            }

            let centerX: CGFloat = 12.0
            let wheelCenterY: CGFloat = 7.7

            ctx.setFillColor(NSColor.black.cgColor)
            ctx.setStrokeColor(NSColor.black.cgColor)

            // 1. 顶部菜单栏圆角横条（加宽加厚提升视觉分量）
            let topBarWidth: CGFloat = 8.4
            let topBarHeight: CGFloat = 2.0
            let topBarRect = CGRect(
                x: centerX - topBarWidth / 2.0,
                y: 16.0,
                width: topBarWidth,
                height: topBarHeight
            )
            let topBarPath = CGPath(
                roundedRect: topBarRect,
                cornerWidth: topBarHeight / 2.0,
                cornerHeight: topBarHeight / 2.0,
                transform: nil
            )
            ctx.addPath(topBarPath)
            ctx.fillPath()

            // 2. 中央宽体竖向滚轮胶囊（Even-Odd 精确镂空 4 条清晰防滑凹槽）
            let wheelWidth: CGFloat = 6.2
            let wheelHeight: CGFloat = 13.4
            let wheelRect = CGRect(
                x: centerX - wheelWidth / 2.0,
                y: wheelCenterY - wheelHeight / 2.0,
                width: wheelWidth,
                height: wheelHeight
            )
            let wheelCompound = CGMutablePath()
            wheelCompound.addPath(
                CGPath(
                    roundedRect: wheelRect,
                    cornerWidth: wheelWidth / 2.0,
                    cornerHeight: wheelWidth / 2.0,
                    transform: nil
                )
            )

            let grooveCount = 4
            let grooveWidth: CGFloat = 3.8
            let grooveHeight: CGFloat = 1.05
            let grooveSpan: CGFloat = 7.2
            let grooveTopY = wheelCenterY + grooveSpan / 2.0
            let grooveStep = grooveSpan / CGFloat(grooveCount - 1)
            for i in 0..<grooveCount {
                let gy = grooveTopY - CGFloat(i) * grooveStep
                let grooveRect = CGRect(
                    x: centerX - grooveWidth / 2.0,
                    y: gy - grooveHeight / 2.0,
                    width: grooveWidth,
                    height: grooveHeight
                )
                wheelCompound.addPath(
                    CGPath(
                        roundedRect: grooveRect,
                        cornerWidth: grooveHeight / 2.0,
                        cornerHeight: grooveHeight / 2.0,
                        transform: nil
                    )
                )
            }
            ctx.addPath(wheelCompound)
            ctx.fillPath(using: .evenOdd)

            // 3. 左右对称圆点 •（饱满圆润）
            let dotRadius: CGFloat = 1.15
            let dotOffsetX: CGFloat = 5.5
            ctx.fillEllipse(in: CGRect(x: centerX - dotOffsetX - dotRadius, y: wheelCenterY - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
            ctx.fillEllipse(in: CGRect(x: centerX + dotOffsetX - dotRadius, y: wheelCenterY - dotRadius, width: dotRadius * 2, height: dotRadius * 2))

            // 4. 左右对称饱满尖角 <  >
            ctx.setLineWidth(1.95)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            let chevronHalfH: CGFloat = 2.85
            // 左尖角 <
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 4.5, y: wheelCenterY + chevronHalfH))
            ctx.addLine(to: CGPoint(x: 1.7, y: wheelCenterY))
            ctx.addLine(to: CGPoint(x: 4.5, y: wheelCenterY - chevronHalfH))
            // 右尖角 >
            ctx.move(to: CGPoint(x: 19.5, y: wheelCenterY + chevronHalfH))
            ctx.addLine(to: CGPoint(x: 22.3, y: wheelCenterY))
            ctx.addLine(to: CGPoint(x: 19.5, y: wheelCenterY - chevronHalfH))
            ctx.strokePath()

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
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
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

        let wsCenter = NSWorkspace.shared.notificationCenter

        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshMenuBarRegions()
                }
            }
        )

        // 切到任意前台应用（例如开启独立平滑滚动规则的 Edge / Chrome）时，检查 Tap 健康与优先级
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.eventTapService.ensureHealthyAndPrioritized()
                }
            }
        )

        // 监听二次启动发来的唤起通知（例如隐藏状态栏图标后双击应用），直接由已运行的单实例打开设置
        reopenDistributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.reopenExistingInstanceNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleReopenRequest()
            }
        }

        // 系统睡眠唤醒、亮屏、锁屏解锁后，延迟 2 秒待 WindowServer / loginwindow 会话切换彻底稳定再温和检查，
        // 绝不在解锁瞬间同步重建 Tap，避免与会话切换或 TCC 争抢。
        let wakeNotifications: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in wakeNotifications {
            workspaceObservers.append(
                wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleSystemWakeOrSessionActive()
                    }
                }
            )
        }
    }

    private func cancelWakeRecoveryWorkItems() {
        for item in wakeRecoveryWorkItems {
            item.cancel()
        }
        wakeRecoveryWorkItems.removeAll()
    }

    private func handleSystemWakeOrSessionActive() {
        cancelWakeRecoveryWorkItems()
        refreshMenuBarRegions()

        let firstCheck = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.refreshMenuBarRegions()
                self?.eventTapService.ensureHealthyAndPrioritized(forceReinstall: true)
            }
        }
        let secondCheck = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.eventTapService.ensureHealthyAndPrioritized(forceReinstall: false)
            }
        }
        wakeRecoveryWorkItems = [firstCheck, secondCheck]
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: firstCheck)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: secondCheck)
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
