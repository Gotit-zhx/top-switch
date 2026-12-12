import CoreGraphics
import Darwin
import Foundation
import TopSwitchCore

/// 只有原生切换器持锁时才会调用以下两个闭包。测试捕获构造完成的真实 CGEvent，绝不投递到系统。
private final class NativeEventCapture: @unchecked Sendable {
    var events: [CGEvent] = []
    var failAt: Int?
    var attempts = 0

    func makeSwitcher() -> NativeAppSwitcher {
        NativeAppSwitcher(makeEvent: { source, key, down in
            self.attempts += 1
            if self.attempts == self.failAt { return nil }
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.timestamp = 1 // 模拟很久以前构造的事件。
            return event
        }, post: { self.events.append($0) })
    }

    typealias Key = (Int64, CGEventType, CGEventFlags)

    func matches(_ expected: [Key]) -> Bool {
        guard events.count == expected.count else { return false }
        return zip(events, expected).allSatisfy { event, key in
            event.getIntegerValueField(.keyboardEventKeycode) == key.0 && event.type == key.1 &&
            event.flags == key.2 && event.getIntegerValueField(.eventSourceUserData) == NativeAppSwitcher.syntheticEventUserData
        }
    }
}

func runNativeSwitcherScenarios(_ check: (String, Bool) -> Void) {
    typealias Key = NativeEventCapture.Key
    let command: [Key] = [(55, .flagsChanged, .maskCommand)]
    let next: [Key] = [(48, .keyDown, .maskCommand), (48, .keyUp, .maskCommand)]
    let shift: CGEventFlags = [.maskCommand, .maskShift]
    let previous: [Key] = [(56, .flagsChanged, shift), (48, .keyDown, shift), (48, .keyUp, shift),
                           (56, .flagsChanged, .maskCommand)]
    let commit: [Key] = [(55, .flagsChanged, [])]
    let cancel: [Key] = [(53, .keyDown, .maskCommand), (53, .keyUp, .maskCommand)] + commit

    do {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        let requested = switcher.requestStep(.next)
        switcher.commit()
        switcher.cancel()
        switcher.resetIfNeeded()
        check("N01 向前步进与确认按键完整，重复结束不会重复松键", requested && capture.matches(command + next + commit))
    }
    do {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        switcher.step(.previous)
        switcher.step(.next)
        switcher.step(.previous)
        let beforeCancel = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        switcher.cancel()
        let keys = command + previous + next + previous + cancel
        let sources = Set(capture.events.map { $0.getIntegerValueField(.eventSourceStateID) })
        check("N02 正反交替只按一次 Command，Shift 成对释放，取消先发 Esc", capture.matches(keys) && sources.count == 1)
        let timestamps = capture.events.map(\.timestamp)
        check("N03 收尾使用提交时刻，保留起步和松键延迟",
              timestamps.count == keys.count && timestamps == timestamps.sorted() && timestamps[0] > 1 &&
              timestamps[1] - timestamps[0] >= 1_900_000 &&
              timestamps.suffix(3).allSatisfy { $0 >= beforeCancel } &&
              timestamps[keys.count - 1] - timestamps[keys.count - 2] >= 900_000)
    }
    do {
        let capture = NativeEventCapture()
        let switcher = NativeAppSwitcher(makeSource: { nil }, post: { capture.events.append($0) })
        let failed = !switcher.requestStep(.previous)
        switcher.resetIfNeeded()
        check("N04 私有事件源不可用时不产生任何按键", failed && capture.events.isEmpty)
    }
    for direction in [AppSwitchDirection.next, .previous] {
        let steps = direction == .next ? next : previous
        let safe = (1...(steps.count + 4)).allSatisfy { failure in
            let capture = NativeEventCapture()
            capture.failAt = failure
            let switcher = capture.makeSwitcher()
            guard !switcher.requestStep(direction) else { return false }
            switcher.resetIfNeeded()
            guard capture.events.isEmpty, capture.attempts == failure else { return false }
            capture.failAt = nil
            guard switcher.requestStep(direction) else { return false }
            switcher.commit()
            return capture.matches(command + steps + commit)
        }
        check(direction == .next ? "N05 首次正向 6 个构造点逐一失败，均无残留且可重试"
                                 : "N06 首次反向 8 个构造点逐一失败，均无残留且可重试", safe)
    }
    let failedDuringSession = (1...4).allSatisfy { offset in
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        guard switcher.requestStep(.next) else { return false }
        capture.failAt = capture.attempts + offset
        guard !switcher.requestStep(.previous) else { return false }
        switcher.commit()
        return capture.matches(command + next + cancel) && capture.attempts == capture.failAt
    }
    check("N07 已开启会话后反向步进构造失败，用预备事件立即取消", failedDuringSession)
    do {
        let capture = NativeEventCapture()
        var switcher: NativeAppSwitcher? = capture.makeSwitcher()
        switcher?.step(.next)
        switcher?.resetIfNeeded()
        switcher?.resetIfNeeded()
        switcher?.step(.previous)
        switcher = nil
        let first = command + next + cancel
        let second = command + previous + cancel
        check("N08 主动中断和释放实例都能取消选择，不遗留 Command", capture.matches(first + second))
    }
    do {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        DispatchQueue.concurrentPerform(iterations: 16) { _ in switcher.step(.previous) }
        switcher.commit()
        let steps = Array(repeating: previous, count: 16).flatMap { $0 }
        check("N09 并行请求串行提交，16 组 Shift 和 Tab 事件不交错", capture.matches(command + steps + commit))
    }
}
