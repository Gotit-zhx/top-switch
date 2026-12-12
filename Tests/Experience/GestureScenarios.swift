import TopSwitchCore

// All times are milliseconds from an arbitrary origin. No events are posted to the OS.
private enum GestureFrame {
    case wheel, smooth, began, changed, stationary, ended, cancelled, momentum, momentumEnd

    var phase: UInt64 {
        switch self {
        case .began: return 1
        case .stationary: return 2
        case .changed: return 4
        case .ended: return 8
        case .cancelled: return 16
        default: return 0
        }
    }
}

private func frame(
    _ ms: Double, _ kind: GestureFrame, _ y: Double = 0, x: Double = 0,
    app: Bool = false, outside: Bool = false, active: Bool = false,
    synthetic: Bool = false, inverted: Bool = false, bypass: Bool = false, unmatched: Bool = false
) -> ScrollSample {
    ScrollSample(
        timestamp: ms / 1000,
        scrollingDeltaX: x, scrollingDeltaY: y,
        isContinuous: kind != .wheel, isDirectionInvertedFromDevice: inverted,
        phaseRaw: kind.phase,
        momentumPhaseRaw: kind == .momentum ? 4 : (kind == .momentumEnd ? 8 : 0),
        isSyntheticEvent: synthetic, spaceTriggerMatched: !app && !unmatched && !bypass,
        optionKeyHeld: app, bypassKeyHeld: bypass, isInMenuBar: !outside,
        isAppSwitchSessionActive: active
    )
}

private func directionMismatches() -> Int {
    var failures = 0
    for mask in 0..<256 {
        func bit(_ position: Int) -> Bool { mask & (1 << position) != 0 }
        let config = RecognizerConfig(
            invertWheelVertical: bit(0), invertWheelHorizontal: bit(1),
            invertSwipeVertical: bit(2), invertSwipeHorizontal: bit(3),
            invertAppSwitchWheelVertical: bit(4), invertAppSwitchWheelHorizontal: bit(5),
            invertAppSwitchSwipeVertical: bit(6), invertAppSwitchSwipeHorizontal: bit(7)
        )

        // Each bit represents a combination of target, physical device, and axis.
        for position in 0..<8 {
            let app = position >= 4
            let touch = position & 2 != 0
            let horizontal = position & 1 != 0
            for synthetic in touch ? [false] : [true, false] {
                for inverted in [true, false] {
                    for physical in [-30.0, 30.0] {
                        let raw = touch && inverted ? -physical : physical
                        let sample = frame(
                            0, touch || synthetic ? .began : .wheel,
                            horizontal ? 0 : raw, x: horizontal ? raw : 0,
                            app: app, synthetic: synthetic, inverted: inverted
                        )
                        let positive = (physical > 0) != bit(position)
                        let expected: ScrollDecision = app
                            ? .stepAppSwitcher(positive ? .previous : .next, consume: true)
                            : .switchSpace(positive ? .left : .right, consume: true)
                        if ScrollGestureRecognizer().process(sample, config: config) != expected {
                            failures += 1
                        }
                    }
                }
            }
        }
    }
    return failures
}

private func actionName(_ decision: ScrollDecision) -> String {
    switch decision {
    case .passThrough: return "透传"
    case .consumeOnly: return "拦截"
    case .stepAppSwitcher(let direction, _): return direction == .previous ? "上一个应用" : "下一个应用"
    case .switchSpace(let direction, let consume):
        return (direction == .left ? "左切" : "右切") + (consume ? "" : "并透传")
    }
}

func runGestureScenarios(_ check: (String, Bool) -> Void) {
    let left = ScrollDecision.switchSpace(.left, consume: true)
    let right = ScrollDecision.switchSpace(.right, consume: true)
    let previous = ScrollDecision.stepAppSwitcher(.previous, consume: true)
    let next = ScrollDecision.stepAppSwitcher(.next, consume: true)
    let pass = ScrollDecision.passThrough
    let consume = ScrollDecision.consumeOnly
    let standard = RecognizerConfig()

    func replay(_ name: String, _ samples: [ScrollSample], _ expected: [ScrollDecision],
                config: RecognizerConfig = RecognizerConfig()) {
        let recognizer = ScrollGestureRecognizer()
        let actual = samples.map { recognizer.process($0, config: config) }
        let trace = actual.map(actionName).joined(separator: " → ")
        let goal = expected.map(actionName).joined(separator: " → ")
        check(actual == expected ? name : "\(name) 实际 \(trace)，预期 \(goal)", actual == expected)
    }

    let mismatches = directionMismatches()
    check("G01 方向矩阵 12288 组，偏差 \(mismatches) 组", mismatches == 0)
    replay("G02 横向抖动边界", [
        frame(0, .wheel), frame(10, .wheel, x: 0.49), frame(20, .wheel, x: 0.50)
    ], [pass, pass, left])
    replay("G03 冷却边界与主动反向", [
        frame(0, .wheel, 1), frame(249, .wheel, 1), frame(250, .wheel, 1),
        frame(350, .wheel, -1), frame(600, .wheel, -1)
    ], [left, consume, left, consume, right])

    let longSwipe = ScrollGestureRecognizer()
    var frames = (0..<240).map { frame(Double($0) * 1000 / 120, $0 == 0 ? .began : .changed, 2) }
    frames.append(frame(2000, .ended))
    frames += (1...120).map { frame(2000 + Double($0) * 1000 / 120, .momentum, -30) }
    frames.append(frame(3010, .momentumEnd))
    var expected = Array(repeating: consume, count: frames.count)
    expected[10] = left
    let actual = frames.map { longSwipe.process($0, config: standard) }
    check("G04 持续滑动与惯性 362 帧", actual == expected && !longSwipe.hasActiveMenuBarTracking)

    for app in [false, true] {
        var failed: [String] = []
        for threshold in [8, 22, 60] {
            let config = RecognizerConfig(swipeThresholdPt: Double(threshold))
            let recognizer = ScrollGestureRecognizer()
            let before = recognizer.process(frame(0, .began, Double(threshold - 1), app: app), config: config)
            var distance = threshold
            var decision = recognizer.process(frame(10, .changed, 1, app: app), config: config)
            // If the configured value did not trigger, measure the actual threshold.
            while decision == consume && distance < 60 {
                distance += 1
                decision = recognizer.process(frame(Double(distance) * 10, .changed, 1, app: app), config: config)
            }
            if before != consume || distance != threshold || decision != (app ? previous : left) {
                failed.append("设为 \(threshold) pt，\(distance) pt 时\(actionName(decision))")
            }
        }
        let name = app ? "G06 应用切换阈值" : "G05 桌面切换阈值"
        check(([name] + failed).joined(separator: " "), failed.isEmpty)
    }

    replay("G07 网页滑动移入菜单栏", [
        frame(0, .began, 10, outside: true), frame(30, .changed, 30),
        frame(60, .ended), frame(70, .momentum, 60)
    ], [pass, pass, pass, pass])
    let zoom = [frame(0, .began, 10, app: true, outside: true), frame(30, .changed, 30, app: true)]
    replay("G08 Option 缩放移入菜单栏", zoom, [pass, pass])
    replay("G09 无相位缩放移入菜单栏", [
        frame(0, .smooth, 10, app: true, outside: true), frame(50, .smooth, 40, app: true)
    ], [pass, pass])
    replay("G10 合成缩放惯性移入菜单栏", [
        frame(0, .began, 5, app: true, outside: true, synthetic: true),
        frame(20, .ended, app: true, outside: true, synthetic: true),
        frame(30, .momentum, 60, app: true, synthetic: true)
    ], [pass, pass, pass])
    replay("G11 直接滚动切应用时网页滑动移入菜单栏", zoom, [pass, pass],
           config: RecognizerConfig(spaceSwitchModifier: .option, appSwitchModifier: []))
    replay("G12 网页滑动中途按下 Option 并移入菜单栏", [
        frame(0, .began, 10, outside: true), frame(30, .changed, 30, app: true)
    ], [pass, pass])

    // Mirror the recognizer reset performed by EventTapService on release or cancellation.
    for (name, keepOption) in [("G13 松键确认后继续原手势", false), ("G14 Esc 取消后继续原手势", true)] {
        let recognizer = ScrollGestureRecognizer()
        let first = recognizer.process(frame(0, .began, 30, app: true), config: standard)
        recognizer.resetAppSwitchState()
        let tail = recognizer.process(frame(50, .changed, 30, app: keepOption), config: standard)
        check("\(name) 余帧\(actionName(tail))", first == previous && (tail == pass || tail == consume))
    }
    let afterCancel = ScrollGestureRecognizer()
    let start = afterCancel.process(frame(0, .began, 30, app: true), config: standard)
    afterCancel.resetAppSwitchState()
    let end = afterCancel.process(frame(50, .ended, app: true), config: standard)
    let restart = afterCancel.process(frame(200, .began, -30, app: true), config: standard)
    check("G15 取消后重新起滑", start == previous && (end == pass || end == consume) && restart == next)
    replay("G16 已打开切换栏，移出菜单栏并反向", [
        frame(0, .wheel, 1, app: true), frame(100, .wheel, -1, app: true, outside: true, active: true)
    ], [previous, next])
    let guards: [(ScrollSample, RecognizerConfig)] = [
        (frame(0, .wheel, 1), RecognizerConfig(isEnabled: false)),
        (frame(0, .wheel, 1), RecognizerConfig(enableSpaceSwitching: false)),
        (frame(0, .wheel, 1, bypass: true), RecognizerConfig(scrollBypassModifier: .shift)),
        (frame(0, .wheel, 1, unmatched: true), RecognizerConfig(spaceSwitchModifier: .shift))
    ]
    let guarded = guards.map { ScrollGestureRecognizer().process($0.0, config: $0.1) }
    check("G17 关闭、跳过与不匹配", guarded.allSatisfy { $0 == pass })
    replay("G18 应用切换去抖边界", [
        frame(0, .wheel, 1, app: true), frame(79, .wheel, 1, app: true, active: true),
        frame(81, .wheel, 1, app: true, active: true)
    ], [previous, consume, previous])
    replay("G19 关闭拦截", [
        frame(0, .began, 10), frame(20, .changed, 12), frame(30, .ended), frame(40, .momentum, 60)
    ], [pass, .switchSpace(.left, consume: false), pass, pass], config: RecognizerConfig(consumeScrollEvent: false))

    let cancel = ScrollGestureRecognizer()
    let aborted = [
        frame(0, .began, 5, synthetic: true), frame(10, .cancelled, synthetic: true),
        frame(20, .momentum, 60, synthetic: true)
    ].map { cancel.process($0, config: standard) }
    check("G20 已取消合成手势的惯性\(actionName(aborted[2]))", aborted.allSatisfy { $0 == consume || $0 == pass })
    for app in [false, true] {
        replay(app ? "G22 合成惯性补选应用一次" : "G21 合成惯性补切桌面一次", [
            frame(0, .began, 5, app: app, synthetic: true),
            frame(10, .ended, app: app, synthetic: true),
            frame(20, .momentum, 60, app: app, synthetic: true),
            frame(420, .momentum, 60, app: app, active: app, synthetic: true)
        ], [consume, consume, app ? previous : left, consume])
    }
    replay("G23 应用切换的静止帧", [
        frame(0, .began, 50, app: true), frame(10, .stationary, app: true, active: true),
        frame(20, .stationary, app: true, active: true)
    ], [previous, consume, consume])
    let reset = [false, true].map { app in
        let recognizer = ScrollGestureRecognizer()
        let first = recognizer.process(frame(0, .began, 20, app: app), config: standard)
        recognizer.reset()
        let tail = recognizer.process(frame(20, .changed, 2, app: app), config: standard)
        return first == consume && (tail == pass || tail == consume)
    }
    check("G24 暂停后重新启用不累加旧位移", reset.allSatisfy { $0 })
}
