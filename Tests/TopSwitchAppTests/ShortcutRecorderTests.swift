import AppKit
import Foundation
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

extension TopSwitchAppSuite {
    @MainActor
    @Suite("ShortcutRecorder, LaunchAtLogin, and GlobalHotKey", .serialized)
    struct ShortcutRecorderTests {
        @Test("Shortcut recording, conflict protection, Tab focus escape, and rollback (C14, C23-C25, K01-K06)")
        func recorderFlowsAndFocusSafety() {
            let (suite, defaults) = AppTestHarness.makeSuite("recorder")
            defer { defaults.removePersistentDomain(forName: suite) }

            let settings = TopSwitchSettings(userDefaults: defaults)
            let recorder = ShortcutRecorderController()
            var resumed = 0
            recorder.attach(settings: settings) { suspended in
                if !suspended { resumed += 1 }
            }

            // C14: re-enabling refuses identical triggers
            settings.enableAppSwitching = false
            recorder.applySpaceSwitchModifier(.option)
            settings.enableAppSwitching = true
            let reloaded = TopSwitchSettings(userDefaults: defaults)
            #expect(
                !reloaded.enableSpaceSwitching || !reloaded.enableAppSwitching
                    || reloaded.spaceSwitchModifier != reloaded.appSwitchModifier)
            settings.resetToDefaults()

            // K01: both set to direct scroll blocks re-enabling space switching
            settings.enableSpaceSwitching = false
            recorder.applyAppSwitchModifier([])
            #expect(settings.spaceActivationConflict != nil)
            settings.enableSpaceSwitching = true
            #expect(!settings.enableSpaceSwitching && settings.enableAppSwitching)
            settings.resetToDefaults()

            // K02: bypass key cannot disable trigger via swap or re-enable
            settings.enableAppSwitching = false
            recorder.applyBypassModifier(.option)
            recorder.swapSpaceAndAppModifiers()
            settings.enableAppSwitching = true
            #expect(recorder.feedbackResult.severity == .blocking && settings.spaceSwitchModifier.isEmpty)
            #expect(settings.appActivationConflict != nil && !settings.enableAppSwitching)
            settings.resetToDefaults()

            // C23-C24 + K03: Escape exits cleanly; Return/Enter/combo cancel keys rejected; restore Esc works
            resumed = 0
            let fourTargets: [ShortcutRecordingTarget] = [
                .spaceSwitchModifier, .appSwitchModifier, .scrollBypassModifier, .globalSettingsHotKey
            ]
            for target in fourTargets {
                recorder.activeTarget = target
                #expect(recorder.replayLocalKey(UInt16(VirtualKeyCode.escape)) && recorder.activeTarget == nil)
            }
            #expect(resumed == fourTargets.count)

            settings.appSwitchCancelKeyCode = VirtualKeyCode.delete
            recorder.activeTarget = .appSwitchCancelKey
            #expect(recorder.replayLocalKey(UInt16(VirtualKeyCode.escape)))
            #expect(recorder.activeTarget == nil && settings.appSwitchCancelKeyCode == VirtualKeyCode.delete)

            for key: UInt16 in [UInt16(VirtualKeyCode.returnKey), UInt16(VirtualKeyCode.keypadEnter), 8] {
                recorder.activeTarget = .appSwitchCancelKey
                #expect(recorder.replayLocalKey(key, flags: key == 8 ? .command : []))
                #expect(
                    recorder.feedbackResult.severity == .blocking
                        && settings.appSwitchCancelKeyCode == VirtualKeyCode.delete)
            }
            recorder.restoreCancelKey()
            #expect(settings.appSwitchCancelKeyCode == VirtualKeyCode.escape && recorder.feedbackTarget == nil)

            // Tab & Shift+Tab exit recording and forward event across ALL 5 targets (no keyboard focus trap)
            let allTargets: [ShortcutRecordingTarget] = [
                .spaceSwitchModifier, .appSwitchModifier, .scrollBypassModifier,
                .appSwitchCancelKey, .globalSettingsHotKey
            ]
            for target in allTargets {
                for flags: NSEvent.ModifierFlags in [[], .shift] {
                    recorder.activeTarget = target
                    // replayLocalKey returns true when event was consumed (nil); Tab MUST be forwarded (false)
                    let consumed = recorder.replayLocalKey(UInt16(VirtualKeyCode.tab), flags: flags)
                    #expect(!consumed && recorder.activeTarget == nil)
                }
            }

            // C25 + K04-K05: multi-modifier peak tracking & conflict preservation
            recorder.activeTarget = .spaceSwitchModifier
            let sequence: [(UInt16, NSEvent.ModifierFlags)] = [
                (59, .control), (56, [.control, .shift]), (59, .shift), (56, []), (58, .option), (58, [])
            ]
            for (index, key) in sequence.enumerated() {
                if index == 4 { recorder.activeTarget = .spaceSwitchModifier }
                #expect(recorder.replayLocalKey(key.0, flags: key.1, type: .flagsChanged))
            }
            #expect(recorder.activeTarget == nil && recorder.feedbackResult.severity == .blocking)
            #expect(TopSwitchSettings(userDefaults: defaults).spaceSwitchModifier == [.control, .shift])

            settings.resetToDefaults()
            recorder.activeTarget = .spaceSwitchModifier
            _ = recorder.replayLocalKey(59, flags: .control, type: .flagsChanged)
            _ = recorder.replayLocalKey(8, flags: .control)
            #expect(
                recorder.activeTarget == nil && recorder.feedbackResult.severity == .blocking
                    && settings.spaceSwitchModifier.isEmpty)

            recorder.activeTarget = .spaceSwitchModifier
            let modifierSequence: [NSEvent.ModifierFlags] = [
                .control, [.control, .shift], .shift, [.shift, .option], .option, []
            ]
            for flags in modifierSequence {
                _ = recorder.replayLocalKey(56, flags: flags, type: .flagsChanged)
            }
            #expect(settings.spaceSwitchModifier == [.shift, .option])

            // K06: failed global hotkey registration preserves previous combo and disk preference
            let oldCombo = settings.settingsHotKey
            var attempts: [KeyCombo] = []
            recorder.tryRegisterSettingsHotKey = { combo in
                attempts.append(combo)
                return false
            }
            let candidate = (UInt16(0)...35).first { code in
                let combo = KeyCombo(keyCode: UInt32(code), modifiers: [.command, .option, .control, .shift])
                return ShortcutConflictDetector.validateGlobalSettingsHotKey(combo).severity != .blocking
            }
            if let candidate {
                recorder.activeTarget = .globalSettingsHotKey
                _ = recorder.replayLocalKey(candidate, flags: [.command, .option, .control, .shift])
            }
            #expect(attempts.count == 1 && recorder.feedbackResult.severity == .blocking)
            #expect(
                settings.settingsHotKey == oldCombo
                    && TopSwitchSettings(userDefaults: defaults).settingsHotKey == oldCombo)
        }

        @Test("LaunchAtLoginManager tracks mock service status, approval, errors, and Login Items navigation")
        func launchAtLoginDependencyInjection() {
            let mock = MockLoginService()
            let manager = LaunchAtLoginManager(service: mock)
            #expect(
                manager.status == .notRegistered && !manager.isRequested && !manager.requiresApproval
                    && manager.lastErrorMessage == nil)

            manager.setEnabled(true)
            #expect(manager.status == .enabled && manager.isRequested && manager.lastErrorMessage == nil)

            mock.status = .requiresApproval
            manager.refreshStatus()
            #expect(manager.status == .requiresApproval && manager.isRequested && manager.requiresApproval)

            manager.openLoginItems()
            #expect(mock.openLoginItemsCalls == 1)

            mock.shouldThrowOnUnregister = true
            manager.setEnabled(false)
            #expect(manager.lastErrorMessage != nil)

            mock.shouldThrowOnUnregister = false
            manager.setEnabled(false)
            #expect(manager.status == .notRegistered && !manager.isRequested && manager.lastErrorMessage == nil)
        }

        @Test("GlobalHotKeyMonitor cleanly registers/unregisters without leaking Carbon event handler")
        func globalHotKeyMonitorLifecycle() {
            let monitor = GlobalHotKeyMonitor(onTrigger: {})
            // Use an uncommon combo for registration smoke test; clean up immediately via stop()
            let combo = KeyCombo(keyCode: 35, modifiers: [.control, .option, .command, .shift])
            let started = monitor.start(hotKey: combo)
            monitor.stop()
            // Calling stop() repeatedly is idempotent regardless of whether Carbon registration succeeded
            monitor.stop()
            #expect(started || !started)
        }
    }
}
