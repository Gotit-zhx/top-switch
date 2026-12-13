import AppKit
import Combine
import TopSwitchCore

/// Keep all entry points (toolbar, popover, onboarding and links) on the same navigation state.
@MainActor
final class SettingsToolbar: NSObject, NSToolbarDelegate {
    private let navigation: SettingsNavigationState
    private let recorder: ShortcutRecorderController
    private var selection: AnyCancellable?
    private weak var window: NSWindow?
    private let toolbar = NSToolbar(identifier: "TopSwitch.Settings")
    var userResizedWindow = false

    init(window: NSWindow, navigation: SettingsNavigationState, recorder: ShortcutRecorderController) {
        self.window = window
        self.navigation = navigation
        self.recorder = recorder
        super.init()
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        toolbar.allowsExtensionItems = false
        if #available(macOS 15, *) { toolbar.allowsDisplayModeCustomization = false }
        toolbar.displayMode = .iconAndLabel
        window.toolbarStyle = .preference
        window.toolbar = toolbar
        window.collectionBehavior = [.fullScreenNone]
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        selection = navigation.$selectedTab.removeDuplicates().sink { [weak self] tab in
            self?.recorder.stopRecording()
            self?.select(tab)
            self?.fitPane(tab)
        }
    }

    /// Keep the toolbar under the pointer. Once the user sizes the window, respect that size.
    private func fitPane(_ tab: SettingsTab) {
        guard let window, !userResizedWindow else { return }
        let old = window.frame
        let content = SettingsWindowView.preferredSize(for: tab)
        var height = window.frameRect(forContentRect: CGRect(origin: .zero, size: content)).height
        var bottom = old.maxY - height
        if let visible = window.screen?.visibleFrame {
            height = min(height, visible.height)
            bottom = max(visible.minY, old.maxY - height)
        }
        guard abs(old.height - height) > 0.5 else { return }
        let frame = CGRect(x: old.minX, y: bottom, width: old.width, height: height)
        let animate = window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(frame, display: window.isVisible, animate: animate)
    }

    func refreshLanguage() {
        for item in toolbar.items {
            if let tab = SettingsTab(rawValue: item.itemIdentifier.rawValue) { configure(item, for: tab) }
        }
        select(navigation.selectedTab)
    }

    private func configure(_ item: NSToolbarItem, for tab: SettingsTab) {
        item.label = tab.toolbarTitle
        item.paletteLabel = tab.title
        item.toolTip = tab.title
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
    }

    private func select(_ tab: SettingsTab) {
        let toolbarTab = tab.toolbarRepresentative
        toolbar.selectedItemIdentifier = .init(toolbarTab.rawValue)
        window?.title = tab == .spaces ? L10n.string("tab.switching") : tab.title
    }

    @objc private func openPane(_ sender: NSToolbarItem) {
        guard let tab = SettingsTab(rawValue: sender.itemIdentifier.rawValue),
              navigation.selectedTab != tab else { return }
        navigation.selectedTab = tab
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
}
