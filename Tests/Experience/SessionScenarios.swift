import AppKit
import TopSwitchCore

@MainActor
func runSessionScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.session.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var time = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let clock = { time }
    let session = SwitchingSession(defaults: defaults, clock: clock)
    let settings = TopSwitchSettings(userDefaults: defaults)
    let state = AppState(settings: settings, launchAtLogin: LaunchAtLoginManager(), session: session)
    state.isAccessibilityTrusted = true
    var changes = [Bool]()
    func active() -> Bool { session.shouldListen(trusted: true, config: settings.configSnapshot()) }
    session.onChange = { changes.append(active()) }
    defer { session.onChange = nil }
    check("R01 总开关和两个分项均开启时可用，撤权后停用", active() &&
          !session.shouldListen(trusted: false, config: settings.configSnapshot()))
    session.pause(minutes: 0)
    session.pause(minutes: Int.max)
    check("R02 拒绝非法暂停时间，不修改总开关", active() && changes.isEmpty)
    session.pause(minutes: 5)
    let firstLimit = time.addingTimeInterval(300)
    check("R03 五分钟后自动恢复，期间保留原开关", session.pauseUntil == firstLimit &&
          settings.isEnabled && !active() && SwitchingStatus(state) == .timedPause)
    let restored = SwitchingSession(defaults: defaults, clock: clock)
    check("R04 重开时沿用原截止时间", restored.pauseUntil == firstLimit && restored.isHeld)
    time.addTimeInterval(299.99)
    session.recheckDeadline()
    check("R05 尚未到时不提前恢复", !active() && changes == [false])
    time = firstLimit
    session.recheckDeadline()
    check("R06 刚好到期只恢复一次，重读不再暂停", active() && changes == [false, true] &&
          !SwitchingSession(defaults: defaults, clock: clock).isHeld)
    session.pause(minutes: 30)
    session.pause(minutes: 60)
    time.addTimeInterval(1801)
    session.recheckDeadline()
    check("R07 旧截止时间不会结束新暂停", !active())
    session.resume()
    session.resume()
    check("R08 提前恢复幂等，重开不会恢复旧计时", active() && changes.suffix(2) == [false, true] &&
          !SwitchingSession(defaults: defaults, clock: clock).isHeld)
    let app = session.exclusions
    app.updateFrontmost(bundleID: "qa.remote", name: "Remote Desktop")
    app.addCurrent()
    check("R09 当前 App 加入例外立即生效", !active() && SwitchingStatus(state) == .excluded)
    session.pause(minutes: 15)
    time.addTimeInterval(901)
    session.recheckDeadline()
    check("R10 到期后当前 App 的例外继续生效", !active() && SwitchingStatus(state) == .excluded)
    session.pause(minutes: 5)
    app.updateFrontmost(bundleID: "qa.writer", name: "Writer")
    check("R11 离开例外 App 时尚未到期，保持暂停", !active() && session.excludedAppName == nil)
    session.setSuspended(.inactiveUser, true)
    session.setSuspended(.sleep, true)
    time.addTimeInterval(320)
    session.recheckDeadline()
    session.setSuspended(.sleep, false)
    check("R12 睡眠中到期，未回到本用户前不恢复", !active() && session.pauseUntil == nil)
    session.setSuspended(.inactiveUser, false)
    check("R13 用户回到原会话时恢复监听", active())
    settings.isEnabled = false
    app.updateFrontmost(bundleID: "qa.remote", name: "Remote Desktop")
    app.removeCurrent()
    check("R14 移除例外不会覆盖用户手动暂停", !active() && SwitchingStatus(state) == .paused)
    settings.isEnabled = true
    settings.enableSpaceSwitching = false
    settings.optionScrollSwitchesApps = false
    check("R15 双关不请求后台监听，重开单项即可恢复", !active() && SwitchingStatus(state) == .noActions)
    settings.enableSpaceSwitching = true
    state.isEventTapRunning = true
    let left = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: true)
    let right = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: .maskControl, isEnabled: true)
    func display(_ ids: [Int64], leftBinding: SpaceHotKeyBinding? = nil) -> DisplayCheck {
        DisplayCheck(id: 1, name: "Screen", spaces: SpaceDiagnostics(
            currentSpaceID: ids.first, spaceIDs: ids, left: leftBinding ?? left, right: right))
    }
    state.displays = [display([2])]
    check("R16 单桌面清楚说明原因", active() && SwitchingStatus(state) == .singleSpace)
    state.displays = [display([2, 3])]
    check("R17 位于桌面边界不误报故障", SwitchingStatus(state) == .spacesOnly)
    state.displays = [display([])]
    check("R18 桌面信息缺失时引导检查", SwitchingStatus(state) == .spaceIssue)
    let off = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: false)
    state.displays = [display([2, 3], leftBinding: off)]
    check("R19 系统热键单向关闭时仍能判断另一侧可用", state.displays.first?.issue == .shortcut &&
          state.displays.first?.spaces.availability(.right) == .ready)
    settings.optionScrollSwitchesApps = true
    settings.enableSpaceSwitching = false
    check("R20 仅切换应用时不让桌面问题覆盖主状态", SwitchingStatus(state) == .appsOnly)
    session.pause(minutes: 60)
    time.addTimeInterval(-3600)
    session.recheckDeadline()
    check("R21 系统时钟大幅回退不导致无限暂停", active())
    let settingsBefore = settings.configSnapshot()
    var seen = [SettingsTab]()
    state.onOpenSettingsWindow = { if let tab = $0 { seen.append(tab) } }
    state.openSettingsWindow(tab: .checks)
    state.openSettingsWindow(tab: .exclusions)
    state.openSettingsWindow(tab: .sensitivity)
    check("R22 菜单栏跳转到指定设置项且不改配置", seen == [.checks, .exclusions, .sensitivity] &&
          settingsBefore == settings.configSnapshot())
    session.pause(minutes: 15)
    time.addTimeInterval(1000)
    check("R23 重启时丢弃已过期暂停", !SwitchingSession(defaults: defaults, clock: clock).isHeld)
    session.recheckDeadline()

    // 与状态机独立的真值表，验证系统、例外、手动、临时和权限状态的任意叠加。
    var differences = 0
    app.addCurrent()
    for mask in 0..<256 {
        func bit(_ index: Int) -> Bool { (mask & (1 << index)) != 0 }
        let config = RecognizerConfig(isEnabled: bit(0), enableSpaceSwitching: bit(1), optionScrollSwitchesApps: bit(2))
        app.updateFrontmost(bundleID: bit(4) ? "qa.remote" : "qa.writer", name: bit(4) ? "Remote Desktop" : "Writer")
        if bit(5) { session.pause(minutes: 5) } else { session.resume() }
        session.setSuspended(.sleep, bit(6))
        session.setSuspended(.inactiveUser, bit(7))
        let expected = bit(3) && bit(0) && (bit(1) || bit(2)) && mask < 16
        if session.shouldListen(trusted: bit(3), config: config) != expected { differences += 1 }
    }
    check("R24 八项条件全排列 256 组，偏差 \(differences) 组", differences == 0)

    session.setSuspended(.sleep, false)
    session.setSuspended(.inactiveUser, false)
    check("R25 例外与倒计时重叠时不承诺恢复", state.pauseLabels?.action == L10n.string("pause.end_timer"))
    app.removeCurrent()
    check("R26 去除例外后可以直接恢复", state.pauseLabels?.action == L10n.string("pause.resume"))
    state.isAccessibilityTrusted = false
    check("R27 撤权期间可以结束计时但不承诺恢复监听", state.pauseLabels?.action == L10n.string("pause.end_timer"))
    session.resume()
    settings.enableSpaceSwitching = true
    state.isAccessibilityTrusted = true
    let pending = AppState(settings: settings, launchAtLogin: LaunchAtLoginManager(), session: session)
    pending.isAccessibilityTrusted = true
    pending.isEventTapRunning = true
    pending.refreshDisplays()
    check("R28 首次查询中不显示已就绪或读取失败", SwitchingStatus(pending) == .checking)
    pending.finishDisplayCheck([])
    check("R29 查询完成但没有屏幕时引导检查", SwitchingStatus(pending) == .spaceIssue)
    pending.finishDisplayCheck([display([1, 2])])
    check("R30 屏幕稳定后状态恢复正常", SwitchingStatus(pending) == .active)

    // 重读一份即将到期的真实偏好。由运行循环唤醒，不手动调用 recheckDeadline。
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
    check("R31 恢复即将到期的偏好后由真实计时器解除一次，重读无残留", initiallyHeld &&
          fired == 1 && !restarted.isHeld && !SwitchingSession(defaults: defaults).isHeld)
}
