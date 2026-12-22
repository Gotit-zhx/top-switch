import Foundation
import Testing

@testable import TopSwitchCore

@Suite("Endurance")
struct EnduranceTests {
    private static let hz = 120
    private static let batchFrames = 8 * hz
    private static let fullBatches = 3_600
    private static let smokeBatches = 64
    private static let frameNS: UInt64 = 1_000_000_000 / UInt64(hz)
    private static let normal = RecognizerConfig(swipeThresholdPt: 22)
    private static let disabled = RecognizerConfig(isEnabled: false)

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

            var phase: UInt64 = tick == 0 ? 1 : tick < 71 ? 4 : tick == 71 ? 8 : 0
            var momentum: UInt64 = tick < 72 ? 0 : tick == 72 ? 1 : tick < 119 ? 4 : 8
            var delta: Double = tick < 71 ? 2 : tick == 71 ? 0 : -10
            var continuous = true
            var synthetic = false
            var inside = true
            var appTrigger = false
            var bypass = false
            var active = false
            var config = normal
            var expected = ScrollDecision.consumeOnly

            switch scenario {
            case 0:
                inside = tick >= 30
                appTrigger = tick < 40
                expected = .passThrough
            case 1:
                if tick == 10 { expected = space }
            case 2, 3:
                let confirm = scenario == 2
                let finish = confirm ? 15 : 8
                if tick == finish { recognizer.resetAppSwitchState() }
                appTrigger = !confirm || tick < finish
                active = tick > 1 && tick < finish
                inside = tick < 4 || tick >= finish
                if tick < 2 {
                    delta = 11
                } else if tick >= finish {
                    delta = 28
                } else if tick == 10 || tick == 11 {
                    delta = -11
                } else {
                    delta = 0
                }
                if tick == 1 { expected = app }
                if confirm && tick == 11 { expected = reverse }
            case 4:
                phase = 0
                momentum = 0
                inside = tick <= 60
                continuous = tick > 0 && inside
                synthetic = continuous
                delta = tick == 0 ? 30 : 3
                if tick == 0 { expected = space }
                if !inside { expected = .passThrough }
            case 5:
                phase = tick == 0 ? 1 : tick == 1 ? 4 : tick == 2 ? 8 : 0
                momentum = tick < 3 ? 0 : tick == 3 ? 1 : tick == 119 ? 8 : 4
                synthetic = true
                delta = tick < 2 ? 4 : tick == 2 ? 0 : 28
                if tick == 3 { expected = space }
            case 6:
                bypass = tick < 18
                expected = .passThrough
            default:
                if tick == 1 { config = disabled }
                if tick > 0 && tick < 30 { expected = .passThrough }
                if tick == 29 { phase = 8 }
                if tick == 30 {
                    phase = 1
                    expected = space
                }
                delta = tick == 0 ? 9 : 24
            }

            let raw = delta * sign * (natural && continuous && !synthetic ? -1 : 1)
            let sample = ScrollSample(
                timestamp: Double(index) / Double(hz),
                scrollingDeltaX: horizontal ? raw : 0,
                scrollingDeltaY: horizontal ? 0 : raw,
                isContinuous: continuous,
                isDirectionInvertedFromDevice: natural,
                phaseRaw: phase,
                momentumPhaseRaw: momentum,
                isSyntheticEvent: synthetic,
                spaceTriggerMatched: !appTrigger,
                appSwitchTriggerHeld: appTrigger,
                bypassKeyHeld: bypass,
                isInMenuBar: inside,
                isAppSwitchSessionActive: active
            )
            let actual = recognizer.process(sample, config: config)
            if actual != expected { mismatches += 1 }
            switch actual {
            case .switchSpace: spaces += 1
            case .stepAppSwitcher: apps += 1
            default: break
            }
        }
    }

    @Test("Accelerated multi-hour 120 Hz recognizer replay produces zero state drift")
    func acceleratedEnduranceReplay() {
        let full = ProcessInfo.processInfo.environment["TOPSWITCH_ENDURANCE"] == "1"
        let batchCount = full ? Self.fullBatches : Self.smokeBatches
        var replay = Replay()
        for batch in 0..<batchCount {
            for frame in 0..<Self.batchFrames {
                replay.frame(batch * Self.batchFrames + frame)
            }
        }
        #expect(replay.mismatches == 0)
        #expect(replay.spaces == batchCount * 4)
        #expect(replay.apps == batchCount * 3)
    }

    @Test("Paced 120 Hz wall-clock replay produces zero mismatches")
    func pacedEnduranceReplay() {
        let full = ProcessInfo.processInfo.environment["TOPSWITCH_ENDURANCE"] == "1"
        let totalFrames = full ? Self.batchFrames : Self.hz
        var replay = Replay()
        let start = MonotonicClock.uptimeNanoseconds()
        for index in 0..<totalFrames {
            let deadline = start + UInt64(index) * Self.frameNS
            let current = MonotonicClock.uptimeNanoseconds()
            if current < deadline {
                Thread.sleep(forTimeInterval: Double(deadline - current) / 1e9)
            }
            replay.frame(index)
        }
        #expect(replay.mismatches == 0)
    }
}
