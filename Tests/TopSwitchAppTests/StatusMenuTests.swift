import AppKit
import Foundation
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("StatusMenuController", .serialized)
    struct StatusMenuTests {
        @Test("Main menu, standard/context/diagnostics menus, temporary pause, and allowlist rules (M01-M17)")
        func statusAndMainMenuBehavior() {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("menu")
            defer { defaults.removePersistentDomain(forName: suite) }

            let settings = TopSwitchSettings(userDefaults: defaults)
            let session = SwitchingSession(defaults: defaults)
            let runtimeStatus = RuntimeStatusStore()
            session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")

            var mockPorts = AppSystemPorts.live
            let mockTap = MockEventTapController()
            mockPorts.makeEventTap = { _ in mockTap }
            mockPorts.isAccessibilityTrusted = { false }
            mockPorts.terminateApp = {}
            mockPorts.presentWindow = { _, _ in }

            let delegate = AppDelegate(
                settings: settings,
                session: session,
                runtimeStatus: runtimeStatus,
                ports: mockPorts
            )
            let controller = delegate.statusMenu

            func makeMenu(_ mode: StatusMenuMode = .context) -> NSMenu {
                let menu = NSMenu()
                controller.populateStatusMenu(menu, mode: mode)
                return menu
            }

            func matches(
                _ item: NSMenuItem?,
                _ title: String,
                _ symbol: String,
                _ action: Selector?,
                _ key: String = ""
            ) -> Bool {
                guard let item,
                    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.tiffRepresentation
                else {
                    return false
                }
                return item.title == title
                    && item.image?.tiffRepresentation == image
                    && item.keyEquivalent == key
                    && (key.isEmpty || item.keyEquivalentModifierMask == .command)
                    && (action == nil ? item.submenu != nil : item.action == action && item.target === controller)
            }

            // M01: unauthorized main menu has only close + quit, and status menu stays empty
            controller.setupMainMenu()
            let restricted = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).map(\.keyEquivalent)
            #expect(restricted == ["w", "q"])
            #expect(makeMenu().items.isEmpty)

            // M02: stopped tap shows retry as first item
            runtimeStatus.isAccessibilityTrusted = true
            #expect(
                matches(
                    makeMenu().items.first, L10n.string("menu.retry"), "arrow.clockwise",
                    #selector(StatusMenuController.menuRetry)))
            let retry = makeMenu(.standard)
            #expect(retry.items.first?.action == #selector(StatusMenuController.menuRetry) && retry.items.count == 5)

            // M11-M13: standard menu has 3 commands, no duplication on repopulate, diagnostics only on Option
            runtimeStatus.isEventTapRunning = true
            let compact = makeMenu(.standard)
            let entries = compact.items
            #expect(entries.count == 4 && entries.allSatisfy { $0.view == nil && $0.submenu == nil })
            #expect(
                matches(
                    entries[0], L10n.string("menu.pause"), "pause.circle",
                    #selector(StatusMenuController.menuToggleEnabled)))
            #expect(entries[1].isSeparatorItem)
            #expect(
                matches(
                    entries[2], L10n.string("menu.settings"), "gearshape",
                    #selector(StatusMenuController.menuOpenSettingsWindow), ","))
            #expect(
                matches(
                    entries[3], L10n.string("action.quit_app"), "power", #selector(StatusMenuController.menuQuit), "q"))
            controller.populateStatusMenu(compact, mode: .standard)
            #expect(compact.items.count == 4)

            let diagnostics = makeMenu(.diagnostics).items
            #expect(diagnostics.contains { $0.action == #selector(StatusMenuController.menuCopyDiagnostics) })
            #expect(!entries.contains { $0.action == #selector(StatusMenuController.menuCopyDiagnostics) })

            func mode(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = []) -> StatusMenuMode {
                StatusMenuMode(
                    event: NSEvent.mouseEvent(
                        with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                        context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                    )
                )
            }
            #expect(mode(.leftMouseDown) == .standard)
            #expect(mode(.rightMouseDown) == .context)
            #expect(mode(.leftMouseDown, .control) == .context)
            #expect(mode(.leftMouseDown, .option) == .diagnostics)
            #expect(StatusMenuMode(event: nil) == .standard)

            // M03-M04: context menu order, symbols, shortcuts, and timed pause submenu
            let items = makeMenu().items
            #expect(items.count == 9)
            #expect(
                matches(
                    items[0], L10n.string("menu.pause"), "pause.circle",
                    #selector(StatusMenuController.menuToggleEnabled)))
            #expect(items[1].isSeparatorItem)
            #expect(matches(items[2], L10n.string("pause.title"), "timer", nil))
            #expect(
                matches(
                    items[3], L10n.format("exclusions.add_named", "Editor"), "plus.circle",
                    #selector(StatusMenuController.menuChangeException(_:))))
            #expect(
                matches(
                    items[4], L10n.string("exclusions.manage"), SettingsTab.exclusions.symbol,
                    #selector(StatusMenuController.menuOpenExclusions)))
            #expect(items[5].isSeparatorItem)
            #expect(
                matches(
                    items[6], L10n.string("menu.settings"), "gearshape",
                    #selector(StatusMenuController.menuOpenSettingsWindow), ","))
            #expect(
                matches(
                    items[7], L10n.string("menu.about"), SettingsTab.about.symbol,
                    #selector(StatusMenuController.menuOpenAbout)))
            #expect(
                matches(
                    items[8], L10n.string("action.quit_app"), "power", #selector(StatusMenuController.menuQuit), "q"))

            let durations = items.compactMap(\.submenu).first?.items ?? []
            #expect(durations.map(\.tag) == [5, 15, 30, 60])
            #expect(
                durations.allSatisfy {
                    $0.target === controller
                        && $0.action == #selector(StatusMenuController.menuPause(_:))
                        && $0.title == L10n.format("pause.minutes", String($0.tag))
                })

            // M05 & M14: timed pause exposes resume and hides retry
            if let first = durations.first { controller.menuPause(first) }
            runtimeStatus.isEventTapRunning = false
            let paused = makeMenu().items
            #expect(!paused.contains { $0.action == #selector(StatusMenuController.menuRetry) })
            #expect(
                paused.contains {
                    matches(
                        $0, L10n.string("pause.resume"), "timer", #selector(StatusMenuController.resumeTemporaryPause))
                })
            #expect(makeMenu(.standard).items.first?.action == #selector(StatusMenuController.resumeTemporaryPause))
            #expect(makeMenu(.standard).items.count == 4)
            controller.resumeTemporaryPause()

            // M06 & M15: excluding current app shows quick remove and hides retry
            if let add = items.first(where: { $0.action == #selector(StatusMenuController.menuChangeException(_:)) }) {
                controller.menuChangeException(add)
            }
            let excluded = makeMenu().items
            #expect(makeMenu(.standard).items.first?.action == #selector(StatusMenuController.menuChangeException(_:)))
            #expect(!excluded.contains { $0.action == #selector(StatusMenuController.menuRetry) })
            #expect(
                excluded.contains {
                    matches(
                        $0, L10n.format("exclusions.remove", "Editor"), "minus.circle",
                        #selector(StatusMenuController.menuChangeException(_:)))
                })
            if let remove = excluded.first(where: {
                $0.action == #selector(StatusMenuController.menuChangeException(_:))
            }) {
                controller.menuChangeException(remove)
            }

            // M07 & M16: manual pause exposes resume only
            controller.menuToggleEnabled()
            let off = makeMenu().items
            #expect(session.excludedAppName == nil)
            #expect(
                matches(
                    off.first, L10n.string("menu.resume"), "play.circle",
                    #selector(StatusMenuController.menuToggleEnabled)))
            #expect(!off.contains { $0.submenu != nil || $0.action == #selector(StatusMenuController.menuRetry) })
            #expect(makeMenu(.standard).items.count == 4)
            #expect(
                matches(
                    makeMenu(.standard).items.first, L10n.string("menu.resume"), "play.circle",
                    #selector(StatusMenuController.menuToggleEnabled)))

            // M08 & M17: authorized main menu file/window/about items
            controller.setupMainMenu()
            let file = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == L10n.string("menu.file") }
            let windowActions = NSApp.windowsMenu?.items.compactMap(\.action) ?? []
            #expect(
                file?.items.first?.action == #selector(NSWindow.performClose(_:))
                    && file?.items.first?.keyEquivalent == "w")
            #expect(windowActions.contains(#selector(NSWindow.performMiniaturize(_:))))
            #expect(windowActions.contains(#selector(NSWindow.performZoom(_:))))
            #expect(windowActions.contains(#selector(NSApplication.arrangeInFront(_:))))
            let about = NSApp.mainMenu?.items.first?.submenu?.items.first
            #expect(
                about?.title == L10n.string("menu.about")
                    && about?.action == #selector(StatusMenuController.menuOpenAbout) && about?.target === controller)

            // M09-M10: allowlist quick allow / disallow
            controller.menuToggleEnabled()
            session.exclusions.isAllowlistMode = true
            func applyRule(title: String, symbol: String) -> Bool {
                guard
                    let change = makeMenu().items.first(where: {
                        $0.action == #selector(StatusMenuController.menuChangeException(_:))
                    }),
                    matches(
                        change, L10n.format(title, "Editor"), symbol,
                        #selector(StatusMenuController.menuChangeException(_:)))
                else {
                    return false
                }
                controller.menuChangeException(change)
                return true
            }
            #expect(applyRule(title: "exclusions.allow_named", symbol: "plus.circle"))
            #expect(session.exclusions.applications.count == 1 && session.excludedAppName == nil)
            #expect(applyRule(title: "exclusions.disallow_named", symbol: "minus.circle"))
            #expect(session.exclusions.applications.isEmpty && session.excludedAppName == "Editor")
        }
    }
}
