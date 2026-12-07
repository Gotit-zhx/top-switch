import AppKit
import Combine
import CoreGraphics
import Foundation
import SwiftUI
import TopSwitchCore

/// 原生 AppKit 文件拖拽图标视图：支持直接将 TopSwitch.app 拖入「系统设置 → 辅助功能」列表
private final class DraggableAppIconNSView: NSView, NSDraggingSource {
    private let appIcon: NSImage

    override init(frame frameRect: NSRect) {
        self.appIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundleURL.path)
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        appIcon.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1.0)
    }

    override func mouseDown(with event: NSEvent) {
        let bundleURL = Bundle.main.bundleURL as NSURL
        let draggingItem = NSDraggingItem(pasteboardWriter: bundleURL)
        let dragImage = appIcon.copy() as? NSImage ?? appIcon
        dragImage.size = bounds.size
        draggingItem.setDraggingFrame(bounds, contents: dragImage)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}

struct DraggableAppBundleIconView: NSViewRepresentable {
    let size: CGFloat

    func makeNSView(context: Context) -> NSView {
        DraggableAppIconNSView(frame: NSRect(x: 0, y: 0, width: size, height: size))
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.invalidateIntrinsicContentSize()
    }
}

/// 原生窗口毛玻璃背景（NSVisualEffectView）
struct VisualEffectSurfaceView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

@MainActor
final class PermissionOnboardingViewModel: ObservableObject {
    @Published var isAuthorized: Bool = false

    let systemSettingsIcon: NSImage = {
        let paths = [
            "/System/Applications/System Settings.app",
            "/System/Applications/System Preferences.app"
        ]
        for path in paths where FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        return NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: "系统设置") ?? NSImage()
    }()

    var onOpenSystemSettings: (() -> Void)?
}

/// 极简 Apple 原生风格单一授权窗口（无虚线框、无嵌套框、无冗余文字、零 @State）
struct PermissionSheetView: View {
    @ObservedObject var viewModel: PermissionOnboardingViewModel

    var body: some View {
        ZStack {
            VisualEffectSurfaceView(material: .underWindowBackground, blendingMode: .behindWindow)

            if viewModel.isAuthorized {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 40, weight: .regular))
                        .foregroundStyle(.green)
                    Text("已授权")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .transition(.opacity)
            } else {
                VStack(spacing: 20) {
                    Spacer(minLength: 8)

                    // 经典 Apple 双图标引导：[可拖拽 TopSwitch 真实图标] › [系统设置真实图标]
                    HStack(spacing: 20) {
                        DraggableAppBundleIconView(size: 60)
                            .frame(width: 60, height: 60)
                            .help("按住可直接拖入系统设置的辅助功能列表")

                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.tertiary)

                        Image(nsImage: viewModel.systemSettingsIcon)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 60, height: 60)
                    }

                    VStack(spacing: 6) {
                        Text("需要辅助功能权限")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)

                        Text("在「系统设置 → 辅助功能」中开启 TopSwitch，或将左侧图标直接拖入列表。")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 268)
                    }

                    Button("打开系统设置") {
                        viewModel.onOpenSystemSettings?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)
                .padding(.bottom, 18)
                .transition(.opacity)
            }
        }
        .frame(width: 340, height: 260)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isAuthorized)
    }
}

/// 单一极简原生授权窗口控制器（自动清理旧 TCC 失效签名，确保直拖或开关一步生效）
@MainActor
final class PermissionOnboardingController: NSObject, NSWindowDelegate {
    private let viewModel = PermissionOnboardingViewModel()
    private var permissionWindow: NSWindow?
    private var autoCloseWorkItem: DispatchWorkItem?
    private var hasCleanedStaleTCC: Bool = false

    var onCompletedAuthorization: (() -> Void)?
    var onDidClose: (() -> Void)?

    override init() {
        super.init()
        viewModel.onOpenSystemSettings = { [weak self] in
            self?.openSystemSettingsAndDock()
        }
    }

    var isShowingAnyUI: Bool {
        permissionWindow?.isVisible ?? false
    }

    func showWelcome() {
        autoCloseWorkItem?.cancel()
        let trusted = EventTapService.isAccessibilityTrusted()
        viewModel.isAuthorized = trusted

        ensureWindow()
        guard let window = permissionWindow else { return }
        window.level = .normal
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func handleAuthorizationGranted() {
        guard !viewModel.isAuthorized else { return }
        viewModel.isAuthorized = true

        guard isShowingAnyUI else { return }

        autoCloseWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.releaseWindow()
            self.onCompletedAuthorization?()
            self.onDidClose?()
        }
        autoCloseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
    }

    func closeAll() {
        autoCloseWorkItem?.cancel()
        autoCloseWorkItem = nil
        releaseWindow()
    }

    func windowWillClose(_ notification: Notification) {
        autoCloseWorkItem?.cancel()
        autoCloseWorkItem = nil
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

    private func ensureWindow() {
        guard permissionWindow == nil else { return }
        let hosting = NSHostingController(rootView: PermissionSheetView(viewModel: viewModel))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 260),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "TopSwitch"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentViewController = hosting
        window.center()
        self.permissionWindow = window
    }

    private func openSystemSettingsAndDock() {
        let proceedOnMain = { [weak self] in
            guard let self = self else { return }
            // 触发一次系统注册，确保当前二进制出现在辅助功能列表；同时直达系统设置对应页
            _ = EventTapService.requestAccessibilityPrompt()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }

            self.ensureWindow()
            self.permissionWindow?.level = .floating
            self.permissionWindow?.orderFrontRegardless()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.dockWindowNearSystemSettings()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) { [weak self] in
                self?.dockWindowNearSystemSettings()
            }
        }

        // 仅在用户主动点击「打开系统设置」且确认当前未授权、无其他同类实例运行时，于后台线程异步清理旧签名 TCC，绝不阻塞主线程
        let bundleID = Bundle.main.bundleIdentifier ?? "com.topswitch.app"
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let hasOtherInstance = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains { $0.processIdentifier != currentPID && !$0.isTerminated }

        if !EventTapService.isAccessibilityTrusted() && !hasCleanedStaleTCC && !hasOtherInstance {
            hasCleanedStaleTCC = true
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                process.arguments = ["reset", "Accessibility", bundleID]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                try? process.run()
                process.waitUntilExit()

                DispatchQueue.main.async {
                    proceedOnMain()
                }
            }
        } else {
            proceedOnMain()
        }
    }

    private func dockWindowNearSystemSettings() {
        guard let window = permissionWindow, window.isVisible else { return }
        let windowSize = window.frame.size

        if let settingsRect = findSystemSettingsWindowCocoaRect(),
           let screen = NSScreen.screens.first(where: { $0.frame.intersects(settingsRect) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            let gap: CGFloat = 14
            var originX = settingsRect.minX - windowSize.width - gap
            if originX < visible.minX + 10 {
                originX = settingsRect.maxX + gap
            }
            if originX + windowSize.width > visible.maxX - 10 {
                originX = visible.maxX - windowSize.width - 20
            }
            var originY = settingsRect.midY - windowSize.height / 2.0
            originY = min(max(originY, visible.minY + 16), visible.maxY - windowSize.height - 16)
            window.setFrame(
                NSRect(x: round(originX), y: round(originY), width: windowSize.width, height: windowSize.height),
                display: true,
                animate: true
            )
        }
    }

    private func findSystemSettingsWindowCocoaRect() -> CGRect? {
        guard let primaryHeight = NSScreen.screens.first?.frame.height,
              let infoList = CGWindowListCopyWindowInfo(
                  [.optionOnScreenOnly, .excludeDesktopElements],
                  kCGNullWindowID
              ) as? [[String: Any]] else {
            return nil
        }

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let owner = info[kCGWindowOwnerName as String] as? String,
                  (owner == "System Settings" || owner == "系统设置" || owner == "System Preferences" || owner == "系统偏好设置"),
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
