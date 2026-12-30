import CoreGraphics
import Darwin
import Foundation
import Testing
import os

@testable import TopSwitchCore

private enum ThreadAllocProfiler {
    typealias MallocLoggerFn = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

    private struct State {
        var active: Int32 = 0
        var count: Int64 = 0
        var targetThreadBits: UInt = 0
        var prev: MallocLoggerFn?
    }

    private struct StateStorage: @unchecked Sendable {
        let ptr: UnsafeMutablePointer<State>
    }

    private static let lock = OSAllocatedUnfairLock()
    // Immutable raw-pointer storage avoids Swift debug exclusivity checks (`swift_beginAccess`)
    // inside the process-wide `malloc_logger` hook when other test threads allocate concurrently.
    private static let storage: StateStorage = {
        let ptr = UnsafeMutablePointer<State>.allocate(capacity: 1)
        ptr.initialize(to: State())
        return StateStorage(ptr: ptr)
    }()

    private static let logger: MallocLoggerFn = { typeFlags, a1, a2, a3, res, frames in
        let state = storage.ptr
        if let prev = state.pointee.prev { prev(typeFlags, a1, a2, a3, res, frames) }
        if state.pointee.active != 0 && (typeFlags & 2) != 0,
            UInt(bitPattern: pthread_self()) == state.pointee.targetThreadBits
        {
            state.pointee.count &+= 1
        }
    }

    static func countAllocations(_ body: () -> Void) -> UInt64? {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger") else { return nil }
        let loggerPtr = sym.assumingMemoryBound(to: MallocLoggerFn?.self)
        let state = storage.ptr
        lock.lock()
        defer { lock.unlock() }
        state.pointee.targetThreadBits = UInt(bitPattern: pthread_self())
        state.pointee.count = 0
        let previous = loggerPtr.pointee
        state.pointee.prev = previous
        OSMemoryBarrier()
        state.pointee.active = 1
        OSMemoryBarrier()
        loggerPtr.pointee = logger
        body()
        state.pointee.active = 0
        OSMemoryBarrier()
        loggerPtr.pointee = previous
        OSMemoryBarrier()
        return UInt64(max(0, state.pointee.count))
    }
}

@Suite("ScrollGestureRecognizer")
struct ScrollGestureRecognizerTests {
    private enum GestureFrame {
        case wheel
        case smooth
        case began
        case changed
        case stationary
        case ended
        case cancelled
        case momentum
        case momentumEnd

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
        _ ms: Double,
        _ kind: GestureFrame,
        _ y: Double = 0,
        x: Double = 0,
        app: Bool = false,
        outside: Bool = false,
        active: Bool = false,
        synthetic: Bool = false,
        inverted: Bool = false,
        bypass: Bool = false,
        unmatched: Bool = false
    ) -> ScrollSample {
        ScrollSample(
            timestamp: ms / 1000,
            scrollingDeltaX: x,
            scrollingDeltaY: y,
            isContinuous: kind != .wheel,
            isDirectionInvertedFromDevice: inverted,
            phaseRaw: kind.phase,
            momentumPhaseRaw: kind == .momentum ? 4 : (kind == .momentumEnd ? 8 : 0),
            isSyntheticEvent: synthetic,
            spaceTriggerMatched: !app && !unmatched && !bypass,
            appSwitchTriggerHeld: app,
            bypassKeyHeld: bypass,
            isInMenuBar: !outside,
            isAppSwitchSessionActive: active
        )
    }

    @Test("Quartz ScrollFrame unit extraction stays isolated across discrete, touch, and fixed-point fallback")
    func quartzScrollFrameUnits() throws {
        let discrete = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -40, wheel2: 0, wheel3: 0)
        )
        discrete.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        discrete.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -40)
        discrete.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: 0.25)
        let discreteFrame = ScrollFrame(discrete)
        #expect(!discreteFrame.header.continuous)
        #expect(discreteFrame.delta.y == 0.25)

        let touch = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 20, wheel2: 0, wheel3: 0)
        )
        touch.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        touch.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(CGScrollPhase.began.rawValue))
        touch.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 20)
        touch.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: -1.0)
        let touchFrame = ScrollFrame(touch)
        #expect(touchFrame.header.continuous)
        #expect(touchFrame.delta.y == 20)

        let fixedFallback = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0)
        )
        fixedFallback.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        fixedFallback.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
        fixedFallback.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -0.75)
        let fallbackFrame = ScrollFrame(fixedFallback)
        #expect(fallbackFrame.delta.y == -0.75)
    }

    @Test("Exhaustive 12,288-case direction inversion matrix (G01)")
    func directionMatrix12288() {
        var failures = 0
        for mask in 0..<256 {
            func bit(_ position: Int) -> Bool { mask & (1 << position) != 0 }
            let config = RecognizerConfig(
                invertWheelVertical: bit(0),
                invertWheelHorizontal: bit(1),
                invertSwipeVertical: bit(2),
                invertSwipeHorizontal: bit(3),
                invertAppSwitchWheelVertical: bit(4),
                invertAppSwitchWheelHorizontal: bit(5),
                invertAppSwitchSwipeVertical: bit(6),
                invertAppSwitchSwipeHorizontal: bit(7)
            )
            for position in 0..<8 {
                let app = position >= 4
                let touch = position & 2 != 0
                let horizontal = position & 1 != 0
                for synthetic in touch ? [false] : [true, false] {
                    for inverted in [true, false] {
                        for physical in [-30.0, 30.0] {
                            let raw = touch && inverted ? -physical : physical
                            let sample = frame(
                                0,
                                touch || synthetic ? .began : .wheel,
                                horizontal ? 0 : raw,
                                x: horizontal ? raw : 0,
                                app: app,
                                synthetic: synthetic,
                                inverted: inverted
                            )
                            let positive = (physical > 0) != bit(position)
                            let expected: ScrollDecision =
                                app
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
        #expect(failures == 0)
    }

    @Test("Wheel cooldown, horizontal threshold, detent bounce, and fixedPt noise guards (G02-G03)")
    func wheelCooldownAndReboundGuards() {
        let left = ScrollDecision.switchSpace(.left, consume: true)
        let right = ScrollDecision.switchSpace(.right, consume: true)

        // G02: horizontal jitter boundary
        let jitter = ScrollGestureRecognizer()
        #expect(jitter.process(frame(0, .wheel), config: RecognizerConfig()) == .passThrough)
        #expect(jitter.process(frame(10, .wheel, x: 0.49), config: RecognizerConfig()) == .passThrough)
        #expect(jitter.process(frame(20, .wheel, x: 0.50), config: RecognizerConfig()) == left)

        // G03: cooldown boundary & opposite direction
        let cool = ScrollGestureRecognizer()
        let seq = [
            frame(0, .wheel, 1),
            frame(249, .wheel, 1),
            frame(250, .wheel, 1),
            frame(350, .wheel, -1),
            frame(600, .wheel, -1)
        ]
        #expect(
            seq.map { cool.process($0, config: RecognizerConfig()) } == [left, .consumeOnly, left, .consumeOnly, right])

        // Rebound: discrete wheel suppresses Mos phaseless echo and weak opposite detent bounce
        let rebound = ScrollGestureRecognizer()
        let config = RecognizerConfig(wheelCooldownSeconds: 0.25)
        let verticalWithNoiseX = ScrollSample(
            timestamp: 1.0,
            scrollingDeltaX: 0.0,
            scrollingDeltaY: -1.0,
            fixedPtDeltaX: 2.0,
            fixedPtDeltaY: -0.1,
            isContinuous: false,
            isInMenuBar: true
        )
        #expect(rebound.process(verticalWithNoiseX, config: config) == right)
        #expect(
            rebound.process(
                ScrollSample(timestamp: 1.12, scrollingDeltaY: -1.0, isContinuous: false, isInMenuBar: true),
                config: config)
                == .consumeOnly
        )
        #expect(
            rebound.process(
                ScrollSample(timestamp: 1.27, scrollingDeltaY: 1.0, isContinuous: false, isInMenuBar: true),
                config: config)
                == .consumeOnly
        )

        // Phaseless opposite rebound tail is cleared and cannot accumulate across guard
        rebound.reset()
        #expect(
            rebound.process(
                ScrollSample(
                    timestamp: 5.00, scrollingDeltaY: -25.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true),
                config: config)
                == right
        )
        #expect(
            rebound.process(
                ScrollSample(
                    timestamp: 5.36, scrollingDeltaY: 25.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true),
                config: config)
                == .consumeOnly
        )
        #expect(
            rebound.process(
                ScrollSample(timestamp: 5.47, scrollingDeltaY: 2.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true),
                config: config)
                == .consumeOnly
        )
    }

    @Test("Synthetic phased smooth-scroll follows wheel inversion and triggers momentum fallback once (G20-G22)")
    func syntheticSmoothScrollAndMomentumFallback() {
        let recognizer = ScrollGestureRecognizer()
        let config = RecognizerConfig(
            invertWheelVertical: true,
            wheelCooldownSeconds: 0.25,
            swipeThresholdPt: 45.0
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.00, scrollingDeltaY: -5.0, isContinuous: true, phaseRaw: 1, isSyntheticEvent: true,
                    isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.01, scrollingDeltaY: -4.0, isContinuous: true, phaseRaw: 4, isSyntheticEvent: true,
                    isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.05, scrollingDeltaY: 0.0, isContinuous: true, phaseRaw: 8, isSyntheticEvent: true,
                    isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.06, scrollingDeltaY: -120.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 1,
                    isSyntheticEvent: true, isInMenuBar: true),
                config: config
            ) == .switchSpace(.left, consume: true)
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.08, scrollingDeltaY: -80.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 4,
                    isSyntheticEvent: true, isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 5.45, scrollingDeltaY: 0.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 8,
                    isSyntheticEvent: true, isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )

        // Real hardware trackpad never triggers on momentum
        recognizer.reset()
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 8.00, scrollingDeltaY: -5.0, isContinuous: true, isDirectionInvertedFromDevice: true,
                    phaseRaw: 1, isSyntheticEvent: false, isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 8.02, scrollingDeltaY: 0.0, isContinuous: true, isDirectionInvertedFromDevice: true,
                    phaseRaw: 8, isSyntheticEvent: false, isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )
        #expect(
            recognizer.process(
                ScrollSample(
                    timestamp: 8.03, scrollingDeltaY: -150.0, isContinuous: true, isDirectionInvertedFromDevice: true,
                    phaseRaw: 0, momentumPhaseRaw: 1, isSyntheticEvent: false, isInMenuBar: true),
                config: config
            ) == .consumeOnly
        )

        // G20: cancelled synthetic gesture never triggers on momentum
        let cancel = ScrollGestureRecognizer()
        let aborted = [
            frame(0, .began, 5, synthetic: true),
            frame(10, .cancelled, synthetic: true),
            frame(20, .momentum, 60, synthetic: true)
        ].map { cancel.process($0, config: RecognizerConfig()) }
        #expect(aborted.allSatisfy { $0 == .consumeOnly || $0 == .passThrough })

        // G21 / G22: synthetic momentum fallback for space & app switching
        for app in [false, true] {
            let rec = ScrollGestureRecognizer()
            let decisions = [
                frame(0, .began, 5, app: app, synthetic: true),
                frame(10, .ended, app: app, synthetic: true),
                frame(20, .momentum, 60, app: app, synthetic: true),
                frame(420, .momentum, 60, app: app, active: app, synthetic: true)
            ].map { rec.process($0, config: RecognizerConfig()) }
            let expected: ScrollDecision =
                app
                ? .stepAppSwitcher(.previous, consume: true)
                : .switchSpace(.left, consume: true)
            #expect(decisions == [.consumeOnly, .consumeOnly, expected, .consumeOnly])
        }
    }

    @Test("Sustained swipe, thresholds, outside-drift protection, guards, and resets (G04-G19, G23-G24)")
    func sustainedSwipeThresholdsAndGuards() {
        let standard = RecognizerConfig()
        let left = ScrollDecision.switchSpace(.left, consume: true)
        let previous = ScrollDecision.stepAppSwitcher(.previous, consume: true)
        let next = ScrollDecision.stepAppSwitcher(.next, consume: true)

        // G04: 362-frame sustained swipe + reverse momentum
        let longSwipe = ScrollGestureRecognizer()
        var frames = (0..<240).map { frame(Double($0) * 1000 / 120, $0 == 0 ? .began : .changed, 2) }
        frames.append(frame(2000, .ended))
        frames += (1...120).map { frame(2000 + Double($0) * 1000 / 120, .momentum, -30) }
        frames.append(frame(3010, .momentumEnd))
        var expected = Array(repeating: ScrollDecision.consumeOnly, count: frames.count)
        expected[10] = left
        #expect(frames.map { longSwipe.process($0, config: standard) } == expected)
        #expect(!longSwipe.hasActiveMenuBarTracking)

        // G05-G06: threshold accuracy across [8, 22, 60] for both spaces & apps
        for app in [false, true] {
            for threshold in [8, 22, 60] {
                let config = RecognizerConfig(swipeThresholdPt: Double(threshold))
                let recognizer = ScrollGestureRecognizer()
                #expect(
                    recognizer.process(frame(0, .began, Double(threshold - 1), app: app), config: config)
                        == .consumeOnly)
                let expectedAction = app ? previous : left
                #expect(recognizer.process(frame(10, .changed, 1, app: app), config: config) == expectedAction)
            }
        }

        // G07-G12: window-to-menubar drift always passes through
        let driftCases: [([ScrollSample], RecognizerConfig)] = [
            (
                [
                    frame(0, .began, 10, outside: true), frame(30, .changed, 30), frame(60, .ended),
                    frame(70, .momentum, 60)
                ], standard
            ),
            ([frame(0, .began, 10, app: true, outside: true), frame(30, .changed, 30, app: true)], standard),
            ([frame(0, .smooth, 10, app: true, outside: true), frame(50, .smooth, 40, app: true)], standard),
            (
                [
                    frame(0, .began, 5, app: true, outside: true, synthetic: true),
                    frame(20, .ended, app: true, outside: true, synthetic: true),
                    frame(30, .momentum, 60, app: true, synthetic: true)
                ], standard
            ),
            (
                [frame(0, .began, 10, app: true, outside: true), frame(30, .changed, 30, app: true)],
                RecognizerConfig(spaceSwitchModifier: .option, appSwitchModifier: [])
            ),
            ([frame(0, .began, 10, outside: true), frame(30, .changed, 30, app: true)], standard)
        ]
        for (samples, config) in driftCases {
            let rec = ScrollGestureRecognizer()
            #expect(samples.map { rec.process($0, config: config) }.allSatisfy { $0 == .passThrough })
        }

        // G13-G15: release / cancel suppresses tail, new gesture recovers
        for keepOption in [false, true] {
            let rec = ScrollGestureRecognizer()
            #expect(rec.process(frame(0, .began, 30, app: true), config: standard) == previous)
            rec.resetAppSwitchState()
            let tail = rec.process(frame(50, .changed, 30, app: keepOption), config: standard)
            #expect(tail == .passThrough || tail == .consumeOnly)
        }
        let afterCancel = ScrollGestureRecognizer()
        #expect(afterCancel.process(frame(0, .began, 30, app: true), config: standard) == previous)
        afterCancel.resetAppSwitchState()
        _ = afterCancel.process(frame(50, .ended, app: true), config: standard)
        #expect(afterCancel.process(frame(200, .began, -30, app: true), config: standard) == next)

        // G16-G19, G23-G24
        let outActive = ScrollGestureRecognizer()
        #expect(outActive.process(frame(0, .wheel, 1, app: true), config: standard) == previous)
        #expect(
            outActive.process(frame(100, .wheel, -1, app: true, outside: true, active: true), config: standard) == next)

        #expect(
            ScrollGestureRecognizer().process(frame(0, .wheel, 1), config: RecognizerConfig(isEnabled: false))
                == .passThrough)
        #expect(
            ScrollGestureRecognizer().process(
                frame(0, .wheel, 1), config: RecognizerConfig(enableSpaceSwitching: false)) == .passThrough)
        #expect(
            ScrollGestureRecognizer().process(
                frame(0, .wheel, 1, bypass: true), config: RecognizerConfig(scrollBypassModifier: .shift))
                == .passThrough)
        #expect(
            ScrollGestureRecognizer().process(
                frame(0, .wheel, 1, unmatched: true), config: RecognizerConfig(spaceSwitchModifier: .shift))
                == .passThrough)

        let debounce = ScrollGestureRecognizer()
        #expect(
            [
                frame(0, .wheel, 1, app: true),
                frame(79, .wheel, 1, app: true, active: true),
                frame(81, .wheel, 1, app: true, active: true)
            ].map { debounce.process($0, config: standard) } == [previous, .consumeOnly, previous])

        let nonConsume = ScrollGestureRecognizer()
        #expect(
            [
                frame(0, .began, 10),
                frame(20, .changed, 12),
                frame(30, .ended),
                frame(40, .momentum, 60)
            ].map { nonConsume.process($0, config: RecognizerConfig(consumeScrollEvent: false)) }
                == [.passThrough, .switchSpace(.left, consume: false), .passThrough, .passThrough])

        let stationary = ScrollGestureRecognizer()
        #expect(
            [
                frame(0, .began, 50, app: true),
                frame(10, .stationary, app: true, active: true),
                frame(20, .stationary, app: true, active: true)
            ].map { stationary.process($0, config: standard) } == [previous, .consumeOnly, .consumeOnly])

        for app in [false, true] {
            let rec = ScrollGestureRecognizer()
            #expect(rec.process(frame(0, .began, 20, app: app), config: standard) == .consumeOnly)
            rec.reset()
            let tail = rec.process(frame(20, .changed, 2, app: app), config: standard)
            #expect(tail == .passThrough || tail == .consumeOnly)
        }
    }

    @Test("Cross-source ownership, idle recovery, interruption, and synthetic streams (F01-F09, F11-F29)")
    func extraContinuousGestureRegressions() {
        let recognizer = ScrollGestureRecognizer()
        let config = RecognizerConfig()
        let left = ScrollDecision.switchSpace(.left, consume: true)
        let right = ScrollDecision.switchSpace(.right, consume: true)
        let previous = ScrollDecision.stepAppSwitcher(.previous, consume: true)
        let next = ScrollDecision.stepAppSwitcher(.next, consume: true)

        @discardableResult
        func scroll(
            _ time: Double,
            _ phase: UInt64,
            _ dy: Double,
            app: Bool = true,
            inside: Bool = true,
            active: Bool = false,
            synthetic: Bool = false,
            momentum: UInt64 = 0,
            bypass: Bool = false
        ) -> ScrollDecision {
            recognizer.process(
                ScrollSample(
                    timestamp: time,
                    scrollingDeltaY: dy,
                    isContinuous: true,
                    phaseRaw: phase,
                    momentumPhaseRaw: momentum,
                    isSyntheticEvent: synthetic,
                    spaceTriggerMatched: !app,
                    appSwitchTriggerHeld: app,
                    bypassKeyHeld: bypass,
                    isInMenuBar: inside,
                    isAppSwitchSessionActive: active
                ),
                config: config
            )
        }

        func pause() {
            _ = recognizer.process(
                ScrollSample(timestamp: 0.01, isContinuous: true, isInMenuBar: true),
                config: RecognizerConfig(isEnabled: false)
            )
        }

        // F01
        scroll(0, 1, 10, app: false)
        #expect(scroll(0.01, 4, 30) == .passThrough)
        #expect(scroll(0.02, 4, 30, app: false) == .passThrough)

        // F02
        recognizer.reset()
        #expect(scroll(0, 0, 40) == previous)
        recognizer.resetAppSwitchState()
        #expect(scroll(0.05, 0, 40, app: false) == .consumeOnly)
        #expect(scroll(0.40, 0, -40) == next)

        // F03
        recognizer.reset()
        scroll(0, 1, 25, synthetic: true)
        scroll(0.02, 8, 0, active: true, synthetic: true)
        recognizer.resetAppSwitchState()
        #expect(scroll(0.04, 0, 60, synthetic: true, momentum: 1) == .consumeOnly)
        scroll(0.05, 0, 0, synthetic: true, momentum: 8)
        #expect(!recognizer.hasActiveMenuBarTracking)

        // F04
        recognizer.reset()
        scroll(0, 1, 5, inside: false)
        #expect(recognizer.isTrackingOutsideMenuBarGesture)
        scroll(0.01, 8, 0, inside: false)
        #expect(scroll(0.02, 1, 22) == previous)
        #expect(scroll(0.03, 4, -22, inside: false, active: true) == next)

        // F05-F09
        recognizer.reset()
        scroll(0, 1, 5, synthetic: true)
        scroll(0.01, 16, 0, synthetic: true)
        #expect(scroll(0.02, 0, 50, synthetic: true, momentum: 1) == .passThrough)
        #expect(scroll(0.03, 1, -25) == next)

        recognizer.reset()
        scroll(0, 8, 0, synthetic: true)
        #expect(scroll(0.01, 0, 25, synthetic: true, momentum: 1) == .passThrough)
        #expect(scroll(0.02, 4, 22) == previous)

        recognizer.reset()
        #expect(scroll(0, 1, 55) == previous)
        #expect(scroll(0.01, 4, 0, active: true) == .consumeOnly)
        #expect(scroll(0.02, 4, -22, active: true) == next)

        recognizer.reset()
        _ = recognizer.process(
            ScrollSample(
                timestamp: 0, scrollingDeltaY: 1, isContinuous: false, appSwitchTriggerHeld: true, isInMenuBar: true),
            config: config
        )
        recognizer.resetAppSwitchState()
        #expect(scroll(0.05, 0, 50, app: false, synthetic: true) == .consumeOnly)
        #expect(scroll(0.06, 1, 22, app: false) == left)

        recognizer.reset()
        scroll(0, 1, 10, bypass: true)
        #expect(scroll(0.01, 4, 30) == .passThrough)
        #expect(scroll(0.02, 1, 30) == previous)

        // F11-F17
        recognizer.reset()
        scroll(0, 1, 28, synthetic: true)
        scroll(0.01, 8, 0, active: true, synthetic: true)
        recognizer.resetAppSwitchState()
        #expect(scroll(0.03, 1, 22, app: false) == left)
        scroll(0.04, 0, 0, synthetic: true, momentum: 8)
        #expect(scroll(0.24, 4, 25, app: false) == .consumeOnly)

        recognizer.reset()
        scroll(0, 1, 1)
        #expect(scroll(0.01, 0, 50, synthetic: true, momentum: 4) == .passThrough)
        #expect(scroll(0.02, 4, 21) == previous)

        recognizer.reset()
        scroll(0, 1, 5, synthetic: true)
        scroll(0.01, 8, 0, synthetic: true)
        scroll(0.02, 0, 0, app: false, momentum: 8)
        #expect(scroll(0.03, 0, -25, synthetic: true, momentum: 1) == next)

        recognizer.reset()
        scroll(0, 1, 28)
        pause()
        #expect(scroll(0.1, 4, 26, app: false) == .passThrough)
        #expect(scroll(0.12, 1, -22, app: false) == right)

        recognizer.reset()
        scroll(0, 1, 20, app: false)
        pause()
        #expect(scroll(0.03, 4, 25) == .passThrough)
        scroll(0.04, 8, 0)
        #expect(scroll(0.05, 4, 2) == .consumeOnly)
        #expect(scroll(0.06, 4, 20) == previous)

        recognizer.reset()
        scroll(0, 0, 40)
        pause()
        #expect(scroll(0.03, 0, -50) == .passThrough)
        #expect(scroll(0.4, 0, -40) == next)

        recognizer.reset()
        scroll(0, 1, 12)
        pause()
        recognizer.reset()
        #expect(scroll(0.02, 4, 22) == previous)

        // F18-F23
        for interrupted in [false, true] {
            recognizer.reset()
            #expect(scroll(0, 1, 38, app: false) == left)
            if interrupted { pause() }
            #expect([1.0, 12.6, 60, 600].allSatisfy { scroll($0, 4, 38, app: false) == left })
        }

        recognizer.reset()
        scroll(0, 1, 38, app: false)
        #expect((1...6).allSatisfy { scroll(Double($0) * 0.5, 4, 38, app: false) == .consumeOnly })
        #expect(scroll(3.79, 4, 38, app: false) == .consumeOnly)
        #expect(scroll(4.60, 4, 38, app: false) == left)
        #expect(scroll(6, 0, 38, app: false, momentum: 4) == .consumeOnly)

        recognizer.reset()
        scroll(0, 1, 20, app: false)
        #expect(scroll(1, 4, 2, app: false) == .consumeOnly)
        #expect(scroll(1.01, 4, 20, app: false) == left)

        recognizer.reset()
        scroll(0, 1, 38)
        recognizer.resetAppSwitchState()
        #expect(scroll(0.5, 4, 38, app: false) == .consumeOnly)
        #expect(scroll(1.5, 4, -38) == next)

        recognizer.reset()
        scroll(0, 1, 38, app: false, inside: false)
        #expect(scroll(10, 4, 38, app: false, inside: false) == .passThrough)
        #expect(scroll(10.1, 4, 38, app: false) == .passThrough)
        #expect(scroll(11.1, 4, 38, app: false) == left)

        // F24-F29
        recognizer.reset()
        scroll(0, 1, 22, app: false)
        #expect(scroll(0.1, 16, 0, app: false, synthetic: true) == .passThrough)
        #expect(scroll(0.25, 4, 25, app: false) == .consumeOnly)
        #expect(scroll(0.3, 1, -20, synthetic: true) == next)

        recognizer.reset()
        scroll(0, 1, 18)
        #expect(scroll(0.02, 0, -60, synthetic: true) == .passThrough)
        #expect(scroll(0.03, 4, 4) == previous)
        #expect(scroll(0.15, 4, -30, active: true, synthetic: true) == .consumeOnly)
        #expect(scroll(0.16, 4, -22, active: true) == next)

        recognizer.reset()
        scroll(0, 1, 5, app: false, inside: false, synthetic: true)
        scroll(0.05, 1, 1, app: false)
        scroll(0.06, 4, 5, app: false, inside: false, synthetic: true)
        scroll(0.07, 8, 0, app: false)
        #expect(scroll(0.08, 4, 30, app: false, synthetic: true) == .passThrough)
        #expect(scroll(0.09, 0, 30, app: false, synthetic: true, momentum: 1) == .passThrough)
        #expect(scroll(0.1, 1, 30, app: false, synthetic: true) == left)

        recognizer.reset()
        scroll(0, 0, 5, app: false, inside: false, synthetic: true)
        scroll(0.01, 1, 1, app: false)
        scroll(0.02, 16, 0, app: false)
        #expect(scroll(0.29, 0, 30, app: false, synthetic: true) == .passThrough)
        #expect(scroll(0.58, 0, 30, app: false, synthetic: true) == .passThrough)
        #expect(scroll(0.89, 0, 30, app: false, synthetic: true) == left)

        recognizer.reset()
        scroll(0, 1, 5, app: false, inside: false)
        scroll(0.01, 1, 1, app: false, synthetic: true)
        scroll(0.02, 8, 0, app: false, synthetic: true)
        scroll(0.03, 0, 0, app: false, synthetic: true, momentum: 8)
        #expect(scroll(0.79, 4, 30, app: false) == .passThrough)
        #expect(scroll(1.60, 4, 30, app: false) == left)

        recognizer.reset()
        scroll(0, 1, 5, app: false, inside: false, synthetic: true)
        let detent = ScrollSample(timestamp: 0.05, scrollingDeltaY: 1, isContinuous: false, isInMenuBar: true)
        #expect(recognizer.process(detent, config: config) == left)
        #expect(scroll(0.4, 4, 30, app: false, synthetic: true) == .passThrough)
    }

    @Test("Hot-path scroll recognizer performs 0 heap allocations")
    func zeroHeapAllocationHotPath() throws {
        let regions = MenuBarHitTester.regions(from: [
            ScreenDescriptor(
                cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 945),
                safeAreaTop: 37,
                statusBarThickness: 24
            )
        ])
        let recognizer = ScrollGestureRecognizer()
        let config = RecognizerConfig()
        var ts = 100.0
        for _ in 0..<10 {
            _ = MenuBarHitTester.isPointInMenuBar(CGPoint(x: 600, y: 400), regions: regions)
            ts += 0.30
            let sample = ScrollSample(
                timestamp: ts,
                scrollingDeltaY: 12,
                isContinuous: false,
                isInMenuBar: true
            )
            _ = recognizer.process(sample, config: config)
        }
        let allocs = try #require(
            ThreadAllocProfiler.countAllocations {
                var i = 0
                while i < 2_000 {
                    _ = MenuBarHitTester.isPointInMenuBar(CGPoint(x: Double(i % 1500), y: 400), regions: regions)
                    ts += 0.30
                    let sample = ScrollSample(
                        timestamp: ts,
                        scrollingDeltaY: 12,
                        isContinuous: false,
                        isInMenuBar: true
                    )
                    _ = recognizer.process(sample, config: config)
                    i &+= 1
                }
            }
        )
        #expect(allocs == 0)
    }
}
