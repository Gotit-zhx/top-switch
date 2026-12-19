import AppKit
import Combine
import SwiftUI
import TopSwitchCore

/// 监听分组表单内真实文档高度，自动驱动设置窗口上下放缩，不再依赖手写像素高度。
@MainActor
final class SettingsHostingController<Content: View>: NSHostingController<Content> {
    var onContentHeightChanged: ((CGFloat) -> Void)?
    private weak var observedDocument: NSView?

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let scrollView = findActiveScrollView(in: view)
        refreshDocumentObserver(using: scrollView)
        reportCurrentHeight(in: scrollView)
    }

    func measuredContentHeight() -> CGFloat? {
        view.layoutSubtreeIfNeeded()
        let scrollView = findActiveScrollView(in: view)
        refreshDocumentObserver(using: scrollView)
        return currentDocumentHeight(in: scrollView)
    }

    private func refreshDocumentObserver(using scrollView: NSScrollView?) {
        let document = scrollView?.documentView
        guard document !== observedDocument else { return }
        if let previous = observedDocument {
            // 临时隐藏时不测量，但保留监听，重新显示同一文档时可能没有布局回调。
            if document == nil, previous.isDescendant(of: view), previous.isHiddenOrHasHiddenAncestor { return }
            NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: previous)
        }
        observedDocument = document
        guard let document else { return }
        document.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(documentFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: document
        )
    }

    @objc private func documentFrameDidChange(_ notification: Notification) {
        let activeScrollView = findActiveScrollView(in: view)
        if activeScrollView?.documentView !== (notification.object as? NSView) {
            refreshDocumentObserver(using: activeScrollView)
        }
        reportCurrentHeight(in: activeScrollView)
    }

    private func currentDocumentHeight(in scrollView: NSScrollView?) -> CGFloat? {
        guard let scrollView, let document = scrollView.documentView else { return nil }
        let height = document.frame.height + scrollView.contentInsets.top + scrollView.contentInsets.bottom
        return height.isFinite && height > 1 ? ceil(height) : nil
    }

    private func reportCurrentHeight(in scrollView: NSScrollView?) {
        guard let height = currentDocumentHeight(in: scrollView) else { return }
        onContentHeightChanged?(height)
    }

    private func findActiveScrollView(in root: NSView) -> NSScrollView? {
        var scrollViews: [NSScrollView] = []
        func collect(_ current: NSView) {
            if let scrollView = current as? NSScrollView {
                scrollViews.append(scrollView)
                return
            }
            for subview in current.subviews {
                collect(subview)
            }
        }
        collect(root)
        return scrollViews.last(where: { !$0.isHiddenOrHasHiddenAncestor })
    }
}

/// 使用系统偏好设置工具栏。切换面板或内容高度变化时保持窗口顶边位置，避免工具栏在指针下移动。
@MainActor
final class SettingsWindow: NSWindow, NSToolbarDelegate {
    static let defaultWidth: CGFloat = 620
    static let minimumWidth: CGFloat = 580
    static let minimumHeight: CGFloat = 90
    static let maximumAutoHeight: CGFloat = 580

    private let pane: SettingsWindowView
    private let hostingController: SettingsHostingController<SettingsWindowView>
    private var observers = Set<AnyCancellable>()
    private var lastMeasuredHeight: CGFloat = 220
    private var lastAppliedAutoHeight: CGFloat = 220
    private var manualHeight: CGFloat?
    private var resizePending = false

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

    func fitContentNow() {
        performFit(animated: false)
    }

    init(view: SettingsWindowView) {
        pane = view
        let controller = SettingsHostingController(rootView: view)
        controller.sizingOptions = []
        hostingController = controller
        let initialSize = NSSize(width: Self.defaultWidth, height: 220)
        super.init(contentRect: NSRect(origin: .zero, size: initialSize),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titlebarSeparatorStyle = .automatic
        isMovableByWindowBackground = false
        contentViewController = controller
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

        // 首次显示前同步测量真实内容高度，避免首次弹出时窗口跳动。
        layoutIfNeeded()
        if let initial = controller.measuredContentHeight() {
            lastMeasuredHeight = initial
            applyHeight(initial, animated: false)
        }

        controller.onContentHeightChanged = { [weak self] height in
            self?.handleMeasuredHeight(height)
        }

        view.navigation.$selectedTab.removeDuplicates().dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] tab in
                guard let self else { return }
                self.manualHeight = nil
                self.pane.recorder.stopRecording()
                self.pane.recorder.clearFeedback()
                self.selectPane(tab)
            }
            .store(in: &observers)
        view.settings.$appLanguage.removeDuplicates().dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.manualHeight = nil
                self.pane.recorder.stopRecording()
                self.refreshLabels()
            }
            .store(in: &observers)
    }

    func refreshLabels() {
        selectPane(pane.navigation.selectedTab)
        for item in toolbar?.items ?? [] {
            if let tab = SettingsTab(rawValue: item.itemIdentifier.rawValue) {
                configure(item, for: tab)
            }
        }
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
        if let latest = hostingController.measuredContentHeight() {
            lastMeasuredHeight = latest
        }
        guard shouldAutoFit(for: lastMeasuredHeight) else { return }
        applyHeight(lastMeasuredHeight, animated: animated)
    }

    private func handleMeasuredHeight(_ height: CGFloat) {
        lastMeasuredHeight = height
        guard !inLiveResize, shouldAutoFit(for: height) else { return }
        scheduleFit()
    }

    private func scheduleFit() {
        guard !resizePending else { return }
        resizePending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.performFit(animated: self.isVisible)
        }
    }

    private func applyHeight(_ measured: CGFloat, animated: Bool) {
        let top = frame.maxY
        let chromeHeight = frameRect(forContentRect: .zero).height
        let visibleFrame = screen?.visibleFrame
        let screenMaxContent = visibleFrame.map { max(Self.minimumHeight, $0.height - chromeHeight) } ?? Self.maximumAutoHeight
        let targetHeight = min(max(measured, Self.minimumHeight), min(Self.maximumAutoHeight, screenMaxContent))
        let currentWidth = max(Self.minimumWidth, contentRect(forFrameRect: frame).width)
        var next = frameRect(forContentRect: NSRect(origin: .zero, size: NSSize(width: currentWidth, height: targetHeight)))
        next.origin = NSPoint(x: frame.minX, y: top - next.height)
        if let screen, let visible = visibleFrame {
            // A short pane may have been moved near the Dock before it expands.
            next.size.height = min(next.height, visible.height)
            next.origin.y = max(visible.minY, top - next.height)
            next = constrainFrameRect(next, to: screen)
        }
        lastAppliedAutoHeight = contentRect(forFrameRect: next).height
        guard abs(next.height - frame.height) > 0.5 || abs(next.width - frame.width) > 0.5 ||
              abs(next.origin.y - frame.origin.y) > 0.5 else { return }
        let shouldAnimate = animated && isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if shouldAnimate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().setFrame(next, display: true)
            }
        } else {
            setFrame(next, display: isVisible)
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsTab.toolbarTabs.map { .init($0.rawValue) }
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let tab = SettingsTab(rawValue: id.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        configure(item, for: tab)
        item.target = self
        item.action = #selector(openPane(_:))
        return item
    }

    @objc private func openPane(_ sender: NSToolbarItem) {
        guard let tab = SettingsTab(rawValue: sender.itemIdentifier.rawValue),
              pane.navigation.selectedTab != tab else { return }
        pane.navigation.selectedTab = tab
    }
}
