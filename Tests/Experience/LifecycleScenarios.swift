import AppKit
import SwiftUI
import TopSwitchCore

/// 真实偏好域、设置模型及离屏按钮。权限与监听结果由用例注入，系统操作只记录回调。
@MainActor
func runLifecycleScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.lifecycle.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    let language = L10n.preferredLanguageOverride
    defer {
        defaults.removePersistentDomain(forName: suite)
        L10n.preferredLanguageOverride = language
    }

    var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    func launch() -> AppState {
        // 每次重新构建所有模型，只通过同一偏好域传递数据。
        let store = UserDefaults(suiteName: suite)!
        let settings = TopSwitchSettings(userDefaults: store, syncsGlobalLanguage: true)
        let state = AppState(settings: settings, launchAtLogin: LaunchAtLoginManager(),
                             session: SwitchingSession(defaults: store, clock: { now }), navigationDefaults: store)
        state.shortcutRecorder.attach(settings: settings, onSuspendGlobalHotKey: nil)
        return state
    }
    func canListen(_ state: AppState) -> Bool {
        state.session.shouldListen(trusted: state.isAccessibilityTrusted, config: state.settings.configSnapshot())
    }
    func generalAction(_ state: AppState, _ key: String) -> Bool {
        let pane = SettingsWindowView(appState: state, settings: state.settings, launchAtLogin: state.launchAtLogin,
                                      navigation: state.navigation, recorder: state.shortcutRecorder).generalSection
        return pressAccessibleButton(L10n.string(key), in: pane.frame(width: 580, height: 400))
    }

    // 新装 → 请求授权 → 授权但监听启动失败 → 恢复。
    let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let second = CGRect(x: -1280, y: 100, width: 1280, height: 800)
    var positionID = 23
    for (r, expected): (CGRect, GuidePlacement.Side) in [
        (CGRect(x: 200, y: 160, width: 800, height: 660), .below),
        (CGRect(x: 200, y: 30, width: 780, height: 820), .right),
        (CGRect(x: 450, y: 30, width: 780, height: 820), .left),
        (CGRect(x: 100, y: 30, width: 1200, height: 680), .above),
        (CGRect(x: -1020, y: 120, width: 740, height: 730), .right)
    ] {
        let result = GuidePlacement.beside(r, screens: [primary, second])
        let valid = result.map { $0.side == expected && !$0.frame.intersects(r)
            && (r.minX < 0 ? second : primary).contains($0.frame) } ?? false
        check("L\(positionID) 授权卡片位于 \(expected) 且不遮挡列表", valid)
        positionID += 1
    }
    let noRoom = GuidePlacement.beside(primary, screens: [primary, second]) == nil
    check("L28 空间不足时退回手动路径", noRoom)
    var state = launch()
    check("L01 全新偏好域启动前无授权、暂停、例外或历史页签",
          !canListen(state) && SwitchingStatus(state) == .needsPermission &&
          !state.session.isHeld && state.session.exclusions.applications.isEmpty &&
          state.navigation.selectedTab == .spaces && state.settings.configSnapshot() == RecognizerConfig())
    let guide = PermissionOnboardingViewModel()
    var attempts = 0
    guide.onOpenSystemSettings = { attempts += 1 }
    let sheet = PermissionSheetView(viewModel: guide)
    check("L02 欢迎页没有设置入口", !pressAccessibleButton(L10n.string("menu.settings"), in: sheet)
          && !canListen(state) && attempts == 0)
    guide.dropped = true
    check("L03 拖入应用不代表已经授权", !guide.isAuthorized && attempts == 0 && !canListen(state))
    state = launch()
    check("L04 未授权重启不会启用功能或改变手感", !canListen(state)
          && state.settings.configSnapshot() == RecognizerConfig() && state.navigation.previousSensitivity == nil)
    check("L06 点开系统设置仅请求一次，等待用户确认期间不提前启用",
          pressAccessibleButton(L10n.string("onboarding.open_settings"), in: sheet.environment(\.controlActiveState, .key)) &&
          attempts == 1 && !canListen(state) && SwitchingStatus(state) == .needsPermission)
    state.isAccessibilityTrusted = true
    var retries = 0
    state.onRetryService = { retries += 1 }
    check("L07 授权后监听尚未启动，点重试仍等待监听状态",
          canListen(state) && SwitchingStatus(state) == .stopped && generalAction(state, "action.retry_service") &&
          retries == 1 && SwitchingStatus(state).menuBarIcon == .attention)
    state.isEventTapRunning = true
    var confirmations = 0
    guide.onConfirm = { confirmations += 1 }
    guide.result = .init(action: .finish, detail: L10n.string("onboarding.spaces"))
    check("L05 授权成功后等待用户点开始使用，不重复发起授权",
          confirmations == 0 && pressAccessibleButton(L10n.string("onboarding.finish"), in: sheet) &&
          confirmations == 1 && attempts == 1)
    check("L08 恢复运行后不再显示重试或结束计时",
          SwitchingStatus(state) == .active && !generalAction(state, "action.retry_service") &&
          !generalAction(state, "pause.end_timer") && retries == 1)

    // 暂停期间重启、撤权和恢复叠加。临时状态不能替代新的系统信任结果。
    state.settings.appLanguage = "en"
    state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
    state.session.exclusions.addCurrent()
    state.session.pause(minutes: 5)
    let deadline = now.addingTimeInterval(300)
    var quit = 0
    state.onQuit = { quit += 1 }
    state.settings.hideStatusBarIcon = true
    check("L09 隐藏菜单图标后从通用页退出一次，不清空例外与倒计时",
          generalAction(state, "action.quit_app") && quit == 1 &&
          state.session.excludedAppName == "Presenter" && state.session.pauseUntil == deadline)
    now.addTimeInterval(60)
    state = launch()
    check("L10 重开保留截止时间、语言及规则，不缓存前台应用或授权",
          state.settings.appLanguage == "en" && L10n.preferredLanguageOverride == "en" &&
          state.session.pauseUntil == deadline && state.session.exclusions.applications.count == 1 &&
          state.session.exclusions.currentApp == nil && SwitchingStatus(state) == .needsPermission && !canListen(state))
    state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
    state.isAccessibilityTrusted = true
    check("L11 再次授权后从通用页结束计时，仍尊重前台例外",
          SwitchingStatus(state) == .timedPause && generalAction(state, "pause.end_timer") &&
          state.session.pauseUntil == nil && !canListen(state) && SwitchingStatus(state) == .excluded)
    state.session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")
    state.isEventTapRunning = true
    check("L12 离开例外应用并收到运行信号后恢复", canListen(state) && SwitchingStatus(state) == .active)
    state.isAccessibilityTrusted = false
    check("L13 运行中撤权立即压过旧运行信号",
          !canListen(state) && SwitchingStatus(state) == .needsPermission && SwitchingStatus(state).menuBarIcon == nil)
    state.settings.isEnabled = false
    state = launch()
    state.isAccessibilityTrusted = true
    check("L14 手动暂停后重开并重新授权，保留暂停且计时不复活",
          SwitchingStatus(state) == .paused && !canListen(state) && state.session.pauseUntil == nil)

    // v1.1.4 的原始持久化字段。直接写旧值，避免新版写入和读取同时改名而测试仍通过。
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
    let expected = RecognizerConfig(invertWheelVertical: true, invertSwipeHorizontal: true,
                                    invertAppSwitchSwipeHorizontal: true, wheelCooldownSeconds: 0.38,
                                    swipeThresholdPt: 31, consumeScrollEvent: false, spaceSwitchModifier: .control,
                                    appSwitchModifier: .option, scrollBypassModifier: .shift, appSwitchCancelKeyCode: 51)
    check("L15 升级保留方向、手感与快捷键，仅缺失的应用方向继承桌面",
          state.settings.configSnapshot() == expected && state.settings.settingsHotKey ==
          KeyCombo(keyCode: 40, modifiers: [.control, .shift]))
    check("L16 升级保留隐藏入口与已停用热键，不凭空启用新功能",
          state.settings.hideStatusBarIcon && !state.settings.showInDock && !state.settings.enableSettingsHotKey &&
          state.settings.appLanguage == "zh-Hans" && state.navigation.selectedTab == .spaces &&
          !state.session.isHeld && state.session.exclusions.applications.isEmpty)
    state.navigation.selectedTab = .general
    state.settings.invertSwipeHorizontal = false
    state = launch()
    check("L17 隐藏双图标且停用热键时，重新载入通用页与已独立的手势方向",
          state.navigation.selectedTab == .general && !state.settings.invertSwipeHorizontal &&
          state.settings.invertAppSwitchSwipeHorizontal && !state.settings.enableSettingsHotKey)
    var broken = legacy
    broken["topswitch.spaceSwitchModifierRaw"] = 2
    broken["topswitch.settingsHotKeyKeyCode"] = 0
    broken["topswitch.settingsHotKeyModifiersRaw"] = 0
    broken["topswitch.appSwitchCancelKeyCode"] = 12
    broken["topswitch.selectedSettingsPane"] = "retired"
    broken["topswitch.pauseUntil"] = now.addingTimeInterval(86_400)
    broken["topswitch.excludedApps"] = ["org.test.editor": "Editor", "com.topswitch.app": "Self", "invalid id": "Bad"]
    defaults.setPersistentDomain(broken, forName: suite)
    state = launch()
    check("L18 异常升级回退默认页、拒绝过长计时并保留有效例外",
          state.navigation.selectedTab == .spaces && defaults.object(forKey: "topswitch.pauseUntil") == nil &&
          state.session.exclusions.applications.map(\.bundleID) == ["org.test.editor"])
    check("L19 升级拒绝无修饰字母热键与退出键，保留原始偏好供修复",
          state.settings.settingsHotKey == nil && state.settings.appSwitchCancelKeyCode == 53 &&
          defaults.object(forKey: "topswitch.appSwitchCancelKeyCode") as? Int == 12)
    state.isAccessibilityTrusted = true
    state.isEventTapRunning = true
    state.navigation.selectedTab = .general
    check("L20 旧触发键冲突从通用页直达快捷键，保留原配置直到用户修改",
          SwitchingStatus(state) == .conflict && generalAction(state, "action.edit_shortcuts") &&
          state.navigation.selectedTab == .shortcuts && state.settings.spaceSwitchModifier == .option)
    state.shortcutRecorder.applySpaceSwitchModifier(.control)
    state = launch()
    state.isAccessibilityTrusted = true
    state.isEventTapRunning = true
    check("L21 修正旧键位后再次启动可正常工作且不丢其他配置",
          SwitchingStatus(state) == .active && state.settings.spaceSwitchModifier == .control &&
          state.settings.appSwitchModifier == .option && state.settings.swipeThresholdPt == 31 &&
          state.session.exclusions.applications.count == 1)

    defaults.removePersistentDomain(forName: suite)
    state = launch()
    check("L22 清除本应用偏好后重新安装，回到初始页与默认配置",
          state.settings.configSnapshot() == RecognizerConfig() && !state.settings.hideStatusBarIcon &&
          state.settings.enableSettingsHotKey && state.settings.settingsHotKey == .defaultSettingsHotKey &&
          state.settings.appLanguage == "system" && state.navigation.selectedTab == .spaces &&
          !state.session.isHeld && state.session.exclusions.applications.isEmpty && !canListen(state))
}
