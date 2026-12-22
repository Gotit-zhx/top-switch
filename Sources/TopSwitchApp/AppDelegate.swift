import AppKit
import Combine
import Foundation
import SwiftUI
import TopSwitchCore

/// TopSwitch 进程入口（供薄可执行壳 `Sources/TopSwitch/main.swift` 调用）
public enum TopSwitchApplication {
    /// 启动 TopSwitch `NSApplication` 主事件循环
    @MainActor
    public static func run() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

/// 独立封装异步诊断任务，确保 `@MainActor` `AppState` 析构时无告警自动取消。
private final class DiagnosticsTaskBox: @unchecked Sendable {
    var task: Task<Void, Never>?

    deinit {
        task?.cancel()
    }

    func replace(with next: Task<Void, Never>?) {
        task?.cancel()
        task = next
    }
}

@MainActor
final class AppState: ObservableObject {
    let settings: TopSwitchSettings
    let launchAtLogin: LaunchAtLoginManager
    let session: SwitchingSession
    let runtimeStatus: RuntimeStatusStore
    let navigation: SettingsNavigationState
    let shortcutRecorder = ShortcutRecorderController()

    @Published var displays: [DisplayCheck] = []
    private(set) var hasReadDisplays = false
    private let diagnosticsTaskBox = DiagnosticsTaskBox()
    private var forwarders = Set<AnyCancellable>()

    var checkingDisplays: Bool { !hasReadDisplays && diagnosticsTaskBox.task != nil }
    var displayIssue: DisplayCheck.Issue? {
        displays.isEmpty && hasReadDisplays ? .unknown : displays.first?.issue
    }
    var pauseLabels: (deadline: String, action: String)? {
        session.pauseLabels(trusted: isAccessibilityTrusted, config: settings.configSnapshot())
    }

    var isAccessibilityTrusted: Bool {
        get { runtimeStatus.isAccessibilityTrusted }
        set { runtimeStatus.isAccessibilityTrusted = newValue }
    }

    var isEventTapRunning: Bool {
        get { runtimeStatus.isEventTapRunning }
        set { runtimeStatus.isEventTapRunning = newValue }
    }

    var hotKeyRegistrationError: String? {
        get { runtimeStatus.hotKeyRegistrationError }
        set { runtimeStatus.hotKeyRegistrationError = newValue }
    }

    var onSuspendGlobalHotKey: ((Bool) -> Void)?
    var onRetryService: (() -> Void)?
    var onQuit: (() -> Void)?

    init(
        settings: TopSwitchSettings,
        launchAtLogin: LaunchAtLoginManager,
        session: SwitchingSession,
        runtimeStatus: RuntimeStatusStore = RuntimeStatusStore(),
        navigationDefaults: UserDefaults? = nil
    ) {
        self.navigation = SettingsNavigationState(defaults: navigationDefaults)
        self.settings = settings
        self.launchAtLogin = launchAtLogin
        self.session = session
        self.runtimeStatus = runtimeStatus

        session.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }.store(in: &forwarders)

        runtimeStatus.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }.store(in: &forwarders)
    }

    deinit {
        diagnosticsTaskBox.replace(with: nil)
    }

    func refreshDisplays(preferred: NSScreen? = nil) {
        let inputs = DisplayCheck.inputs(preferred: preferred)
        let task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let results = await DisplayCheck.read(inputs)
            guard !Task.isCancelled else { return }
            self?.finishDisplayCheck(results)
        }
        diagnosticsTaskBox.replace(with: task)
    }

    func finishDisplayCheck(_ results: [DisplayCheck]) {
        diagnosticsTaskBox.replace(with: nil)
        hasReadDisplays = true
        displays = results
    }

    func retryService() { onRetryService?() }
    func quitApp() { onQuit?() }
}

/// TopSwitch 组合根：连接设置、事件监听、菜单栏、挂起/恢复协调器与窗口控制器。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings: TopSwitchSettings
    let session: SwitchingSession
    let runtimeStatus: RuntimeStatusStore
    let eventTapService: any EventTapControlling
    let ports: AppSystemPorts
    let recoveryCoordinator = AccessibilityRecoveryCoordinator()
    let suspensionCoordinator: SystemSuspensionCoordinator
    lazy var statusMenu: StatusMenuController = StatusMenuController(
        settings: settings,
        session: session,
        runtimeStatus: runtimeStatus,
        actions: makeStatusMenuActions()
    )

    // 全部 UI 相关对象按需懒创建并在关闭后立即释放，后台常驻时零 SwiftUI / CoreAnimation / GPU 显存占用
    private var launchAtLogin: LaunchAtLoginManager?
    private(set) var appState: AppState?
    private(set) var permissionOnboarding: PermissionOnboardingController?
    private(set) var settingsWindowController: SettingsWindowController?
    private var hotKeyMonitor: (any HotKeyRegistering)?

    private var terminating = false
    private var deferredLaunch = false
    private var pendingOpenSettingsAfterAuth = false
    private var didPresentLaunchUI = false
    private var cancellables = Set<AnyCancellable>()
    private var terminatedAsDuplicate = false

    override convenience init() {
        self.init(settings: TopSwitchSettings(), session: SwitchingSession(), ports: .live)
    }

    init(
        settings: TopSwitchSettings,
        session: SwitchingSession,
        runtimeStatus: RuntimeStatusStore = RuntimeStatusStore(),
        ports: AppSystemPorts = .live
    ) {
        self.settings = settings
        self.session = session
        self.runtimeStatus = runtimeStatus
        self.ports = ports
        self.eventTapService = ports.makeEventTap(settings)
        self.suspensionCoordinator = SystemSuspensionCoordinator(session: session, ports: ports)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.topswitch.app"
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let existingInstances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }
        if !existingInstances.isEmpty {
            terminatedAsDuplicate = true
            DistributedNotificationCenter.default().postNotificationName(
                SystemSuspensionCoordinator.reopenExistingInstanceNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            ports.terminateApp()
            return
        }

        settings.applyLanguagePreference()
        SkyLightHotKeyBridge.updateScreensHaveSeparateSpaces(ports.screensHaveSeparateSpaces())
        session.exclusions.updateFrontmost(ports.frontmostApplication())
        configureCallbacks()
        suspensionCoordinator.startObserving(handlers: makeSuspensionHandlers())
        suspensionCoordinator.detectSuspensionAtLaunch(ports.sessionInfo(), handlers: makeSuspensionHandlers())
        guard !session.systemSuspended else {
            deferredLaunch = true
            return
        }
        pollAccessibilityStatus()
        presentLaunchUI()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        suspensionCoordinator.reconcileActiveSession(handlers: makeSuspensionHandlers())
        launchAtLogin?.refreshStatus()
        if !runtimeStatus.isAccessibilityTrusted {
            checkPermissionOnActivation()
        } else if recoveryCoordinator.recoveryTimer != nil
            || settingsWindowController != nil
            || permissionOnboarding != nil
        {
            pollAccessibilityStatus()
        }
        if let window = settingsWindowController?.settingsWindow {
            appState?.refreshDisplays(preferred: window.screen)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !terminatedAsDuplicate else { return }
        terminating = true
        suspensionCoordinator.stopAll()
        recoveryCoordinator.cancel()
        permissionOnboarding?.closeAll()
        permissionOnboarding = nil
        statusMenu.syncStatusItemVisibility(hide: true)
        closeAndReleaseSettingsWindow()
        hotKeyMonitor?.stop()
        hotKeyMonitor = nil
        eventTapService.stop()
        cancellables.removeAll()
    }

    // MARK: - Window & Onboarding Presentation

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

        if settingsWindowController == nil {
            let controller = SettingsWindowController(appState: state)
            controller.onWillClose = { [weak self] in
                self?.settingsWindowController = nil
                self?.releaseUIContextIfIdle()
            }
            settingsWindowController = controller
        }

        guard let window = settingsWindowController?.settingsWindow else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        state.refreshDisplays(preferred: window.screen)
        ports.presentWindow(window, true)
    }

    func configureCallbacks() {
        let recover: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self, !self.terminating, !self.session.systemSuspended else { return }
                let trusted = self.ports.isAccessibilityTrusted()
                guard !trusted || !self.eventTapService.isRunning else { return }
                self.setStatusFlags(trusted: trusted, running: false)
                if trusted, let controller = self.permissionOnboarding {
                    controller.handleAuthorizationGranted(self.permissionResult(displayIssue: controller.displayIssue))
                }
                self.statusMenu.updateStatusIconAppearance()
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

        settings.$enableAppSwitching.removeDuplicates().dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled { self.eventTapService.cancelAppSwitching() }
                Task { @MainActor [weak self] in self?.pollAccessibilityStatus() }
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(
            settings.$spaceSwitchModifier,
            settings.$appSwitchModifier,
            settings.$scrollBypassModifier
        )
        .dropFirst()
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in self?.statusMenu.updateStatusIconAppearance() }
        .store(in: &cancellables)

        settings.$hideStatusBarIcon
            .dropFirst()
            .sink { [weak self] hide in self?.statusMenu.syncStatusItemVisibility(hide: hide) }
            .store(in: &cancellables)

        settings.$showInDock
            .dropFirst()
            .sink { [weak self] show in self?.syncDockIconVisibility(showInDock: show) }
            .store(in: &cancellables)

        settings.$enableSettingsHotKey
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled { self.appState?.shortcutRecorder.stopRecording() }
                self.syncGlobalHotKey(enabled: enabled, hotKey: self.settings.settingsHotKey)
            }
            .store(in: &cancellables)

        settings.$settingsHotKey
            .dropFirst()
            .sink { [weak self] combo in
                guard let self else { return }
                self.syncGlobalHotKey(enabled: self.settings.enableSettingsHotKey, hotKey: combo)
            }
            .store(in: &cancellables)

        // 全局唯一语言变更订阅（先更新 L10n，再刷新主菜单、设置窗工具栏与状态图标）
        settings.$appLanguage
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] newLanguage in
                TopSwitchSettings.applyLanguagePreference(newLanguage)
                self?.refreshLocalizedChrome()
            }
            .store(in: &cancellables)
    }

    func pollAccessibilityStatus(trusted supplied: Bool? = nil) {
        guard !terminating else { return }
        let trusted =
            session.systemSuspended
            ? runtimeStatus.isAccessibilityTrusted
            : (supplied ?? ports.isAccessibilityTrusted())
        let shouldRun = session.shouldListen(trusted: trusted, config: settings.configSnapshot())
        if shouldRun && !runtimeStatus.isEventTapRunning { refreshMenuBarRegions() }
        eventTapService.setPaused(!shouldRun)
        if !trusted && eventTapService.isRunning { eventTapService.stop() }
        setStatusFlags(trusted: trusted, running: shouldRun && eventTapService.isRunning)
        if trusted && !session.systemSuspended, let permissionOnboarding {
            permissionOnboarding.handleAuthorizationGranted(
                permissionResult(displayIssue: permissionOnboarding.displayIssue)
            )
        }
        scheduleRecovery()
        statusMenu.updateStatusIconAppearance()
    }

    func scheduleRecovery() {
        let config = settings.configSnapshot()
        let shouldListenIfTrusted = session.shouldListen(trusted: true, config: config)
        recoveryCoordinator.schedule(
            terminating: terminating,
            systemSuspended: session.systemSuspended,
            isTrusted: runtimeStatus.isAccessibilityTrusted,
            isRunning: runtimeStatus.isEventTapRunning,
            isShowingOnboardingUI: permissionOnboarding?.isShowingAnyUI == true,
            config: config,
            shouldListenIfTrusted: shouldListenIfTrusted,
            checkTrusted: ports.isAccessibilityTrusted
        ) { [weak self] trusted in
            self?.pollAccessibilityStatus(trusted: trusted)
        }
    }

    func checkPermissionOnActivation() {
        guard !terminating, !session.systemSuspended, !runtimeStatus.isAccessibilityTrusted else { return }
        recoveryCoordinator.cancel()
        pollAccessibilityStatus()
    }

    func permissionResult(displayIssue: DisplayCheck.Issue?) -> PermissionResult {
        let config = settings.configSnapshot()
        let status = SwitchingStatus(
            config: config,
            trusted: true,
            running: runtimeStatus.isEventTapRunning,
            session: session
        )
        switch status {
        case .paused:
            return .init(action: .resume, detail: L10n.string("onboarding.paused"))
        case .timedPause:
            return .init(action: .endPause, detail: status.text)
        case .excluded:
            return .init(action: .exceptions, detail: status.text)
        case .noActions:
            return .init(action: .configure, detail: status.text)
        case .conflict:
            return .init(action: .shortcuts, detail: status.text)
        case .active, .spacesOnly, .appsOnly:
            if status == .spacesOnly, let issue = displayIssue {
                let key = issue == .single ? "onboarding.single" : "checks.inspect"
                return .init(action: .checks, detail: L10n.string(key))
            }
            let apps = status == .appsOnly || (status == .active && displayIssue != nil)
            let tip = PermissionOnboardingViewModel.gestureDescription(apps: apps, config: config)
            return .init(action: .finish, detail: tip)
        case .singleSpace, .checking, .spaceIssue:
            return .init(action: .checks, detail: status.text)
        case .needsPermission, .stopped:
            return .init(action: .retry, detail: L10n.string("onboarding.stopped"))
        }
    }

    func makeSuspensionHandlers() -> SystemSuspensionCoordinator.Handlers {
        SystemSuspensionCoordinator.Handlers(
            onSystemClockChanged: { [weak self] in self?.session.recheckDeadline() },
            onDisplayGeometryChanged: { [weak self] in self?.refreshDisplayGeometry() },
            onApplicationActivated: { [weak self] app in self?.handleApplicationActivated(app) },
            onReopenExistingInstance: { [weak self] in self?.showSettingsWindow() },
            onAccessibilityChanged: { [weak self] in
                guard let self, !self.session.systemSuspended else { return }
                self.pollAccessibilityStatus()
            },
            onEnteringSuspension: { [weak self] in
                self?.recoveryCoordinator.authorizingInSettings = false
                self?.appState?.shortcutRecorder.stopRecording()
            },
            onBeforeExitFinalSuspension: { [weak self] in
                self?.refreshForeground()
                self?.session.recheckDeadline()
            },
            onExitedAllSuspensions: { [weak self] in
                guard let self, self.deferredLaunch else { return }
                self.presentLaunchUI()
            },
            onWakeRecoveryFired: { [weak self] in
                guard let self else { return }
                self.refreshForeground()
                self.appState?.refreshDisplays()
                if self.runtimeStatus.isEventTapRunning {
                    self.refreshMenuBarRegions()
                    self.eventTapService.ensureHealthyAndPrioritized()
                }
            }
        )
    }

    // MARK: - Private Composition Helpers

    private func makeStatusMenuActions() -> StatusMenuController.Actions {
        StatusMenuController.Actions(
            onPrepareMenuOpen: { [weak self] in
                guard let self else { return false }
                self.suspensionCoordinator.reconcileActiveSession(handlers: self.makeSuspensionHandlers())
                guard self.allowAppAccess() else { return false }
                self.refreshForeground()
                return true
            },
            onOpenSettingsTab: { [weak self] tab in self?.showSettingsWindow(tab: tab) },
            onRetryService: { [weak self] in self?.retryService() },
            onCopyDiagnostics: { [weak self] in self?.copyDiagnosticsSummary() },
            onToggleEnabled: { [weak self] in self?.settings.isEnabled.toggle() },
            onPauseMinutes: { [weak self] minutes in self?.session.pause(minutes: minutes) },
            onResumeTemporaryPause: { [weak self] in self?.session.resume() },
            onApplyExclusionAction: { [weak self] action in self?.session.exclusions.apply(action) },
            onQuit: { [weak self] in self?.ports.terminateApp() }
        )
    }

    private func presentLaunchUI() {
        deferredLaunch = false
        didPresentLaunchUI = true
        syncAccessUI()
        let trusted = runtimeStatus.isAccessibilityTrusted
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

    private func ensureUIContext() -> (AppState, LaunchAtLoginManager) {
        let loginManager =
            launchAtLogin
            ?? {
                let created = LaunchAtLoginManager(service: ports.makeLoginService())
                launchAtLogin = created
                return created
            }()
        let state =
            appState
            ?? {
                let created = AppState(
                    settings: settings,
                    launchAtLogin: loginManager,
                    session: session,
                    runtimeStatus: runtimeStatus,
                    navigationDefaults: .standard
                )
                created.onSuspendGlobalHotKey = { [weak self] suspended in
                    guard let self else { return }
                    if suspended {
                        self.hotKeyMonitor?.stop()
                    } else {
                        self.syncGlobalHotKey(
                            enabled: self.settings.enableSettingsHotKey, hotKey: self.settings.settingsHotKey)
                    }
                }
                created.onRetryService = { [weak self] in self?.retryService() }
                created.shortcutRecorder.tryRegisterSettingsHotKey = { [weak self] combo in
                    self?.ensureHotKeyMonitor().start(hotKey: combo) ?? false
                }
                created.onQuit = { [weak self] in self?.ports.terminateApp() }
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
        guard settingsWindowController == nil else { return }
        appState = nil
        launchAtLogin = nil
    }

    private func showPermissionOnboarding(activate: Bool = true) {
        let controller =
            permissionOnboarding
            ?? {
                let created = PermissionOnboardingController(settings: settings, ports: ports)
                created.onCheckPermission = { [weak self] in self?.pollAccessibilityStatus() }
                created.onResolve = { [weak self] action in
                    guard let self else { return }
                    switch action {
                    case .finish: break
                    case .resume: self.settings.isEnabled = true
                    case .retry: self.retryService()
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
                    guard self.runtimeStatus.isAccessibilityTrusted else {
                        self.recoveryCoordinator.cancel()
                        self.ports.terminateApp()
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

    private func refreshLocalizedChrome() {
        statusMenu.setupMainMenu()
        settingsWindowController?.refreshForLanguageChange()
        statusMenu.updateStatusIconAppearance()
        appState?.shortcutRecorder.clearFeedback()
        if runtimeStatus.hotKeyRegistrationError != nil, let hotKey = settings.settingsHotKey {
            runtimeStatus.hotKeyRegistrationError = L10n.format("conflict.global_occupied", hotKey.displayString)
        }
    }

    private func setStatusFlags(trusted: Bool, running: Bool) {
        if !trusted && runtimeStatus.isAccessibilityTrusted {
            permissionOnboarding?.handleAuthorizationRevoked()
        }
        if trusted { recoveryCoordinator.authorizingInSettings = false }
        let accessChanged = runtimeStatus.isAccessibilityTrusted != trusted
        if accessChanged {
            runtimeStatus.isAccessibilityTrusted = trusted
        }
        if runtimeStatus.isEventTapRunning != running {
            runtimeStatus.isEventTapRunning = running
        }
        if accessChanged && didPresentLaunchUI {
            syncAccessUI()
            if !trusted && permissionOnboarding == nil {
                showPermissionOnboarding(activate: NSApp.isActive)
            }
        }
    }

    private func syncAccessUI() {
        if !runtimeStatus.isAccessibilityTrusted { closeAndReleaseSettingsWindow() }
        statusMenu.setupMainMenu()
        statusMenu.syncStatusItemVisibility(hide: settings.hideStatusBarIcon)
        syncGlobalHotKey(enabled: settings.enableSettingsHotKey, hotKey: settings.settingsHotKey)
        syncDockIconVisibility(showInDock: settings.showInDock)
    }

    private func allowAppAccess() -> Bool {
        guard !terminating, !session.systemSuspended else { return false }
        pollAccessibilityStatus()
        guard runtimeStatus.isAccessibilityTrusted else {
            showPermissionOnboarding()
            return false
        }
        return true
    }

    private func syncDockIconVisibility(showInDock: Bool) {
        let targetPolicy: NSApplication.ActivationPolicy =
            runtimeStatus.isAccessibilityTrusted && showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != targetPolicy else { return }

        let settingsWasVisible = settingsWindowController?.settingsWindow.isVisible ?? false
        NSApp.setActivationPolicy(targetPolicy)
        if settingsWasVisible, let window = settingsWindowController?.settingsWindow {
            ports.presentWindow(window, true)
        }
    }

    private func ensureHotKeyMonitor() -> any HotKeyRegistering {
        if let hotKeyMonitor { return hotKeyMonitor }
        let monitor = ports.makeHotKeyMonitor { [weak self] in
            self?.showSettingsWindow()
        }
        hotKeyMonitor = monitor
        return monitor
    }

    private func syncGlobalHotKey(enabled: Bool, hotKey: KeyCombo?) {
        if runtimeStatus.isAccessibilityTrusted, enabled, let hotKey {
            let registered = ensureHotKeyMonitor().start(hotKey: hotKey)
            if !registered { hotKeyMonitor?.stop() }
            runtimeStatus.hotKeyRegistrationError =
                registered
                ? nil
                : L10n.format("conflict.global_occupied", hotKey.displayString)
        } else {
            hotKeyMonitor?.stop()
            runtimeStatus.hotKeyRegistrationError = nil
        }
    }

    private func closeAndReleaseSettingsWindow() {
        guard let controller = settingsWindowController else { return }
        settingsWindowController = nil
        controller.closeAndRelease()
        releaseUIContextIfIdle()
    }

    private func refreshDisplayGeometry() {
        SkyLightHotKeyBridge.updateScreensHaveSeparateSpaces(ports.screensHaveSeparateSpaces())
        refreshMenuBarRegions()
        appState?.refreshDisplays()
    }

    private func refreshMenuBarRegions() {
        guard !session.systemSuspended else { return }
        eventTapService.updateMenuBarRegions(ports.screenRegions())
    }

    private func refreshForeground() {
        if let app = ports.frontmostApplication() {
            session.exclusions.updateFrontmost(app)
        }
    }

    private func handleApplicationActivated(_ app: SystemSuspensionCoordinator.ActivatedApplication?) {
        guard !session.systemSuspended else { return }
        let wasRunning = runtimeStatus.isEventTapRunning
        if let app {
            if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                if app.bundleIdentifier != nil || session.exclusions.isAllowlistMode {
                    session.exclusions.updateFrontmost(bundleID: app.bundleIdentifier, name: app.localizedName)
                }
            }
            permissionOnboarding?.frontmostChanged(app.bundleIdentifier)
            if recoveryCoordinator.noteActivatedApp(
                app.bundleIdentifier,
                isTrusted: runtimeStatus.isAccessibilityTrusted
            ) {
                checkPermissionOnActivation()
            }
        } else {
            refreshForeground()
        }
        if wasRunning && runtimeStatus.isEventTapRunning {
            eventTapService.ensureHealthyAndPrioritized()
        }
    }

    private func retryService() {
        recoveryCoordinator.cancel()
        pollAccessibilityStatus()
        if runtimeStatus.isEventTapRunning { eventTapService.ensureHealthyAndPrioritized() }
    }

    private func copyDiagnosticsSummary() {
        let config = settings.configSnapshot()
        let taps = EventTapOrderInspector.evaluate(taps: EventTapOrderInspector.currentSystemTaps(), ownPID: getpid())
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let lines = [
            "TopSwitch \(version) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "AccessibilityTrusted: \(runtimeStatus.isAccessibilityTrusted), EventTapRunning: \(runtimeStatus.isEventTapRunning), TapOrder: \(taps)",
            "Enabled: \(config.isEnabled), Spaces: \(config.enableSpaceSwitching), Apps: \(config.enableAppSwitching)",
            "Threshold: \(Int(config.swipeThresholdPt))pt, Cooldown: \(Int(config.wheelCooldownSeconds * 1000))ms",
            "Exclusions: \(session.exclusions.applications.count) (allowlist=\(session.exclusions.isAllowlistMode))",
            "Screens: \(NSScreen.screens.count)"
        ]
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }
}
