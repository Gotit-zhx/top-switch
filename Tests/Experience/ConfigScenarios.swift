import AppKit
import TopSwitchCore

@MainActor
func runConfigScenarios(_ check: (String, Bool) -> Void) {
    typealias Detector = ShortcutConflictDetector
    let name = "com.topswitch.tests.experience.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: name) else {
        fatalError("无法建立独立测试偏好域")
    }
    let previousOverride = L10n.overrideLanguageCodeForTesting
    let previousPreference = L10n.preferredLanguageOverride
    defer {
        defaults.removePersistentDomain(forName: name)
        L10n.preferredLanguageOverride = previousPreference
        L10n.overrideLanguageCodeForTesting = previousOverride
    }
    func read() -> TopSwitchSettings { TopSwitchSettings(userDefaults: defaults) }
    func fresh() -> TopSwitchSettings {
        defaults.removePersistentDomain(forName: name)
        return read()
    }
    func isInitial(_ s: TopSwitchSettings) -> Bool {
        s.configSnapshot() == RecognizerConfig() && s.spaceSwitchModifier.isEmpty &&
            s.appSwitchModifier == .option && s.appSwitchCancelKeyCode == 53 &&
            s.swipeThresholdPt == 22 && s.wheelCooldownSeconds == 0.25 && s.consumeScrollEvent &&
            s.isEnabled && s.enableSpaceSwitching && s.optionScrollSwitchesApps &&
            !s.hideStatusBarIcon && !s.showInDock && s.appLanguage == "system" &&
            s.enableSettingsHotKey && s.settingsHotKey?.displayString == "⌃⌥⌘,"
    }
    var settings = fresh()
    check("C01 首次启动默认值", isInitial(settings))

    typealias Axis = ReferenceWritableKeyPath<TopSwitchSettings, Bool>
    let axes: [(Axis, Axis)] = [
        (\.invertWheelVertical, \.invertAppSwitchWheelVertical),
        (\.invertWheelHorizontal, \.invertAppSwitchWheelHorizontal),
        (\.invertSwipeVertical, \.invertAppSwitchSwipeVertical),
        (\.invertSwipeHorizontal, \.invertAppSwitchSwipeHorizontal)
    ]
    func countIndependentAxes(_ pairs: [(Axis, Axis)]) -> Int {
        pairs.filter { changed, untouched in
            let current = fresh()
            current[keyPath: changed] = true
            let reloaded = read()
            return !current[keyPath: untouched] && !reloaded[keyPath: untouched] &&
                reloaded[keyPath: changed] && reloaded.configSnapshot() == current.configSnapshot()
        }.count
    }
    let independent = countIndependentAxes(axes)
    check("C02 只反转桌面，重读后应用方向保持独立 \(independent)/4", independent == axes.count)
    check("C03 只反转应用，重读后桌面方向保持独立", countIndependentAxes(axes.map { ($1, $0) }) == 4)

    defaults.setPersistentDomain([
        "topswitch.invertWheelDirection": true, "topswitch.invertSwipeDirection": true,
        "topswitch.invertWheelHorizontal": false, "topswitch.invertAppSwitchSwipeVertical": false
    ], forName: name)
    settings = read()
    check("C04 旧版合并方向和单轴偏好混合迁移",
          axes.map { settings[keyPath: $0.0] } == [true, false, true, true] &&
          axes.map { settings[keyPath: $0.1] } == [true, false, false, true])
    settings.invertWheelVertical = false
    check("C05 升级后再次修改桌面，保留应用原方向",
          settings.invertAppSwitchWheelVertical && read().invertAppSwitchWheelVertical)

    defaults.setPersistentDomain(["topswitch.invertSwipeDirection": true], forName: name)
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
    check("C06 仅重置快捷键保留其余偏好",
          settings.spaceSwitchModifier.isEmpty && settings.appSwitchModifier == .option &&
          settings.scrollBypassModifier.isEmpty && settings.settingsHotKey == .defaultSettingsHotKey &&
          settings.enableSettingsHotKey && settings.appSwitchCancelKeyCode == 53 && !settings.isEnabled &&
          settings.hideStatusBarIcon && settings.showInDock && settings.appLanguage == "en" &&
          settings.swipeThresholdPt == 37 && settings.invertSwipeVertical && !settings.invertAppSwitchSwipeVertical)
    settings.resetToDefaults()
    check("C07 全部重置后旧方向不复活", isInitial(read()))

    settings = fresh()
    settings.scrollBypassModifier = .shift
    settings.appSwitchCancelKeyCode = 51
    let original = settings.configSnapshot()
    settings.swapSpaceAndAppModifiers()
    settings = read()
    let swapped = settings.spaceSwitchModifier == .option && settings.appSwitchModifier.isEmpty
    settings.swapSpaceAndAppModifiers()
    check("C08 两次互换触发键不影响其余配置", swapped && read().configSnapshot() == original)
    settings.appSwitchCancelKeyCode = nil
    settings.settingsHotKey = nil
    settings.enableSettingsHotKey = false
    settings = read()
    check("C09 清空键位并重读", settings.appSwitchCancelKeyCode == nil &&
          settings.settingsHotKey == nil && !settings.enableSettingsHotKey)

    settings = fresh()
    let endpoints = [(8.0, 0.1), (60.0, 0.6)].allSatisfy { threshold, cooldown in
        settings.swipeThresholdPt = threshold
        settings.wheelCooldownSeconds = cooldown
        let snapshot = settings.configSnapshot()
        return snapshot == read().configSnapshot() && snapshot.swipeThresholdPt == threshold &&
            snapshot.wheelCooldownSeconds == cooldown
    }
    defaults.set(200.0, forKey: "topswitch.swipeThresholdPt")
    defaults.set(-1.0, forKey: "topswitch.wheelCooldownSeconds")
    settings = read()
    check("C10 灵敏度端点和越界偏好", endpoints && settings.swipeThresholdPt == 60 &&
          settings.wheelCooldownSeconds == 0.1)
    defaults.set(Double.nan, forKey: "topswitch.swipeThresholdPt")
    defaults.set(Double.nan, forKey: "topswitch.wheelCooldownSeconds")
    settings = read()
    check("C11 异常偏好应可显示，实际 \(settings.swipeThresholdPt) pt、\(settings.wheelCooldownSeconds) s",
          (8...60).contains(settings.swipeThresholdPt) && (0.1...0.6).contains(settings.wheelCooldownSeconds))

    L10n.overrideLanguageCodeForTesting = "zh-Hans"
    let modifiers = (UInt32(0)...15).map(ModifierKeyMask.init(rawValue:))
    check("C12 16 种修饰键组合及双触发冲突", modifiers.allSatisfy { space in
        let flags = space.cgEventFlags.union([.maskAlphaShift, .maskSecondaryFn])
        return ModifierKeyMask.from(cgEventFlags: flags) == space && modifiers.allSatisfy { app in
            let s = Detector.validateSpaceSwitchModifier(space, appSwitchModifier: app, appSwitchEnabled: true, bypassModifier: [])
            let a = Detector.validateAppSwitchModifier(app, spaceSwitchModifier: space, bypassModifier: [])
            return (s.severity == .blocking) == (space == app) && (a.severity == .blocking) == (space == app)
        }
    })

    // 按照 EventTapService 在会话开始前对跳过键的判定，回放准确按下触发键的首帧。
    var mismatches = 0
    for trigger in modifiers where !trigger.isEmpty {
        for bypass in modifiers where !bypass.isEmpty {
            let held = bypass.isHeld(in: trigger.cgEventFlags)
            let sample = ScrollSample(timestamp: 1, scrollingDeltaY: 4, isContinuous: false,
                                      bypassKeyHeld: held, isInMenuBar: true)
            let config = RecognizerConfig(optionScrollSwitchesApps: false,
                                          spaceSwitchModifier: trigger, scrollBypassModifier: bypass)
            let blocked = ScrollGestureRecognizer().process(sample, config: config) == .passThrough
            let validations = [
                Detector.validateSpaceSwitchModifier(trigger, appSwitchModifier: [], appSwitchEnabled: true, bypassModifier: bypass),
                Detector.validateAppSwitchModifier(trigger, spaceSwitchModifier: [], bypassModifier: bypass),
                Detector.validateBypassModifier(bypass, spaceSwitchModifier: trigger, appSwitchModifier: [], appSwitchEnabled: true),
                Detector.validateBypassModifier(bypass, spaceSwitchModifier: [], appSwitchModifier: trigger, appSwitchEnabled: true)
            ]
            if validations.contains(where: { ($0.severity == .blocking) != blocked }) { mismatches += 1 }
        }
    }
    check("C13 触发键与跳过键在两种录入顺序下可用，\(mismatches)/225 对判定不符", mismatches == 0)

    settings = fresh()
    let recorder = ShortcutRecorderController()
    recorder.attach(settings: settings, onSuspendGlobalHotKey: nil)
    settings.optionScrollSwitchesApps = false
    recorder.applySpaceSwitchModifier(.option)
    settings.optionScrollSwitchesApps = true
    settings = read()
    check("C14 重新启用时避免同键，实际桌面 \(settings.spaceSwitchModifier.displayName)、应用 \(settings.appSwitchModifier.displayName)", !settings.enableSpaceSwitching ||
          !settings.optionScrollSwitchesApps || settings.spaceSwitchModifier != settings.appSwitchModifier)

    let reserved = KeyCodeFormatter.modifierOnlyKeyCodes.union([48, 12, 4])
    check("C15 取消键保护 Tab、Q、H 和纯修饰键", reserved.allSatisfy {
        let result = Detector.validateCancelKeyCode($0)
        return result.severity == .blocking && result.message?.isEmpty == false
    } && Detector.validateCancelKeyCode(53) == .ok && Detector.validateCancelKeyCode(51) == .ok)
    let blockedCombos = [48, 49, 12, 13, 4, 46, 43, 8, 9, 7, 6, 0, 1].map {
        KeyCombo(keyCode: UInt32($0), modifiers: .command)
    } + [KeyCombo(keyCode: 0, modifiers: []), KeyCombo(keyCode: 0, modifiers: .shift),
         KeyCombo(keyCode: 53, modifiers: [.option, .command])]
    let functions: [UInt32] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    check("C16 全局热键保护常规输入和保留组合，允许空闲功能键", blockedCombos.allSatisfy {
        Detector.validateGlobalSettingsHotKey($0, systemHotKeys: []).severity == .blocking
    } && functions.allSatisfy {
        Detector.validateGlobalSettingsHotKey(KeyCombo(keyCode: $0, modifiers: []), systemHotKeys: []) == .ok
    })
    let occupied = SystemHotKeyEntry(name: "测试占用项", combo: .defaultSettingsHotKey)
    let hit = Detector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: [occupied])
    let different = KeyCombo(keyCode: 43, modifiers: [.control, .shift])
    check("C17 系统占用提示包含具体操作", hit.severity == .blocking &&
          hit.message?.contains(occupied.name) == true &&
          Detector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: []) == .ok &&
          Detector.validateGlobalSettingsHotKey(different, systemHotKeys: [occupied]) == .ok)

    L10n.overrideLanguageCodeForTesting = nil
    settings = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: true)
    let translations = [("en", "Language", "quits"), ("zh-Hans", "界面语言", "退出")]
    let changedLanguage = translations.allSatisfy { language, title, verb in
        settings.appLanguage = language
        return read().appLanguage == language && L10n.string("general.language.title") == title &&
            Detector.validateCancelKeyCode(12).message?.contains(verb) == true
    }
    settings.appLanguage = "system"
    check("C18 语言即时切换、重读和返回跟随系统", changedLanguage && read().appLanguage == "system" &&
          L10n.preferredLanguageOverride == nil)
    let languages: [([String], String)] = [
        (["ZH_hans_cn"], "zh-Hans"), (["zh-Hant-HK"], "zh-Hans"), (["en-GB"], "en"),
        (["fr-FR", "zh-Hans"], "en"), ([], "en")
    ]
    check("C19 系统地区变体及无资源回退", languages.allSatisfy {
        L10n.resolveLocalizationCode(preferredLanguages: $0, availableLocalizations: ["en", "zh-Hans"]) == $1
    })
    defaults.set("xx-Unknown", forKey: "topswitch.appLanguage")
    let names = L10n.bundledLanguageOptions.map(\.displayName)
    check("C20 缺失语言恢复系统选项且可按自称找回", read().appLanguage == "system" &&
          names.contains("English") && names.contains("简体中文"))
    check("C21 两种语言的确认时间、冲突名和设置热键插值", ["en", "zh-Hans"].allSatisfy {
        L10n.overrideLanguageCodeForTesting = $0
        let combo = KeyCombo.defaultSettingsHotKey.displayString
        let hint = L10n.format("general.hide_menubar.subtitle.hotkey", combo)
        let error = Detector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: [occupied])
        return L10n.string("shortcuts.app_trigger.subtitle.direct").contains("0.85") &&
            hint.contains(combo) && !hint.contains("%@") && error.message?.contains(occupied.name) == true
    })
    settings = fresh()
    let switches: [(Axis, KeyPath<RecognizerConfig, Bool>)] = [
        (\.isEnabled, \.isEnabled), (\.enableSpaceSwitching, \.enableSpaceSwitching),
        (\.optionScrollSwitchesApps, \.optionScrollSwitchesApps), (\.consumeScrollEvent, \.consumeScrollEvent)
    ]
    check("C22 功能开关即时同步并保留", switches.allSatisfy { setting, snapshot in
        [false, true].allSatisfy { enabled in
            settings[keyPath: setting] = enabled
            return settings.configSnapshot()[keyPath: snapshot] == enabled && read()[keyPath: setting] == enabled
        }
    })

    settings = fresh()
    var resumed = 0
    recorder.attach(settings: settings) { suspended in if !suspended { resumed += 1 } }
    let targets: [ShortcutRecordingTarget] = [.spaceSwitchModifier, .appSwitchModifier, .scrollBypassModifier, .globalSettingsHotKey]
    let cancelled = targets.allSatisfy { target in
        // 直接设置录制目标，避免安装应用事件监听器。
        recorder.activeTarget = target
        return recorder.replayLocalKey(53) && recorder.activeTarget == nil && isInitial(settings)
    }
    check("C23 四种录制下 Esc 退出并恢复热键回调", cancelled && resumed == targets.count)
    settings.appSwitchCancelKeyCode = 51
    recorder.activeTarget = .appSwitchCancelKey
    let handled = recorder.replayLocalKey(53)
    let actual = settings.appSwitchCancelKeyCode.map { String($0) } ?? "nil"
    check("C24 录制取消键时 Esc 保留原键码 51，实际 \(actual)",
          handled && recorder.activeTarget == nil && settings.appSwitchCancelKeyCode == 51)
    recorder.activeTarget = .spaceSwitchModifier
    let sequence: [(UInt16, NSEvent.ModifierFlags)] = [
        (59, .control), (56, [.control, .shift]), (59, .shift), (56, []), (58, .option), (58, [])
    ]
    var consumed = true
    for (index, key) in sequence.enumerated() {
        if index == 4 { recorder.activeTarget = .spaceSwitchModifier }
        if !recorder.replayLocalKey(key.0, flags: key.1, type: .flagsChanged) { consumed = false }
    }
    check("C25 组合录制后冲突不覆盖旧值", consumed && recorder.activeTarget == nil &&
          recorder.feedbackResult.severity == .blocking && read().spaceSwitchModifier == [.control, .shift])
}
