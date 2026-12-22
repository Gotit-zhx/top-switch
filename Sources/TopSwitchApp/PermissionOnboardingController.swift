import AppKit
import Combine
import SwiftUI
import TopSwitchCore

struct PermissionResult: Equatable {
    enum Action: String {
        case finish
        case resume
        case retry
        case configure
        case endPause = "end_pause"
        case exceptions
        case checks
        case shortcuts

        var localizationKey: String { "onboarding." + rawValue }
    }

    let action: Action
    let detail: String
}

@MainActor
final class PermissionOnboardingViewModel: ObservableObject {
    enum Stage: Equatable {
        case opening
        case positioned(GuidePlacement.Side)
        case manual
    }

    @Published var guide: Stage?
    @Published var result: PermissionResult?
    @Published var settingsBehind = false
    @Published var isDragging = false
    @Published var dropped = false

    var isAuthorized: Bool { result != nil }
    var slowMotion = false
    var settings: TopSwitchSettings?
    var onOpenSystemSettings: (() -> Void)?
    var onCloseGuide: (() -> Void)?
    var onConfirm: (() -> Void)?

    var buttonTitle: String {
        switch guide {
        case nil: return L10n.string("onboarding.open_settings")
        case .opening: return L10n.string("onboarding.opening")
        case .positioned, .manual: return L10n.string("onboarding.reopen_settings")
        }
    }

    var paneName: String {
        if #available(macOS 27, *) { return L10n.string("onboarding.pane.device") }
        return L10n.string("onboarding.pane.accessibility")
    }

    static func gestureDescription(apps: Bool, config: RecognizerConfig) -> String {
        let modifier = apps ? config.appSwitchModifier : config.spaceSwitchModifier
        let key = apps ? "onboarding.apps" : "onboarding.spaces"
        if modifier.isEmpty { return L10n.string(key) }
        let name = modifier.keycapSymbols.count == 1 ? modifier.displayName : modifier.compactSymbols
        return L10n.format(key + ".key", name)
    }

    var instructions: String {
        guard let config = settings?.configSnapshot() else { return L10n.string("onboarding.welcome.subtitle") }
        if config.enableSpaceSwitching && config.spaceSwitchModifier.isEmpty
            && config.enableAppSwitching && config.appSwitchModifier == .option
        {
            return L10n.string("onboarding.welcome.subtitle")
        }
        var lines: [String] = []
        if config.enableSpaceSwitching {
            lines.append(Self.gestureDescription(apps: false, config: config))
        }
        if config.enableAppSwitching {
            lines.append(Self.gestureDescription(apps: true, config: config))
        }
        return lines.isEmpty ? L10n.string("status.no_actions") : lines.joined(separator: "\n")
    }
}

struct PermissionSheetView: View {
    static let size = CGSize(width: DesignTokens.Window.onboardingWidth, height: DesignTokens.Window.onboardingHeight)

    @ObservedObject var viewModel: PermissionOnboardingViewModel
    @Environment(\.interfaceDisplay) private var display
    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var appeared = false

    private var secondary: Color { display.highContrast ? .primary : .secondary }
    private var transition: AnyTransition {
        display.reduceMotion ? .identity : .opacity.combined(with: .offset(y: 5))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(maxWidth: .infinity)
            Spacer(minLength: 22)
            Group {
                if let result = viewModel.result {
                    resultView(result).transition(transition)
                } else {
                    permissionView.transition(transition)
                }
            }
            .padding(.bottom, 28)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            if display.reduceTransparency || display.highContrast {
                Color(nsColor: .windowBackgroundColor)
            } else if #available(macOS 26, *) {
                Color.clear
            } else {
                Rectangle().fill(.regularMaterial)
            }
        }
        .animation(display.reduceMotion ? nil : .easeInOut(duration: 0.23), value: viewModel.result)
        .animation(
            display.reduceMotion ? nil : .easeInOut(duration: DesignTokens.Animation.smooth), value: viewModel.guide
        )
        .onAppear { appeared = true }
    }

    private var header: some View {
        VStack(spacing: 0) {
            TopSwitchWelcomeArtworkRepresentable(
                reduceMotion: display.reduceMotion,
                isDark: colorScheme == .dark,
                isAuthorized: viewModel.result?.action == .finish,
                slowMotion: viewModel.slowMotion
            )
            .frame(
                width: TopSwitchWelcomeArtworkNSView.stageSize.width,
                height: TopSwitchWelcomeArtworkNSView.stageSize.height
            )
            .help(L10n.string("onboarding.drag_help"))
            .accessibilityHidden(true)
            .padding(.top, 28)

            Text(L10n.string(viewModel.isAuthorized ? "onboarding.authorized" : "onboarding.welcome.title"))
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.top, DesignTokens.Spacing.lg)
            Text(viewModel.result?.detail ?? viewModel.instructions)
                .font(.title3)
                .lineSpacing(3)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DesignTokens.Spacing.md)
                .offset(y: appeared || display.reduceMotion ? 0 : 6)
                .animation(display.reduceMotion ? nil : .easeOut(duration: 0.36), value: appeared)
        }
    }

    private var permissionView: some View {
        VStack(spacing: 0) {
            Label(
                viewModel.guide == .manual ? L10n.format("onboarding.path", viewModel.paneName) : viewModel.paneName,
                systemImage: "lock"
            )
            .font(.headline)
            Text(L10n.string(viewModel.guide == .manual ? "onboarding.manual" : "onboarding.purpose"))
                .font(.callout)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DesignTokens.Spacing.xs)
            primaryButton(viewModel.buttonTitle, identifier: "onboarding.primary.open_settings") {
                viewModel.onOpenSystemSettings?()
            }
            .disabled(viewModel.guide == .opening)
            .padding(.top, DesignTokens.Spacing.xxl)
        }
    }

    private func resultView(_ result: PermissionResult) -> some View {
        VStack(spacing: DesignTokens.Spacing.xxl) {
            if result.action == .finish {
                Label {
                    Text(L10n.string("onboarding.running"))
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(display.highContrast ? Color.primary : Color.green)
                }
                .font(.body.weight(.medium))
                .transition(transition)
            }
            primaryButton(L10n.string(result.action.localizationKey), identifier: "onboarding.primary.confirm") {
                viewModel.onConfirm?()
            }
        }
    }

    private func primaryButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.body.weight(.medium)).frame(minWidth: 210, minHeight: 27)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier(identifier)
    }
}

/// Escape follows the same delegate path as the red close button in every stage.
private final class PermissionWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard UInt32(event.keyCode) == VirtualKeyCode.escape,
            event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        else {
            return super.performKeyEquivalent(with: event)
        }
        performClose(nil)
        return true
    }
}

/// 统一管理异步任务与浮动指引面板，确保控制器析构时全部任务与面板均能无告警释放。
private final class OnboardingAsyncResources: @unchecked Sendable {
    var tracking: Task<Void, Never>?
    var displayProbe: Task<Void, Never>?
    var verification: Task<Void, Never>?
    var panel: NSPanel?

    deinit {
        cancelAllTasks()
        if let panel {
            Task { @MainActor in
                panel.orderOut(nil)
                panel.contentView = nil
                panel.close()
            }
        }
    }

    func cancelAllTasks() {
        tracking?.cancel()
        tracking = nil
        displayProbe?.cancel()
        displayProbe = nil
        verification?.cancel()
        verification = nil
    }
}

/// Keep the original window intact while System Settings owns the keyboard.
@MainActor
final class PermissionOnboardingController: NSWindowController, NSWindowDelegate {
    private static let settingsID = "com.apple.systempreferences"

    private let viewModel = PermissionOnboardingViewModel()
    private let ports: AppSystemPorts
    private let resources = OnboardingAsyncResources()
    private(set) var displayIssue: DisplayCheck.Issue?

    var onCompletedAuthorization: (() -> Void)?
    var onCheckPermission: (() -> Void)?
    var onResolve: ((PermissionResult.Action) -> Void)?
    var onDidClose: (() -> Void)?

    init(settings: TopSwitchSettings, ports: AppSystemPorts = .live) {
        self.ports = ports
        super.init(window: nil)
        viewModel.settings = settings
        #if DEBUG
            viewModel.slowMotion = CommandLine.arguments.contains("--slow-motion")
        #endif
        viewModel.onOpenSystemSettings = { [weak self] in self?.openSystemSettings() }
        viewModel.onConfirm = { [weak self] in self?.confirm() }
        viewModel.onCloseGuide = { [weak self] in self?.stopGuide() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    deinit {
        resources.cancelAllTasks()
    }

    var isShowingAnyUI: Bool {
        (window?.isVisible ?? false) || resources.panel?.isVisible == true
    }

    func showWelcome(activate: Bool = true) {
        if window == nil {
            let created = PermissionWindow(
                contentRect: NSRect(origin: .zero, size: PermissionSheetView.size),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            created.title = L10n.string("app.name")
            created.tabbingMode = .disallowed
            created.titleVisibility = .hidden
            created.titlebarAppearsTransparent = true
            created.isMovableByWindowBackground = true
            created.isReleasedWhenClosed = false
            created.delegate = self
            let host = NSHostingController(rootView: PermissionSheetView(viewModel: viewModel))
            host.sizingOptions = []
            created.contentViewController = host
            created.setContentSize(PermissionSheetView.size)
            created.center()
            window = created
        }
        guard let window else { return }
        ports.presentWindow(window, activate)
    }

    func handleAuthorizationGranted(_ result: PermissionResult) {
        guard !viewModel.isAuthorized else {
            if viewModel.result != result { viewModel.result = result }
            return
        }
        guard isShowingAnyUI else {
            dismiss()
            return
        }
        let wasGuiding = viewModel.guide != nil
        stopGuide()
        viewModel.result = result
        if viewModel.settings?.enableSpaceSwitching == true {
            let inputs = Array(DisplayCheck.inputs(preferred: window?.screen).prefix(1))
            resources.displayProbe?.cancel()
            resources.displayProbe = Task { [weak self] in
                let check = await DisplayCheck.read(inputs).first
                guard !Task.isCancelled, let self else { return }
                self.displayIssue = check?.issue
                if self.viewModel.isAuthorized { self.onCheckPermission?() }
            }
        }
        if wasGuiding && (ports.frontmostApplication()?.bundleIdentifier == Self.settingsID || NSApp.isActive) {
            showWelcome()
        }
        NSAccessibility.post(
            element: NSApplication.shared,
            notification: .announcementRequested,
            userInfo: [
                .announcement: L10n.format(
                    "onboarding.announcement", L10n.string("onboarding.authorized"), result.detail
                ),
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
        // A late revocation notification may be missed. Revalidate once, never auto-advance.
        resources.verification?.cancel()
        resources.verification = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if !self.isShowingAnyUI {
                self.dismiss()
            } else if !self.ports.isAccessibilityTrusted() {
                self.onCheckPermission?()
            }
        }
    }

    func handleAuthorizationRevoked() {
        resources.displayProbe?.cancel()
        resources.displayProbe = nil
        displayIssue = nil
        resources.verification?.cancel()
        resources.verification = nil
        viewModel.result = nil
    }

    func closeAll() {
        resources.cancelAllTasks()
        stopGuide()
        guard let currentWindow = window else { return }
        window = nil
        currentWindow.delegate = nil
        currentWindow.orderOut(nil)
        currentWindow.contentViewController = nil
        currentWindow.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        closing.delegate = nil
        closing.contentViewController = nil
        window = nil
        dismiss()
    }

    /// Pause tracking while another app is active. Only this short-lived session queries the WindowServer.
    func frontmostChanged(_ bundleID: String?) {
        guard case .positioned = viewModel.guide, !viewModel.isDragging else { return }
        let behind = bundleID != Self.settingsID
        guard behind != viewModel.settingsBehind else { return }
        viewModel.settingsBehind = behind
        if behind {
            resources.tracking?.cancel()
            resources.tracking = nil
            resources.panel?.level = .normal
        } else {
            resources.panel?.level = .floating
            followSettings()
        }
    }

    // MARK: - Private Flow

    private func confirm() {
        guard let result = viewModel.result else { return }
        guard ports.isAccessibilityTrusted() else {
            handleAuthorizationRevoked()
            onCheckPermission?()
            return
        }
        if result.action == .finish {
            let completed = onCompletedAuthorization
            closeAll()
            completed?()
            onDidClose?()
        } else {
            onResolve?(result.action)
        }
    }

    private func dismiss() {
        closeAll()
        onDidClose?()
    }

    private func stopGuide() {
        resources.tracking?.cancel()
        resources.tracking = nil
        resources.panel?.orderOut(nil)
        resources.panel?.contentView = nil
        resources.panel?.close()
        resources.panel = nil
        viewModel.guide = nil
        viewModel.settingsBehind = false
        viewModel.isDragging = false
        viewModel.dropped = false
    }

    private func openSystemSettings() {
        guard viewModel.guide != .opening, !viewModel.isDragging else { return }
        guard !ports.isAccessibilityTrusted() else {
            onCheckPermission?()
            return
        }
        stopGuide()
        viewModel.guide = .opening
        let screen = window?.screen ?? NSScreen.main
        let area = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 800, height: 600)
        let x = (window?.frame.midX ?? area.midX) - 150
        let y = window.map { $0.frame.minY + 22 } ?? area.midY - 26
        let start = CGRect(
            x: max(area.minX, min(x, area.maxX - 300)),
            y: max(area.minY, min(y, area.maxY - 52)),
            width: 300,
            height: 52
        )
        let card = NSPanel(
            contentRect: start,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        card.title = viewModel.paneName
        card.tabbingMode = .disallowed
        card.hidesOnDeactivate = false
        card.isReleasedWhenClosed = false
        card.isOpaque = false
        card.backgroundColor = .clear
        card.hasShadow = true
        card.level = .floating
        card.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: PermissionGuide(model: viewModel))
        host.sizingOptions = []
        card.contentView = host
        resources.panel = card

        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !reduce { card.alphaValue = 0 }
        card.orderFrontRegardless()
        if !reduce {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = DesignTokens.Animation.quick
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                card.animator().alphaValue = 1
            }
        }

        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
            NSWorkspace.shared.open(url)
        else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
            manualPath()
            return
        }
        followSettings()
    }

    private func manualPath() {
        stopGuide()
        viewModel.guide = .manual
        if NSApp.isActive || ports.frontmostApplication()?.bundleIdentifier == Self.settingsID {
            showWelcome()
        }
    }

    private func followSettings() {
        resources.tracking?.cancel()
        resources.tracking = Task { [weak self] in
            var identifier: CGWindowID?
            var lastMatch = ProcessInfo.processInfo.systemUptime
            let end = lastMatch + 180
            while !Task.isCancelled {
                guard let self, let card = self.resources.panel else { return }
                let app = self.ports.frontmostApplication()
                if self.viewModel.isDragging {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    continue
                }
                if app?.bundleIdentifier == Self.settingsID,
                    let pid = app?.processIdentifier,
                    let height = NSScreen.screens.first?.frame.height,
                    let target = await Self.settingsWindow(pid: pid, id: identifier)
                {
                    guard !Task.isCancelled, card === self.resources.panel else { return }
                    identifier = target.id
                    lastMatch = ProcessInfo.processInfo.systemUptime
                    let rect = CGRect(
                        x: target.rect.minX,
                        y: height - target.rect.maxY,
                        width: target.rect.width,
                        height: target.rect.height
                    )
                    if !self.viewModel.isDragging {
                        guard
                            let placement = GuidePlacement.beside(
                                rect, screens: NSScreen.screens.map(\.visibleFrame)
                            )
                        else {
                            self.manualPath()
                            return
                        }
                        self.place(card, at: placement)
                    }
                } else if !Task.isCancelled {
                    identifier = nil
                    self.frontmostChanged(app?.bundleIdentifier)
                    if ProcessInfo.processInfo.systemUptime - lastMatch > 5 {
                        self.manualPath()
                        return
                    }
                }
                if ProcessInfo.processInfo.systemUptime > end {
                    self.frontmostChanged(nil)
                    return
                }
                try? await Task.sleep(nanoseconds: identifier == nil ? 150_000_000 : 330_000_000)
            }
        }
    }

    private func place(_ card: NSPanel, at target: GuidePlacement) {
        let stage = PermissionOnboardingViewModel.Stage.positioned(target.side)
        guard card.frame != target.frame || viewModel.guide != stage else { return }
        let first = viewModel.guide == .opening
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        viewModel.guide = stage
        if let host = card.contentView as? NSHostingView<PermissionGuide> {
            let compact = target.frame.width < 400
            if host.rootView.compact != compact {
                host.rootView = PermissionGuide(model: viewModel, compact: compact)
            }
        }
        let distance = hypot(card.frame.midX - target.frame.midX, card.frame.midY - target.frame.midY)
        if first || distance > 400 || reduce || card.frame.size != target.frame.size {
            var start = target.frame
            if !reduce {
                card.alphaValue = 0
                // Enter from the gap beside the list, never sweep over its controls.
                switch target.side {
                case .below: start.origin.y += DesignTokens.Spacing.sm
                case .above: start.origin.y -= DesignTokens.Spacing.sm
                case .left: start.origin.x += DesignTokens.Spacing.sm
                case .right: start.origin.x -= DesignTokens.Spacing.sm
                }
            }
            card.setFrame(start, display: true)
            card.invalidateShadow()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduce ? 0 : DesignTokens.Animation.smooth
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if card.frame != target.frame { card.animator().setFrame(target.frame, display: true) }
            card.animator().alphaValue = 1
        }
    }

    /// 显式在后台协作线程池查询 System Settings 窗口矩形，避免阻塞主线程。
    private nonisolated static func settingsWindow(
        pid: pid_t,
        id: CGWindowID?
    ) async -> (id: CGWindowID, rect: CGRect)? {
        await Task.detached(priority: .utility) {
            let options: CGWindowListOption =
                id == nil
                ? [.optionOnScreenOnly, .excludeDesktopElements]
                : [.optionIncludingWindow]
            guard let list = CGWindowListCopyWindowInfo(options, id ?? kCGNullWindowID) as? [[String: Any]] else {
                return nil
            }
            for item in list {
                guard item[kCGWindowOwnerPID as String] as? pid_t == pid,
                    item[kCGWindowLayer as String] as? Int == 0,
                    item[kCGWindowIsOnscreen as String] as? Bool != false,
                    let number = item[kCGWindowNumber as String] as? CGWindowID,
                    let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                    let rect = CGRect(dictionaryRepresentation: bounds),
                    rect.width >= 480, rect.height >= 320
                else {
                    continue
                }
                return (number, rect)
            }
            return nil
        }.value
    }
}
