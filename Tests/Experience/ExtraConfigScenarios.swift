import AppKit
import Combine
import TopSwitchCore

@MainActor
func runExtraConfigScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.extra-config.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = TopSwitchSettings(userDefaults: defaults)
    let recorder = ShortcutRecorderController()
    recorder.attach(settings: settings, onSuspendGlobalHotKey: nil)

    settings.enableSpaceSwitching = false
    recorder.applyAppSwitchModifier([])
    let blocked = settings.spaceActivationConflict != nil
    settings.enableSpaceSwitching = true
    let preserved = !settings.enableSpaceSwitching && settings.optionScrollSwitchesApps
    settings.resetToDefaults()
    check("K01 两项都设为直接滚动时拒绝重启桌面，全部重置仍可恢复",
          blocked && preserved && settings.configSnapshot() == RecognizerConfig())

    settings.optionScrollSwitchesApps = false
    recorder.applyBypassModifier(.option)
    recorder.swapSpaceAndAppModifiers()
    settings.optionScrollSwitchesApps = true
    check("K02 跳过键不会通过互换或重新开启使触发键失效",
          recorder.feedbackResult.severity == .blocking && settings.spaceSwitchModifier.isEmpty &&
          settings.appActivationConflict != nil && !settings.optionScrollSwitchesApps)
    settings.resetToDefaults()

    settings.appSwitchCancelKeyCode = 51
    let rejected = [UInt16(36), 76, 8].allSatisfy { key in
        recorder.activeTarget = .appSwitchCancelKey
        return recorder.replayLocalKey(key, flags: key == 8 ? .command : []) &&
            recorder.feedbackResult.severity == .blocking && settings.appSwitchCancelKeyCode == 51
    }
    recorder.restoreCancelKey()
    check("K03 拒绝普通回车、小键盘回车和组合取消键，支持恢复 Esc",
          rejected && settings.appSwitchCancelKeyCode == 53 && recorder.feedbackTarget == nil)

    recorder.activeTarget = .spaceSwitchModifier
    _ = recorder.replayLocalKey(59, flags: .control, type: .flagsChanged)
    _ = recorder.replayLocalKey(8, flags: .control)
    check("K04 误输入普通字母时不保存残缺的触发键",
          recorder.activeTarget == nil && recorder.feedbackResult.severity == .blocking && settings.spaceSwitchModifier.isEmpty)

    recorder.activeTarget = .spaceSwitchModifier
    for flags: NSEvent.ModifierFlags in [.control, [.control, .shift], .shift, [.shift, .option], .option, []] {
        _ = recorder.replayLocalKey(56, flags: flags, type: .flagsChanged)
    }
    check("K05 交替按键不拼出从未同时按住的三键组合", settings.spaceSwitchModifier == [.shift, .option])

    let oldCombo = settings.settingsHotKey
    var attempts: [KeyCombo] = []
    recorder.tryRegisterSettingsHotKey = { combo in
        attempts.append(combo)
        return false
    }
    // 用系统符号热键未占用的组合，确保真的进入下一级注册失败分支。
    let system = ShortcutConflictDetector.currentEnabledSystemHotKeys()
    let candidate = (UInt16(0)...35).first { code in
        let combo = KeyCombo(keyCode: UInt32(code), modifiers: [.command, .option, .control, .shift])
        return ShortcutConflictDetector.validateGlobalSettingsHotKey(combo, systemHotKeys: system).severity != .blocking
    }
    if let candidate {
        recorder.activeTarget = .globalSettingsHotKey
        _ = recorder.replayLocalKey(candidate, flags: [.command, .option, .control, .shift])
    }
    check("K06 全局热键注册失败后，保留当前键与重读偏好并显示冲突",
          attempts.count == 1 && recorder.feedbackResult.severity == .blocking &&
          settings.settingsHotKey == oldCombo && TopSwitchSettings(userDefaults: defaults).settingsHotKey == oldCombo)

    var snapshots: [RecognizerConfig] = []
    let token = settings.$appSwitchModifier.dropFirst().sink { _ in snapshots.append(settings.configSnapshot()) }
    settings.swapSpaceAndAppModifiers()
    token.cancel()
    check("K07 交换期间监听器不读取两个相同的触发键",
          !snapshots.isEmpty && snapshots.allSatisfy { $0.spaceSwitchModifier != $0.appSwitchModifier } &&
          settings.configSnapshot().appSwitchModifier == [.shift, .option])

    settings.wheelCooldownSeconds = 0.43
    settings.swipeThresholdPt = 48
    settings.wheelCooldownSeconds = .infinity
    settings.swipeThresholdPt = .nan
    let reloaded = TopSwitchSettings(userDefaults: defaults)
    check("K08 非有限数值立即恢复默认并可安全重读",
          settings.wheelCooldownSeconds == 0.25 && settings.swipeThresholdPt == 22 &&
          settings.configSnapshot() == reloaded.configSnapshot())

    defaults.set(Int.max, forKey: "topswitch.settingsHotKeyKeyCode")
    defaults.set(Int.max, forKey: "topswitch.appSwitchCancelKeyCode")
    let corrupted = TopSwitchSettings(userDefaults: defaults)
    check("K09 超出键码范围的偏好安全回退", corrupted.settingsHotKey == nil && corrupted.appSwitchCancelKeyCode == 53)

    defaults.set(0, forKey: "topswitch.settingsHotKeyKeyCode")
    defaults.removeObject(forKey: "topswitch.settingsHotKeyModifiersRaw")
    let withoutModifiers = TopSwitchSettings(userDefaults: defaults)
    defaults.set(12, forKey: "topswitch.settingsHotKeyKeyCode")
    defaults.set(Int(ModifierKeyMask.command.rawValue), forKey: "topswitch.settingsHotKeyModifiersRaw")
    let reserved = TopSwitchSettings(userDefaults: defaults)
    check("K10 旧偏好不能注册裸字母或系统保留组合", withoutModifiers.settingsHotKey == nil &&
          reserved.settingsHotKey == nil && defaults.integer(forKey: "topswitch.settingsHotKeyKeyCode") == 12)
}
