import AppKit
import Foundation
import SwiftUI
import Testing
import os

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("Recovery and Lifecycle", .serialized)
    struct RecoveryAndLifecycleTests {
        @Test("Accessibility recovery backoff, system suspension stacking, and unauthorized onboarding lock (Z01-Z19)")
        func recoveryAndSuspensionFlow() {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("power")
            let trustedState = OSAllocatedUnfairLock(initialState: (trusted: false, checks: 0))
            var didQuit = false
            let mockTap = MockEventTapController()

            var ports = AppSystemPorts.live
            ports.makeEventTap = { _ in mockTap }
            ports.isAccessibilityTrusted = {
                trustedState.withLock { st in
                    st.checks += 1
                    return st.trusted
                }
            }
            ports.terminateApp = { didQuit = true }
            ports.presentWindow = { _, _ in }
            ports.screenRegions = { [] }
            ports.frontmostApplication = { nil }

            let settings = TopSwitchSettings(userDefaults: defaults)
            let session = SwitchingSession(defaults: defaults)
            let delegate = AppDelegate(settings: settings, session: session, ports: ports)
            defer {
                delegate.recoveryCoordinator.cancel()
                delegate.suspensionCoordinator.stopAll()
                delegate.permissionOnboarding?.closeAll()
                session.onChange = nil
                defaults.removePersistentDomain(forName: suite)
            }

            delegate.configureCallbacks()
            let handlers = delegate.makeSuspensionHandlers()

            // Z01-Z03
            delegate.pollAccessibilityStatus()
            let initial = delegate.recoveryCoordinator.recoveryTimer
            let pauses = mockTap.pauses
            delegate.scheduleRecovery()
            #expect(initial != nil && delegate.recoveryCoordinator.recoveryTimer === initial)
            #expect(delegate.recoveryCoordinator.retryReason == .permission)
            for _ in 0..<8 { delegate.recoveryCoordinator.recoveryTimer?.fire() }
            #expect(mockTap.pauses == pauses)
            #expect((delegate.recoveryCoordinator.recoveryTimer?.fireDate.timeIntervalSinceNow ?? 0) > 299)
            #expect(AccessibilityRecoveryCoordinator.RetryReason.guide.delay(after: 0) == 0.5)
            #expect(AccessibilityRecoveryCoordinator.RetryReason.guide.delay(after: 150) == 30)

            // Z04
            settings.isEnabled = false
            #expect(delegate.recoveryCoordinator.recoveryTimer == nil)
            settings.isEnabled = true
            let pending = delegate.recoveryCoordinator.recoveryTimer

            // Z13 + Z05: stacked suspensions cancel pending timer and suppress AX polling
            delegate.suspensionCoordinator.detectSuspensionAtLaunch(
                ["CGSSessionScreenIsLocked": true, kCGSessionOnConsoleKey as String: false],
                handlers: handlers
            )
            #expect(session.systemSuspended && !session.isLastSuspension(.locked))

            let checksBefore = trustedState.withLock { $0.checks }
            delegate.suspensionCoordinator.handleSuspension(.sleep, entering: true, handlers: handlers)
            delegate.suspensionCoordinator.handleSuspension(.inactiveUser, entering: true, handlers: handlers)
            delegate.suspensionCoordinator.handleSuspension(.display, entering: true, handlers: handlers)
            delegate.suspensionCoordinator.handleSuspension(.sleep, entering: false, handlers: handlers)
            delegate.suspensionCoordinator.handleSuspension(.inactiveUser, entering: false, handlers: handlers)
            delegate.suspensionCoordinator.handleSuspension(.display, entering: false, handlers: handlers)
            delegate.pollAccessibilityStatus()
            #expect(pending?.isValid == false && session.systemSuspended)
            #expect(trustedState.withLock { $0.checks } == checksBefore)
            #expect(delegate.recoveryCoordinator.recoveryTimer == nil)
            #expect(delegate.suspensionCoordinator.wakeRecoveryWorkItem == nil)

            // Z06-Z08 + Z17: exiting final suspension tries once, listener backoff & recovery
            trustedState.withLock { $0.trusted = true }
            mockTap.mayStart = false
            delegate.suspensionCoordinator.handleSuspension(.locked, entering: false, handlers: handlers)
            let work = delegate.suspensionCoordinator.wakeRecoveryWorkItem
            delegate.suspensionCoordinator.handleSuspension(.locked, entering: false, handlers: handlers)
            #expect(work != nil && delegate.suspensionCoordinator.wakeRecoveryWorkItem === work)
            #expect(mockTap.starts == 1 && delegate.recoveryCoordinator.retryReason == .listener)
            for _ in 0..<8 { delegate.recoveryCoordinator.recoveryTimer?.fire() }
            #expect(delegate.permissionResult(displayIssue: nil).action == .retry)
            #expect((delegate.recoveryCoordinator.recoveryTimer?.fireDate.timeIntervalSinceNow ?? 0) > 299)
            mockTap.mayStart = true
            delegate.recoveryCoordinator.recoveryTimer?.fire()
            #expect(delegate.recoveryCoordinator.recoveryTimer == nil && delegate.runtimeStatus.isEventTapRunning)

            // Z09-Z12
            delegate.suspensionCoordinator.handleSuspension(.locked, entering: true, handlers: handlers)
            #expect(work?.isCancelled == true && !delegate.runtimeStatus.isEventTapRunning)
            session.pause(minutes: 5)
            delegate.suspensionCoordinator.handleSuspension(.locked, entering: false, handlers: handlers)
            #expect(
                session.pauseUntil != nil && !delegate.runtimeStatus.isEventTapRunning
                    && delegate.recoveryCoordinator.recoveryTimer == nil)
            session.resume()
            trustedState.withLock { $0.trusted = false }
            delegate.pollAccessibilityStatus()
            #expect(
                !delegate.runtimeStatus.isEventTapRunning && delegate.recoveryCoordinator.retryReason == .permission)
            trustedState.withLock { $0.trusted = true }
            delegate.checkPermissionOnActivation()
            #expect(delegate.runtimeStatus.isEventTapRunning && delegate.recoveryCoordinator.recoveryTimer == nil)

            // Z18-Z19: unauthorized entry points stay on single welcome window; Escape closes & requests quit
            trustedState.withLock { $0.trusted = false }
            delegate.showSettingsWindow(tab: .sensitivity)
            let welcome = delegate.permissionOnboarding?.window
            _ = delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
            delegate.statusMenu.menuOpenAbout()
            delegate.statusMenu.menuOpenSettingsWindow()
            delegate.statusMenu.menuOpenExclusions()
            delegate.statusMenu.menuOpenDiagnostics()
            #expect(welcome != nil && delegate.permissionOnboarding?.window === welcome)
            #expect(delegate.settingsWindowController == nil && delegate.appState == nil)
            #expect(!delegate.runtimeStatus.isEventTapRunning && !delegate.runtimeStatus.isAccessibilityTrusted)

            if let welcome,
                let escape = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: welcome.windowNumber, context: nil,
                    characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                    isARepeat: false, keyCode: UInt16(VirtualKeyCode.escape)
                )
            {
                _ = welcome.performKeyEquivalent(with: escape)
            }
            #expect(
                didQuit && delegate.permissionOnboarding == nil && delegate.recoveryCoordinator.recoveryTimer == nil
                    && delegate.settingsWindowController == nil)
        }

        @Test("Onboarding guide placement, fresh install, revocation, and v1.1.4 upgrade migrations (L01-L28)")
        func lifecycleAndUpgradeScenarios() {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("lifecycle")
            let previousLanguage = L10n.preferredLanguageOverride
            defer {
                defaults.removePersistentDomain(forName: suite)
                L10n.preferredLanguageOverride = previousLanguage
            }

            var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
            func launch() -> AppState {
                guard let store = UserDefaults(suiteName: suite) else {
                    preconditionFailure("Unable to create isolated UserDefaults suite \(suite)")
                }
                let settings = TopSwitchSettings(userDefaults: store)
                settings.applyLanguagePreference()
                let state = AppState(
                    settings: settings,
                    launchAtLogin: LaunchAtLoginManager(service: MockLoginService()),
                    session: SwitchingSession(defaults: store, clock: { now }),
                    navigationDefaults: store
                )
                state.shortcutRecorder.attach(settings: settings, onSuspendGlobalHotKey: nil)
                return state
            }
            func canListen(_ state: AppState) -> Bool {
                state.session.shouldListen(
                    trusted: state.isAccessibilityTrusted, config: state.settings.configSnapshot())
            }
            func generalAction(_ state: AppState, _ key: String) -> Bool {
                let pane = SettingsWindowView(appState: state).generalPane
                return AppTestHarness.pressAccessibleButton(L10n.string(key), in: pane.frame(width: 580, height: 400))
            }

            // L23-L28: GuidePlacement beside System Settings
            let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
            let second = CGRect(x: -1280, y: 100, width: 1280, height: 800)
            let placements: [(CGRect, GuidePlacement.Side)] = [
                (CGRect(x: 200, y: 160, width: 800, height: 660), .below),
                (CGRect(x: 200, y: 30, width: 780, height: 820), .right),
                (CGRect(x: 450, y: 30, width: 780, height: 820), .left),
                (CGRect(x: 100, y: 30, width: 1200, height: 680), .above),
                (CGRect(x: -1020, y: 120, width: 740, height: 730), .right)
            ]
            for (rect, expectedSide) in placements {
                let result = GuidePlacement.beside(rect, screens: [primary, second])
                #expect(result?.side == expectedSide)
                #expect(result.map { !$0.frame.intersects(rect) } == true)
                #expect(result.map { (rect.minX < 0 ? second : primary).contains($0.frame) } == true)
            }
            #expect(GuidePlacement.beside(primary, screens: [primary, second]) == nil)

            // L01-L08
            var state = launch()
            #expect(!canListen(state) && SwitchingStatus(state) == .needsPermission)
            #expect(!state.session.isHeld && state.session.exclusions.applications.isEmpty)
            #expect(state.navigation.selectedTab == .spaces && state.settings.configSnapshot() == RecognizerConfig())

            let guide = PermissionOnboardingViewModel()
            var attempts = 0
            guide.onOpenSystemSettings = { attempts += 1 }
            let sheet = PermissionSheetView(viewModel: guide)
            #expect(!AppTestHarness.pressAccessibleButton(L10n.string("menu.settings"), in: sheet) && attempts == 0)
            guide.dropped = true
            #expect(!guide.isAuthorized && attempts == 0 && !canListen(state))

            state = launch()
            #expect(
                !canListen(state) && state.settings.configSnapshot() == RecognizerConfig()
                    && state.navigation.previousSensitivity == nil)
            #expect(
                AppTestHarness.pressAccessibleButton(
                    L10n.string("onboarding.open_settings"),
                    in: sheet.environment(\.controlActiveState, .key)
                ) && attempts == 1 && !canListen(state)
            )

            state.isAccessibilityTrusted = true
            var retries = 0
            state.onRetryService = { retries += 1 }
            #expect(canListen(state) && SwitchingStatus(state) == .stopped)
            #expect(
                generalAction(state, "action.retry_service") && retries == 1
                    && SwitchingStatus(state).menuBarIcon == .attention)

            state.isEventTapRunning = true
            var confirmations = 0
            guide.onConfirm = { confirmations += 1 }
            guide.result = .init(action: .finish, detail: L10n.string("onboarding.spaces"))
            #expect(
                confirmations == 0 && AppTestHarness.pressAccessibleButton(L10n.string("onboarding.finish"), in: sheet))
            #expect(confirmations == 1 && attempts == 1)
            #expect(
                SwitchingStatus(state) == .active && !generalAction(state, "action.retry_service")
                    && !generalAction(state, "pause.end_timer"))

            // L09-L14
            state.settings.appLanguage = "en"
            state.settings.applyLanguagePreference()
            state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
            state.session.exclusions.applyCurrentAction()
            state.session.pause(minutes: 5)
            let deadline = now.addingTimeInterval(300)
            var quit = 0
            state.onQuit = { quit += 1 }
            state.settings.hideStatusBarIcon = true
            #expect(generalAction(state, "action.quit_app") && quit == 1)
            #expect(state.session.excludedAppName == "Presenter" && state.session.pauseUntil == deadline)

            now.addTimeInterval(60)
            state = launch()
            #expect(state.settings.appLanguage == "en" && L10n.preferredLanguageOverride == "en")
            #expect(state.session.pauseUntil == deadline && state.session.exclusions.applications.count == 1)
            #expect(state.session.exclusions.currentApp == nil && SwitchingStatus(state) == .needsPermission)

            state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
            state.isAccessibilityTrusted = true
            #expect(SwitchingStatus(state) == .timedPause && generalAction(state, "pause.end_timer"))
            #expect(state.session.pauseUntil == nil && !canListen(state) && SwitchingStatus(state) == .excluded)

            state.session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")
            state.isEventTapRunning = true
            #expect(canListen(state) && SwitchingStatus(state) == .active)

            state.isAccessibilityTrusted = false
            #expect(
                !canListen(state) && SwitchingStatus(state) == .needsPermission
                    && SwitchingStatus(state).menuBarIcon == nil)

            state.settings.isEnabled = false
            state = launch()
            state.isAccessibilityTrusted = true
            #expect(SwitchingStatus(state) == .paused && !canListen(state) && state.session.pauseUntil == nil)

            // L15-L22: v1.1.4 legacy persistence & corrupted upgrade recovery
            let legacy: [String: Any] = [
                "topswitch.isEnabled": true, "topswitch.enableSpaceSwitching": true,
                "topswitch.optionScrollSwitchesApps": true, "topswitch.hideStatusBarIcon": true,
                "topswitch.showInDock": false, "topswitch.appLanguage": "zh-Hans",
                "topswitch.enableSettingsHotKey": false, "topswitch.settingsHotKeyKeyCode": 40,
                "topswitch.settingsHotKeyModifiersRaw": 5, "topswitch.spaceSwitchModifierRaw": 1,
                "topswitch.appSwitchModifierRaw": 2, "topswitch.scrollBypassModifierRaw": 4,
                "topswitch.appSwitchCancelKeyCode": 51, "topswitch.invertWheelVertical": true,
                "topswitch.invertSwipeHorizontal": true, "topswitch.invertAppSwitchWheelVertical": false,
                "topswitch.swipeThresholdPt": 31.0, "topswitch.wheelCooldownSeconds": 0.38,
                "topswitch.consumeScrollEvent": false
            ]
            defaults.setPersistentDomain(legacy, forName: suite)
            state = launch()
            let expected = RecognizerConfig(
                invertWheelVertical: true, invertSwipeHorizontal: true,
                invertAppSwitchSwipeHorizontal: true, wheelCooldownSeconds: 0.38,
                swipeThresholdPt: 31, consumeScrollEvent: false, spaceSwitchModifier: .control,
                appSwitchModifier: .option, scrollBypassModifier: .shift, appSwitchCancelKeyCode: 51
            )
            #expect(state.settings.configSnapshot() == expected)
            #expect(state.settings.settingsHotKey == KeyCombo(keyCode: 40, modifiers: [.control, .shift]))
            #expect(
                state.settings.hideStatusBarIcon && !state.settings.showInDock && !state.settings.enableSettingsHotKey)
            #expect(state.settings.appLanguage == "zh-Hans" && state.navigation.selectedTab == .spaces)

            state.navigation.selectedTab = .general
            state.settings.invertSwipeHorizontal = false
            state = launch()
            #expect(state.navigation.selectedTab == .general && !state.settings.invertSwipeHorizontal)
            #expect(state.settings.invertAppSwitchSwipeHorizontal && !state.settings.enableSettingsHotKey)

            var broken = legacy
            broken["topswitch.spaceSwitchModifierRaw"] = 2
            broken["topswitch.settingsHotKeyKeyCode"] = 0
            broken["topswitch.settingsHotKeyModifiersRaw"] = 0
            broken["topswitch.appSwitchCancelKeyCode"] = 12
            broken["topswitch.selectedSettingsPane"] = "retired"
            broken["topswitch.pauseUntil"] = now.addingTimeInterval(86_400)
            broken["topswitch.excludedApps"] = [
                "org.test.editor": "Editor", "com.topswitch.app": "Self", "invalid id": "Bad"
            ]
            defaults.setPersistentDomain(broken, forName: suite)
            state = launch()
            #expect(state.navigation.selectedTab == .spaces && defaults.object(forKey: "topswitch.pauseUntil") == nil)
            #expect(state.session.exclusions.applications.map(\.bundleID) == ["org.test.editor"])
            #expect(
                state.settings.settingsHotKey == nil && state.settings.appSwitchCancelKeyCode == VirtualKeyCode.escape)
            #expect(defaults.object(forKey: "topswitch.appSwitchCancelKeyCode") as? Int == 12)

            state.isAccessibilityTrusted = true
            state.isEventTapRunning = true
            state.navigation.selectedTab = .general
            #expect(SwitchingStatus(state) == .conflict && generalAction(state, "action.edit_shortcuts"))
            #expect(state.navigation.selectedTab == .shortcuts && state.settings.spaceSwitchModifier == .option)

            state.shortcutRecorder.applySpaceSwitchModifier(.control)
            state = launch()
            state.isAccessibilityTrusted = true
            state.isEventTapRunning = true
            #expect(SwitchingStatus(state) == .active && state.settings.spaceSwitchModifier == .control)
            #expect(state.settings.appSwitchModifier == .option && state.settings.swipeThresholdPt == 31)
            #expect(state.session.exclusions.applications.count == 1)

            defaults.removePersistentDomain(forName: suite)
            state = launch()
            #expect(state.settings.configSnapshot() == RecognizerConfig() && !state.settings.hideStatusBarIcon)
            #expect(state.settings.enableSettingsHotKey && state.settings.settingsHotKey == .defaultSettingsHotKey)
            #expect(
                state.settings.appLanguage == "system" && state.navigation.selectedTab == .spaces && !canListen(state))
        }
    }
}
