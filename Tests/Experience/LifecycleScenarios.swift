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
    func cardAction(_ state: AppState, _ key: String) -> Bool {
        let card = SettingsPopoverView(appState: state, settings: state.settings, launchAtLogin: state.launchAtLogin)
        return pressAccessibleButton(L10n.string(key), in: card)
    }

    // 新装 → 先试用 → 稍后授权 → 从卡片重试 → 授权但监听启动失败 → 恢复。
    var state = launch()
    check("L01 全新偏好域启动前无授权、暂停、例外或历史页签",
          !canListen(state) && SwitchingStatus(state) == .needsPermission &&
          !state.session.isHeld && state.session.exclusions.applications.isEmpty &&
          state.navigation.selectedTab == .spaces && state.settings.configSnapshot() == RecognizerConfig())
    let guide = PermissionOnboardingViewModel()
    var attempts = 0, deferred = 0, trials = 0, requests = 0
    guide.onOpenSystemSettings = { attempts += 1 }
    guide.onDismiss = { deferred += 1 }
    guide.onTryGestures = { trials += 1 }
    let sheet = PermissionSheetView(viewModel: guide)
    check("L02 未授权点试用只调用试用入口", pressAccessibleButton(L10n.string("onboarding.try"), in: sheet) &&
          trials == 1 && attempts == 0 && deferred == 0 && !canListen(state))
    state.navigation.selectedTab = .sensitivity
    state.navigation.tune(state.settings, threshold: 34, cooldown: 0.42)
    check("L03 点击稍后再说不打开系统设置或改变授权",
          pressAccessibleButton(L10n.string("action.later"), in: sheet) && deferred == 1 &&
          attempts == 0 && !guide.isAuthorized && !canListen(state))
    state = launch()
    check("L04 未授权重开保留试用手感与所在页，不保留撤回历史",
          !canListen(state) && state.navigation.selectedTab == .sensitivity &&
          state.settings.sensitivity == .init(threshold: 34, cooldown: 0.42) && state.navigation.previousSensitivity == nil)
    state.onOpenPermissionOnboarding = { requests += 1 }
    check("L05 菜单授权入口仅请求一次引导", cardAction(state, "action.authorize") && requests == 1 && attempts == 0)
    check("L06 点开系统设置仅请求一次，等待用户确认期间不提前启用",
          pressAccessibleButton(L10n.string("onboarding.open_settings"), in: sheet.environment(\.controlActiveState, .key)) &&
          attempts == 1 && !canListen(state) && SwitchingStatus(state) == .needsPermission)
    state.isAccessibilityTrusted = true
    var retries = 0
    state.onRetryService = { retries += 1 }
    check("L07 授权后监听尚未启动，点重试仍等待监听状态",
          canListen(state) && SwitchingStatus(state) == .stopped && cardAction(state, "action.retry_service") &&
          retries == 1 && SwitchingStatus(state).menuBarIcon == .attention)
    state.isEventTapRunning = true
    var opened = [SettingsTab?]()
    state.onOpenSettingsWindow = { opened.append($0) }
    check("L08 恢复后点设置保留上次页面，点切换检查直达诊断",
          SwitchingStatus(state) == .active && cardAction(state, "menu.settings") && cardAction(state, "tab.checks") &&
          opened == [nil, .checks])

    // 暂停期间重启、撤权和恢复叠加。临时状态不能替代新的系统信任结果。
    state.settings.appLanguage = "en"
    state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
    state.session.exclusions.addCurrent()
    state.session.pause(minutes: 5)
    let deadline = now.addingTimeInterval(300)
    var quit = 0
    state.onQuit = { quit += 1 }
    check("L09 英文暂停卡片点退出一次，不清空例外与倒计时",
          cardAction(state, "action.quit_app") && quit == 1 &&
          state.session.excludedAppName == "Presenter" && state.session.pauseUntil == deadline)
    now.addTimeInterval(60)
    state = launch()
    check("L10 重开保留截止时间、语言及规则，不缓存前台应用或授权",
          state.settings.appLanguage == "en" && L10n.preferredLanguageOverride == "en" &&
          state.session.pauseUntil == deadline && state.session.exclusions.applications.count == 1 &&
          state.session.exclusions.currentApp == nil && SwitchingStatus(state) == .needsPermission && !canListen(state))
    state.session.exclusions.updateFrontmost(bundleID: "org.test.presenter", name: "Presenter")
    state.isAccessibilityTrusted = true
    check("L11 再次授权后从卡片结束计时，仍尊重前台例外",
          SwitchingStatus(state) == .timedPause && cardAction(state, "pause.end_timer") &&
          state.session.pauseUntil == nil && !canListen(state) && SwitchingStatus(state) == .excluded)
    state.session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")
    state.isEventTapRunning = true
    check("L12 离开例外应用并收到运行信号后恢复", canListen(state) && SwitchingStatus(state) == .active)
    state.isAccessibilityTrusted = false
    check("L13 运行中撤权立即压过旧运行信号",
          !canListen(state) && SwitchingStatus(state) == .needsPermission && SwitchingStatus(state).menuBarIcon == .permissionNeeded)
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
    opened = []
    state.onOpenSettingsWindow = { opened.append($0) }
    check("L20 旧触发键冲突从卡片直达快捷键，保留原配置直到用户修改",
          SwitchingStatus(state) == .conflict && cardAction(state, "action.edit_shortcuts") &&
          opened == [.shortcuts] && state.settings.spaceSwitchModifier == .option)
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
