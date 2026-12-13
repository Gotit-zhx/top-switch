import CoreGraphics
import TopSwitchCore

/// 对连续手势的归属、取消后首个新手势及多屏接缝做双向回归。
func runExtraGestureScenarios(_ check: (String, Bool) -> Void) {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig()
    let previous = ScrollDecision.stepAppSwitcher(.previous, consume: true)
    let next = ScrollDecision.stepAppSwitcher(.next, consume: true)

    @discardableResult
    func scroll(_ time: Double, _ phase: UInt64, _ dy: Double, app: Bool = true, inside: Bool = true,
                active: Bool = false, synthetic: Bool = false, momentum: UInt64 = 0, bypass: Bool = false) -> ScrollDecision {
        recognizer.process(ScrollSample(
            timestamp: time, scrollingDeltaY: dy, isContinuous: true,
            phaseRaw: phase, momentumPhaseRaw: momentum, isSyntheticEvent: synthetic,
            spaceTriggerMatched: !app, optionKeyHeld: app, bypassKeyHeld: bypass,
            isInMenuBar: inside, isAppSwitchSessionActive: active
        ), config: config)
    }

    scroll(0, 1, 10, app: false)
    let changedMode = scroll(0.01, 4, 30)
    let changedBack = scroll(0.02, 4, 30, app: false)
    check("F01 中途切换目标再改回，不产生额外动作", changedMode == .passThrough && changedBack == .passThrough)

    recognizer.reset()
    let initial = scroll(0, 0, 40)
    recognizer.resetAppSwitchState()
    let tail = scroll(0.05, 0, 40, app: false)
    let fresh = scroll(0.40, 0, -40)
    check("F02 无相位手势取消后区分余滑与新滑动", initial == previous && tail == .consumeOnly && fresh == next)

    recognizer.reset()
    scroll(0, 1, 25, synthetic: true)
    scroll(0.02, 8, 0, active: true, synthetic: true)
    recognizer.resetAppSwitchState()
    let delayed = scroll(0.04, 0, 60, synthetic: true, momentum: 1)
    scroll(0.05, 0, 0, synthetic: true, momentum: 8)
    check("F03 抬手后取消，再收到合成惯性", delayed == .consumeOnly && !recognizer.hasActiveMenuBarTracking)

    recognizer.reset()
    scroll(0, 1, 5, inside: false)
    let fastPath = recognizer.isTrackingOutsideMenuBarGesture
    scroll(0.01, 8, 0, inside: false)
    let reopened = scroll(0.02, 1, 22)
    let outside = scroll(0.03, 4, -22, inside: false, active: true)
    check("F04 窗口滚动放行，新手势可在菜单栏起滑后移出连续选应用", fastPath && reopened == previous && outside == next)

    recognizer.reset()
    scroll(0, 1, 5, synthetic: true)
    scroll(0.01, 16, 0, synthetic: true)
    let cancelled = scroll(0.02, 0, 50, synthetic: true, momentum: 1)
    check("F05 已取消的平滑滚轮不借惯性切应用", cancelled == .passThrough && scroll(0.03, 1, -25) == next)

    recognizer.reset()
    scroll(0, 8, 0, synthetic: true)
    let orphan = scroll(0.01, 0, 25, synthetic: true, momentum: 1)
    let missingBegan = scroll(0.02, 4, 22)
    check("F06 孤立结束帧与惯性不触发，缺少起始帧的有效滑动可用", orphan == .passThrough && missingBegan == previous)

    recognizer.reset()
    let fast = scroll(0, 1, 55)
    let stopped = scroll(0.01, 4, 0, active: true)
    let reverse = scroll(0.02, 4, -22, active: true)
    check("F07 大位移后停住不跳选，反向一格立即响应", fast == previous && stopped == .consumeOnly && reverse == next)

    recognizer.reset()
    let wheel = ScrollSample(timestamp: 0, scrollingDeltaY: 1, isContinuous: false, optionKeyHeld: true, isInMenuBar: true)
    _ = recognizer.process(wheel, config: config)
    recognizer.resetAppSwitchState()
    let echo = scroll(0.05, 0, 50, app: false, synthetic: true)
    let touch = scroll(0.06, 1, 22, app: false)
    check("F08 切应用后平滑滚轮回声不切桌面，真实新手势可用",
          echo == .consumeOnly && touch == .switchSpace(.left, consume: true))

    recognizer.reset()
    scroll(0, 1, 10, bypass: true)
    let bypassed = scroll(0.01, 4, 30)
    let deliberate = scroll(0.02, 1, 30)
    check("F09 松开跳过键不接管同一手势，新起手即恢复", bypassed == .passThrough && deliberate == previous)

    let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let right = CGRect(x: 1440, y: -50, width: 1920, height: 900)
    let screens = [main, right].map { ScreenDescriptor(cocoaFrame: $0, visibleFrame: $0) }
    let regions = MenuBarHitTester.regions(from: screens)
    func hit(_ x: CGFloat, _ y: CGFloat) -> Bool {
        MenuBarHitTester.isPointInMenuBar(CGPoint(x: x, y: y), regions: regions)
    }
    check("F10 横排错位屏幕半点接缝及外侧顶角",
          !hit(1439.5, 60) && hit(1440, 60) && hit(3360, 50) && hit(1439.5, 0))

    recognizer.reset()
    scroll(0, 1, 28, synthetic: true)
    scroll(0.01, 8, 0, active: true, synthetic: true)
    recognizer.resetAppSwitchState()
    let desktop = scroll(0.03, 1, 22, app: false)
    scroll(0.04, 0, 0, synthetic: true, momentum: 8)
    let sameSwipe = scroll(0.24, 4, 25, app: false)
    check("F11 合成惯性结束不能解除新触控板手势的单次切换限制",
          desktop == .switchSpace(.left, consume: true) && sameSwipe == .consumeOnly)

    recognizer.reset()
    scroll(0, 1, 1)
    let stray = scroll(0.01, 0, 50, synthetic: true, momentum: 4)
    let realStep = scroll(0.02, 4, 21)
    check("F12 合成惯性不代替触控板选应用，也不清空真实位移", stray == .passThrough && realStep == previous)

    recognizer.reset()
    scroll(0, 1, 5, synthetic: true)
    scroll(0.01, 8, 0, synthetic: true)
    scroll(0.02, 0, 0, app: false, momentum: 8)
    let fallback = scroll(0.03, 0, -25, synthetic: true, momentum: 1)
    check("F13 硬件惯性结束不能截断平滑滚轮的有效惯性补选", fallback == next)

    // 通过关闭状态的采样调用与 EventTap 暂停时相同的 interrupt()。
    func pause() {
        let sample = ScrollSample(timestamp: 0.01, isContinuous: true, isInMenuBar: true)
        _ = recognizer.process(sample, config: RecognizerConfig(isEnabled: false))
    }

    recognizer.reset()
    scroll(0, 1, 28)
    pause()
    let resumed = scroll(0.1, 4, 26, app: false)
    let restart = scroll(0.12, 1, -22, app: false)
    check("F14 暂停时松开 Option，恢复后余滑不切桌面，新起手可切换",
          resumed == .passThrough && restart == .switchSpace(.right, consume: true))

    recognizer.reset()
    scroll(0, 1, 20, app: false)
    pause()
    let held = scroll(0.03, 4, 25)
    scroll(0.04, 8, 0)
    let partial = scroll(0.05, 4, 2)
    let complete = scroll(0.06, 4, 20)
    check("F15 暂停时换键不切应用，抬手后允许缺少起始帧的新手势且不继承旧位移",
          held == .passThrough && partial == .consumeOnly && complete == previous)

    recognizer.reset()
    scroll(0, 0, 40)
    pause()
    let smoothTail = scroll(0.03, 0, -50)
    let smoothRestart = scroll(0.4, 0, -40)
    check("F16 无相位滚动暂停后不接管余滑，空闲后恢复", smoothTail == .passThrough && smoothRestart == next)

    recognizer.reset()
    scroll(0, 1, 12)
    pause()
    recognizer.reset()
    check("F17 显式重置清除中断手势边界", scroll(0.02, 4, 22) == previous)

    let left = ScrollDecision.switchSpace(.left, consume: true)
    for interrupted in [false, true] {
        recognizer.reset()
        let first = scroll(0, 1, 38, app: false)
        if interrupted { pause() }
        let later = [1.0, 12.6, 60, 600].map { scroll($0, 4, 38, app: false) }
        check(interrupted ? "F19 中断后只收到 changed 也能恢复" : "F18 丢失结束帧后只收到 changed 也能恢复",
              first == left && later.allSatisfy { $0 == left })
    }

    recognizer.reset()
    scroll(0, 1, 38, app: false)
    let continuous = (1...6).map { scroll(Double($0) * 0.5, 4, 38, app: false) }
    let briefPause = scroll(3.79, 4, 38, app: false)
    let newSwipe = scroll(4.60, 4, 38, app: false)
    let inertia = scroll(6, 0, 38, app: false, momentum: 4)
    check("F20 持续滑动中短停、800ms 空闲边界与迟到的惯性",
          continuous.allSatisfy { $0 == .consumeOnly } && briefPause == .consumeOnly
            && newSwipe == left && inertia == .consumeOnly)

    recognizer.reset()
    scroll(0, 1, 20, app: false)
    let small = scroll(1, 4, 2, app: false)
    check("F21 空闲后不继承未达阈值的位移", small == .consumeOnly && scroll(1.01, 4, 20, app: false) == left)

    recognizer.reset()
    scroll(0, 1, 38)
    recognizer.resetAppSwitchState()
    let suppressed = scroll(0.5, 4, 38, app: false)
    check("F22 取消后短暂停顿仍算余滑，长时间空闲后可重新选应用",
          suppressed == .consumeOnly && scroll(1.5, 4, -38) == next)

    recognizer.reset()
    scroll(0, 1, 38, app: false, inside: false)
    let outsideAgain = scroll(10, 4, 38, app: false, inside: false)
    let entering = scroll(10.1, 4, 38, app: false)
    check("F23 空闲后在窗口内继续滚动，滑入菜单栏仍透传",
          outsideAgain == .passThrough && entering == .passThrough && scroll(11.1, 4, 38, app: false) == left)

    recognizer.reset()
    scroll(0, 1, 22, app: false)
    let cancelledElsewhere = scroll(0.1, 16, 0, app: false, synthetic: true)
    let sameTouch = scroll(0.25, 4, 25, app: false)
    let freshSmooth = scroll(0.3, 1, -20, synthetic: true)
    check("F24 异源取消不解除本次手势的单切限制，另一起手仍可立即接管",
          cancelledElsewhere == .passThrough && sameTouch == .consumeOnly && freshSmooth == next)

    recognizer.reset()
    scroll(0, 1, 18)
    let otherStream = scroll(0.02, 0, -60, synthetic: true)
    let step = scroll(0.03, 4, 4)
    let strayDuringSelection = scroll(0.15, 4, -30, active: true, synthetic: true)
    let reverseStep = scroll(0.16, 4, -22, active: true)
    check("F25 无相位回声不串用位移，选应用时拦下异源余帧且不跳选",
          otherStream == .passThrough && step == previous && strayDuringSelection == .consumeOnly && reverseStep == next)

    recognizer.reset()
    scroll(0, 1, 5, app: false, inside: false, synthetic: true)
    scroll(0.05, 1, 1, app: false)
    scroll(0.06, 4, 5, app: false, inside: false, synthetic: true)
    scroll(0.07, 8, 0, app: false)
    let incoming = scroll(0.08, 4, 30, app: false, synthetic: true)
    let incomingInertia = scroll(0.09, 0, 30, app: false, synthetic: true, momentum: 1)
    let explicitStart = scroll(0.1, 1, 30, app: false, synthetic: true)
    check("F26 异源起手并结束后仍透传窗口滚动及其惯性，新起手可用",
          incoming == .passThrough && incomingInertia == .passThrough && explicitStart == left)

    recognizer.reset()
    scroll(0, 0, 5, app: false, inside: false, synthetic: true)
    scroll(0.01, 1, 1, app: false)
    scroll(0.02, 16, 0, app: false)
    let shortGap = scroll(0.29, 0, 30, app: false, synthetic: true)
    let anotherTail = scroll(0.58, 0, 30, app: false, synthetic: true)
    let longGap = scroll(0.89, 0, 30, app: false, synthetic: true)
    check("F27 异源取消不改变无相位余帧归属，超过 300 ms 空闲后恢复",
          shortGap == .passThrough && anotherTail == .passThrough && longGap == left)

    recognizer.reset()
    scroll(0, 1, 5, app: false, inside: false)
    scroll(0.01, 1, 1, app: false, synthetic: true)
    scroll(0.02, 8, 0, app: false, synthetic: true)
    scroll(0.03, 0, 0, app: false, synthetic: true, momentum: 8)
    let hardwareTail = scroll(0.79, 4, 30, app: false)
    let missingStart = scroll(1.60, 4, 30, app: false)
    check("F28 合成惯性结束不解除窗口触控板归属，超过 800 ms 仍允许缺起始帧的手势",
          hardwareTail == .passThrough && missingStart == left)

    recognizer.reset()
    scroll(0, 1, 5, app: false, inside: false, synthetic: true)
    let detent = ScrollSample(timestamp: 0.05, scrollingDeltaY: 1, isContinuous: false, isInMenuBar: true)
    let triggered = recognizer.process(detent, config: config)
    let residual = scroll(0.4, 4, 30, app: false, synthetic: true)
    check("F29 独立滚轮刻度可切换，窗口内已透传的平滑滚动移入菜单栏后不会再切一次",
          triggered == left && residual == .passThrough)
}
