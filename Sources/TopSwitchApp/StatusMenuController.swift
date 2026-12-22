import AppKit
import Foundation
import TopSwitchCore

/// 状态栏菜单展开模式（左键标准、右键/Control 上下文、Option 诊断）
enum StatusMenuMode: Equatable {
    case standard
    case context
    case diagnostics

    init(event: NSEvent?) {
        if event?.modifierFlags.contains(.option) == true {
            self = .diagnostics
        } else if event?.type == .rightMouseDown
            || event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        {
            self = .context
        } else {
            self = .standard
        }
    }
}

/// 状态栏图标、主菜单栏与上下文菜单控制器（与 AppDelegate 业务编排解耦）
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    struct Actions {
        var onPrepareMenuOpen: @MainActor () -> Bool
        var onOpenSettingsTab: @MainActor (SettingsTab?) -> Void
        var onRetryService: @MainActor () -> Void
        var onCopyDiagnostics: @MainActor () -> Void
        var onToggleEnabled: @MainActor () -> Void
        var onPauseMinutes: @MainActor (Int) -> Void
        var onResumeTemporaryPause: @MainActor () -> Void
        var onApplyExclusionAction: @MainActor (AppExclusions.MenuAction) -> Void
        var onQuit: @MainActor () -> Void
    }

    private let settings: TopSwitchSettings
    private let session: SwitchingSession
    private let runtimeStatus: RuntimeStatusStore
    private let actions: Actions
    private var statusItem: NSStatusItem?

    init(
        settings: TopSwitchSettings,
        session: SwitchingSession,
        runtimeStatus: RuntimeStatusStore,
        actions: Actions
    ) {
        self.settings = settings
        self.session = session
        self.runtimeStatus = runtimeStatus
        self.actions = actions
        super.init()
    }

    func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: L10n.string("app.name"))

        guard runtimeStatus.isAccessibilityTrusted else {
            appMenu.addItem(
                withTitle: L10n.string("menu.close_window"),
                action: #selector(NSWindow.performClose(_:)),
                keyEquivalent: "w"
            )
            appMenu.addItem(
                withTitle: L10n.string("action.quit_app"),
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
            appMenuItem.submenu = appMenu
            mainMenu.addItem(appMenuItem)
            NSApp.windowsMenu = nil
            NSApp.servicesMenu = nil
            NSApp.mainMenu = mainMenu
            return
        }

        appMenu.addItem(
            withTitle: L10n.string("menu.about"),
            action: #selector(menuOpenAbout),
            keyEquivalent: ""
        ).target = self
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: L10n.string("menu.settings"),
            action: #selector(menuOpenSettingsWindow),
            keyEquivalent: ","
        ).target = self
        appMenu.addItem(.separator())
        let services = NSMenu(title: L10n.string("menu.services"))
        appMenu.addItem(withTitle: services.title, action: nil, keyEquivalent: "").submenu = services
        NSApp.servicesMenu = services
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: L10n.string("menu.hide"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = appMenu.addItem(
            withTitle: L10n.string("menu.hide_others"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: L10n.string("menu.show_all"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: L10n.string("action.quit_app"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let file = NSMenu(title: L10n.string("menu.file"))
        file.addItem(
            withTitle: L10n.string("menu.close_window"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        let fileMenuItem = NSMenuItem()
        fileMenuItem.submenu = file
        mainMenu.addItem(fileMenuItem)

        let edit = NSMenu(title: L10n.string("menu.edit"))
        edit.addItem(withTitle: L10n.string("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: L10n.string("menu.redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: L10n.string("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L10n.string("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L10n.string("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(
            withTitle: L10n.string("menu.select_all"),
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = edit
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.string("menu.window"))
        windowMenu.addItem(
            withTitle: L10n.string("menu.minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenu.addItem(
            withTitle: L10n.string("menu.zoom"),
            action: #selector(NSWindow.performZoom(_:)),
            keyEquivalent: ""
        )
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            withTitle: L10n.string("menu.front"),
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    func syncStatusItemVisibility(hide: Bool) {
        if !runtimeStatus.isAccessibilityTrusted || hide {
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

    func updateStatusIconAppearance() {
        guard let button = statusItem?.button else { return }
        let config = settings.configSnapshot()
        let status = SwitchingStatus(
            config: config,
            trusted: runtimeStatus.isAccessibilityTrusted,
            running: runtimeStatus.isEventTapRunning,
            session: session
        )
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
        button.toolTip = L10n.format("status.tooltip", L10n.string("app.name"), label)
        button.setAccessibilityValue(label)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem?.menu else { return }
        let mode = StatusMenuMode(event: NSApp.currentEvent)
        guard actions.onPrepareMenuOpen() else {
            menu.removeAllItems()
            menu.cancelTracking()
            return
        }
        populateStatusMenu(menu, mode: mode)
    }

    func populateStatusMenu(_ menu: NSMenu, mode: StatusMenuMode) {
        menu.removeAllItems()
        guard runtimeStatus.isAccessibilityTrusted else { return }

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
            populateStandardOrContextCommands(in: menu, mode: mode, command: command)
        }

        menu.addItem(.separator())
        command(L10n.string("menu.settings"), "gearshape", #selector(menuOpenSettingsWindow), key: ",")
        if mode == .context {
            command(L10n.string("menu.about"), SettingsTab.about.symbol, #selector(menuOpenAbout))
        }
        command(L10n.string("action.quit_app"), "power", #selector(menuQuit), key: "q")
    }

    private func populateStandardOrContextCommands(
        in menu: NSMenu,
        mode: StatusMenuMode,
        command: (String, String, Selector, String) -> NSMenuItem
    ) {
        let config = settings.configSnapshot()
        let status = SwitchingStatus(
            config: config,
            trusted: true,
            running: runtimeStatus.isEventTapRunning,
            session: session
        )
        let pause = session.pauseLabels(trusted: true, config: config)
        let exception = session.exclusions.menuAction

        switch status {
        case .stopped:
            _ = command(L10n.string("menu.retry"), "arrow.clockwise", #selector(menuRetry), "")
        case .conflict:
            _ = command(L10n.string("menu.shortcuts"), SettingsTab.shortcuts.symbol, #selector(menuOpenShortcuts), "")
        case .noActions:
            _ = command(L10n.string("menu.switching"), SettingsTab.spaces.symbol, #selector(menuOpenSwitching), "")
        case .excluded where mode == .standard:
            if let exception, exception.currentlyPaused {
                command(
                    exception.title,
                    exception.remove ? "minus.circle" : "plus.circle",
                    #selector(menuChangeException(_:)),
                    ""
                ).representedObject = exception
            }
        default:
            break
        }

        if let pause, mode == .standard {
            command(pause.action, "timer", #selector(resumeTemporaryPause), "").toolTip = pause.deadline
        } else {
            _ = command(
                L10n.string(settings.isEnabled ? "menu.pause" : "menu.resume"),
                settings.isEnabled ? "pause.circle" : "play.circle",
                #selector(menuToggleEnabled),
                ""
            )
        }

        guard mode == .context else { return }
        menu.addItem(.separator())
        if let pause {
            command(pause.action, "timer", #selector(resumeTemporaryPause), "").toolTip = pause.deadline
        } else if settings.isEnabled {
            let pauseMenu = NSMenu(title: L10n.string("pause.title"))
            for duration in SwitchingSession.durations {
                let item = pauseMenu.addItem(
                    withTitle: L10n.format("pause.minutes", String(duration)),
                    action: #selector(menuPause(_:)),
                    keyEquivalent: ""
                )
                item.tag = duration
                item.target = self
            }
            let item = menu.addItem(withTitle: pauseMenu.title, action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
            item.submenu = pauseMenu
        }
        if let exception {
            command(
                exception.title,
                exception.remove ? "minus.circle" : "plus.circle",
                #selector(menuChangeException(_:)),
                ""
            ).representedObject = exception
        }
        _ = command(
            L10n.string("exclusions.manage"),
            SettingsTab.exclusions.symbol,
            #selector(menuOpenExclusions),
            ""
        )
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

    // MARK: - Menu Action Selectors

    @objc func menuOpenSwitching() { actions.onOpenSettingsTab(.spaces) }
    @objc func menuOpenShortcuts() { actions.onOpenSettingsTab(.shortcuts) }
    @objc func menuOpenDiagnostics() { actions.onOpenSettingsTab(.checks) }
    @objc func menuOpenExclusions() { actions.onOpenSettingsTab(.exclusions) }
    @objc func menuOpenAbout() { actions.onOpenSettingsTab(.about) }
    @objc func menuOpenSettingsWindow() { actions.onOpenSettingsTab(nil) }

    @objc func menuCopyDiagnostics() {
        guard runtimeStatus.isAccessibilityTrusted else { return }
        actions.onCopyDiagnostics()
    }

    @objc func menuRetry() { actions.onRetryService() }

    @objc func menuPause(_ item: NSMenuItem) {
        guard runtimeStatus.isAccessibilityTrusted else { return }
        actions.onPauseMinutes(item.tag)
    }

    @objc func menuChangeException(_ item: NSMenuItem) {
        guard runtimeStatus.isAccessibilityTrusted else { return }
        if let action = item.representedObject as? AppExclusions.MenuAction {
            actions.onApplyExclusionAction(action)
        }
    }

    @objc func resumeTemporaryPause() {
        guard runtimeStatus.isAccessibilityTrusted else { return }
        actions.onResumeTemporaryPause()
    }

    @objc func menuToggleEnabled() {
        guard runtimeStatus.isAccessibilityTrusted else { return }
        actions.onToggleEnabled()
    }

    @objc func menuQuit() { actions.onQuit() }
}
