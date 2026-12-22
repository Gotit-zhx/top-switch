import Combine
import CoreGraphics
import Foundation
import Testing

@testable import TopSwitchCore

@MainActor
@Suite("Settings and Shortcuts")
struct SettingsAndShortcutsTests {
    private func makeSuite() -> (String, UserDefaults) {
        let name = "com.topswitch.tests.settings.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            preconditionFailure("Unable to create isolated UserDefaults suite \(name)")
        }
        defaults.removePersistentDomain(forName: name)
        return (name, defaults)
    }

    @Test("Defaults, read-only init, persistence, clamping, and reset (C01-C11, C22, K07-K10)")
    func settingsPersistenceMigrationAndClamping() {
        let (suite, defaults) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        func read() -> TopSwitchSettings { TopSwitchSettings(userDefaults: defaults) }
        func fresh() -> TopSwitchSettings {
            defaults.removePersistentDomain(forName: suite)
            return read()
        }
        func isInitial(_ s: TopSwitchSettings) -> Bool {
            s.configSnapshot() == RecognizerConfig()
                && s.spaceSwitchModifier.isEmpty
                && s.appSwitchModifier == .option
                && s.appSwitchCancelKeyCode == VirtualKeyCode.escape
                && s.swipeThresholdPt == 22
                && s.wheelCooldownSeconds == 0.25
                && s.consumeScrollEvent
                && s.isEnabled
                && s.enableSpaceSwitching
                && s.enableAppSwitching
                && !s.hideStatusBarIcon
                && !s.showInDock
                && s.appLanguage == "system"
                && s.enableSettingsHotKey
                && s.settingsHotKey?.displayString == "⌃⌥⌘,"
        }

        // C01 + read-only init: init does not write to UserDefaults
        var settings = fresh()
        #expect(isInitial(settings))
        #expect((defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)

        // C02-C03: independent space vs app direction axes
        typealias Axis = ReferenceWritableKeyPath<TopSwitchSettings, Bool>
        let axes: [(Axis, Axis)] = [
            (\.invertWheelVertical, \.invertAppSwitchWheelVertical),
            (\.invertWheelHorizontal, \.invertAppSwitchWheelHorizontal),
            (\.invertSwipeVertical, \.invertAppSwitchSwipeVertical),
            (\.invertSwipeHorizontal, \.invertAppSwitchSwipeHorizontal)
        ]
        for (changed, untouched) in axes + axes.map({ ($1, $0) }) {
            let current = fresh()
            current[keyPath: changed] = true
            let reloaded = read()
            #expect(!current[keyPath: untouched])
            #expect(!reloaded[keyPath: untouched])
            #expect(reloaded[keyPath: changed])
            #expect(reloaded.configSnapshot() == current.configSnapshot())
        }

        // C04-C05: legacy combined direction migration + locking app direction on first desktop edit
        defaults.setPersistentDomain(
            [
                "topswitch.invertWheelDirection": true,
                "topswitch.invertSwipeDirection": true,
                "topswitch.invertWheelHorizontal": false,
                "topswitch.invertAppSwitchSwipeVertical": false
            ], forName: suite)
        settings = read()
        #expect(axes.map { settings[keyPath: $0.0] } == [true, false, true, true])
        #expect(axes.map { settings[keyPath: $0.1] } == [true, false, false, true])
        // Read-only init must not have written new keys before user edits
        #expect(defaults.object(forKey: "topswitch.invertAppSwitchWheelVertical") == nil)
        settings.invertWheelVertical = false
        #expect(settings.invertAppSwitchWheelVertical)
        #expect(read().invertAppSwitchWheelVertical)

        // C06-C07: shortcut-only reset preserves preferences; full reset clears legacy keys
        defaults.setPersistentDomain(
            [
                "topswitch.invertSwipeDirection": true,
                "unrelated.externalKey": "keep-me"
            ], forName: suite)
        settings = read()
        settings.isEnabled = false
        settings.hideStatusBarIcon = true
        settings.showInDock = true
        settings.appLanguage = "en"
        settings.swipeThresholdPt = 37
        settings.invertAppSwitchSwipeVertical = false
        settings.swapSpaceAndAppModifiers()
        settings.scrollBypassModifier = .shift
        settings.settingsHotKey = nil
        settings.enableSettingsHotKey = false
        settings.appSwitchCancelKeyCode = nil
        settings.resetShortcutsToDefaults()
        settings = read()
        #expect(settings.spaceSwitchModifier.isEmpty)
        #expect(settings.appSwitchModifier == .option)
        #expect(settings.scrollBypassModifier.isEmpty)
        #expect(settings.settingsHotKey == .defaultSettingsHotKey)
        #expect(settings.enableSettingsHotKey)
        #expect(settings.appSwitchCancelKeyCode == VirtualKeyCode.escape)
        #expect(!settings.isEnabled)
        #expect(settings.hideStatusBarIcon)
        #expect(settings.showInDock)
        #expect(settings.appLanguage == "en")
        #expect(settings.swipeThresholdPt == 37)
        #expect(settings.invertSwipeVertical)
        #expect(!settings.invertAppSwitchSwipeVertical)

        settings.resetToDefaults()
        #expect(isInitial(read()))
        #expect(defaults.string(forKey: "unrelated.externalKey") == "keep-me")

        // C08-C09 + K07: swap publishes atomic snapshot without transient equal triggers
        settings = fresh()
        settings.scrollBypassModifier = .shift
        settings.appSwitchCancelKeyCode = VirtualKeyCode.delete
        let original = settings.configSnapshot()
        var snapshots: [RecognizerConfig] = []
        let token = settings.$appSwitchModifier.dropFirst().sink { _ in snapshots.append(settings.configSnapshot()) }
        settings.swapSpaceAndAppModifiers()
        token.cancel()
        #expect(!snapshots.isEmpty)
        #expect(snapshots.allSatisfy { $0.spaceSwitchModifier != $0.appSwitchModifier })
        #expect(read().spaceSwitchModifier == .option)
        #expect(read().appSwitchModifier.isEmpty)
        settings.swapSpaceAndAppModifiers()
        #expect(read().configSnapshot() == original)

        settings.appSwitchCancelKeyCode = nil
        settings.settingsHotKey = nil
        settings.enableSettingsHotKey = false
        settings = read()
        #expect(settings.appSwitchCancelKeyCode == nil)
        #expect(settings.settingsHotKey == nil)
        #expect(!settings.enableSettingsHotKey)

        // C10-C11 + K08: endpoints, clamping, and non-finite recovery
        settings = fresh()
        for (threshold, cooldown) in [(8.0, 0.1), (60.0, 0.6)] {
            settings.swipeThresholdPt = threshold
            settings.wheelCooldownSeconds = cooldown
            let snapshot = settings.configSnapshot()
            #expect(snapshot == read().configSnapshot())
            #expect(snapshot.swipeThresholdPt == threshold)
            #expect(snapshot.wheelCooldownSeconds == cooldown)
        }
        defaults.set(200.0, forKey: "topswitch.swipeThresholdPt")
        defaults.set(-1.0, forKey: "topswitch.wheelCooldownSeconds")
        settings = read()
        #expect(settings.swipeThresholdPt == 60)
        #expect(settings.wheelCooldownSeconds == 0.1)

        defaults.set(Double.nan, forKey: "topswitch.swipeThresholdPt")
        defaults.set(Double.nan, forKey: "topswitch.wheelCooldownSeconds")
        settings = read()
        #expect((8...60).contains(settings.swipeThresholdPt))
        #expect((0.1...0.6).contains(settings.wheelCooldownSeconds))

        settings.wheelCooldownSeconds = 0.43
        settings.swipeThresholdPt = 48
        settings.wheelCooldownSeconds = .infinity
        settings.swipeThresholdPt = .nan
        #expect(settings.wheelCooldownSeconds == 0.25)
        #expect(settings.swipeThresholdPt == 22)
        #expect(settings.configSnapshot() == read().configSnapshot())

        // K09-K10: out-of-range & invalid persisted keycodes fall back without clobbering disk
        defaults.set(Int.max, forKey: "topswitch.settingsHotKeyKeyCode")
        defaults.set(Int.max, forKey: "topswitch.appSwitchCancelKeyCode")
        let corrupted = read()
        #expect(corrupted.settingsHotKey == nil)
        #expect(corrupted.appSwitchCancelKeyCode == VirtualKeyCode.escape)

        defaults.set(0, forKey: "topswitch.settingsHotKeyKeyCode")
        defaults.removeObject(forKey: "topswitch.settingsHotKeyModifiersRaw")
        #expect(read().settingsHotKey == nil)

        defaults.set(Int(VirtualKeyCode.ansiQ), forKey: "topswitch.settingsHotKeyKeyCode")
        defaults.set(Int(ModifierKeyMask.command.rawValue), forKey: "topswitch.settingsHotKeyModifiersRaw")
        #expect(read().settingsHotKey == nil)
        #expect(defaults.integer(forKey: "topswitch.settingsHotKeyKeyCode") == Int(VirtualKeyCode.ansiQ))

        // C22: feature switches sync immediately and persist under backward-compatible keys
        settings = fresh()
        let switches: [(Axis, KeyPath<RecognizerConfig, Bool>)] = [
            (\.isEnabled, \.isEnabled),
            (\.enableSpaceSwitching, \.enableSpaceSwitching),
            (\.enableAppSwitching, \.enableAppSwitching),
            (\.consumeScrollEvent, \.consumeScrollEvent)
        ]
        for (settingPath, snapshotPath) in switches {
            for enabled in [false, true] {
                settings[keyPath: settingPath] = enabled
                #expect(settings.configSnapshot()[keyPath: snapshotPath] == enabled)
                #expect(read()[keyPath: settingPath] == enabled)
            }
        }
        // Verify persisted UserDefaults key compatibility for enableAppSwitching
        settings.enableAppSwitching = false
        #expect(defaults.object(forKey: "topswitch.optionScrollSwitchesApps") as? Bool == false)
    }

    @Test("Conflict detector validates 16 masks, 225 bypass pairs, cancel keys, and global hotkeys (C12-C13, C15-C17)")
    func shortcutConflictDetectorCoverage() {
        typealias Detector = ShortcutConflictDetector
        let previousOverride = L10n.overrideLanguageCodeForTesting
        L10n.overrideLanguageCodeForTesting = "zh-Hans"
        defer { L10n.overrideLanguageCodeForTesting = previousOverride }

        // C12: 16 modifier masks & dual-trigger conflict
        let modifiers = (UInt32(0)...15).map(ModifierKeyMask.init(rawValue:))
        for space in modifiers {
            let flags = space.cgEventFlags.union([.maskAlphaShift, .maskSecondaryFn])
            #expect(ModifierKeyMask.from(cgEventFlags: flags) == space)
            for app in modifiers {
                let s = Detector.validateSpaceSwitchModifier(
                    space, appSwitchModifier: app, appSwitchEnabled: true, bypassModifier: [])
                let a = Detector.validateAppSwitchModifier(app, spaceSwitchModifier: space, bypassModifier: [])
                #expect((s.severity == .blocking) == (space == app))
                #expect((a.severity == .blocking) == (space == app))
            }
        }

        // C13: 225 trigger × bypass pairs match runtime recognizer behavior
        for trigger in modifiers where !trigger.isEmpty {
            for bypass in modifiers where !bypass.isEmpty {
                let held = bypass.isHeld(in: trigger.cgEventFlags)
                let sample = ScrollSample(
                    timestamp: 1, scrollingDeltaY: 4, isContinuous: false, bypassKeyHeld: held, isInMenuBar: true)
                let config = RecognizerConfig(
                    enableAppSwitching: false, spaceSwitchModifier: trigger, scrollBypassModifier: bypass)
                let blocked = ScrollGestureRecognizer().process(sample, config: config) == .passThrough
                let validations = [
                    Detector.validateSpaceSwitchModifier(
                        trigger, appSwitchModifier: [], appSwitchEnabled: true, bypassModifier: bypass),
                    Detector.validateAppSwitchModifier(trigger, spaceSwitchModifier: [], bypassModifier: bypass),
                    Detector.validateBypassModifier(
                        bypass, spaceSwitchModifier: trigger, appSwitchModifier: [], appSwitchEnabled: true),
                    Detector.validateBypassModifier(
                        bypass, spaceSwitchModifier: [], appSwitchModifier: trigger, appSwitchEnabled: true)
                ]
                #expect(validations.allSatisfy { ($0.severity == .blocking) == blocked })
            }
        }

        // C15: cancel key protects Tab, Q, H, Return, Enter, and modifier-only keys
        let reserved = KeyCodeFormatter.modifierOnlyKeyCodes.union([
            VirtualKeyCode.tab, VirtualKeyCode.ansiQ, VirtualKeyCode.ansiH,
            VirtualKeyCode.returnKey, VirtualKeyCode.keypadEnter
        ])
        for code in reserved {
            let result = Detector.validateCancelKeyCode(code)
            #expect(result.severity == .blocking)
            #expect(result.message?.isEmpty == false)
        }
        #expect(Detector.validateCancelKeyCode(VirtualKeyCode.escape) == .ok)
        #expect(Detector.validateCancelKeyCode(VirtualKeyCode.delete) == .ok)

        // C16-C17: global settings hotkey validation + dynamic system hotkey conflicts
        let blockedCombos =
            [48, 49, 12, 13, 4, 46, 43, 8, 9, 7, 6, 0, 1].map {
                KeyCombo(keyCode: UInt32($0), modifiers: .command)
            } + [
                KeyCombo(keyCode: 0, modifiers: []),
                KeyCombo(keyCode: 0, modifiers: .shift),
                KeyCombo(keyCode: VirtualKeyCode.escape, modifiers: [.option, .command])
            ]
        for combo in blockedCombos {
            #expect(Detector.validateGlobalSettingsHotKey(combo, systemHotKeys: []).severity == .blocking)
        }
        let functionKeys: [UInt32] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        for fnKey in functionKeys {
            #expect(
                Detector.validateGlobalSettingsHotKey(KeyCombo(keyCode: fnKey, modifiers: []), systemHotKeys: []) == .ok
            )
        }

        let occupied = SystemHotKeyEntry(name: "测试占用项", combo: .defaultSettingsHotKey)
        let hit = Detector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: [occupied])
        #expect(hit.severity == .blocking)
        #expect(hit.message?.contains(occupied.name) == true)
        #expect(Detector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: []) == .ok)
        #expect(
            Detector.validateGlobalSettingsHotKey(
                KeyCombo(keyCode: 43, modifiers: [.control, .shift]), systemHotKeys: [occupied]) == .ok)

        // KeyCodeFormatter localizes Space and unknown keys
        L10n.overrideLanguageCodeForTesting = "en"
        #expect(KeyCodeFormatter.displaySymbol(for: VirtualKeyCode.space) == "Space")
        #expect(KeyCodeFormatter.displaySymbol(for: 999) == "Key 999")
        L10n.overrideLanguageCodeForTesting = "zh-Hans"
        #expect(KeyCodeFormatter.displaySymbol(for: VirtualKeyCode.space) == "空格")
        #expect(KeyCodeFormatter.displaySymbol(for: 999) == "按键 999")
    }
}
