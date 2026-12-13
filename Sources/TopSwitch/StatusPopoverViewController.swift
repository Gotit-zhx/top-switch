import AppKit
import Combine
import TopSwitchCore

/// 保留 NSButton 的键盘、焦点与悬停高亮行为（纯 AppKit，点击菜单栏不拉起 SwiftUI 运行时）
private final class NativePopoverCommand: NSButton {
    private var hovered = false { didSet { needsDisplay = true } }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        hovered = false
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        let selected = hovered || isHighlighted
        if selected {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }
        let labelColor: NSColor = selected ? .alternateSelectedControlTextColor : .labelColor
        let shortcutColor: NSColor = selected || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            ? labelColor : .secondaryLabelColor
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        func drawText(_ text: String, at x: CGFloat?, color: NSColor) {
            let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            let size = string.size()
            string.draw(at: NSPoint(x: x ?? bounds.width - size.width - 10, y: (bounds.height - size.height) / 2))
        }
        if let image = image?.withSymbolConfiguration(.init(paletteColors: [labelColor])) {
            let rect = NSRect(x: 10 + (16 - image.size.width) / 2, y: (bounds.height - image.size.height) / 2,
                              width: image.size.width, height: image.size.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        drawText(title, at: 34, color: labelColor)
        if !keyEquivalent.isEmpty {
            drawText("⌘" + keyEquivalent.uppercased(), at: nil, color: shortcutColor)
        }
    }
}

/// 菜单栏弹窗纯 AppKit 控制器：零 SwiftUI 视图树开销，冷开更跟手、关闭即彻底释放。
@MainActor
final class StatusPopoverViewController: NSViewController {
    private let appState: AppState
    private let settings: TopSwitchSettings
    private var cancellables = Set<AnyCancellable>()

    private let appIconView = NSImageView()
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let authorizeButton = NSButton()
    private let retryButton = NSButton()
    private let enableSwitch = NSSwitch()

    private let middleStack = NSStackView()
    private let spacesDetailLabel = NSTextField(labelWithString: "")
    private let appsDetailLabel = NSTextField(labelWithString: "")
    private let summaryStack = NSStackView()
    private let noActionsStack = NSStackView()

    private let timedPauseRow = NSStackView()
    private let timedPauseLabel = NSTextField(labelWithString: "")
    private let timedPauseResumeButton = NSButton()

    private let excludedRow = NSStackView()
    private let excludedLabel = NSTextField(wrappingLabelWithString: "")
    private let excludedRemoveButton = NSButton()
    private var pendingRemoveAction: AppExclusions.MenuAction?

    private let actionsRow = NSStackView()
    private let pauseMenuButton = NSPopUpButton(frame: .zero, pullsDown: true)
    private let secondaryActionButton = NSButton()
    private var secondaryActionTarget: (() -> Void)?

    private var rootWidthConstraint: NSLayoutConstraint?

    init(appState: AppState, settings: TopSwitchSettings) {
        self.appState = appState
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    override func loadView() {
        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        view = root

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -6)
        ])

        func addRow(_ row: NSView, inset: CGFloat = 10, spacing: CGFloat = 10) {
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * inset).isActive = true
            stack.setCustomSpacing(spacing, after: row)
        }
        func addDivider(spacing: CGFloat) {
            let separator = NSBox()
            separator.boxType = .separator
            addRow(separator, spacing: spacing)
        }

        addRow(makeHeader(), inset: 6, spacing: 8)
        addDivider(spacing: 11)

        middleStack.orientation = .vertical
        middleStack.alignment = .leading
        middleStack.spacing = 10
        middleStack.detachesHiddenViews = true
        buildMiddleSection()
        addRow(middleStack, spacing: 11)

        addDivider(spacing: 5)
        addRow(command("menu.settings", symbol: "gearshape", shortcut: ",", action: #selector(handleOpenSettings)),
               inset: 0, spacing: 0)
        addRow(command("action.quit_app", symbol: "power", shortcut: "q", action: #selector(handleQuit)),
               inset: 0, spacing: 0)

        let width: CGFloat = 320
        let widthConstraint = root.widthAnchor.constraint(equalToConstant: width)
        widthConstraint.isActive = true
        rootWidthConstraint = widthConstraint

        observeChanges()
        refreshVisualState()
        updatePreferredSize()
    }

    private func makeHeader() -> NSView {
        appIconView.imageScaling = .scaleProportionallyUpOrDown
        appIconView.cell?.setAccessibilityElement(false)
        appIconView.widthAnchor.constraint(equalToConstant: 40).isActive = true
        appIconView.heightAnchor.constraint(equalToConstant: 40).isActive = true

        let title = NSTextField(labelWithString: L10n.string("app.name"))
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        statusIcon.cell?.setAccessibilityElement(false)
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.lineBreakMode = .byTruncatingTail
        let statusRow = NSStackView(views: [statusIcon, statusLabel])
        statusRow.alignment = .centerY
        statusRow.spacing = 4

        let description = NSStackView(views: [title, statusRow])
        description.orientation = .vertical
        description.alignment = .leading
        description.spacing = 1

        authorizeButton.title = L10n.string("action.authorize")
        authorizeButton.bezelStyle = .rounded
        authorizeButton.controlSize = .small
        authorizeButton.target = self
        authorizeButton.action = #selector(handleAuthorize)

        retryButton.title = L10n.string("action.retry_service")
        retryButton.bezelStyle = .rounded
        retryButton.controlSize = .small
        retryButton.target = self
        retryButton.action = #selector(handleRetry)

        enableSwitch.target = self
        enableSwitch.action = #selector(handleToggleChanged(_:))
        enableSwitch.setAccessibilityLabel(L10n.string("switching.master"))

        let spacer = NSView()
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 0).isActive = true
        let row = NSStackView(views: [appIconView, description, spacer, retryButton, enableSwitch, authorizeButton])
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets.right = 4
        row.detachesHiddenViews = true
        return row
    }

    private func buildMiddleSection() {
        summaryStack.orientation = .vertical
        summaryStack.alignment = .leading
        summaryStack.spacing = 8
        let spacesRow = makeSummaryRow(symbol: SettingsTab.spaces.symbol, title: L10n.string("popover.target.spaces"), detail: spacesDetailLabel)
        let appsRow = makeSummaryRow(symbol: SettingsTab.appSwitch.symbol, title: L10n.string("popover.target.apps"), detail: appsDetailLabel)
        summaryStack.addArrangedSubview(spacesRow)
        summaryStack.addArrangedSubview(appsRow)
        spacesRow.widthAnchor.constraint(equalTo: summaryStack.widthAnchor).isActive = true
        appsRow.widthAnchor.constraint(equalTo: summaryStack.widthAnchor).isActive = true

        noActionsStack.orientation = .vertical
        noActionsStack.alignment = .leading
        noActionsStack.spacing = 6
        let openSpaces = makeLinkButton(title: SettingsTab.spaces.title, symbol: SettingsTab.spaces.symbol, action: #selector(handleOpenSpaces))
        let openApps = makeLinkButton(title: SettingsTab.appSwitch.title, symbol: SettingsTab.appSwitch.symbol, action: #selector(handleOpenAppSwitch))
        noActionsStack.addArrangedSubview(openSpaces)
        noActionsStack.addArrangedSubview(openApps)
        openSpaces.widthAnchor.constraint(equalTo: noActionsStack.widthAnchor).isActive = true
        openApps.widthAnchor.constraint(equalTo: noActionsStack.widthAnchor).isActive = true

        timedPauseRow.orientation = .horizontal
        timedPauseRow.alignment = .centerY
        timedPauseRow.spacing = 6
        timedPauseLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        timedPauseResumeButton.bezelStyle = .rounded
        timedPauseResumeButton.controlSize = .small
        timedPauseResumeButton.target = self
        timedPauseResumeButton.action = #selector(handleResume)
        let timedSpacer = NSView()
        timedSpacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 0).isActive = true
        timedPauseRow.addArrangedSubview(timedPauseLabel)
        timedPauseRow.addArrangedSubview(timedSpacer)
        timedPauseRow.addArrangedSubview(timedPauseResumeButton)

        excludedRow.orientation = .horizontal
        excludedRow.alignment = .centerY
        excludedRow.spacing = 6
        excludedLabel.font = .systemFont(ofSize: 12)
        excludedLabel.maximumNumberOfLines = 2
        excludedLabel.lineBreakMode = .byTruncatingMiddle
        excludedRemoveButton.title = L10n.string("exclusions.remove_short")
        excludedRemoveButton.bezelStyle = .rounded
        excludedRemoveButton.controlSize = .small
        excludedRemoveButton.target = self
        excludedRemoveButton.action = #selector(handleRemoveExclusion)
        let excludedSpacer = NSView()
        excludedSpacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 0).isActive = true
        excludedRow.addArrangedSubview(excludedLabel)
        excludedRow.addArrangedSubview(excludedSpacer)
        excludedRow.addArrangedSubview(excludedRemoveButton)

        actionsRow.orientation = .horizontal
        actionsRow.alignment = .centerY
        actionsRow.spacing = 6
        pauseMenuButton.controlSize = .small
        pauseMenuButton.bezelStyle = .rounded
        pauseMenuButton.autoenablesItems = false
        secondaryActionButton.controlSize = .small
        secondaryActionButton.bezelStyle = .rounded
        secondaryActionButton.target = self
        secondaryActionButton.action = #selector(handleSecondaryAction)
        let actionSpacer = NSView()
        actionSpacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 0).isActive = true
        actionsRow.addArrangedSubview(pauseMenuButton)
        actionsRow.addArrangedSubview(actionSpacer)
        actionsRow.addArrangedSubview(secondaryActionButton)

        for row in [summaryStack, noActionsStack, timedPauseRow, excludedRow, actionsRow] {
            middleStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: middleStack.widthAnchor).isActive = true
        }
    }

    private func makeSummaryRow(symbol: String, title: String, detail: NSTextField) -> NSView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
        icon.contentTintColor = .labelColor
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
        icon.cell?.setAccessibilityElement(false)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 12)
        detail.font = .systemFont(ofSize: 12)
        detail.alignment = .right
        detail.lineBreakMode = .byTruncatingTail

        let spacer = NSView()
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 6).isActive = true
        let row = NSStackView(views: [icon, titleLabel, spacer, detail])
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func makeLinkButton(title: String, symbol: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
        button.imagePosition = .imageLeading
        button.font = .systemFont(ofSize: 12)
        button.alignment = .left
        return button
    }

    private func command(_ key: String, symbol: String, shortcut: String, action: Selector) -> NSButton {
        let button = NativePopoverCommand(title: L10n.string(key), target: self, action: action)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        button.cell?.setAccessibilityLabel(button.title)
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
        button.keyEquivalent = shortcut
        button.keyEquivalentModifierMask = .command
        button.addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited],
                                              owner: button, userInfo: nil))
        return button
    }

    private func observeChanges() {
        appState.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshAndResize() }
            .store(in: &cancellables)
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshAndResize() }
            .store(in: &cancellables)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayOptionsChanged(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
    }

    @objc private func displayOptionsChanged(_ notification: Notification) {
        refreshAndResize()
    }

    private func refreshAndResize() {
        refreshVisualState()
        updatePreferredSize()
    }

    private func updatePreferredSize() {
        view.layoutSubtreeIfNeeded()
        let width = rootWidthConstraint?.constant ?? 320
        let height = ceil(view.fittingSize.height)
        guard height > 0 else { return }
        preferredContentSize = NSSize(width: width, height: height)
        view.setFrameSize(preferredContentSize)
    }

    private func refreshVisualState() {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let detailColor: NSColor = highContrast ? .labelColor : .secondaryLabelColor
        let isDark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        appIconView.image = AppBrandIconView.image(for: isDark ? .dark : .light)

        let status = SwitchingStatus(appState)
        statusIcon.image = NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        statusIcon.contentTintColor = highContrast ? .labelColor : status.nsColor
        statusLabel.stringValue = status.text
        statusLabel.textColor = detailColor

        let trusted = appState.isAccessibilityTrusted
        authorizeButton.isHidden = trusted
        authorizeButton.keyEquivalent = trusted ? "" : "\r"
        retryButton.isHidden = !trusted || status != .stopped
        enableSwitch.isHidden = !trusted
        enableSwitch.state = settings.isEnabled ? .on : .off
        enableSwitch.toolTip = L10n.string(settings.isEnabled ? "popover.toggle.pause_help" : "popover.toggle.resume_help")

        let noActions = status == .noActions
        summaryStack.isHidden = noActions
        noActionsStack.isHidden = !noActions

        if !noActions {
            let blocked = SwitchingStatus.blockedTriggers(in: settings)
            spacesDetailLabel.stringValue = summaryDetail(
                enabled: settings.enableSpaceSwitching, blocked: blocked.spaces,
                modifier: settings.spaceSwitchModifier, status: status,
                availability: spaceAvailability(for: status)
            )
            appsDetailLabel.stringValue = summaryDetail(
                enabled: settings.optionScrollSwitchesApps, blocked: blocked.apps,
                modifier: settings.appSwitchModifier, status: status
            )
            spacesDetailLabel.textColor = detailColor
            appsDetailLabel.textColor = detailColor
        }

        if let pause = appState.pauseLabels {
            timedPauseRow.isHidden = false
            timedPauseLabel.stringValue = pause.deadline
            timedPauseResumeButton.title = pause.action
        } else {
            timedPauseRow.isHidden = true
        }

        if let name = appState.session.excludedAppName,
           let action = appState.session.exclusions.menuAction, action.remove {
            excludedRow.isHidden = false
            excludedLabel.stringValue = L10n.format("pause.excluded", name)
            excludedRemoveButton.toolTip = action.title
            pendingRemoveAction = action
            actionsRow.isHidden = true
        } else {
            excludedRow.isHidden = true
            pendingRemoveAction = nil
            let showActions = appState.session.pauseUntil == nil && settings.isEnabled
                && trusted && status != .stopped && status != .noActions
            actionsRow.isHidden = !showActions
            if showActions {
                rebuildPauseMenu()
                if status == .conflict {
                    secondaryActionButton.title = L10n.string("action.edit_shortcuts")
                    secondaryActionTarget = { [weak self] in self?.appState.openSettingsWindow(tab: .shortcuts) }
                } else {
                    secondaryActionButton.title = L10n.string(status == .singleSpace ? "checks.add_space" : "tab.checks")
                    secondaryActionTarget = { [weak self] in self?.appState.openSettingsWindow(tab: .checks) }
                }
            }
        }
    }

    private func rebuildPauseMenu() {
        pauseMenuButton.removeAllItems()
        let titleItem = NSMenuItem(title: L10n.string("pause.title"), action: nil, keyEquivalent: "")
        titleItem.image = NSImage(systemSymbolName: "pause.circle", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        pauseMenuButton.menu?.addItem(titleItem)
        for duration in SwitchingSession.durations {
            let item = NSMenuItem(title: L10n.format("pause.minutes", String(duration)),
                                  action: #selector(handlePauseMinutes(_:)), keyEquivalent: "")
            item.target = self
            item.tag = duration
            pauseMenuButton.menu?.addItem(item)
        }
        pauseMenuButton.menu?.addItem(.separator())
        if let action = appState.session.exclusions.menuAction, !action.remove {
            let item = NSMenuItem(title: action.title, action: #selector(handleAddCurrentExclusion), keyEquivalent: "")
            item.target = self
            pauseMenuButton.menu?.addItem(item)
        }
        let manage = NSMenuItem(title: L10n.string("tab.exclusions"), action: #selector(handleOpenExclusions), keyEquivalent: "")
        manage.target = self
        pauseMenuButton.menu?.addItem(manage)
    }

    private func summaryDetail(enabled: Bool, blocked: Bool, modifier: ModifierKeyMask,
                               status: SwitchingStatus, availability: String? = nil) -> String {
        if !enabled { return L10n.string("status.off") }
        if status == .paused || status == .timedPause || status == .excluded { return L10n.string("status.paused") }
        if status == .stopped || status == .needsPermission || blocked { return L10n.string("status.unavailable") }
        if let availability { return availability }
        return modifier.isEmpty
            ? L10n.string("popover.trigger.direct")
            : L10n.format("popover.trigger.modifier", modifier.compactSymbols)
    }

    private func spaceAvailability(for status: SwitchingStatus) -> String? {
        if status == .checking { return L10n.string("checks.loading") }
        if status == .singleSpace { return L10n.string("checks.edge") }
        guard status == .spaceIssue else { return nil }
        guard let display = appState.displays.first else { return L10n.string("status.unavailable") }
        if display.spaces.availability(.left) == .ready { return L10n.string("checks.left_only") }
        if display.spaces.availability(.right) == .ready { return L10n.string("checks.right_only") }
        return L10n.string("status.unavailable")
    }

    @objc private func handleAuthorize() { appState.openPermissionOnboarding() }
    @objc private func handleRetry() { appState.retryService() }
    @objc private func handleToggleChanged(_ sender: NSSwitch) { settings.isEnabled = sender.state == .on }
    @objc private func handleOpenSettings() { appState.openSettingsWindow(tab: nil) }
    @objc private func handleOpenSpaces() { appState.openSettingsWindow(tab: .spaces) }
    @objc private func handleOpenAppSwitch() { appState.openSettingsWindow(tab: .appSwitch) }
    @objc private func handleOpenExclusions() { appState.openSettingsWindow(tab: .exclusions) }
    @objc private func handleQuit() { appState.quitApp() }
    @objc private func handleResume() { appState.session.resume() }
    @objc private func handleRemoveExclusion() {
        if let action = pendingRemoveAction { appState.session.exclusions.apply(action) }
    }
    @objc private func handleAddCurrentExclusion() {
        if let action = appState.session.exclusions.menuAction, !action.remove {
            appState.session.exclusions.apply(action)
        }
    }
    @objc private func handlePauseMinutes(_ sender: NSMenuItem) {
        appState.session.pause(minutes: sender.tag)
    }
    @objc private func handleSecondaryAction() { secondaryActionTarget?() }
}
