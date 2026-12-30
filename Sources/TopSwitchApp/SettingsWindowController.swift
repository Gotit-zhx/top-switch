import AppKit
import Combine
import SwiftUI
import TopSwitchCore

/// 使用系统偏好设置工具栏的窗口。切换面板或内容高度变化时保持窗口顶边位置，避免工具栏在指针下移动。
@MainActor
final class SettingsWindow: NSWindow, NSToolbarDelegate {
    static let defaultWidth: CGFloat = DesignTokens.Window.settingsDefaultWidth
    static let minimumWidth: CGFloat = DesignTokens.Window.settingsMinWidth
    static let minimumHeight: CGFloat = DesignTokens.Window.settingsMinHeight
    static let maximumAutoHeight: CGFloat = DesignTokens.Window.settingsMaxAutoHeight

    private let appState: AppState
    private let heightObserver = SettingsHeightObserver()
    private let hostingController: NSHostingController<SettingsWindowView>
    private var tabObserver: AnyCancellable?
    private var lastMeasuredHeight: CGFloat = 220
    private var hasReportedPreferenceHeight = false
    private var lastAppliedAutoHeight: CGFloat = 220
    private var manualHeight: CGFloat?
    private var resizePending = false

    init(appState: AppState) {
        self.appState = appState
        let initialSize = NSSize(width: Self.defaultWidth, height: 220)
        self.hostingController = NSHostingController(
            rootView: SettingsWindowView(appState: appState, heightObserver: heightObserver)
        )
        self.hostingController.sizingOptions = []

        super.init(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )

        isReleasedWhenClosed = false
        titlebarSeparatorStyle = .automatic
        isMovableByWindowBackground = false
        heightObserver.onContentHeightChanged = { [weak self] height, tab in
            self?.handleReportedHeight(height, from: tab)
        }
        contentViewController = hostingController

        let bar = NSToolbar(identifier: "TopSwitch.Settings")
        bar.allowsUserCustomization = false
        bar.autosavesConfiguration = false
        bar.allowsExtensionItems = false
        if #available(macOS 15, *) { bar.allowsDisplayModeCustomization = false }
        bar.displayMode = .iconAndLabel
        bar.delegate = self
        toolbarStyle = .preference
        toolbar = bar
        showsToolbarButton = false
        collectionBehavior = [.fullScreenNone]
        contentMinSize = NSSize(width: Self.minimumWidth, height: Self.minimumHeight)
        setContentSize(initialSize)

        refreshLabels()
        layoutIfNeeded()
        hostingController.view.layoutSubtreeIfNeeded()
        if hasReportedPreferenceHeight {
            applyHeight(lastMeasuredHeight, animated: false)
        }

        tabObserver = appState.navigation.$selectedTab.removeDuplicates().dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] tab in
                guard let self else { return }
                self.manualHeight = nil
                self.appState.shortcutRecorder.stopRecording()
                self.appState.shortcutRecorder.clearFeedback()
                self.selectPane(tab)
            }
    }

    func handleLiveResizeEnded() {
        let currentHeight = contentRect(forFrameRect: frame).height
        if abs(currentHeight - lastAppliedAutoHeight) > 1.5 {
            manualHeight = currentHeight
        } else {
            // 仅调整了宽度时重新测量，适配换行后的真实高度。
            manualHeight = nil
            scheduleFit()
        }
    }

    func refreshForLanguageChange() {
        manualHeight = nil
        hasReportedPreferenceHeight = false
        appState.shortcutRecorder.stopRecording()
        refreshLabels()
    }

    func refreshLabels() {
        selectPane(appState.navigation.selectedTab)
        for item in toolbar?.items ?? [] {
            if let tab = SettingsTab(rawValue: item.itemIdentifier.rawValue) {
                configure(item, for: tab)
            }
        }
    }

    /// 供内部渲染和窗口测试立即同步当前内容高度
    func fitContentNow() {
        performFit(animated: false)
    }

    /// 供单元测试直接注入 SwiftUI PreferenceKey 汇报的测量高度
    func handleReportedHeight(_ height: CGFloat, from tab: SettingsTab? = nil) {
        // 离场页签的异步 onPreferenceChange 可能在切页后才到达（macOS 15 复现过）
        if let tab, tab != appState.navigation.selectedTab { return }
        guard height.isFinite, height > 1 else { return }
        hasReportedPreferenceHeight = true
        lastMeasuredHeight = ceil(height)
        guard !inLiveResize, shouldAutoFit(for: lastMeasuredHeight) else { return }
        scheduleFit()
    }

    // MARK: - NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsTab.toolbarTabs.map { .init($0.rawValue) }
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier id: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let tab = SettingsTab(rawValue: id.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        configure(item, for: tab)
        item.target = self
        item.action = #selector(openPane(_:))
        return item
    }

    // MARK: - Private Sizing & Toolbar Helpers

    @objc private func openPane(_ sender: NSToolbarItem) {
        guard let tab = SettingsTab(rawValue: sender.itemIdentifier.rawValue),
            appState.navigation.selectedTab != tab
        else {
            return
        }
        appState.navigation.selectedTab = tab
    }

    private func configure(_ item: NSToolbarItem, for tab: SettingsTab) {
        item.label = tab.toolbarTitle
        item.paletteLabel = tab.windowTitle
        item.toolTip = tab.windowTitle
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.windowTitle)
    }

    private func selectPane(_ tab: SettingsTab) {
        let toolbarTab = tab.toolbarRepresentative
        toolbar?.selectedItemIdentifier = .init(toolbarTab.rawValue)
        title = tab.windowTitle
        scheduleFit()
    }

    private func shouldAutoFit(for height: CGFloat) -> Bool {
        guard let manual = manualHeight else { return true }
        if height < manual - 1 {
            manualHeight = nil
            return true
        }
        return false
    }

    private func performFit(animated: Bool) {
        resizePending = false
        guard !inLiveResize else { return }
        hostingController.view.layoutSubtreeIfNeeded()
        guard hasReportedPreferenceHeight, shouldAutoFit(for: lastMeasuredHeight) else { return }
        applyHeight(lastMeasuredHeight, animated: animated)
    }

    private func scheduleFit() {
        guard !resizePending else { return }
        resizePending = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.resizePending else { return }
                self.performFit(animated: self.isVisible)
            }
        }
    }

    private func applyHeight(_ measured: CGFloat, animated: Bool) {
        let top = frame.maxY
        let chromeHeight = frameRect(forContentRect: .zero).height
        let visibleFrame = screen?.visibleFrame
        let screenMaxContent =
            visibleFrame.map { max(Self.minimumHeight, $0.height - chromeHeight) }
            ?? Self.maximumAutoHeight
        let targetHeight = min(max(measured, Self.minimumHeight), min(Self.maximumAutoHeight, screenMaxContent))
        let currentWidth = max(Self.minimumWidth, contentRect(forFrameRect: frame).width)
        var next = frameRect(
            forContentRect: NSRect(origin: .zero, size: NSSize(width: currentWidth, height: targetHeight)))
        next.origin = NSPoint(x: frame.minX, y: top - next.height)
        if let screen, let visible = visibleFrame {
            // A short pane may have been moved near the Dock before it expands.
            next.size.height = min(next.height, visible.height)
            next.origin.y = max(visible.minY, top - next.height)
            next = constrainFrameRect(next, to: screen)
        }
        lastAppliedAutoHeight = contentRect(forFrameRect: next).height
        guard
            abs(next.height - frame.height) > 0.5
                || abs(next.width - frame.width) > 0.5
                || abs(next.origin.y - frame.origin.y) > 0.5
        else {
            return
        }
        let shouldAnimate = animated && isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if shouldAnimate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = DesignTokens.Animation.standard
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().setFrame(next, display: true)
            }
        } else {
            setFrame(next, display: isVisible)
        }
    }
}

/// 标准 `NSWindowController` 包装器，统一管理设置窗口生命周期、释放与委托回调。
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let settingsWindow: SettingsWindow
    private let appState: AppState
    var onWillClose: (() -> Void)?

    init(appState: AppState) {
        self.appState = appState
        let window = SettingsWindow(appState: appState)
        self.settingsWindow = window
        super.init(window: window)
        window.delegate = self
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func refreshForLanguageChange() {
        settingsWindow.refreshForLanguageChange()
    }

    func closeAndRelease() {
        appState.shortcutRecorder.stopRecording()
        if let sheet = settingsWindow.attachedSheet {
            settingsWindow.endSheet(sheet, returnCode: .cancel)
        }
        settingsWindow.orderOut(nil)
        settingsWindow.delegate = nil
        settingsWindow.contentViewController = nil
        settingsWindow.close()
    }

    func windowDidResignKey(_ notification: Notification) {
        if let closing = notification.object as? NSWindow, closing === settingsWindow {
            appState.shortcutRecorder.stopRecording()
        }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        if let resized = notification.object as? SettingsWindow, resized === settingsWindow {
            resized.handleLiveResizeEnded()
        }
    }

    func windowDidChangeScreen(_ notification: Notification) {
        if let moved = notification.object as? NSWindow, moved === settingsWindow {
            appState.refreshDisplays(preferred: moved.screen)
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? SettingsWindow, closed === settingsWindow else { return }
        appState.shortcutRecorder.stopRecording()
        closed.delegate = nil
        closed.contentViewController = nil
        onWillClose?()
    }
}
