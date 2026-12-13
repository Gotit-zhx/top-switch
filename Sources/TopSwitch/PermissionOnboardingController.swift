import AppKit
import Combine
import SwiftUI
import TopSwitchCore

struct PermissionResult: Equatable {
    enum Action: String { case finish, resume, retry, configure, endPause, exceptions, checks, shortcuts }
    let action: Action
    let detail: String
}

@MainActor
final class PermissionOnboardingViewModel: ObservableObject {
    enum Stage: Equatable { case opening, positioned(GuidePlacement.Side), manual }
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
        if config.enableSpaceSwitching && config.spaceSwitchModifier.isEmpty &&
           config.optionScrollSwitchesApps && config.appSwitchModifier == .option {
            return L10n.string("onboarding.welcome.subtitle")
        }
        var lines: [String] = []
        if config.enableSpaceSwitching {
            lines.append(Self.gestureDescription(apps: false, config: config))
        }
        if config.optionScrollSwitchesApps { lines.append(Self.gestureDescription(apps: true, config: config)) }
        return lines.isEmpty ? L10n.string("status.no_actions") : lines.joined(separator: "\n")
    }
}

struct PermissionSheetView: View {
    static let size = CGSize(width: 424, height: 386)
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
        .animation(display.reduceMotion ? nil : .easeInOut(duration: 0.18), value: viewModel.guide)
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
            .frame(width: TopSwitchWelcomeArtworkNSView.stageSize.width,
                   height: TopSwitchWelcomeArtworkNSView.stageSize.height)
            .help(L10n.string("onboarding.drag_help"))
            .accessibilityHidden(true)
            .padding(.top, 28)

            Text(L10n.string(viewModel.isAuthorized ? "onboarding.authorized" : "onboarding.welcome.title"))
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            Text(viewModel.result?.detail ?? viewModel.instructions)
                .font(.title3)
                .lineSpacing(3)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 9)
                .offset(y: appeared || display.reduceMotion ? 0 : 6)
                .animation(display.reduceMotion ? nil : .easeOut(duration: 0.36), value: appeared)
        }
    }

    private var permissionView: some View {
        VStack(spacing: 0) {
            Label(viewModel.guide == .manual ? L10n.format("onboarding.path", viewModel.paneName) : viewModel.paneName,
                  systemImage: "lock")
                .font(.headline)
            Text(L10n.string(viewModel.guide == .manual ? "onboarding.manual" : "onboarding.purpose"))
                .font(.callout)
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
            primaryButton(viewModel.buttonTitle) { viewModel.onOpenSystemSettings?() }
                .disabled(viewModel.guide == .opening)
                .padding(.top, 16)
        }
    }

    private func resultView(_ result: PermissionResult) -> some View {
        VStack(spacing: 15) {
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
            primaryButton(L10n.string("onboarding." + result.action.rawValue)) { viewModel.onConfirm?() }
        }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.body.weight(.medium)).frame(minWidth: 210, minHeight: 27)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
    }
}

/// Escape follows the same delegate path as the red close button in every stage.
private final class PermissionWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        else { return super.performKeyEquivalent(with: event) }
        performClose(nil)
        return true
    }
}

/// Keep the original window intact while System Settings owns the keyboard.
@MainActor
final class PermissionOnboardingController: NSObject, NSWindowDelegate {
    private let viewModel = PermissionOnboardingViewModel()
    private var permissionWindow: NSWindow?
    private var panel: NSPanel?
    private var tracking: Task<Void, Never>?
    private var displayProbe: Task<Void, Never>?
    private(set) var displayIssue: DisplayCheck.Issue?
    private var verification: Task<Void, Never>?
    private static let settingsID = "com.apple.systempreferences"

    var onCompletedAuthorization: (() -> Void)?
    var onCheckPermission: (() -> Void)?
    var onResolve: ((PermissionResult.Action) -> Void)?
    var onDidClose: (() -> Void)?

    init(settings: TopSwitchSettings) {
        super.init()
        viewModel.settings = settings
        #if DEBUG
        viewModel.slowMotion = CommandLine.arguments.contains("--slow-motion")
        #endif
        viewModel.onOpenSystemSettings = { [weak self] in self?.openSystemSettings() }
        viewModel.onConfirm = { [weak self] in self?.confirm() }
        viewModel.onCloseGuide = { [weak self] in self?.stopGuide() }
    }

    var isShowingAnyUI: Bool {
        (permissionWindow?.isVisible ?? false) || panel?.isVisible == true
    }

    func showWelcome(activate: Bool = true) {
        if permissionWindow == nil {
            let window = PermissionWindow(contentRect: NSRect(origin: .zero, size: PermissionSheetView.size),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = L10n.string("app.name")
            window.tabbingMode = .disallowed
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            let host = NSHostingController(rootView: PermissionSheetView(viewModel: viewModel))
            host.sizingOptions = []
            window.contentViewController = host
            window.setContentSize(PermissionSheetView.size)
            window.center()
            permissionWindow = window
        }
        guard let window = permissionWindow else { return }
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFront(nil)
        }
    }

    func handleAuthorizationGranted(_ result: PermissionResult) {
        guard !viewModel.isAuthorized else {
            if viewModel.result != result { viewModel.result = result }
            return
        }
        guard isShowingAnyUI else { dismiss(); return }
        let wasGuiding = viewModel.guide != nil
        stopGuide()
        viewModel.result = result
        if viewModel.settings?.enableSpaceSwitching == true {
            // Probe only the relevant display. Never query Spaces on the scroll path.
            let inputs = Array(DisplayCheck.inputs(preferred: permissionWindow?.screen).prefix(1))
            displayProbe?.cancel()
            displayProbe = Task { [weak self] in
                let check = await DisplayCheck.read(inputs).first
                guard !Task.isCancelled, let self else { return }
                self.displayIssue = check?.issue
                if self.viewModel.isAuthorized { self.onCheckPermission?() }
            }
        }
        if wasGuiding && (NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.settingsID ||
                            NSApp.isActive) {
            showWelcome()
        }
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: L10n.string("onboarding.authorized") + " " + result.detail,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
        // A late revocation notification may be missed. Revalidate once, never auto-advance.
        verification = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if !self.isShowingAnyUI { self.dismiss() }
            else if !EventTapService.isAccessibilityTrusted() { self.onCheckPermission?() }
        }
    }

    func handleAuthorizationRevoked() {
        displayProbe?.cancel()
        displayIssue = nil
        verification?.cancel()
        viewModel.result = nil
    }

    private func confirm() {
        guard let result = viewModel.result else { return }
        guard EventTapService.isAccessibilityTrusted() else {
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

    func closeAll() {
        displayProbe?.cancel()
        verification?.cancel()
        stopGuide()
        guard let window = permissionWindow else { return }
        permissionWindow = nil
        window.delegate = nil
        window.orderOut(nil)
        window.contentViewController = nil
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === permissionWindow else { return }
        window.delegate = nil
        window.contentViewController = nil
        permissionWindow = nil
        dismiss()
    }

    private func stopGuide() {
        tracking?.cancel()
        tracking = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel?.close()
        panel = nil
        viewModel.guide = nil
        viewModel.settingsBehind = false
        viewModel.isDragging = false
        viewModel.dropped = false
    }

    private func openSystemSettings() {
        guard viewModel.guide != .opening, !viewModel.isDragging else { return }
        guard !EventTapService.isAccessibilityTrusted() else { onCheckPermission?(); return }
        stopGuide()
        viewModel.guide = .opening
        let screen = permissionWindow?.screen ?? NSScreen.main
        let area = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 800, height: 600)
        let x = (permissionWindow?.frame.midX ?? area.midX) - 150
        let y = permissionWindow.map { $0.frame.minY + 22 } ?? area.midY - 26
        let start = CGRect(x: max(area.minX, min(x, area.maxX - 300)),
                           y: max(area.minY, min(y, area.maxY - 52)), width: 300, height: 52)
        let card = NSPanel(contentRect: start, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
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
        panel = card
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !reduce { card.alphaValue = 0 }
        card.orderFrontRegardless()
        if !reduce {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                card.animator().alphaValue = 1
            }
        }

        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
              NSWorkspace.shared.open(url) else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
            manualPath()
            return
        }
        followSettings()
    }

    private func manualPath() {
        stopGuide()
        viewModel.guide = .manual
        if NSApp.isActive || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.settingsID {
            showWelcome()
        }
    }

    /// Pause tracking while another app is active. Only this short-lived session queries the WindowServer.
    func frontmostChanged(_ bundleID: String?) {
        guard case .positioned = viewModel.guide, !viewModel.isDragging else { return }
        let behind = bundleID != Self.settingsID
        guard behind != viewModel.settingsBehind else { return }
        viewModel.settingsBehind = behind
        if behind {
            tracking?.cancel()
            tracking = nil
            panel?.level = .normal
        } else {
            panel?.level = .floating
            followSettings()
        }
    }

    private func followSettings() {
        tracking?.cancel()
        tracking = Task { [weak self] in
            var identifier: CGWindowID?
            var lastMatch = ProcessInfo.processInfo.systemUptime
            let end = lastMatch + 180
            while !Task.isCancelled {
                guard let self, let card = self.panel else { return }
                let app = NSWorkspace.shared.frontmostApplication
                if self.viewModel.isDragging {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    continue
                }
                if app?.bundleIdentifier == Self.settingsID, let pid = app?.processIdentifier,
                   let height = NSScreen.screens.first?.frame.height,
                   let target = await Self.settingsWindow(pid: pid, id: identifier) {
                    guard !Task.isCancelled, card === self.panel else { return }
                    identifier = target.id
                    lastMatch = ProcessInfo.processInfo.systemUptime
                    let rect = CGRect(x: target.rect.minX, y: height - target.rect.maxY,
                                      width: target.rect.width, height: target.rect.height)
                    if !self.viewModel.isDragging {
                        guard let placement = GuidePlacement.beside(rect, screens: NSScreen.screens.map(\.visibleFrame)) else {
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
            if host.rootView.compact != compact { host.rootView = PermissionGuide(model: viewModel, compact: compact) }
        }
        let distance = hypot(card.frame.midX - target.frame.midX, card.frame.midY - target.frame.midY)
        if first || distance > 400 || reduce || card.frame.size != target.frame.size {
            var start = target.frame
            if !reduce {
                card.alphaValue = 0
                // Enter from the gap beside the list, never sweep over its controls.
                switch target.side {
                case .below: start.origin.y += 6
                case .above: start.origin.y -= 6
                case .left: start.origin.x += 6
                case .right: start.origin.x -= 6
                }
            }
            card.setFrame(start, display: true)
            card.invalidateShadow()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduce ? 0 : 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if card.frame != target.frame { card.animator().setFrame(target.frame, display: true) }
            card.animator().alphaValue = 1
        }
    }

    /// Once attached, query the one known window instead of enumerating every onscreen window.
    private nonisolated static func settingsWindow(pid: pid_t, id: CGWindowID?) async -> (id: CGWindowID, rect: CGRect)? {
        let options: CGWindowListOption = id == nil ? [.optionOnScreenOnly, .excludeDesktopElements] : [.optionIncludingWindow]
        guard let list = CGWindowListCopyWindowInfo(options, id ?? kCGNullWindowID) as? [[String: Any]] else { return nil }
        for item in list {
            guard item[kCGWindowOwnerPID as String] as? pid_t == pid,
                  item[kCGWindowLayer as String] as? Int == 0,
                  item[kCGWindowIsOnscreen as String] as? Bool != false,
                  let number = item[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 480, rect.height >= 320 else { continue }
            return (number, rect)
        }
        return nil
    }
}
