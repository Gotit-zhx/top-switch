import AppKit
import Foundation
import SwiftUI
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("SwitchingSession and Status", .serialized)
    struct SwitchingSessionTests {
        @Test("Timed pause, exclusions, suspension truth table, and live timer expiration (R01-R31)")
        func sessionStateMachineAndTruthTable() {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("session")
            defer { defaults.removePersistentDomain(forName: suite) }

            var time = Date(timeIntervalSinceReferenceDate: 800_000_000)
            let clock = { time }
            let session = SwitchingSession(defaults: defaults, clock: clock)
            let settings = TopSwitchSettings(userDefaults: defaults)
            let state = AppState(
                settings: settings,
                launchAtLogin: LaunchAtLoginManager(service: MockLoginService()),
                session: session
            )
            state.isAccessibilityTrusted = true
            var changes: [Bool] = []
            func active() -> Bool { session.shouldListen(trusted: true, config: settings.configSnapshot()) }
            session.onChange = { changes.append(active()) }
            defer { session.onChange = nil }

            // R01-R08
            #expect(active() && !session.shouldListen(trusted: false, config: settings.configSnapshot()))
            session.pause(minutes: 0)
            session.pause(minutes: Int.max)
            #expect(active() && changes.isEmpty)

            session.pause(minutes: 5)
            let firstLimit = time.addingTimeInterval(300)
            #expect(
                session.pauseUntil == firstLimit && settings.isEnabled && !active()
                    && SwitchingStatus(state) == .timedPause)
            let restored = SwitchingSession(defaults: defaults, clock: clock)
            #expect(restored.pauseUntil == firstLimit && restored.isHeld)

            time.addTimeInterval(299.99)
            session.recheckDeadline()
            #expect(!active() && changes == [false])

            time = firstLimit
            session.recheckDeadline()
            #expect(active() && changes == [false, true] && !SwitchingSession(defaults: defaults, clock: clock).isHeld)

            session.pause(minutes: 30)
            session.pause(minutes: 60)
            time.addTimeInterval(1801)
            session.recheckDeadline()
            #expect(!active())

            session.resume()
            session.resume()
            #expect(
                active() && changes.suffix(2) == [false, true]
                    && !SwitchingSession(defaults: defaults, clock: clock).isHeld)

            // R09-R23
            let app = session.exclusions
            app.updateFrontmost(bundleID: "qa.remote", name: "Remote Desktop")
            app.applyCurrentAction()
            #expect(!active() && SwitchingStatus(state) == .excluded)

            session.pause(minutes: 15)
            time.addTimeInterval(901)
            session.recheckDeadline()
            #expect(!active() && SwitchingStatus(state) == .excluded)

            session.pause(minutes: 5)
            app.updateFrontmost(bundleID: "qa.writer", name: "Writer")
            #expect(!active() && session.excludedAppName == nil)

            session.setSuspended(.inactiveUser, true)
            session.setSuspended(.sleep, true)
            time.addTimeInterval(320)
            session.recheckDeadline()
            session.setSuspended(.sleep, false)
            #expect(!active() && session.pauseUntil == nil)
            session.setSuspended(.inactiveUser, false)
            #expect(active())

            settings.isEnabled = false
            app.updateFrontmost(bundleID: "qa.remote", name: "Remote Desktop")
            app.applyCurrentAction()
            #expect(!active() && SwitchingStatus(state) == .paused)

            settings.isEnabled = true
            settings.enableSpaceSwitching = false
            settings.enableAppSwitching = false
            #expect(!active() && SwitchingStatus(state) == .noActions)

            settings.enableSpaceSwitching = true
            state.isEventTapRunning = true
            let left = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: true)
            let right = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: .maskControl, isEnabled: true)
            func display(_ ids: [Int64], leftBinding: SpaceHotKeyBinding? = nil) -> DisplayCheck {
                DisplayCheck(
                    id: 1, name: "Screen",
                    spaces: SpaceDiagnostics(
                        currentSpaceID: ids.first, spaceIDs: ids, left: leftBinding ?? left, right: right)
                )
            }
            state.displays = [display([2])]
            #expect(active() && SwitchingStatus(state) == .singleSpace)
            state.displays = [display([2, 3])]
            #expect(SwitchingStatus(state) == .spacesOnly)
            state.displays = [display([])]
            #expect(SwitchingStatus(state) == .spaceIssue)

            let off = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: false)
            state.displays = [display([2, 3], leftBinding: off)]
            #expect(
                state.displays.first?.issue == .shortcut && state.displays.first?.spaces.availability(.right) == .ready)

            settings.enableAppSwitching = true
            settings.enableSpaceSwitching = false
            #expect(SwitchingStatus(state) == .appsOnly)

            session.pause(minutes: 60)
            time.addTimeInterval(-3600)
            session.recheckDeadline()
            #expect(active())

            let settingsBefore = settings.configSnapshot()
            state.navigation.selectedTab = .checks
            let checks = SwitchingChecks(state: state).frame(width: 580, height: 360)
            #expect(AppTestHarness.pressAccessibleButton(L10n.string("checks.practice"), in: checks))
            #expect(state.navigation.selectedTab == .sensitivity && settingsBefore == settings.configSnapshot())

            session.pause(minutes: 15)
            time.addTimeInterval(1000)
            #expect(!SwitchingSession(defaults: defaults, clock: clock).isHeld)
            session.recheckDeadline()

            // R24: 256-state truth table across all 8 boolean conditions
            app.updateFrontmost(bundleID: "qa.remote", name: "Remote Desktop")
            app.applyCurrentAction()
            for mask in 0..<256 {
                func bit(_ index: Int) -> Bool { (mask & (1 << index)) != 0 }
                let config = RecognizerConfig(
                    isEnabled: bit(0),
                    enableSpaceSwitching: bit(1),
                    enableAppSwitching: bit(2)
                )
                app.updateFrontmost(
                    bundleID: bit(4) ? "qa.remote" : "qa.writer", name: bit(4) ? "Remote Desktop" : "Writer")
                if bit(5) { session.pause(minutes: 5) } else { session.resume() }
                session.setSuspended(.sleep, bit(6))
                session.setSuspended(.inactiveUser, bit(7))
                let expected = bit(3) && bit(0) && (bit(1) || bit(2)) && mask < 16
                #expect(session.shouldListen(trusted: bit(3), config: config) == expected)
            }

            // R25-R30
            session.setSuspended(.sleep, false)
            session.setSuspended(.inactiveUser, false)
            #expect(state.pauseLabels?.action == L10n.string("pause.end_timer"))
            app.applyCurrentAction()
            #expect(state.pauseLabels?.action == L10n.string("pause.resume"))
            state.isAccessibilityTrusted = false
            #expect(state.pauseLabels?.action == L10n.string("pause.end_timer"))
            session.resume()
            settings.enableSpaceSwitching = true
            state.isAccessibilityTrusted = true
            let pending = AppState(
                settings: settings,
                launchAtLogin: LaunchAtLoginManager(service: MockLoginService()),
                session: session
            )
            pending.isAccessibilityTrusted = true
            pending.isEventTapRunning = true
            pending.refreshDisplays()
            #expect(SwitchingStatus(pending) == .checking)
            pending.finishDisplayCheck([])
            #expect(SwitchingStatus(pending) == .spaceIssue)
            pending.finishDisplayCheck([display([1, 2])])
            #expect(SwitchingStatus(pending) == .active)

            // R31: real RunLoop timer expires persisted soon-due pause exactly once
            let now = Date()
            let saved = SwitchingSession(defaults: defaults, clock: { now.addingTimeInterval(-299.8) })
            saved.pause(minutes: 5)
            let restarted = SwitchingSession(defaults: defaults)
            let initiallyHeld = restarted.isHeld
            var fired = 0
            restarted.onChange = { fired += 1 }
            let limit = Date().addingTimeInterval(2)
            while restarted.isHeld && Date() < limit {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            #expect(initiallyHeld && fired == 1 && !restarted.isHeld && !SwitchingSession(defaults: defaults).isHeld)
        }

        @Test("SwitchingStatus priority and legacy trigger conflict diagnostics (S01-S11)")
        func switchingStatusPriority() {
            let (suite, defaults) = AppTestHarness.makeSuite("status")
            defer { defaults.removePersistentDomain(forName: suite) }

            let settings = TopSwitchSettings(userDefaults: defaults)
            let state = AppState(
                settings: settings,
                launchAtLogin: LaunchAtLoginManager(service: MockLoginService()),
                session: SwitchingSession(defaults: defaults)
            )
            state.isEventTapRunning = true
            #expect(SwitchingStatus(state) == .needsPermission)
            state.isAccessibilityTrusted = true
            #expect(SwitchingStatus(state) == .active)
            settings.enableSpaceSwitching = false
            #expect(SwitchingStatus(state) == .appsOnly)
            settings.enableAppSwitching = false
            #expect(SwitchingStatus(state) == .noActions && settings.isEnabled)
            settings.enableSpaceSwitching = true
            #expect(SwitchingStatus(state) == .spacesOnly)
            state.isEventTapRunning = false
            #expect(SwitchingStatus(state) == .stopped)
            settings.isEnabled = false
            #expect(SwitchingStatus(state) == .paused)

            var retries = 0
            state.onRetryService = { retries += 1 }
            settings.isEnabled = true
            state.retryService()
            #expect(retries == 1 && SwitchingStatus(state) == .stopped)

            state.isEventTapRunning = true
            settings.enableAppSwitching = true
            settings.spaceSwitchModifier = .option
            let conflict = SwitchingStatus.blockedTriggers(in: settings)
            #expect(SwitchingStatus(state) == .conflict && conflict.spaces && !conflict.apps)
            settings.spaceSwitchModifier = []
            settings.scrollBypassModifier = .option
            let bypass = SwitchingStatus.blockedTriggers(in: settings)
            #expect(SwitchingStatus(state) == .conflict && !bypass.spaces && bypass.apps)
            state.isEventTapRunning = false
            #expect(SwitchingStatus(state) == .stopped)
        }
    }
}
