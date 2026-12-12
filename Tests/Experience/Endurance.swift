import Foundation
import TopSwitchCore

// 同一个识别器跨批次复用。输入时间按 120 Hz 单调递增，每批 8 个连续的 1 秒情景。
// 计时包含样本构造、识别和逐帧校验，不含 SwiftPM 构建、系统监听与桌面动画。
private let hz = 120
private let batchFrames = 8 * hz
private let batches = 3_600
private let frameNS: UInt64 = 1_000_000_000 / UInt64(hz)
private let normal = RecognizerConfig(swipeThresholdPt: 22)
private let disabled = RecognizerConfig(isEnabled: false)

private func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

private func percentile(_ sorted: [UInt64], _ p: Int) -> UInt64 {
    sorted[(sorted.count * p + 99) / 100 - 1]
}

private struct Replay {
    let recognizer = ScrollGestureRecognizer()
    var mismatches = 0
    var spaces = 0
    var apps = 0

    mutating func frame(_ index: Int) {
        let batch = index / batchFrames
        let scenario = index % batchFrames / hz
        let tick = index % hz
        let horizontal = batch & 2 != 0
        let natural = batch & 4 != 0
        let sign: Double = batch.isMultiple(of: 2) ? 1 : -1
        let space = ScrollDecision.switchSpace(sign > 0 ? .left : .right, consume: true)
        let app = ScrollDecision.stepAppSwitcher(sign > 0 ? .previous : .next, consume: true)
        let reverse = ScrollDecision.stepAppSwitcher(sign > 0 ? .next : .previous, consume: true)

        // 与识别器接口一致，使用 NSEvent.Phase 原始值。前 72 帧手势，后 48 帧惯性。
        var phase: UInt64 = tick == 0 ? 1 : tick < 71 ? 4 : tick == 71 ? 8 : 0
        var momentum: UInt64 = tick < 72 ? 0 : tick == 72 ? 1 : tick < 119 ? 4 : 8
        var delta: Double = tick < 71 ? 2 : tick == 71 ? 0 : -10
        var continuous = true, synthetic = false, inside = true
        var option = false, bypass = false, active = false
        var config = normal
        var expected = ScrollDecision.consumeOnly
        switch scenario {
        case 0: // 窗口内开始缩放，中途移入菜单栏并松开修饰键。
            inside = tick >= 30
            option = tick < 40
            expected = .passThrough
        case 1: // 11 × 2 pt 达阈值，余滑和反向惯性不再切换。
            if tick == 10 { expected = space }
        case 2, 3: // 选中并移出菜单栏。分别模拟反向后松键确认，以及保持 Option 时取消。
            let confirm = scenario == 2
            let finish = confirm ? 15 : 8
            if tick == finish { recognizer.resetAppSwitchState() }
            option = !confirm || tick < finish
            active = tick > 1 && tick < finish
            inside = tick < 4 || tick >= finish
            if tick < 2 { delta = 11 }
            else if tick >= finish { delta = 28 }
            else if tick == 10 || tick == 11 { delta = -11 }
            else { delta = 0 }
            if tick == 1 { expected = app }
            if confirm && tick == 11 { expected = reverse }
        case 4: // 一格物理滚轮加半秒平滑回声，随后光标离开菜单栏。
            phase = 0
            momentum = 0
            inside = tick <= 60
            continuous = tick > 0 && inside
            synthetic = continuous
            delta = tick == 0 ? 30 : 3
            if tick == 0 { expected = space }
            if !inside { expected = .passThrough }
        case 5: // 平滑滚轮主动位移不足，第一帧惯性补切一次。
            phase = tick == 0 ? 1 : tick == 1 ? 4 : tick == 2 ? 8 : 0
            momentum = tick < 3 ? 0 : tick == 3 ? 1 : tick == 119 ? 8 : 4
            synthetic = true
            delta = tick < 2 ? 4 : tick == 2 ? 0 : 28
            if tick == 3 { expected = space }
        case 6: // 按住跳过键起手，随后释放，不接管本次手势。
            bypass = tick < 18
            expected = .passThrough
        default: // 途中暂停、恢复，余帧透传。新起手才允许切换。
            if tick == 1 { config = disabled }
            if tick > 0 && tick < 30 { expected = .passThrough }
            if tick == 29 { phase = 8 }
            if tick == 30 { phase = 1; expected = space }
            delta = tick == 0 ? 9 : 24
        }
        let raw = delta * sign * (natural && continuous && !synthetic ? -1 : 1)
        let sample = ScrollSample(
            timestamp: Double(index) / Double(hz),
            scrollingDeltaX: horizontal ? raw : 0, scrollingDeltaY: horizontal ? 0 : raw,
            isContinuous: continuous, isDirectionInvertedFromDevice: natural,
            phaseRaw: phase, momentumPhaseRaw: momentum, isSyntheticEvent: synthetic,
            spaceTriggerMatched: !option, optionKeyHeld: option, bypassKeyHeld: bypass,
            isInMenuBar: inside, isAppSwitchSessionActive: active
        )
        let actual = recognizer.process(sample, config: config)
        if actual != expected {
            if mismatches < 5 { print("DIFF 第 \(index) 帧，情景 \(scenario)，预期 \(expected)，实际 \(actual)") }
            mismatches += 1
        }
        switch actual {
        case .switchSpace: spaces += 1
        case .stepAppSwitcher: apps += 1
        default: break
        }
    }
}

private func accelerated() -> Int {
    var replay = Replay()
    var durations = [UInt64]()
    durations.reserveCapacity(batches)
    let start = now()
    for batch in 0..<batches {
        let before = now()
        for frame in 0..<batchFrames { replay.frame(batch * batchFrames + frame) }
        durations.append(now() - before)
    }
    let elapsed = Double(now() - start) / 1e9
    durations.sort()
    print("加速回放 \(batchFrames * batches) 帧，模拟 120 Hz × 8 小时，偏差 \(replay.mismatches) 帧")
    print("桌面切换请求 \(replay.spaces) 次，应用步进请求 \(replay.apps) 次")
    print(String(format: "实际回放耗时 %.3f 秒，%d 批 × %d 帧，单批 P50 %.2f 微秒，P99 %.2f 微秒",
                 elapsed, batches, batchFrames, Double(percentile(durations, 50)) / 1e3,
                 Double(percentile(durations, 99)) / 1e3))
    return replay.mismatches
}

private func paced() -> Int {
    // 按实际时钟送入一批固定时间戳样本。调度延迟只描述此进程，不代表设备或系统交互延迟。
    var replay = Replay()
    var late = 0
    let start = now()
    for index in 0..<batchFrames {
        let deadline = start + UInt64(index) * 1_000_000_000 / UInt64(hz)
        let current = now()
        if current < deadline { Thread.sleep(forTimeInterval: Double(deadline - current) / 1e9) }
        if now() >= deadline + frameNS { late += 1 }
        replay.frame(index)
    }
    print(String(format: "120 Hz 定时回放 %d 帧，实际耗时 %.3f 秒，偏差 %d 帧，调度迟到一帧以上 %d 次",
                 batchFrames, Double(now() - start) / 1e9, replay.mismatches, late))
    return replay.mismatches
}

let failures = accelerated() + paced()
print("仅覆盖内存中识别器的决策。未运行 8 小时真实监听，未测原生切换延迟与功耗。")
if failures > 0 { exit(1) }
