import AppKit
import Combine
import Foundation
import SwiftUI
import TopSwitchCore

@MainActor
final class AppState: ObservableObject {
    let settings: TopSwitchSettings
    let launchAtLogin: LaunchAtLoginManager
    let session: SwitchingSession
    let navigation: SettingsNavigationState
    @Published var displays: [DisplayCheck] = []
    private(set) var hasReadDisplays = false
    var checkingDisplays: Bool { !hasReadDisplays && diagnosticsTask != nil }
    var displayIssue: DisplayCheck.Issue? {
        displays.isEmpty && hasReadDisplays ? .unknown : displays.first?.issue
    }
    var pauseLabels: (deadline: String, action: String)? {
        session.pauseLabels(trusted: isAccessibilityTrusted, config: settings.configSnapshot())
    }
    private var diagnosticsTask: Task<Void, Never>?
    private var sessionObservation: AnyCancellable?
    let shortcutRecorder = ShortcutRecorderController()

    @Published var isAccessibilityTrusted: Bool = false
    @Published var isEventTapRunning: Bool = false
    @Published var hotKeyRegistrationError: String? = nil

    var onSuspendGlobalHotKey: ((Bool) -> Void)?
    var onRetryService: (() -> Void)?
    var onQuit: (() -> Void)?

    init(settings: TopSwitchSettings, launchAtLogin: LaunchAtLoginManager, session: SwitchingSession,
         navigationDefaults: UserDefaults? = nil) {
        navigation = SettingsNavigationState(defaults: navigationDefaults)
        self.settings = settings
        self.launchAtLogin = launchAtLogin
        self.session = session
        sessionObservation = session.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    func refreshDisplays(preferred: NSScreen? = nil) {
        let inputs = DisplayCheck.inputs(preferred: preferred)
        diagnosticsTask?.cancel()
        diagnosticsTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let results = await DisplayCheck.read(inputs)
            guard !Task.isCancelled else { return }
            self?.finishDisplayCheck(results)
        }
    }

    func finishDisplayCheck(_ results: [DisplayCheck]) {
        diagnosticsTask = nil
        hasReadDisplays = true
        displays = results
    }

    func retryService() {
        onRetryService?()
    }

    func quitApp() {
        onQuit?()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private static let reopenExistingInstanceNotification = Notification.Name("com.topswitch.app.reopenExistingInstance")

    private lazy var settings = TopSwitchSettings()
    private lazy var session = SwitchingSession()
    private lazy var eventTapService = EventTapService(settings: settings)

    // 全部 UI 相关对象按需懒创建并在关闭后立即释放，后台常驻时零 SwiftUI / CoreAnimation / GPU 显存占用
    private var launchAtLogin: LaunchAtLoginManager?
    private var appState: AppState?
    private var permissionOnboarding: PermissionOnboardingController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var settingsToolbar: SettingsToolbar?

    private var isAccessibilityTrusted: Bool = false
    private var isEventTapRunning: Bool = false
    private var hotKeyRegistrationError: String? = nil
    private var hotKeyMonitor: GlobalHotKeyMonitor?
    private var recoveryTimer: Timer?
    private var retryReason: RetryReason?
    private var retryAttempt = 0
    private var terminating = false
    private var deferredLaunch = false
    private var authorizingInSettings = false
    private var pendingOpenSettingsAfterAuth = false
    private var didPresentLaunchUI = false
    private var wakeRecoveryWorkItem: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()
    private var screenObserver: NSObjectProtocol?
    private var clockObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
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

        session.exclusions.updateFrontmost(NSWorkspace.shared.frontmostApplication)
        configureCallbacks()
        observeSystemChanges()
        detectSuspensionAtLaunch(CGSessionCopyCurrentDictionary() as? [String: Any])
        guard !session.systemSuspended else {
            deferredLaunch = true
            return
        }
        pollAccessibilityStatus()
        presentLaunchUI()
    }

    private func detectSuspensionAtLaunch(_ info: [String: Any]?) {
        if info?["CGSSessionScreenIsLocked"] as? Bool == true { handleSuspension(.locked, entering: true) }
        if info?[kCGSessionOnConsoleKey as String] as? Bool == false { handleSuspension(.inactiveUser, entering: true) }
    }

    // 休眠时分布式通知可能丢失。用户实际回到应用时，核实登录会话后再解除挂起。
    private func reconcileActiveSession() {
        guard session.systemSuspended, let info = CGSessionCopyCurrentDictionary() as? [String: Any],
              info[kCGSessionOnConsoleKey as String] as? Bool == true,
              info["CGSSessionScreenIsLocked"] as? Bool != true else { return }
        handleSuspension(.locked, entering: false)
        handleSuspension(.inactiveUser, entering: false)
        handleSuspension(.display, entering: false)
        handleSuspension(.sleep, entering: false)
    }

    private func presentLaunchUI() {
        deferredLaunch = false
        didPresentLaunchUI = true
        syncAccessUI()
        let trusted = isAccessibilityTrusted
        let requestedSettings = CommandLine.arguments.contains("--open-settings")
        #if DEBUG
        if CommandLine.arguments.contains("--preview-welcome") {
            showPermissionOnboarding()
            return
        }
        #endif
        if !trusted {
            pendingOpenSettingsAfterAuth = requestedSettings
            showPermissionOnboarding()
        } else if requestedSettings {
            showSettingsWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        handleReopenRequest()
        return true
    }

    private func handleReopenRequest() {
        showSettingsWindow()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        reconcileActiveSession()
        launchAtLogin?.refreshStatus()
        if !isAccessibilityTrusted { checkPermissionOnActivation() }
        else if recoveryTimer != nil || settingsWindow != nil || permissionOnboarding != nil { pollAccessibilityStatus() }
        if let settingsWindow { appState?.refreshDisplays(preferred: settingsWindow.screen) }
    }

    func windowDidResignKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow {
            appState?.shortcutRecorder.stopRecording()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if terminatedAsDuplicate {
            return
        }
        wakeRecoveryWorkItem?.cancel()
        wakeRecoveryWorkItem = nil
        terminating = true
        cancelRecovery()
        permissionOnboarding?.closeAll()
        permissionOnboarding = nil
        syncStatusItemVisibility(hide: true)
        closeAndReleaseSettingsWindow()
        hotKeyMonitor?.stop()
        hotKeyMonitor = nil
        eventTapService.stop()

        if let clockObserver { NotificationCenter.default.removeObserver(clockObserver) }
        if let screenObserver = screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        distributedObservers.removeAll()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: L10n.string("app.name"))
        guard isAccessibilityTrusted else {
            appMenu.addItem(withTitle: L10n.string("menu.close_window"),
                            action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
            appMenu.addItem(withTitle: L10n.string("action.quit_app"),
                            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            appMenuItem.submenu = appMenu
            mainMenu.addItem(appMenuItem)
            NSApp.windowsMenu = nil
            NSApp.servicesMenu = nil
            NSApp.mainMenu = mainMenu
            return
        }
        appMenu.addItem(withTitle: L10n.string("menu.about"),
                        action: #selector(menuOpenAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.string("menu.settings"),
                        action: #selector(menuOpenSettingsWindow), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        let services = NSMenu(title: L10n.string("menu.services"))
        appMenu.addItem(withTitle: services.title, action: nil, keyEquivalent: "").submenu = services
        NSApp.servicesMenu = services
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.string("menu.hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: L10n.string("menu.hide_others"),
                                         action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: L10n.string("menu.show_all"),
                        action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.string("action.quit_app"),
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let file = NSMenu(title: L10n.string("menu.file"))
        file.addItem(withTitle: L10n.string("menu.close_window"),
                     action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let fileMenuItem = NSMenuItem()
        fileMenuItem.submenu = file
        mainMenu.addItem(fileMenuItem)

        // Route editing shortcuts through the responder chain, including the search field editor.
        let edit = NSMenu(title: L10n.string("menu.edit"))
        edit.addItem(withTitle: L10n.string("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: L10n.string("menu.redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: L10n.string("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L10n.string("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L10n.string("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L10n.string("menu.select_all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = edit
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.string("menu.window"))
        windowMenu.addItem(withTitle: L10n.string("menu.minimize"),
                           action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: L10n.string("menu.zoom"),
                           action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: L10n.string("menu.front"),
                           action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    private func ensureUIContext() -> (AppState, LaunchAtLoginManager) {
        let loginManager = launchAtLogin ?? {
            let created = LaunchAtLoginManager()
            launchAtLogin = created
            return created
        }()
        let state = appState ?? {
            let created = AppState(settings: settings, launchAtLogin: loginManager, session: session, navigationDefaults: .standard)
            created.isAccessibilityTrusted = isAccessibilityTrusted
            created.isEventTapRunning = isEventTapRunning
            created.hotKeyRegistrationError = hotKeyRegistrationError
            created.onSuspendGlobalHotKey = { [weak self] suspended in
                guard let self = self else { return }
                if suspended {
                    self.hotKeyMonitor?.stop()
                } else {
                    self.syncGlobalHotKey(enabled: self.settings.enableSettingsHotKey, hotKey: self.settings.settingsHotKey)
                }
            }
            created.onRetryService = { [weak self] in self?.menuRetry() }
            created.shortcutRecorder.tryRegisterSettingsHotKey = { [weak self] combo in
                self?.ensureHotKeyMonitor().start(hotKey: combo) ?? false
            }
            created.onQuit = {
                NSApp.terminate(nil)
            }
            created.shortcutRecorder.attach(
                settings: settings,
                onSuspendGlobalHotKey: created.onSuspendGlobalHotKey
            )
            appState = created
            return created
        }()
        return (state, loginManager)
    }

    private func releaseUIContextIfIdle() {
        guard settingsWindow == nil else { return }
        appState = nil
        launchAtLogin = nil
    }

    private func showPermissionOnboarding(activate: Bool = true) {
        let controller = permissionOnboarding ?? {
            let created = PermissionOnboardingController(settings: settings)
            created.onCheckPermission = { [weak self] in self?.pollAccessibilityStatus() }
            created.onResolve = { [weak self] action in
                guard let self else { return }
                switch action {
                case .finish: break
                case .resume: self.settings.isEnabled = true
                case .retry: self.menuRetry()
                case .configure: self.showSettingsWindow(tab: .spaces)
                case .endPause: self.session.resume()
                case .exceptions: self.showSettingsWindow(tab: .exclusions)
                case .checks: self.showSettingsWindow(tab: .checks)
                case .shortcuts: self.showSettingsWindow(tab: .shortcuts)
                }
            }
            created.onCompletedAuthorization = { [weak self] in
                guard let self else { return }
                if self.pendingOpenSettingsAfterAuth { self.showSettingsWindow() }
            }
            created.onDidClose = { [weak self, weak created] in
                guard let self, self.permissionOnboarding === created else { return }
                self.pendingOpenSettingsAfterAuth = false
                self.permissionOnboarding = nil
                guard self.isAccessibilityTrusted else {
                    self.cancelRecovery()
                    NSApp.terminate(nil)
                    return
                }
                self.scheduleRecovery()
                self.releaseUIContextIfIdle()
            }
            permissionOnboarding = created
            return created
        }()
        controller.showWelcome(activate: activate)
        scheduleRecovery()
    }

    private func configureCallbacks() {
        let recover: () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self, !self.terminating, !self.session.systemSuspended else { return }
                let trusted = EventTapService.isAccessibilityTrusted()
                guard !trusted || !self.eventTapService.isRunning else { return }
                self.setStatusFlags(trusted: trusted, running: false)
                if trusted, let controller = self.permissionOnboarding {
                    controller.handleAuthorizationGranted(self.permissionResult(displayIssue: controller.displayIssue))
                }
                self.updateStatusIconAppearance()
                self.scheduleRecovery()
            }
        }
        eventTapService.onAccessibilityRevoked = recover
        eventTapService.onServiceInterrupted = recover

        session.onChange = { [weak self] in self?.pollAccessibilityStatus() }

        settings.$isEnabled
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled { self.session.resume() }
                self.pollAccessibilityStatus()
            }
            .store(in: &cancellables)

        settings.$enableSpaceSwitching.removeDuplicates().dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled { self.eventTapService.cancelSpaceSwitching() }
                // 分项订阅早于 didSet，待冲突校验与快照发布后再综合启停。
                Task { @MainActor [weak self] in self?.pollAccessibilityStatus() }
            }
            .store(in: &cancellables)

        settings.$optionScrollSwitchesApps.removeDuplicates().dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled { self.eventTapService.cancelAppSwitching() }
                Task { @MainActor [weak self] in self?.pollAccessibilityStatus() }
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(settings.$spaceSwitchModifier, settings.$appSwitchModifier, settings.$scrollBypassModifier)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusIconAppearance() }
            .store(in: &cancellables)

        settings.$hideStatusBarIcon
            .dropFirst()
            .sink { [weak self] hide in
                self?.syncStatusItemVisibility(hide: hide)
            }
            .store(in: &cancellables)

        settings.$showInDock
            .dropFirst()
            .sink { [weak self] show in
                self?.syncDockIconVisibility(showInDock: show)
            }
            .store(in: &cancellables)

        settings.$enableSettingsHotKey
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self = self else { return }
                if !enabled { self.appState?.shortcutRecorder.stopRecording() }
                self.syncGlobalHotKey(enabled: enabled, hotKey: self.settings.settingsHotKey)
            }
            .store(in: &cancellables)

        settings.$settingsHotKey
            .dropFirst()
            .sink { [weak self] combo in
                guard let self = self else { return }
                self.syncGlobalHotKey(enabled: self.settings.enableSettingsHotKey, hotKey: combo)
            }
            .store(in: &cancellables)

        settings.$appLanguage
            .dropFirst()
            .sink { [weak self] _ in
                self?.refreshLocalizedChrome()
            }
            .store(in: &cancellables)
    }

    private func refreshLocalizedChrome() {
        setupMainMenu()
        settingsToolbar?.refreshLanguage()
        updateStatusIconAppearance()
        appState?.shortcutRecorder.clearFeedback()
        if hotKeyRegistrationError != nil, let hotKey = settings.settingsHotKey {
            let errorMessage = L10n.format("conflict.global_occupied", hotKey.displayString)
            hotKeyRegistrationError = errorMessage
            appState?.hotKeyRegistrationError = errorMessage
        }
    }

    private func setStatusFlags(trusted: Bool, running: Bool) {
        if !trusted && isAccessibilityTrusted { permissionOnboarding?.handleAuthorizationRevoked() }
        if trusted { authorizingInSettings = false }
        let accessChanged = isAccessibilityTrusted != trusted
        if accessChanged {
            isAccessibilityTrusted = trusted
            appState?.isAccessibilityTrusted = trusted
        }
        if isEventTapRunning != running {
            isEventTapRunning = running
            appState?.isEventTapRunning = running
        }
        if accessChanged && didPresentLaunchUI {
            syncAccessUI()
            if !trusted && permissionOnboarding == nil {
                showPermissionOnboarding(activate: NSApp.isActive)
            }
        }
    }

    // Only the permission window is available until macOS grants access.
    private func syncAccessUI() {
        if !isAccessibilityTrusted { closeAndReleaseSettingsWindow() }
        setupMainMenu()
        syncStatusItemVisibility(hide: settings.hideStatusBarIcon)
        syncGlobalHotKey(enabled: settings.enableSettingsHotKey, hotKey: settings.settingsHotKey)
        syncDockIconVisibility(showInDock: settings.showInDock)
    }

    private func allowAppAccess() -> Bool {
        guard !terminating, !session.systemSuspended else { return false }
        pollAccessibilityStatus()
        guard isAccessibilityTrusted else {
            showPermissionOnboarding()
            return false
        }
        return true
    }

    private func syncDockIconVisibility(showInDock: Bool) {
        let targetPolicy: NSApplication.ActivationPolicy = isAccessibilityTrusted && showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != targetPolicy else { return }

        let settingsWasVisible = settingsWindow?.isVisible ?? false
        NSApp.setActivationPolicy(targetPolicy)
        if settingsWasVisible, let window = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func syncStatusItemVisibility(hide: Bool) {
        if !isAccessibilityTrusted || hide {
            if let item = statusItem {
                item.menu?.cancelTracking()
                item.menu?.delegate = nil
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

    private func ensureHotKeyMonitor() -> GlobalHotKeyMonitor {
        if let hotKeyMonitor { return hotKeyMonitor }
        let monitor = GlobalHotKeyMonitor { [weak self] in
            Task { @MainActor in self?.showSettingsWindow() }
        }
        hotKeyMonitor = monitor
        return monitor
    }

    private func syncGlobalHotKey(enabled: Bool, hotKey: KeyCombo?) {
        if isAccessibilityTrusted, enabled, let hotKey {
            let registered = ensureHotKeyMonitor().start(hotKey: hotKey)
            // 这里同步的是已保存的组合（如恢复默认）。不让另一组旧键在后台继续工作。
            if !registered { hotKeyMonitor?.stop() }
            let errorMessage = registered ? nil : L10n.format("conflict.global_occupied", hotKey.displayString)
            hotKeyRegistrationError = errorMessage
            appState?.hotKeyRegistrationError = errorMessage
        } else {
            hotKeyMonitor?.stop()
            hotKeyRegistrationError = nil
            appState?.hotKeyRegistrationError = nil
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.setAccessibilityLabel(L10n.string("app.name"))
            button.imagePosition = .imageOnly
        }
        let menu = NSMenu(title: L10n.string("app.name"))
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    private func closeAndReleaseSettingsWindow() {
        appState?.shortcutRecorder.stopRecording()
        guard let window = settingsWindow else { return }
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
        window.delegate = nil
        window.orderOut(nil)
        window.contentViewController = nil
        window.close()
        settingsToolbar = nil
        settingsWindow = nil
        releaseUIContextIfIdle()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow, closedWindow === settingsWindow else {
            return
        }
        appState?.shortcutRecorder.stopRecording()
        settingsWindow?.contentViewController = nil
        settingsWindow?.delegate = nil
        settingsToolbar = nil
        settingsWindow = nil
        releaseUIContextIfIdle()
    }

    func showSettingsWindow(tab: SettingsTab? = nil) {
        guard allowAppAccess() else { return }
        pendingOpenSettingsAfterAuth = false
        permissionOnboarding?.closeAll()
        permissionOnboarding = nil

        let (state, loginManager) = ensureUIContext()
        loginManager.refreshStatus()
        if let tab {
            state.shortcutRecorder.stopRecording()
            state.navigation.selectedTab = tab
        }

        if settingsWindow == nil {
            let hostingController = NSHostingController(
                rootView: SettingsWindowView(
                    appState: state,
                    settings: settings,
                    launchAtLogin: loginManager,
                    navigation: state.navigation,
                    recorder: state.shortcutRecorder
                )
            )
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: SettingsWindowView.preferredSize(for: state.navigation.selectedTab)),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.titlebarSeparatorStyle = .automatic
            window.isMovableByWindowBackground = false
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentViewController = hostingController
            window.contentMinSize = SettingsWindowView.minimumSize
            window.setContentSize(SettingsWindowView.preferredSize(for: state.navigation.selectedTab))
            settingsToolbar = SettingsToolbar(window: window, navigation: state.navigation, recorder: state.shortcutRecorder)
            window.center()
            self.settingsWindow = window
        }

        guard let window = settingsWindow else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        state.refreshDisplays(preferred: window.screen)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow {
            settingsToolbar?.userResizedWindow = true
        }
    }

    func windowDidChangeScreen(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow {
            appState?.refreshDisplays(preferred: window.screen)
        }
    }

    private func observeSystemChanges() {
        clockObserver = NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.session.recheckDeadline() }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMenuBarRegions()
                self?.appState?.refreshDisplays()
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
                    self?.appState?.refreshDisplays()
                }
            }
        )

        // 切到任意前台应用（例如开启独立平滑滚动规则的 Edge / Chrome）时，检查 Tap 健康与优先级
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard !self.session.systemSuspended else { return }
                    let wasRunning = self.isEventTapRunning
                    if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                        self.session.exclusions.updateFrontmost(app)
                        self.checkSettingsTransition(app)
                    } else {
                        self.refreshForeground()
                    }
                    if wasRunning && self.isEventTapRunning { self.eventTapService.ensureHealthyAndPrioritized() }
                }
            }
        )

        // 监听二次启动发来的唤起通知（例如隐藏状态栏图标后双击应用），直接由已运行的单实例打开设置
        let dnc = DistributedNotificationCenter.default()
        distributedObservers.append(dnc.addObserver(
            forName: Self.reopenExistingInstanceNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleReopenRequest() }
        })
        distributedObservers.append(dnc.addObserver(
            forName: .init("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.session.systemSuspended else { return }
                self.pollAccessibilityStatus()
            }
        })

        // 锁屏、显示器休眠、系统睡眠和快速切换用户可重叠，只有最后一个状态解除才恢复。
        for (name, entering) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            distributedObservers.append(dnc.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleSuspension(.locked, entering: entering) }
            })
        }
        let transitions: [(Notification.Name, SwitchingSession.Suspension, Bool)] = [
            (NSWorkspace.willSleepNotification, .sleep, true),
            (NSWorkspace.didWakeNotification, .sleep, false),
            (NSWorkspace.screensDidSleepNotification, .display, true),
            (NSWorkspace.screensDidWakeNotification, .display, false),
            (NSWorkspace.sessionDidResignActiveNotification, .inactiveUser, true),
            (NSWorkspace.sessionDidBecomeActiveNotification, .inactiveUser, false)
        ]
        for (name, reason, entering) in transitions {
            workspaceObservers.append(wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleSuspension(reason, entering: entering) }
            })
        }
    }

    private func refreshForeground() {
        // 系统唤醒时前台进程可能暂时未知，此时保留原来的例外，等待可靠的前台通知。
        if let app = NSWorkspace.shared.frontmostApplication {
            session.exclusions.updateFrontmost(app)
        }
    }

    private func handleSuspension(_ reason: SwitchingSession.Suspension, entering: Bool) {
        guard !terminating else { return }
        let suspended = session.systemSuspended
        if entering {
            if !suspended {
                authorizingInSettings = false
                wakeRecoveryWorkItem?.cancel()
                wakeRecoveryWorkItem = nil
                appState?.shortcutRecorder.stopRecording()
            }
        } else if session.isLastSuspension(reason) {
            // 在恢复监听前更新前台例外和限时暂停，避免短暂启用不该运行的手势。
            refreshForeground()
            session.recheckDeadline()
        }
        session.setSuspended(reason, entering)
        guard suspended, !session.systemSuspended else { return }
        if deferredLaunch { presentLaunchUI() }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.wakeRecoveryWorkItem = nil
            guard !self.terminating, !self.session.systemSuspended else { return }
            self.refreshForeground()
            self.appState?.refreshDisplays()
            if self.isEventTapRunning {
                self.refreshMenuBarRegions()
                self.eventTapService.ensureHealthyAndPrioritized()
            }
        }
        wakeRecoveryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: item)
    }

    private func refreshMenuBarRegions() {
        guard !session.systemSuspended else { return }
        let regions = MenuBarHitTester.currentScreenRegions()
        eventTapService.updateMenuBarRegions(regions)
    }

    // 通知和主动打开设置随时生效。计时器只兜底漏掉的通知或启动失败，每次仅保留一个。
    private enum RetryReason {
        case guide, permission, listener

        func delay(after attempts: Int) -> TimeInterval {
            switch self {
            case .guide:
                // 进入引导的前半分钟保持快速响应，长时间未操作时逐步放缓。
                if attempts < 60 { return 0.5 }
                if attempts < 120 { return 1 }
                if attempts < 144 { return 5 }
                return 30
            case .permission, .listener:
                let delays: [TimeInterval] = self == .listener
                    ? [1, 3, 10, 30, 60, 120, 300] : [5, 15, 30, 60, 120, 300]
                return delays[min(attempts, delays.count - 1)]
            }
        }
    }

    private func cancelRecovery() {
        recoveryTimer?.invalidate()
        recoveryTimer = nil
        retryReason = nil
        retryAttempt = 0
    }

    private func scheduleRecovery() {
        guard !terminating, !session.systemSuspended else { cancelRecovery(); return }
        let reason: RetryReason
        if !isAccessibilityTrusted && (permissionOnboarding?.isShowingAnyUI == true || (authorizingInSettings && settings.configSnapshot().isEnabled)) {
            reason = .guide
        } else if session.shouldListen(trusted: true, config: settings.configSnapshot()) && !isEventTapRunning {
            reason = isAccessibilityTrusted ? .listener : .permission
        } else {
            cancelRecovery()
            return
        }
        if retryReason != reason {
            cancelRecovery()
            retryReason = reason
        }
        guard recoveryTimer == nil else { return }
        let interval = reason.delay(after: retryAttempt)
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.recoveryTimer === timer else { return }
                self.recoveryTimer = nil
                self.retryAttempt += 1
                // 权限未变时不重复刷新界面或操作监听。
                let trusted = EventTapService.isAccessibilityTrusted()
                if !trusted && !self.isAccessibilityTrusted {
                    self.scheduleRecovery()
                } else {
                    self.pollAccessibilityStatus(trusted: trusted)
                }
            }
        }
        timer.tolerance = interval / 10
        recoveryTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func checkSettingsTransition(_ app: NSRunningApplication) {
        permissionOnboarding?.frontmostChanged(app.bundleIdentifier)
        let leaving = authorizingInSettings
        authorizingInSettings = !isAccessibilityTrusted && app.bundleIdentifier == "com.apple.systempreferences"
        if leaving || authorizingInSettings { checkPermissionOnActivation() }
    }

    private func checkPermissionOnActivation() {
        guard !terminating, !session.systemSuspended, !isAccessibilityTrusted else { return }
        cancelRecovery()
        pollAccessibilityStatus()
    }

    private func pollAccessibilityStatus(trusted supplied: Bool? = nil) {
        guard !terminating else { return }
        let trusted = session.systemSuspended ? isAccessibilityTrusted : (supplied ?? EventTapService.isAccessibilityTrusted())
        let shouldRun = session.shouldListen(trusted: trusted, config: settings.configSnapshot())
        if shouldRun && !isEventTapRunning { refreshMenuBarRegions() }
        eventTapService.setPaused(!shouldRun)
        if !trusted && eventTapService.isRunning { eventTapService.stop() }
        setStatusFlags(trusted: trusted, running: shouldRun && eventTapService.isRunning)
        if trusted && !session.systemSuspended, let permissionOnboarding {
            permissionOnboarding.handleAuthorizationGranted(permissionResult(displayIssue: permissionOnboarding.displayIssue))
        }
        scheduleRecovery()
        updateStatusIconAppearance()
    }

    private func permissionResult(displayIssue: DisplayCheck.Issue?) -> PermissionResult {
        let config = settings.configSnapshot()
        let status = SwitchingStatus(config: config, trusted: true, running: isEventTapRunning, session: session)
        switch status {
        case .paused: return .init(action: .resume, detail: L10n.string("onboarding.paused"))
        case .timedPause: return .init(action: .endPause, detail: status.text)
        case .excluded: return .init(action: .exceptions, detail: status.text)
        case .noActions: return .init(action: .configure, detail: status.text)
        case .conflict: return .init(action: .shortcuts, detail: status.text)
        case .active, .spacesOnly, .appsOnly:
            if status == .spacesOnly, let issue = displayIssue {
                let key = issue == .single ? "onboarding.single" : "checks.inspect"
                return .init(action: .checks, detail: L10n.string(key))
            }
            let apps = status == .appsOnly || (status == .active && displayIssue != nil)
            let tip = PermissionOnboardingViewModel.gestureDescription(apps: apps, config: config)
            return .init(action: .finish, detail: tip)
        case .singleSpace, .checking, .spaceIssue: return .init(action: .checks, detail: status.text)
        case .needsPermission, .stopped: return .init(action: .retry, detail: L10n.string("onboarding.stopped"))
        }
    }

    private func updateStatusIconAppearance() {
        guard let button = statusItem?.button else { return }
        let config = settings.configSnapshot()
        let status = SwitchingStatus(config: config, trusted: isAccessibilityTrusted, running: isEventTapRunning, session: session)
        let label: String
        if status == .timedPause, let pause = session.pauseLabels(trusted: true, config: config) {
            label = pause.deadline
        } else if status == .excluded, let name = session.excludedAppName {
            label = L10n.format("pause.excluded", name)
        } else {
            label = status.text
        }
        let image = status.menuBarIcon?.image
        if button.image !== image { button.image = image }
        button.toolTip = L10n.string("app.name") + " — " + label
        button.setAccessibilityValue(label)
    }

    private enum StatusMenuMode {
        case standard, context, diagnostics

        init(event: NSEvent?) {
            if event?.modifierFlags.contains(.option) == true {
                self = .diagnostics
            } else if event?.type == .rightMouseDown || event?.type == .rightMouseUp
                        || event?.modifierFlags.contains(.control) == true {
                self = .context
            } else {
                self = .standard
            }
        }
    }

    // AppKit owns tracking, focus, keyboard navigation and dismissal.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem?.menu else { return }
        let mode = StatusMenuMode(event: NSApp.currentEvent)
        reconcileActiveSession()
        guard allowAppAccess() else {
            menu.removeAllItems()
            menu.cancelTracking()
            return
        }
        refreshForeground()
        populateStatusMenu(menu, mode: mode)
    }

    private func populateStatusMenu(_ menu: NSMenu, mode: StatusMenuMode) {
        menu.removeAllItems()
        guard isAccessibilityTrusted else { return }
        @discardableResult
        func command(_ title: String, _ symbol: String, _ action: Selector, key: String = "") -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            return item
        }

        if mode == .diagnostics {
            command(L10n.string("menu.diagnostics"), SettingsTab.checks.symbol, #selector(menuOpenDiagnostics))
            command(L10n.string("menu.copy_diagnostics"), "doc.on.doc", #selector(menuCopyDiagnostics))
        } else {
            let config = settings.configSnapshot()
            let status = SwitchingStatus(config: config, trusted: true, running: isEventTapRunning, session: session)
            let pause = session.pauseLabels(trusted: true, config: config)
            let exception = session.exclusions.menuAction
            switch status {
            case .stopped:
                command(L10n.string("menu.retry"), "arrow.clockwise", #selector(menuRetry))
            case .conflict:
                command(L10n.string("menu.shortcuts"), SettingsTab.shortcuts.symbol, #selector(menuOpenShortcuts))
            case .noActions:
                command(L10n.string("menu.switching"), SettingsTab.spaces.symbol, #selector(menuOpenSwitching))
            case .excluded where mode == .standard:
                if let exception, exception.currentlyPaused {
                    command(exception.title, exception.remove ? "minus.circle" : "plus.circle",
                            #selector(menuChangeException(_:))).representedObject = exception
                }
            default: break
            }
            if let pause, mode == .standard {
                command(pause.action, "timer", #selector(resumeTemporaryPause)).toolTip = pause.deadline
            } else {
                command(L10n.string(settings.isEnabled ? "menu.pause" : "menu.resume"),
                        settings.isEnabled ? "pause.circle" : "play.circle", #selector(menuToggleEnabled))
            }
            if mode == .context {
                menu.addItem(.separator())
                if let pause {
                    command(pause.action, "timer", #selector(resumeTemporaryPause)).toolTip = pause.deadline
                } else if settings.isEnabled {
                    let pauseMenu = NSMenu(title: L10n.string("pause.title"))
                    for duration in SwitchingSession.durations {
                        let item = pauseMenu.addItem(withTitle: L10n.format("pause.minutes", String(duration)),
                                                     action: #selector(menuPause(_:)), keyEquivalent: "")
                        item.tag = duration
                        item.target = self
                    }
                    let item = menu.addItem(withTitle: pauseMenu.title, action: nil, keyEquivalent: "")
                    item.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
                    item.submenu = pauseMenu
                }
                if let exception {
                    command(exception.title, exception.remove ? "minus.circle" : "plus.circle",
                            #selector(menuChangeException(_:))).representedObject = exception
                }
                command(L10n.string("exclusions.manage"), SettingsTab.exclusions.symbol, #selector(menuOpenExclusions))
            }
        }
        menu.addItem(.separator())
        command(L10n.string("menu.settings"), "gearshape", #selector(menuOpenSettingsWindow), key: ",")
        if mode == .context {
            command(L10n.string("menu.about"), SettingsTab.about.symbol, #selector(menuOpenAbout))
        }
        command(L10n.string("action.quit_app"), "power", #selector(menuQuit), key: "q")
    }

    @objc private func menuOpenSwitching() { showSettingsWindow(tab: .spaces) }
    @objc private func menuOpenShortcuts() { showSettingsWindow(tab: .shortcuts) }

    @objc private func menuOpenDiagnostics() {
        showSettingsWindow(tab: .checks)
    }

    @objc private func menuCopyDiagnostics() {
        guard isAccessibilityTrusted else { return }
        let config = settings.configSnapshot()
        let taps = EventTapOrderInspector.evaluate(taps: EventTapOrderInspector.currentSystemTaps(), ownPID: getpid())
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let lines = [
            "TopSwitch \(version) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "AccessibilityTrusted: \(isAccessibilityTrusted), EventTapRunning: \(isEventTapRunning), TapOrder: \(taps)",
            "Enabled: \(config.isEnabled), Spaces: \(config.enableSpaceSwitching), Apps: \(config.optionScrollSwitchesApps)",
            "Threshold: \(Int(config.swipeThresholdPt))pt, Cooldown: \(Int(config.wheelCooldownSeconds * 1000))ms",
            "Exclusions: \(session.exclusions.applications.count) (allowlist=\(session.exclusions.isAllowlistMode))",
            "Screens: \(NSScreen.screens.count)"
        ]
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }

    @objc private func menuRetry() {
        cancelRecovery()
        pollAccessibilityStatus()
        if isEventTapRunning { eventTapService.ensureHealthyAndPrioritized() }
    }

    @objc private func menuOpenExclusions() { showSettingsWindow(tab: .exclusions) }

    @objc private func menuOpenAbout() { showSettingsWindow(tab: .about) }

    @objc private func menuOpenSettingsWindow() {
        showSettingsWindow()
    }

    @objc private func menuPause(_ item: NSMenuItem) {
        guard isAccessibilityTrusted else { return }
        session.pause(minutes: item.tag)
    }

    @objc private func menuChangeException(_ item: NSMenuItem) {
        guard isAccessibilityTrusted else { return }
        if let action = item.representedObject as? AppExclusions.MenuAction { session.exclusions.apply(action) }
    }
    @objc private func resumeTemporaryPause() {
        guard isAccessibilityTrusted else { return }
        session.resume()
    }

    @objc private func menuToggleEnabled() {
        guard isAccessibilityTrusted else { return }
        settings.isEnabled.toggle()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
