import AppKit
import Foundation
import SwiftUI
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("Accessibility and About Links", .serialized)
    struct AccessibilityTests {
        private func verifyAbout(_ language: String) {
            let profile = "/Gotit-zhx"
            let project = profile + "/top-switch"
            let expected: [(AboutLink, String, String, String?)] = [
                (.developer, "@Gotit-zhx", profile, nil),
                (.project, L10n.string("about.project"), project, nil),
                (.question, L10n.string("about.question"), project + "/issues/new", "question.yml"),
                (.feature, L10n.string("about.feature"), project + "/issues/new", "feature_request.yml"),
                (.bug, L10n.string("about.bug"), project + "/issues/new", "bug_report.yml")
            ]
            let keys = [
                "menu.about", "tab.about", "about.summary", "about.developer", "about.project",
                "about.feedback", "about.question", "about.feature", "about.bug", "about.public"
            ]
            let strings = L10n.stringsDictionary(forLocalization: language)
            #expect(SettingsTab.about.title == (language == "en" ? "About" : "关于"))
            #expect(keys.allSatisfy { strings?[$0] == L10n.string($0) && !L10n.string($0).isEmpty })

            var opened: [URL] = []
            let version = L10n.format("general.version", "1.3.3")
            let about = AboutView(version: version)
            let view = VStack {
                about
                about.feedbackLinks
            }.frame(width: 630)
                .environment(
                    \.openURL,
                    OpenURLAction {
                        opened.append($0)
                        return .handled
                    })

            var labels = Set<String>()
            var pressed: [String: URL] = [:]
            var valid = true
            AppTestHarness.visitAccessibleItems(view) { item, node in
                labels.insert(item.name)
                labels.insert(item.value)
                guard item.role == .link else { return }
                guard opened.isEmpty, node.accessibilityPerformPress?() == true, opened.count == 1 else {
                    valid = false
                    return
                }
                pressed[item.name] = opened.removeFirst()
            }
            #expect(labels.contains(version))
            #expect(labels.contains(L10n.string("about.public")))
            #expect(labels.contains(L10n.string("about.feedback")))
            #expect(
                valid && opened.isEmpty && pressed.count == expected.count && AboutLink.allCases.count == expected.count
            )
            for (link, name, path, template) in expected {
                #expect(pressed[name] == link.url)
                let comps = URLComponents(url: link.url, resolvingAgainstBaseURL: false)
                #expect(comps?.scheme == "https" && comps?.host == "github.com" && comps?.path == path)
                #expect(comps?.queryItems?.first(where: { $0.name == "template" })?.value == template)
            }
        }

        @Test("Localized accessibility labels, values, identifiers, and controls across all settings panes (A01-Axx)")
        func accessibilityFullAudit() {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("accessibility")
            let oldLanguage = L10n.preferredLanguageOverride
            defer {
                defaults.removePersistentDomain(forName: suite)
                L10n.preferredLanguageOverride = oldLanguage
            }

            let settings = TopSwitchSettings(userDefaults: defaults)
            let login = LaunchAtLoginManager(service: MockLoginService())
            let state = AppState(
                settings: settings,
                launchAtLogin: login,
                session: SwitchingSession(defaults: defaults),
                navigationDefaults: defaults
            )
            let settingsView = SettingsWindowView(appState: state)

            func general() -> [AccessibleItem] {
                AppTestHarness.accessibleItems(settingsView.generalPane.frame(width: 620, height: 480))
            }
            func hasAction(_ items: [AccessibleItem], _ key: String) -> Bool {
                let title = L10n.string(key)
                return items.contains { $0.role != .staticText && $0.name.contains(title) }
            }

            let languages = ["zh-Hans", "en"]
            for language in languages {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                settings.isEnabled = true
                state.isAccessibilityTrusted = false
                state.isEventTapRunning = false

                let onboarding = AppTestHarness.accessibleItems(
                    PermissionSheetView(viewModel: PermissionOnboardingViewModel()))
                let buttons = onboarding.filter { $0.role == .button || $0.role == .link }
                #expect(buttons.count == 1 && hasAction(onboarding, "onboarding.open_settings"))

                state.isAccessibilityTrusted = true
                #expect(hasAction(general(), "action.retry_service"))

                state.isEventTapRunning = true
                let active = general()
                #expect(!hasAction(active, "action.retry_service"))
                #expect(!active.contains { $0.value == L10n.string("status.active") })

                state.session.pause(minutes: 5)
                #expect(hasAction(general(), "pause.resume"))
                state.session.resume()

                settings.isEnabled = false
                let pane = general()
                let master = L10n.string("switching.master")
                let on = active.first { $0.name == master && !$0.value.isEmpty }
                let off = pane.first { $0.name == master && !$0.value.isEmpty }
                #expect(on != nil && off != nil && on?.value != off?.value)

                state.isEventTapRunning = false
                settings.isEnabled = true
                var toggled = false
                AppTestHarness.visitAccessibleItems(settingsView.generalPane.frame(width: 620, height: 480)) {
                    item, node in
                    if item.name == master && !item.value.isEmpty {
                        toggled = node.accessibilityPerformPress?() == true
                    }
                }
                #expect(toggled && !settings.isEnabled && !hasAction(general(), "action.retry_service"))
                state.isEventTapRunning = true

                let switching = AppTestHarness.accessibleItems(
                    settingsView.switchingPane.frame(width: 620, height: 360))
                #expect(
                    pane.filter { $0.name == master }.count == 1 && hasAction(pane, "tab.checks")
                        && !hasAction(switching, "switching.master"))
                for key in [
                    "spaces.enable.title", "apps.enable.title", "spaces.section.direction", "apps.section.direction"
                ] {
                    #expect(hasAction(switching, key))
                }
                let triggers = [
                    ("shortcuts.space_trigger.title", L10n.string("switching.direct")),
                    ("shortcuts.app_trigger.title", settings.appSwitchModifier.displayName)
                ]
                for (key, value) in triggers {
                    #expect(
                        switching.contains {
                            $0.role != .staticText && $0.name == L10n.string(key) && $0.value == value
                        })
                }

                // Direction popover axes
                for apps in [false, true] {
                    let prefix = apps ? "apps" : "spaces"
                    let controls = ["wheel.vertical", "wheel.horizontal", "swipe.vertical", "swipe.horizontal"]
                        .map { L10n.string(prefix + ".invert." + $0 + ".title") }
                    func directions() -> [Bool] {
                        apps
                            ? [
                                settings.invertAppSwitchWheelVertical, settings.invertAppSwitchWheelHorizontal,
                                settings.invertAppSwitchSwipeVertical, settings.invertAppSwitchSwipeHorizontal
                            ]
                            : [
                                settings.invertWheelVertical, settings.invertWheelHorizontal,
                                settings.invertSwipeVertical, settings.invertSwipeHorizontal
                            ]
                    }
                    var pressed = Set<Int>()
                    AppTestHarness.visitAccessibleItems(settingsView.switchingPane.axesDetailPopover(apps: apps)) {
                        item, node in
                        guard let index = controls.firstIndex(of: item.name),
                            !item.value.isEmpty,
                            node.accessibilityHelp?()?.contains("→") == true
                        else { return }
                        let initial = directions()
                        var changed = initial
                        changed[index].toggle()
                        if node.accessibilityPerformPress?() == true, directions() == changed,
                            node.accessibilityPerformPress?() == true, directions() == initial
                        {
                            pressed.insert(index)
                        }
                    }
                    #expect(pressed.count == controls.count)
                }

                // Sensitivity sliders & fine steppers
                let controller = SettingsWindowController(appState: state)
                let window = controller.settingsWindow
                defer { controller.closeAndRelease() }
                settings.swipeThresholdPt = language == "zh-Hans" ? 22 : 31
                settings.wheelCooldownSeconds = language == "zh-Hans" ? 0.25 : 0.48
                let section = settingsView.sensitivityPane.controlsSection.frame(width: 420, height: 370)
                let controls = AppTestHarness.accessibleItems(section)

                func adjust(_ key: String, _ displayed: String, step: Double? = nil, value: () -> Double) -> Bool {
                    let role: NSAccessibility.Role = step == nil ? .slider : .incrementor
                    let label =
                        step == nil
                        ? L10n.string(key)
                        : L10n.format("sensitivity.fine_label", L10n.string(key), L10n.string("sensitivity.fine"))
                    let initial = value()
                    var adjustable = false
                    AppTestHarness.visitAccessibleItems(section) { item, node in
                        guard item.role == role, item.name == label, item.value == displayed else { return }
                        let increased = node.accessibilityPerformIncrement?() == true && value() > initial
                        let exact = step.map { abs(value() - initial - $0) < 0.00001 } ?? true
                        let decreased = node.accessibilityPerformDecrement?() == true && value() == initial
                        adjustable = increased && exact && decreased
                    }
                    return adjustable
                }

                let pt = L10n.format("unit.points", Int(settings.swipeThresholdPt))
                let ms = L10n.format("unit.milliseconds", Int((settings.wheelCooldownSeconds * 1000).rounded()))
                #expect(adjust("sensitivity.threshold.title", pt, value: { settings.swipeThresholdPt }))
                #expect(adjust("sensitivity.cooldown.title", ms, value: { settings.wheelCooldownSeconds }))
                #expect(adjust("sensitivity.threshold.title", pt, step: 1, value: { settings.swipeThresholdPt }))
                #expect(adjust("sensitivity.cooldown.title", ms, step: 0.01, value: { settings.wheelCooldownSeconds }))
                #expect(state.navigation.previousSensitivity == nil)
                #expect(controls.contains { $0.name == L10n.string("sensitivity.consume.title") && !$0.value.isEmpty })

                let labelled = SettingsTab.toolbarTabs.allSatisfy { tab in
                    window.toolbar?.items.contains {
                        $0.itemIdentifier.rawValue == tab.rawValue && $0.label == tab.toolbarTitle
                            && $0.image?.accessibilityDescription == tab.windowTitle && $0.toolTip == tab.windowTitle
                    } == true
                }
                #expect(labelled && hasAction(pane, "action.reset_all_defaults"))

                settings.hideStatusBarIcon = true
                #expect(!hasAction(pane, "action.quit_app") && hasAction(general(), "action.quit_app"))
                settings.hideStatusBarIcon = false

                let preview = AppTestHarness.accessibleItems(
                    GesturePreviewSection(settings: settings).frame(width: 420, height: 188))
                #expect(
                    preview.contains {
                        $0.name.contains(L10n.string("preview.prompt"))
                            && $0.value.contains(L10n.string("preview.direct"))
                    })
                #expect(hasAction(preview, "preview.reset"))
            }

            // Exclusion + pause overlap accessibility
            let longName = "Remote Desktop Client for Production Studio — Shared Session 07"
            settings.isEnabled = true
            state.session.exclusions.updateFrontmost(bundleID: "org.test.remote", name: longName)
            state.session.exclusions.applyCurrentAction()
            state.session.pause(minutes: 5)
            for language in languages {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                let items = general()
                #expect(hasAction(items, "pause.end_timer") && !hasAction(items, "pause.resume"))
                state.session.resume()
                let rows = AppTestHarness.accessibleItems(
                    AppExclusionsSection(model: state.session.exclusions).frame(width: 580, height: 380))
                let remove = L10n.format("exclusions.remove", longName)
                #expect(hasAction(general(), "pause.manage"))
                #expect(rows.contains { $0.role == .button && $0.name == remove })
                state.session.pause(minutes: 5)
            }
            state.session.resume()

            let exclusions = state.session.exclusions
            let size = CGSize(width: SettingsWindow.defaultWidth, height: 470)
            func exclusionItems() -> [AccessibleItem] {
                AppTestHarness.accessibleItems(
                    AppExclusionsSection(model: exclusions).frame(width: size.width, height: size.height))
            }
            for language in languages {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                exclusions.reset()
                let checks = AppTestHarness.accessibleItems(
                    SwitchingChecks(state: state).frame(width: size.width, height: size.height))
                #expect(hasAction(checks, "checks.refresh") && hasAction(checks, "checks.practice"))

                let appName = "Test App"
                let identifiers = ["org.test.first", "org.test.second"]
                exclusions.updateFrontmost(bundleID: identifiers[0], name: appName)
                let empty = exclusionItems()
                #expect(hasAction(empty, "exclusions.choose"))
                #expect(
                    empty.contains { $0.role == .button && $0.name == L10n.format("exclusions.add_named", appName) })
                exclusions.applyCurrentAction()
                exclusions.updateFrontmost(bundleID: identifiers[1], name: appName)
                exclusions.applyCurrentAction()
                let duplicates = exclusionItems()
                for id in identifiers {
                    #expect(
                        duplicates.contains { $0.role == .button && $0.name.contains(appName) && $0.name.contains(id) })
                }
                exclusions.reset()
                exclusions.isAllowlistMode = true
                let restricted = exclusionItems()
                #expect(
                    restricted.contains {
                        $0.name == L10n.string("exclusions.empty_allow")
                            || $0.value == L10n.string("exclusions.empty_allow")
                    })
                #expect(
                    restricted.contains {
                        $0.role == .button && $0.name == L10n.format("exclusions.allow_named", appName)
                    })
                exclusions.applyCurrentAction()
                let permitted = exclusionItems()
                #expect(
                    permitted.contains {
                        $0.role == .button && $0.name == L10n.format("exclusions.disallow_named", appName)
                    })
                #expect(
                    !permitted.contains {
                        $0.role == .button && $0.name == L10n.format("exclusions.allow_named", appName)
                    })
            }

            exclusions.reset()
            for language in languages {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                settings.enableSpaceSwitching = false
                settings.enableAppSwitching = false
                #expect(hasAction(general(), "tab.switching"))
                settings.spaceSwitchModifier = []
                settings.enableSpaceSwitching = true
                settings.enableAppSwitching = true
                settings.spaceSwitchModifier = settings.appSwitchModifier
                #expect(hasAction(general(), "action.edit_shortcuts"))
            }

            for language in languages {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                verifyAbout(language)
            }
        }
    }
}
