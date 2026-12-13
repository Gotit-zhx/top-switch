import AppKit
import Combine
import TopSwitchCore

/// 使用本进程的鼠标滚轮事件与独立识别器，不调用系统事件投递或全局监听。
@MainActor
func runPreviewScenarios(_ check: (String, Bool) -> Void) {
    let preview = GesturePreviewSession()
    let suite = "com.topswitch.qa.preview.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = TopSwitchSettings(userDefaults: defaults)
    settings.isEnabled = false
    settings.enableSpaceSwitching = false
    settings.optionScrollSwitchesApps = false
    settings.swipeThresholdPt = 24
    let original = settings.configSnapshot()

    func event(_ ms: Int, _ dy: Int32, dx: Int32 = 0, phase: CGScrollPhase? = nil,
               momentum: Int64 = 0, natural: Bool = false, synthetic: Bool = false) -> NSEvent {
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                        wheel1: dy, wheel2: dx, wheel3: 0)!
        e.timestamp = UInt64(ms) * 1_000_000
        e.location = CGPoint(x: 50, y: 50)
        e.setIntegerValueField(.eventSourceUnixProcessID, value: synthetic ? 123 : 0)
        e.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
        e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
        e.setIntegerValueField(.scrollWheelEventIsContinuous, value: phase != nil || momentum != 0 ? 1 : 0)
        e.setIntegerValueField(CGEventField(rawValue: 137)!, value: natural ? 1 : 0)
        return NSEvent(cgEvent: e)!
    }
    // 常规用例用构造事件里的秒数推进模拟时钟，不依赖测试进程的执行速度。
    func send(_ e: NSEvent) { preview.receive(e, config: settings.configSnapshot(), at: e.timestamp) }

    send(event(1000, 12, phase: .began))
    check("P01 暂停且分项全关时，练习区仍能显示真实滑动距离", preview.feedback == .progress(12) && preview.steps == 0)
    send(event(1010, 12, phase: .changed))
    send(event(1020, -65, phase: .changed))
    send(event(1030, 0, phase: .ended))
    send(event(1040, -35, momentum: 1))
    check("P02 达到阈值后仅模拟一次，惯性不覆盖结果", preview.feedback == .space(.left) && preview.steps == 1)
    send(event(1500, 26, phase: .began, natural: true))
    check("P03 预览遵循自然滚动方向", preview.feedback == .space(.right) && preview.steps == 2)

    preview.mode = .apps
    check("P04 更换练习目标清除位移与计数", preview.feedback == .idle && preview.steps == 0)
    send(event(1510, 0, dx: -24, phase: .began))
    send(event(1520, 0, dx: -24, phase: .changed))
    send(event(1530, 0, dx: 24, phase: .changed))
    check("P05 不按修饰键也能横向连续选应用并反向", preview.feedback == .app(.previous) && preview.steps == 3)
    check("P06 试用不改变真实开关与持久化偏好", settings.configSnapshot() == original &&
          TopSwitchSettings(userDefaults: defaults).configSnapshot() == original)
    settings.invertAppSwitchWheelVertical = true
    send(event(1700, 10))
    check("P07 应用试用读取独立反转设置", preview.feedback == .app(.next) && preview.steps == 4)

    preview.mode = .spaces
    settings.wheelCooldownSeconds = 0.40
    send(event(2100, 10))
    send(event(2490, 10))
    check("P08 用户设定的滚轮冷却期内显示过滤原因", preview.feedback == .filtered && preview.steps == 1)
    send(event(2510, 10))
    check("P09 冷却结束时恢复，桌面方向仍然独立", preview.feedback == .space(.left) && preview.steps == 2)
    // 事件本身的时间可以跨得很远，也可以非常接近。识别只看接收间隔。
    preview.reset()
    preview.receive(event(1000, 10), config: settings.configSnapshot(), at: 3.00)
    preview.receive(event(2000, 10), config: settings.configSnapshot(), at: 3.39)
    check("P19 事件时间跨过冷却期，接收只隔 390ms 时仍合并", preview.feedback == .filtered && preview.steps == 1)
    preview.reset()
    preview.receive(event(2000, 10), config: settings.configSnapshot(), at: 4.00)
    preview.receive(event(2010, 10), config: settings.configSnapshot(), at: 4.41)
    check("P20 事件时间相近，接收已隔 410ms 时允许下一次切换", preview.feedback == .space(.left) && preview.steps == 2)
    preview.reset()
    send(event(2700, 8, phase: .began, synthetic: true))
    check("P10 平滑工具的模拟滚动不显示错误的硬件阈值", preview.feedback == .smooth)
    preview.reset()
    settings.swipeThresholdPt = 8
    send(event(2800, 8, phase: .began))
    check("P11 试用即时读取新灵敏度", preview.feedback == .space(.left) && preview.steps == 1)

    let first = event(2900, 1, phase: .began)
    let location = first.locationInWindow
    let parent = NSView(frame: NSRect(origin: .zero, size: CGSize(width: 2048, height: 2048)))
    let pad = GesturePreviewPad(frame: NSRect(x: location.x - 10, y: location.y - 10, width: 100, height: 60))
    parent.addSubview(pad)
    var calls = 0
    pad.receive = { _ in calls += 1 }
    pad.scrollWheel(with: event(2890, 4, phase: .changed))
    pad.scrollWheel(with: first)
    let inside = calls == 1
    pad.setFrameOrigin(NSPoint(x: location.x + 120, y: location.y))
    pad.scrollWheel(with: event(2910, 4, phase: .changed))
    pad.scrollWheel(with: event(2920, 4))
    check("P12 练习区不接管外部开始的手势，移出后不再处理", inside && calls == 1)
    pad.setFrameOrigin(NSPoint(x: location.x - 10, y: location.y - 10))
    pad.scrollWheel(with: event(3000, 1, phase: .began))
    pad.scrollWheel(with: event(3010, 0, phase: .ended))
    pad.scrollWheel(with: event(3500, 4, phase: .changed))
    check("P13 未产生惯性的练习结束后，不接管下一段从表单滑入的手势", calls == 3)

    let navigation = SettingsNavigationState()
    let before = settings.configSnapshot()
    let start = settings.sensitivity
    navigation.tune(settings, threshold: 17)
    navigation.tune(settings, threshold: 31)
    navigation.tune(settings, cooldown: 0.48)
    check("P14 连续拖动两根滑杆共用一次还原点", navigation.previousSensitivity == start &&
          settings.swipeThresholdPt == 31 && settings.wheelCooldownSeconds == 0.48)
    navigation.selectedTab = .checks
    navigation.selectedTab = .sensitivity
    navigation.restore(.defaults, to: settings)
    check("P15 单独重置手感不改变开关和方向，跨页后仍可撤回", settings.sensitivity == .defaults &&
          settings.invertAppSwitchWheelVertical && !settings.isEnabled && navigation.previousSensitivity == start)
    if let old = navigation.previousSensitivity { navigation.restore(old, to: settings) }
    check("P16 撤回后完整配置及重启读回与调整前一致", navigation.previousSensitivity == nil &&
          settings.configSnapshot() == before && TopSwitchSettings(userDefaults: defaults).configSnapshot() == before)
    navigation.tune(settings, cooldown: 0.22)
    navigation.tune(settings, cooldown: start.cooldown)
    check("P17 调回原值不残留撤回提示", navigation.previousSensitivity == nil)
    navigation.tune(settings, threshold: 19)
    navigation.forgetSensitivity()
    check("P18 清除还原点不覆盖已保存的值", navigation.previousSensitivity == nil &&
          TopSwitchSettings(userDefaults: defaults).swipeThresholdPt == 19)
    settings.appSwitchModifier = [.control, .shift]
    let keys = settings.appSwitchModifier.compactSymbols
    check("P21 实际操作提示复用当前触发键，组合键紧凑显示",
          settings.triggerSummary(apps: true) == L10n.format("shortcuts.app_trigger.subtitle.modifier", keys))
    settings.appSwitchModifier = []
    check("P22 直接切应用的提示说明停滚确认",
          settings.triggerSummary(apps: true) == L10n.string("shortcuts.app_trigger.subtitle.direct"))
    var changes = 0
    let observation = settings.objectWillChange.sink { changes += 1 }
    navigation.tune(settings, threshold: settings.swipeThresholdPt, cooldown: settings.wheelCooldownSeconds)
    check("P23 滑杆停留在同一刻度时不重发设置变更", withExtendedLifetime(observation) { changes == 0 })
}
