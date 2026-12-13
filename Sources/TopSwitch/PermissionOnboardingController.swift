import AppKit
import Combine
import CoreGraphics
import Foundation
import SwiftUI
import TopSwitchCore

/// 原生 AppKit 文件拖拽图标视图：支持直接将 TopSwitch.app 拖入「系统设置 → 辅助功能」列表
private final class DraggableAppIconNSView: NSView, NSDraggingSource {
    private let appURL: URL
    private var dragStart: NSPoint?
    var appIcon: NSImage {
        didSet { if appIcon !== oldValue { needsDisplay = true } }
    }

    init(size: CGFloat, icon: NSImage) {
        let bundle = Bundle.main
        // SwiftPM 直接运行时 bundleURL 是构建目录，应拖动可执行文件。
        appURL = bundle.bundleURL.pathExtension == "app" ? bundle.bundleURL : (bundle.executableURL ?? bundle.bundleURL)
        appIcon = icon
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        appIcon.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1.0)
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
    }

    override func mouseDragged(with event: NSEvent) {
        // 单击或触控板轻微抖动都不应创建拖拽会话。
        guard let start = dragStart,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3,
              let dragImage = appIcon.copy() as? NSImage else { return }
        dragStart = nil
        let draggingItem = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        dragImage.size = bounds.size
        draggingItem.setDraggingFrame(bounds, contents: dragImage)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}

private struct DraggableAppBundleIconView: NSViewRepresentable {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> DraggableAppIconNSView {
        DraggableAppIconNSView(size: size, icon: AppBrandIconView.image(for: scheme))
    }

    func updateNSView(_ nsView: DraggableAppIconNSView, context: Context) {
        nsView.appIcon = AppBrandIconView.image(for: scheme)
        nsView.setAccessibilityLabel(L10n.string("app.name"))
        nsView.setAccessibilityHelp(L10n.string("onboarding.drag_help"))
    }
}

/// 较早的系统需要提供窗口背景，新版系统由窗口自身绘制材质。
private struct PermissionWindowBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct WelcomeFeatureRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let highContrast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(highContrast ? Color.primary.opacity(0.14) : tint.opacity(0.15))
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(highContrast ? Color.primary : tint)
            }
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(highContrast ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
final class PermissionOnboardingViewModel: ObservableObject {
    @Published var isAuthorized: Bool = false
    @Published var isCompanionWaiting: Bool = false
    @Published var revealedFeatures: Bool = true
    @Published var waitingPulse: Bool = false
    var slowMotion: Bool = false

    let systemSettingsIcon: NSImage = {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: nil) ?? NSImage()
    }()

    var onOpenSystemSettings: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onTryGestures: (() -> Void)?
}

/// 三态一体化欢迎与权限引导页：欢迎介绍（Hero 两幕动效 + 3 核心亮点）→ 伴随拖拽授权态 → 授权成功庆祝态
struct PermissionSheetView: View {
    static let size = CGSize(width: 456, height: 500)
    static let companionSize = CGSize(width: 408, height: 336)
    private let companionIconSize: CGFloat = 74

    @ObservedObject var viewModel: PermissionOnboardingViewModel
    @Environment(\.interfaceDisplay) private var display
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if viewModel.isAuthorized {
                authorizedView
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if viewModel.isCompanionWaiting {
                companionView
                    .transition(.opacity)
            } else {
                welcomeView
                    .transition(.opacity)
            }
        }
        .frame(width: viewModel.isCompanionWaiting ? Self.companionSize.width : Self.size.width)
        .frame(minHeight: viewModel.isCompanionWaiting ? Self.companionSize.height : Self.size.height)
        .background {
            if display.reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else if #available(macOS 26, *) {
                Color.clear
            } else {
                PermissionWindowBackground()
            }
        }
        .animation(display.reduceMotion ? nil : .easeInOut(duration: 0.22), value: viewModel.isAuthorized)
        .animation(display.reduceMotion ? nil : .easeInOut(duration: 0.22), value: viewModel.isCompanionWaiting)
    }

    private var welcomeView: some View {
        VStack(spacing: 0) {
            TopSwitchWelcomeArtworkRepresentable(
                reduceMotion: display.reduceMotion,
                isDark: colorScheme == .dark,
                isAuthorized: viewModel.isAuthorized,
                slowMotion: viewModel.slowMotion,
                onEntranceSettled: {
                    if !viewModel.revealedFeatures {
                        withAnimation(display.reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.84)) {
                            viewModel.revealedFeatures = true
                        }
                    }
                }
            )
            .frame(width: TopSwitchWelcomeArtworkNSView.stageSize.width,
                   height: TopSwitchWelcomeArtworkNSView.stageSize.height)
            .help(L10n.string("onboarding.drag_help"))
            .padding(.top, 14)

            Text(L10n.string("onboarding.welcome.title"))
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilitySortPriority(1)
                .padding(.top, 4)

            Text(L10n.string("onboarding.welcome.subtitle"))
                .font(.callout)
                .foregroundStyle(display.highContrast ? Color.primary : Color.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
                .padding(.horizontal, 12)

            VStack(spacing: 12) {
                WelcomeFeatureRow(
                    symbol: "rectangle.split.3x1",
                    tint: .blue,
                    title: L10n.string("onboarding.feature1.title"),
                    detail: L10n.string("onboarding.feature1.detail"),
                    highContrast: display.highContrast
                )
                WelcomeFeatureRow(
                    symbol: "square.stack.3d.up",
                    tint: .indigo,
                    title: L10n.string("onboarding.feature2.title"),
                    detail: L10n.string("onboarding.feature2.detail"),
                    highContrast: display.highContrast
                )
                WelcomeFeatureRow(
                    symbol: "shield.lefthalf.filled",
                    tint: .teal,
                    title: L10n.string("onboarding.feature3.title"),
                    detail: L10n.string("onboarding.feature3.detail"),
                    highContrast: display.highContrast
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(display.highContrast ? 0.08 : 0.045))
            )
            .padding(.top, 18)
            .opacity(viewModel.revealedFeatures ? 1 : 0)
            .offset(y: viewModel.revealedFeatures ? 0 : 12)

            HStack(spacing: 10) {
                Button(L10n.string("action.later")) { viewModel.onDismiss?() }
                    .keyboardShortcut(.cancelAction)
                openSettingsButton(title: L10n.string("onboarding.open_settings"))
            }
            .controlSize(.large)
            .padding(.top, 18)

            Button(L10n.string("onboarding.try")) { viewModel.onTryGestures?() }
                .buttonStyle(.link)
                .font(.callout)
                .padding(.top, 10)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
    }

    private var companionView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                DraggableAppBundleIconView(size: companionIconSize)
                    .frame(width: companionIconSize, height: companionIconSize)
                    .help(L10n.string("onboarding.drag_help"))

                Image(systemName: "arrow.right")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(display.highContrast ? Color.primary : Color.accentColor)
                    .offset(x: viewModel.waitingPulse && !display.reduceMotion ? 3 : -2)
                    .animation(
                        display.reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                        value: viewModel.waitingPulse
                    )
                    .accessibilityHidden(true)

                Image(nsImage: viewModel.systemSettingsIcon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .accessibilityLabel(L10n.string("onboarding.system_settings_a11y"))
                    .frame(width: companionIconSize, height: companionIconSize)
            }
            .padding(.bottom, 10)

            Text(L10n.string("onboarding.title"))
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Text(authorizationSteps)
                .font(.callout)
                .foregroundStyle(display.highContrast ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            HStack(spacing: 6) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
                    .opacity(viewModel.waitingPulse && !display.reduceMotion ? 0.35 : 1.0)
                    .animation(
                        display.reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                        value: viewModel.waitingPulse
                    )
                Text(L10n.string("onboarding.waiting"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(display.highContrast ? Color.primary : Color.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .padding(.top, 12)

            HStack(spacing: 10) {
                Button(L10n.string("action.later")) { viewModel.onDismiss?() }
                    .keyboardShortcut(.cancelAction)
                openSettingsButton(title: L10n.string("onboarding.reopen_settings"))
            }
            .controlSize(.large)
            .padding(.top, 16)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 26)
        .padding(.top, 26)
        .padding(.bottom, 20)
        .onAppear { viewModel.waitingPulse = true }
        .onDisappear { viewModel.waitingPulse = false }
    }

    private var authorizedView: some View {
        VStack(spacing: 12) {
            TopSwitchWelcomeArtworkRepresentable(
                reduceMotion: display.reduceMotion,
                isDark: colorScheme == .dark,
                isAuthorized: true,
                slowMotion: false,
                onEntranceSettled: {}
            )
            .frame(width: TopSwitchWelcomeArtworkNSView.stageSize.width,
                   height: TopSwitchWelcomeArtworkNSView.stageSize.height)

            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(display.highContrast ? Color.primary : Color.green)
                    .accessibilityHidden(true)
                Text(L10n.string("onboarding.authorized"))
                    .font(.title2.weight(.semibold))
            }

            Text(L10n.string("onboarding.authorized.detail"))
                .font(.callout)
                .foregroundStyle(display.highContrast ? Color.primary : Color.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 28)
    }

    // macOS 27 renamed the Accessibility pane without changing its deep link.
    private var authorizationSteps: String {
        if #available(macOS 27, *) { return L10n.string("onboarding.steps.device_access") }
        return L10n.string("onboarding.steps")
    }

    @ViewBuilder private func openSettingsButton(title: String) -> some View {
        let button = Button(title) { viewModel.onOpenSystemSettings?() }
            .keyboardShortcut(.defaultAction)
        #if compiler(>=6.2)
        // When System Settings takes focus the guide stays visible beside it.
        // Keep a legible standard control even when the glass backdrop is inactive.
        if #available(macOS 26, *), activeState == .key, !display.reduceTransparency, !display.highContrast {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
        #else
        button.buttonStyle(.borderedProminent)
        #endif
    }
}

/// 只在用户主动请求时打开辅助功能设置，保留已有授权记录。
@MainActor
final class PermissionOnboardingController: NSObject, NSWindowDelegate {
    private let viewModel = PermissionOnboardingViewModel()
    private let celebrationOverlay = WelcomeCelebrationOverlay()
    private var permissionWindow: NSWindow?
    private var autoCloseWorkItem: DispatchWorkItem?

    var onTryGestures: (() -> Void)?
    var onCompletedAuthorization: (() -> Void)?
    var onAuthorizationRevoked: (() -> Void)?
    var onDidClose: (() -> Void)?

    override init() {
        super.init()
        #if DEBUG
        viewModel.slowMotion = CommandLine.arguments.contains("--slow-motion")
        #endif
        viewModel.onOpenSystemSettings = { [weak self] in
            self?.openSystemSettingsAndDock()
        }
        viewModel.onTryGestures = { [weak self] in
            guard let self else { return }
            self.permissionWindow?.performClose(nil)
            self.onTryGestures?()
        }
        viewModel.onDismiss = { [weak self] in
            self?.permissionWindow?.performClose(nil)
        }
    }

    var isShowingAnyUI: Bool {
        permissionWindow?.isVisible ?? false
    }

    func showWelcome() {
        autoCloseWorkItem?.cancel()
        celebrationOverlay.stop()
        #if DEBUG
        let previewMode = CommandLine.arguments.contains("--preview-welcome")
        #else
        let previewMode = false
        #endif
        if !previewMode && EventTapService.isAccessibilityTrusted() {
            closeAll()
            onCompletedAuthorization?()
            onDidClose?()
            return
        }
        viewModel.isAuthorized = false
        viewModel.isCompanionWaiting = false

        ensureWindow()
        guard let window = permissionWindow else { return }
        window.level = .normal
        resizeWindow(to: PermissionSheetView.size, animate: false)
        if !isShowingAnyUI { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func handleAuthorizationGranted() {
        guard !viewModel.isAuthorized else { return }
        viewModel.isAuthorized = true
        viewModel.isCompanionWaiting = false

        guard isShowingAnyUI else {
            closeAll()
            onDidClose?()
            return
        }
        if permissionWindow?.isVisible == true {
            celebrationOverlay.celebrate()
        }
        // 成功状态会自动关闭，主动通知 VoiceOver，以免错过短暂的文字反馈。
        NSAccessibility.post(
            element: NSApplication.shared,
            notification: .announcementRequested,
            userInfo: [
                .announcement: L10n.string("onboarding.authorized"),
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )

        autoCloseWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            // 成功提示期间可能已撤权，系统通知和后台检查都可能晚于关窗。
            guard EventTapService.isAccessibilityTrusted() else {
                self.handleAuthorizationRevoked()
                self.onAuthorizationRevoked?()
                return
            }
            // 用户在成功提示期间隐藏应用时，不要再次把设置带到前台。
            let shouldContinue = self.isShowingAnyUI
            self.releaseWindow()
            if shouldContinue { self.onCompletedAuthorization?() }
            self.onDidClose?()
        }
        autoCloseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05, execute: work)
    }

    func handleAuthorizationRevoked() {
        guard viewModel.isAuthorized else { return }
        autoCloseWorkItem?.cancel()
        autoCloseWorkItem = nil
        celebrationOverlay.stop()
        viewModel.isAuthorized = false
    }

    func closeAll() {
        autoCloseWorkItem?.cancel()
        autoCloseWorkItem = nil
        celebrationOverlay.stop()
        releaseWindow()
    }

    func windowWillClose(_ notification: Notification) {
        autoCloseWorkItem?.cancel()
        autoCloseWorkItem = nil
        celebrationOverlay.stop()
        permissionWindow?.contentViewController = nil
        permissionWindow?.delegate = nil
        permissionWindow = nil
        onDidClose?()
    }

    private func releaseWindow() {
        guard let window = permissionWindow else { return }
        window.delegate = nil
        window.orderOut(nil)
        window.contentViewController = nil
        window.close()
        permissionWindow = nil
    }

    private func resizeWindow(to contentSize: NSSize, animate: Bool) {
        guard let window = permissionWindow else { return }
        let targetFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize))
        let current = window.frame
        let next = NSRect(
            x: round(current.midX - targetFrame.width / 2),
            y: round(current.maxY - targetFrame.height),
            width: targetFrame.width,
            height: targetFrame.height
        )
        window.setFrame(next, display: true, animate: animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func ensureWindow() {
        guard permissionWindow == nil else { return }
        let hosting = NSHostingController(rootView: PermissionSheetView(viewModel: viewModel))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: PermissionSheetView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.string("app.name")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentViewController = hosting
        window.setContentSize(PermissionSheetView.size)
        self.permissionWindow = window
    }

    private func openSystemSettingsAndDock() {
        if EventTapService.isAccessibilityTrusted() {
            handleAuthorizationGranted()
            return
        }
        viewModel.isCompanionWaiting = true
        resizeWindow(to: PermissionSheetView.companionSize, animate: isShowingAnyUI)
        permissionWindow?.level = .normal
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
              NSWorkspace.shared.open(url) else {
            // 直接跳转不可用时，用户可按窗口内的说明手动进入。
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
            return
        }

        // 等系统设置就绪再靠边放置。若屏幕空间不足，避免浮窗遮住授权开关。
        for delay in [0.35, 0.90] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.dockWindowNearSystemSettings()
            }
        }
    }

    private func dockWindowNearSystemSettings() {
        guard let window = permissionWindow, window.isVisible, !viewModel.isAuthorized else { return }
        let windowSize = window.frame.size

        if let settingsRect = findSystemSettingsWindowCocoaRect(),
           let screen = NSScreen.screens.first(where: {
               $0.frame.contains(CGPoint(x: settingsRect.midX, y: settingsRect.midY))
           }) {
            let visible = screen.visibleFrame
            let gap: CGFloat = 14
            var originX = settingsRect.minX - windowSize.width - gap
            if originX < visible.minX + 10 {
                originX = settingsRect.maxX + gap
            }
            guard originX + windowSize.width <= visible.maxX - 10, visible.height >= windowSize.height + 32 else {
                window.level = .normal
                return
            }
            window.level = .floating
            var originY = settingsRect.midY - windowSize.height / 2.0
            originY = min(max(originY, visible.minY + 16), visible.maxY - windowSize.height - 16)
            window.setFrame(
                NSRect(x: round(originX), y: round(originY), width: windowSize.width, height: windowSize.height),
                display: true,
                animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            )
        }
    }

    private func findSystemSettingsWindowCocoaRect() -> CGRect? {
        guard let primaryHeight = NSScreen.screens.first?.frame.height,
              let settings = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let infoList = CGWindowListCopyWindowInfo(
                  [.optionOnScreenOnly, .excludeDesktopElements],
                  kCGNullWindowID
              ) as? [[String: Any]] else {
            return nil
        }

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  info[kCGWindowOwnerPID as String] as? pid_t == settings.processIdentifier,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let quartzRect = CGRect(dictionaryRepresentation: boundsDict),
                  quartzRect.width >= 300, quartzRect.height >= 200 else {
                continue
            }
            let cocoaY = primaryHeight - quartzRect.maxY
            return CGRect(x: quartzRect.minX, y: cocoaY, width: quartzRect.width, height: quartzRect.height)
        }
        return nil
    }
}
