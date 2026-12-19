import Combine
import CoreGraphics
import Darwin
import Foundation
import os
import TopSwitchCore

private typealias MallocLoggerFn = @convention(c) (
    UInt32, UInt, UInt, UInt, UInt, UInt32
) -> Void

private struct ThreadAllocState {
    var active: Int32 = 0
    var count: Int64 = 0
    var targetThread: pthread_t? = nil
    var prev: MallocLoggerFn? = nil
}

private let threadAllocStatePtr: UnsafeMutablePointer<ThreadAllocState> = {
    let p = UnsafeMutablePointer<ThreadAllocState>.allocate(capacity: 1)
    p.initialize(to: ThreadAllocState())
    return p
}()

private var threadAllocLock = os_unfair_lock_s()

private let countingMallocLogger: MallocLoggerFn = { typeFlags, a1, a2, a3, res, frames in
    let st = threadAllocStatePtr
    if let prev = st.pointee.prev { prev(typeFlags, a1, a2, a3, res, frames) }
    if st.pointee.active != 0 && (typeFlags & 2) != 0,
       let target = st.pointee.targetThread,
       pthread_equal(pthread_self(), target) != 0 {
        st.pointee.count &+= 1
    }
}

private func countThreadHeapAllocations(_ body: () -> Void) -> UInt64? {
    guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger") else { return nil }
    let loggerPtr = sym.assumingMemoryBound(to: MallocLoggerFn?.self)
    os_unfair_lock_lock(&threadAllocLock)
    defer { os_unfair_lock_unlock(&threadAllocLock) }
    let st = threadAllocStatePtr
    st.pointee.targetThread = pthread_self()
    st.pointee.count = 0
    st.pointee.prev = loggerPtr.pointee
    OSMemoryBarrier()
    st.pointee.active = 1
    OSMemoryBarrier()
    loggerPtr.pointee = countingMallocLogger
    body()
    st.pointee.active = 0
    OSMemoryBarrier()
    loggerPtr.pointee = st.pointee.prev
    OSMemoryBarrier()
    let total = UInt64(max(0, st.pointee.count))
    st.pointee.prev = nil
    st.pointee.targetThread = nil
    return total
}

private var passedCount = 0
private var failedCount = 0

private func runTest(_ name: String, _ block: () throws -> Void) {
    do {
        try block()
        passedCount += 1
        print("PASS: \(name)")
    } catch {
        failedCount += 1
        fputs("FAIL: \(name) -> \(error)\n", stderr)
    }
}

private struct AssertionError: Error, CustomStringConvertible {
    let description: String
}

private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: String = #fileID, line: Int = #line) throws {
    guard actual == expected else {
        throw AssertionError(description: "\(file):\(line) \(message) expected=\(expected) actual=\(actual)")
    }
}

private func expectTrue(_ condition: Bool, _ message: String = "", file: String = #fileID, line: Int = #line) throws {
    guard condition else {
        throw AssertionError(description: "\(file):\(line) \(message) expected true")
    }
}

private func expectFalse(_ condition: Bool, _ message: String = "", file: String = #fileID, line: Int = #line) throws {
    guard !condition else {
        throw AssertionError(description: "\(file):\(line) \(message) expected false")
    }
}

// MARK: - MenuBarGeometry Tests

runTest("MenuBarGeometry: single standard screen and corners") {
    let primary = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
        safeAreaTop: 0,
        statusBarThickness: 24
    )
    let regions = MenuBarHitTester.regions(from: [primary])
    try expectEqual(regions.count, 1)
    try expectEqual(regions[0].menuBarQuartzRect, CGRect(x: 0, y: 0, width: 1440, height: 25))

    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 0, y: 0), regions: regions), "top-left corner")
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 720, y: 12), regions: regions), "middle")
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 1440, y: 0), regions: regions), "top-right corner")
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 1440, y: 25), regions: regions), "bottom-right edge")
    try expectFalse(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 720, y: 26), regions: regions), "below menu bar")
}

runTest("MenuBarGeometry: notched MacBook screen and fullscreen space") {
    let notchedFullscreen = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), // fullscreen space has visibleFrame == frame
        safeAreaTop: 37,
        statusBarThickness: 24
    )
    let regions = MenuBarHitTester.regions(from: [notchedFullscreen])
    try expectEqual(regions[0].menuBarQuartzRect, CGRect(x: 0, y: 0, width: 1512, height: 37))
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 800, y: 36), regions: regions))
    try expectFalse(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 800, y: 38), regions: regions))

    let standardFullscreen = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        safeAreaTop: 0,
        statusBarThickness: 24
    )
    let fallbackRegions = MenuBarHitTester.regions(from: [standardFullscreen])
    try expectEqual(fallbackRegions[0].menuBarQuartzRect.height, 24)
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 100, y: 10), regions: fallbackRegions))
}

runTest("MenuBarGeometry: multi-monitor horizontal, above, and below") {
    let primary = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 945),
        safeAreaTop: 37,
        statusBarThickness: 24
    )
    let rightTaller = ScreenDescriptor(
        cocoaFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415),
        safeAreaTop: 0,
        statusBarThickness: 24
    )
    let aboveScreen = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: 982, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 982, width: 1920, height: 1055),
        safeAreaTop: 0,
        statusBarThickness: 24
    )
    let belowScreen = ScreenDescriptor(
        cocoaFrame: CGRect(x: 0, y: -1080, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: -1080, width: 1920, height: 1055),
        safeAreaTop: 0,
        statusBarThickness: 24
    )

    let regions = MenuBarHitTester.regions(from: [primary, rightTaller, aboveScreen, belowScreen])
    try expectEqual(regions.count, 4)

    // rightTaller quartzMinY = 982 - 1440 = -458
    try expectEqual(regions[1].menuBarQuartzRect, CGRect(x: 1512, y: -458, width: 2560, height: 25))
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 2000, y: -450), regions: regions))
    try expectFalse(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 2000, y: -420), regions: regions))

    // aboveScreen quartzMinY = 982 - 2062 = -1080
    try expectEqual(regions[2].menuBarQuartzRect, CGRect(x: 0, y: -1080, width: 1920, height: 25))
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: -1075), regions: regions))
    try expectFalse(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: -1040), regions: regions))

    // belowScreen quartzMinY = 982 - 0 = 982
    try expectEqual(regions[3].menuBarQuartzRect, CGRect(x: 0, y: 982, width: 1920, height: 25))
    try expectTrue(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: 990), regions: regions))
    try expectFalse(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: 1020), regions: regions))
}

// MARK: - ScrollGestureRecognizer Tests

runTest("Quartz: raw wheel, continuous touch and fixed-point fallback stay in their own units") {
    let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2,
                        wheel1: -3, wheel2: 0, wheel3: 0)!
    event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
    event.setDoubleValueField(.scrollWheelEventRawDeltaAxis2, value: 1.25)
    func sample() -> ScrollSample {
        ScrollFrame(event).sample(at: 1, spaceTriggerMatched: true, optionKeyHeld: false)
    }
    try expectEqual(sample().scrollingDeltaX, 1.25)
    try expectEqual(sample().scrollingDeltaY, 0)
    event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(CGScrollPhase.changed.rawValue))
    event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -12)
    try expectTrue(sample().isContinuous)
    try expectEqual(sample().scrollingDeltaY, -12)
    try expectEqual(sample().scrollingDeltaX, 0)
    let empty = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                        wheel1: 0, wheel2: 0, wheel3: 0)!
    empty.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -0.125)
    let small = ScrollFrame(empty).sample(at: 2, spaceTriggerMatched: true, optionKeyHeld: false)
    try expectEqual(small.scrollingDeltaY, -0.125)
}

runTest("Wheel: synthetic phases and momentum cannot replay a detent after the cooldown") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig()
    func frame(_ time: Double, phase: UInt64, momentum: UInt64 = 0) -> ScrollDecision {
        recognizer.process(ScrollSample(timestamp: time, scrollingDeltaY: 30, isContinuous: true,
                                        phaseRaw: phase, momentumPhaseRaw: momentum, sourcePID: 129,
                                        isInMenuBar: true), config: config)
    }
    let wheel = ScrollSample(timestamp: 0, scrollingDeltaY: 1, isContinuous: false, isInMenuBar: true)
    try expectEqual(recognizer.process(wheel, config: config), .switchSpace(.left, consume: true))
    try expectEqual(frame(0.02, phase: 1), .consumeOnly)
    try expectEqual(frame(0.32, phase: 4), .consumeOnly)
    try expectEqual(frame(0.36, phase: 8), .consumeOnly)
    try expectEqual(frame(0.70, phase: 0, momentum: 1), .consumeOnly)
    try expectEqual(frame(0.90, phase: 1), .switchSpace(.left, consume: true))
}

runTest("Wheel: UP -> left and DOWN -> right (Natural Scrolling OFF)") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig()

    let up = ScrollSample(timestamp: 1.0, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true)
    try expectEqual(recognizer.process(up, config: config), .switchSpace(.left, consume: true))

    let down = ScrollSample(timestamp: 1.5, scrollingDeltaY: -3.0, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true)
    try expectEqual(recognizer.process(down, config: config), .switchSpace(.right, consume: true))
}

runTest("Wheel: consistent direction across discrete (isInverted=true) and smooth (isInverted=false) events") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig()

    // Discrete mouse wheel tick with negative scrollingDeltaY (even if isDirectionInvertedFromDevice == true) -> .right
    let discreteDown = ScrollSample(timestamp: 1.0, scrollingDeltaY: -3.0, isContinuous: false, isDirectionInvertedFromDevice: true, isInMenuBar: true)
    try expectEqual(recognizer.process(discreteDown, config: config), .switchSpace(.right, consume: true))

    // Synthetic smooth-scroll tick (> 0.65s later) with same negative scrollingDeltaY and isDirectionInvertedFromDevice == false -> MUST ALSO BE .right!
    let smoothDown = ScrollSample(timestamp: 2.0, scrollingDeltaY: -25.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, isInMenuBar: true)
    try expectEqual(recognizer.process(smoothDown, config: config), .switchSpace(.right, consume: true))

    // Positive scrollingDeltaY -> .left regardless of isDirectionInvertedFromDevice
    let discreteUp = ScrollSample(timestamp: 3.0, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: true, isInMenuBar: true)
    try expectEqual(recognizer.process(discreteUp, config: config), .switchSpace(.left, consume: true))
}

runTest("Wheel: inverted direction setting, slow notch fixedPt fallback, and cooldown") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(invertWheelVertical: true, wheelCooldownSeconds: 0.25)

    // Slow notch: scrollingDeltaY == 0, fixedPtDeltaY == 0.1 (physical UP -> inverted -> .right)
    let first = ScrollSample(timestamp: 10.0, scrollingDeltaY: 0, fixedPtDeltaY: 0.1, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true)
    try expectEqual(recognizer.process(first, config: config), .switchSpace(.right, consume: true))

    // Within 250ms cooldown -> consumeOnly
    let tooSoon = ScrollSample(timestamp: 10.10, scrollingDeltaY: -1.0, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true)
    try expectEqual(recognizer.process(tooSoon, config: config), .consumeOnly)

    // After 250ms cooldown -> triggers (.left because physical DOWN + inverted)
    let afterCooldown = ScrollSample(timestamp: 10.30, scrollingDeltaY: -1.0, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true)
    try expectEqual(recognizer.process(afterCooldown, config: config), .switchSpace(.left, consume: true))
}

runTest("Swipe: trackpad two-finger LEFT -> left, RIGHT -> right (Natural ON & OFF)") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(swipeThresholdPt: 20.0)

    // Natural Scrolling ON: fingers move LEFT -> scrollingDeltaX < 0, isDirectionInvertedFromDevice == true
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.0, scrollingDeltaX: -8, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.02, scrollingDeltaX: -14, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: config),
        .switchSpace(.left, consume: true)
    )
    // Extra changed events in same gesture MUST be locked out
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.04, scrollingDeltaX: -30, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: config),
        .consumeOnly
    )
    // Ended resets lock
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.06, scrollingDeltaX: 0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: config),
        .consumeOnly
    )
    // Momentum phase after ended MUST NEVER trigger another switch and should be consumed
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.08, scrollingDeltaX: -40, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, momentumPhaseRaw: 4, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.12, scrollingDeltaX: 0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, momentumPhaseRaw: 8, isInMenuBar: true), config: config),
        .consumeOnly
    )

    // Next gesture: fingers move RIGHT (Natural OFF: scrollingDeltaX < 0, inverted == false)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.50, scrollingDeltaX: -10, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 1, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.52, scrollingDeltaX: -15, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 4, isInMenuBar: true), config: config),
        .switchSpace(.right, consume: true)
    )
}

runTest("Swipe: vertical two-finger scroll and inverted swipe toggle") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(invertSwipeVertical: true, swipeThresholdPt: 18.0)

    // Natural ON: fingers move UP -> scrollingDeltaY < 0 -> physicalY > 0 -> default .left, inverted -> .right
    _ = recognizer.process(ScrollSample(timestamp: 2.0, scrollingDeltaY: -10, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: config)
    let decision = recognizer.process(ScrollSample(timestamp: 2.02, scrollingDeltaY: -12, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: config)
    try expectEqual(decision, .switchSpace(.right, consume: true))
}

runTest("Swipe: window-to-menubar drift does NOT accidentally switch spaces") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(swipeThresholdPt: 15.0)

    // Gesture begins INSIDE normal app window (isInMenuBar == false)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.0, scrollingDeltaY: -10, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: false), config: config),
        .passThrough
    )
    try expectTrue(recognizer.isTrackingOutsideMenuBarGesture, "outside gesture should enable fast-path skip")
    try expectFalse(recognizer.hasActiveMenuBarTracking, "outside gesture must not mark menu bar tracking")
    // Cursor drifts up into menu bar mid-scroll -> must STILL pass through!
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.02, scrollingDeltaY: -30, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: config),
        .passThrough
    )
    // Gesture ends and momentum continues -> must pass through!
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.05, scrollingDeltaY: 0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: config),
        .passThrough
    )
    try expectFalse(recognizer.isTrackingOutsideMenuBarGesture, "ended gesture clears outside tracking")
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.07, scrollingDeltaY: -30, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, momentumPhaseRaw: 4, isInMenuBar: true), config: config),
        .passThrough
    )
}

runTest("Swipe: phaseless continuous device (Magic Mouse) idle-gap reset") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(swipeThresholdPt: 20.0)

    // Phaseless continuous stream uses direct event sign (not flipped by isDirectionInvertedFromDevice)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.00, scrollingDeltaX: -12, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.02, scrollingDeltaX: -12, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .switchSpace(.right, consume: true)
    )
    // Continued movement without gap -> locked
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.05, scrollingDeltaX: -25, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .consumeOnly
    )
    // After >0.45s true idle pause -> fresh opposite swipe
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.60, scrollingDeltaX: 25, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .switchSpace(.left, consume: true)
    )
}

runTest("Rebound: discrete wheel suppresses Mos phaseless echo and weak opposite detent bounce") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(wheelCooldownSeconds: 0.25, swipeThresholdPt: 20.0)

    // Physical wheel DOWN -> .right
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 10.0, scrollingDeltaY: -3.0, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true), config: config),
        .switchSpace(.right, consume: true)
    )

    // 200ms later: synthetic phaseless opposite tail (e.g. Mos) must be suppressed
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 10.20, scrollingDeltaY: 30.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, isInMenuBar: true), config: config),
        .consumeOnly
    )

    // 300ms later: weak mechanical detent bounce in opposite direction (+0.2) must be suppressed
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 10.30, scrollingDeltaY: 0.2, isContinuous: false, isDirectionInvertedFromDevice: false, isInMenuBar: true), config: config),
        .consumeOnly
    )

    // Intentional phased trackpad gesture (.began -> .changed) in opposite direction STILL works immediately
    _ = recognizer.process(ScrollSample(timestamp: 10.32, scrollingDeltaX: -5, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: config)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 10.34, scrollingDeltaX: -22, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: config),
        .switchSpace(.left, consume: true)
    )
}

runTest("SpaceBoundaryChecker: blocks wraparound at leftmost and rightmost desktop") {
    let spaces: [Int64] = [143, 4, 129]
    try expectFalse(SpaceBoundaryChecker.canMove(.left, currentSpaceID: 143, spaceIDs: spaces))
    try expectTrue(SpaceBoundaryChecker.canMove(.right, currentSpaceID: 143, spaceIDs: spaces))

    try expectTrue(SpaceBoundaryChecker.canMove(.left, currentSpaceID: 4, spaceIDs: spaces))
    try expectTrue(SpaceBoundaryChecker.canMove(.right, currentSpaceID: 4, spaceIDs: spaces))

    try expectTrue(SpaceBoundaryChecker.canMove(.left, currentSpaceID: 129, spaceIDs: spaces))
    try expectFalse(SpaceBoundaryChecker.canMove(.right, currentSpaceID: 129, spaceIDs: spaces))

    try expectFalse(SpaceBoundaryChecker.canMove(.left, currentSpaceID: 143, spaceIDs: [143]))
    try expectFalse(SpaceBoundaryChecker.canMove(.right, currentSpaceID: 143, spaceIDs: [143]))
}

runTest("SpaceDiagnostics: issue a request only for an enabled shortcut with a real neighbor") {
    for count in 1...12 {
        let ids = (1...count).map { Int64($0 * 17) }
        for (index, id) in ids.enumerated() {
            for mask in 0..<4 {
                let left = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: mask & 1 != 0)
                let right = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: .maskControl, isEnabled: mask & 2 != 0)
                let snapshot = SpaceDiagnostics(currentSpaceID: id, spaceIDs: ids, left: left, right: right)
                try expectEqual(snapshot.availableBinding(for: .left), index > 0 && left.isEnabled ? left : nil)
                try expectEqual(snapshot.availableBinding(for: .right), index < count - 1 && right.isEnabled ? right : nil)
            }
        }
    }
}

runTest("SpaceDiagnostics: ambiguous snapshots and duplicate shortcuts never allow a switch") {
    let left = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: .maskControl, isEnabled: true)
    let right = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 123, flags: [.maskControl, .maskSecondaryFn], isEnabled: true)
    for ids: [Int64] in [[1, 2, 2], [1, 3], [1, 2, 3]] {
        let snapshot = SpaceDiagnostics(currentSpaceID: 2, spaceIDs: ids, left: left, right: right)
        let expected: SpaceDiagnostics.Availability = ids == [1, 2, 3] ? .shortcutUnavailable : .spacesUnavailable
        for side in [SpaceDirection.left, .right] {
            try expectEqual(snapshot.availability(side), expected)
            try expectEqual(snapshot.availableBinding(for: side), nil)
        }
    }
}

runTest("Swipe: clearing the preview discards partial movement at every supported threshold") {
    let recognizer = ScrollGestureRecognizer()
    for threshold in 8...60 {
        let config = RecognizerConfig(swipeThresholdPt: Double(threshold))
        let sample = ScrollSample(timestamp: Double(threshold), scrollingDeltaY: Double(threshold - 1),
                                  isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 1, isInMenuBar: true)
        try expectEqual(recognizer.process(sample, config: config), .consumeOnly)
        try expectEqual(recognizer.pendingSwipeDistance, Double(threshold - 1))
        recognizer.reset()
        try expectEqual(recognizer.pendingSwipeDistance, 0)
        try expectFalse(recognizer.hasActiveMenuBarTracking)
    }
}

runTest("Behavior: Option bypass (when app switcher disabled), disabled toggle, and non-consume mode") {
    let recognizer = ScrollGestureRecognizer()

    let bypassed = recognizer.process(
        ScrollSample(timestamp: 1.0, scrollingDeltaY: 3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true),
        config: RecognizerConfig(bypassWithOptionKey: true, optionScrollSwitchesApps: false)
    )
    try expectEqual(bypassed, .passThrough)

    let notBypassed = recognizer.process(
        ScrollSample(timestamp: 1.0, scrollingDeltaY: 3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true),
        config: RecognizerConfig(consumeScrollEvent: false, bypassWithOptionKey: false, optionScrollSwitchesApps: false)
    )
    try expectEqual(notBypassed, .switchSpace(.left, consume: false))

    let disabled = recognizer.process(
        ScrollSample(timestamp: 2.0, scrollingDeltaY: 3.0, isContinuous: false, isInMenuBar: true),
        config: RecognizerConfig(isEnabled: false)
    )
    try expectEqual(disabled, .passThrough)
}

// MARK: - Option + Scroll App Switcher Tests

runTest("AppSwitcher: Option + wheel shares unified wheel inversion with Space switching") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(
        invertWheelVertical: false,
        invertSwipeVertical: true,
        invertSwipeHorizontal: true,
        optionScrollSwitchesApps: true
    )

    // Wheel DOWN (deltaY < 0) -> .next (swipe inversion MUST NOT affect mouse wheel)
    let down = ScrollSample(timestamp: 1.0, scrollingDeltaY: -3.0, isContinuous: false, isDirectionInvertedFromDevice: true, optionKeyHeld: true, isInMenuBar: true)
    try expectEqual(recognizer.process(down, config: config), .stepAppSwitcher(.next, consume: true))

    // Within 80ms micro-debounce -> consumeOnly
    let tooSoon = ScrollSample(timestamp: 1.04, scrollingDeltaY: -3.0, isContinuous: false, isDirectionInvertedFromDevice: true, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(tooSoon, config: config), .consumeOnly)

    // Wheel UP (deltaY > 0) after debounce -> .previous
    let up = ScrollSample(timestamp: 1.15, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: true, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(up, config: config), .stepAppSwitcher(.previous, consume: true))

    // Independent invertAppSwitchWheelVertical = true flips AppSwitcher (.previous -> .next)
    // while Space-only invertWheelVertical = true does NOT affect AppSwitcher
    let spaceOnlyInverted = RecognizerConfig(invertWheelVertical: true, invertAppSwitchWheelVertical: false, optionScrollSwitchesApps: true)
    let upUnflipped = ScrollSample(timestamp: 1.28, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: false, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(upUnflipped, config: spaceOnlyInverted), .stepAppSwitcher(.previous, consume: true))

    let invertedAppWheelConfig = RecognizerConfig(invertWheelVertical: false, invertAppSwitchWheelVertical: true, optionScrollSwitchesApps: true)
    let upInverted = ScrollSample(timestamp: 1.40, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: false, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(upInverted, config: invertedAppWheelConfig), .stepAppSwitcher(.next, consume: true))

    // Phaseless continuous smooth wheel follows independent invertAppSwitchWheelVertical with anti-overshoot pacing
    let smoothWheelUp = ScrollSample(timestamp: 2.10, scrollingDeltaY: 36.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(smoothWheelUp, config: invertedAppWheelConfig), .stepAppSwitcher(.next, consume: true))

    // Immediate next smooth frame within 90ms pacing window must NOT overshoot a second app
    let smoothWheelOvershoot = ScrollSample(timestamp: 2.13, scrollingDeltaY: 40.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(smoothWheelOvershoot, config: invertedAppWheelConfig), .consumeOnly)
}

runTest("AppSwitcher: outside menu bar passes through unless session is already active") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(optionScrollSwitchesApps: true)

    // Outside menu bar + no active session -> must passThrough (don't hijack Figma/Maps Option+Scroll zoom!)
    let outsideZoom = ScrollSample(timestamp: 2.0, scrollingDeltaY: -3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: false, isAppSwitchSessionActive: false)
    try expectEqual(recognizer.process(outsideZoom, config: config), .passThrough)

    // Session already open (started in menu bar) and cursor drifted slightly below -> still steps smoothly!
    let driftedStep = ScrollSample(timestamp: 2.2, scrollingDeltaY: -3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: false, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(driftedStep, config: config), .stepAppSwitcher(.next, consume: true))
}

runTest("AppSwitcher: continuous trackpad multi-step scrubbing, unified swipe inversion, and momentum filtering") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(
        invertWheelVertical: true,
        invertWheelHorizontal: true,
        invertSwipeVertical: false,
        invertSwipeHorizontal: true,
        swipeThresholdPt: 20.0,
        optionScrollSwitchesApps: true
    )

    // Natural ON: dragging fingers DOWN gives scrollingDeltaY > 0 -> physicalY < 0 -> .next (wheel/horizontal inversion must NOT flip vertical trackpad)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.00, scrollingDeltaY: 10, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, optionKeyHeld: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.02, scrollingDeltaY: 12, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, optionKeyHeld: true, isInMenuBar: true), config: config),
        .stepAppSwitcher(.next, consume: true)
    )
    // Continuing same swipe another 20pt steps a SECOND time!
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.04, scrollingDeltaY: 20, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: config),
        .stepAppSwitcher(.next, consume: true)
    )
    // Momentum phase after release must NEVER step
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.08, scrollingDeltaY: 50, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, momentumPhaseRaw: 4, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: config),
        .consumeOnly
    )

    // Phased trackpad with invertAppSwitchSwipeVertical = true flips DOWN -> .previous
    let invertedSwipeConfig = RecognizerConfig(invertAppSwitchSwipeVertical: true, swipeThresholdPt: 20.0, optionScrollSwitchesApps: true)
    _ = recognizer.process(ScrollSample(timestamp: 3.50, scrollingDeltaY: 0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: invertedSwipeConfig)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.52, scrollingDeltaY: 22, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: invertedSwipeConfig),
        .stepAppSwitcher(.previous, consume: true)
    )
}

// MARK: - Settings Persistence Tests

runTest("Settings: UserDefaults persistence, legacy migration, clamping, and reset") {
    let suiteName = "com.topswitch.tests.\(UUID().uuidString)"
    guard let suite = UserDefaults(suiteName: suiteName) else {
        throw AssertionError(description: "Failed to create UserDefaults suite")
    }
    defer { suite.removePersistentDomain(forName: suiteName) }

    // 1. Legacy keys migrate cleanly into both vertical & horizontal flags when new keys are absent
    suite.set(true, forKey: "topswitch.invertWheelDirection")
    suite.set(true, forKey: "topswitch.invertSwipeDirection")
    let migrated = TopSwitchSettings(userDefaults: suite)
    try expectTrue(migrated.invertWheelVertical)
    try expectTrue(migrated.invertWheelHorizontal)
    try expectTrue(migrated.invertSwipeVertical)
    try expectTrue(migrated.invertSwipeHorizontal)
    try expectTrue(migrated.invertAppSwitchWheelVertical)
    try expectTrue(migrated.invertAppSwitchWheelHorizontal)
    try expectTrue(migrated.invertAppSwitchSwipeVertical)
    try expectTrue(migrated.invertAppSwitchSwipeHorizontal)

    // 2. Clean suite starts at defaults and persists all 4 axes independently
    suite.removePersistentDomain(forName: suiteName)
    let settings = TopSwitchSettings(userDefaults: suite)
    try expectEqual(settings.configSnapshot(), RecognizerConfig())

    settings.invertWheelVertical = true
    settings.invertWheelHorizontal = false
    settings.invertSwipeVertical = false
    settings.invertSwipeHorizontal = true
    settings.wheelCooldownSeconds = 2.0 // should clamp to 0.60
    settings.swipeThresholdPt = 1.0 // should clamp to 8.0
    settings.bypassWithOptionKey = false
    settings.hideStatusBarIcon = true
    settings.enableSettingsHotKey = false
    settings.optionScrollSwitchesApps = false

    let reloaded = TopSwitchSettings(userDefaults: suite)
    let snap = reloaded.configSnapshot()
    try expectTrue(snap.invertWheelVertical)
    try expectFalse(snap.invertWheelHorizontal)
    try expectFalse(snap.invertSwipeVertical)
    try expectTrue(snap.invertSwipeHorizontal)
    try expectEqual(snap.wheelCooldownSeconds, 0.60)
    try expectEqual(snap.swipeThresholdPt, 8.0)
    try expectFalse(snap.bypassWithOptionKey)
    try expectFalse(snap.optionScrollSwitchesApps)
    try expectTrue(reloaded.hideStatusBarIcon)
    try expectFalse(reloaded.enableSettingsHotKey)

    reloaded.resetToDefaults()
    try expectEqual(reloaded.configSnapshot(), RecognizerConfig())
    try expectFalse(reloaded.hideStatusBarIcon)
    try expectTrue(reloaded.enableSettingsHotKey)
    try expectTrue(reloaded.optionScrollSwitchesApps)
}

runTest("Wheel: prevents wrong-direction switch from fixedPtX noise, burst detent bounce, and phaseless tail") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(wheelCooldownSeconds: 0.25, swipeThresholdPt: 22.0)

    // 1. Vertical scroll DOWN (-1) must NOT be overridden by larger fixedPtDeltaX (+2.5)
    let verticalWithNoiseX = ScrollSample(
        timestamp: 1.0,
        scrollingDeltaX: 0,
        scrollingDeltaY: -1.0,
        fixedPtDeltaX: 2.5,
        fixedPtDeltaY: 0.1,
        isContinuous: false,
        isDirectionInvertedFromDevice: false,
        isInMenuBar: true
    )
    try expectEqual(recognizer.process(verticalWithNoiseX, config: config), .switchSpace(.right, consume: true))

    // 2. Fast burst continues downward at 1.12s (inside cooldown), then 1-notch detent bounce UP (+1) at 1.27s
    // (0.27s after switch > 0.25s cooldown, but only 0.15s after last downward tick < 0.18s burst detent guard)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.12, scrollingDeltaY: -1.0, isContinuous: false, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.27, scrollingDeltaY: 1.0, isContinuous: false, isInMenuBar: true), config: config),
        .consumeOnly
    )

    // 3. Phaseless smooth-scroll opposite tail accumulated during guard must be cleared and NOT fire at +0.46s
    recognizer.reset()
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.00, scrollingDeltaY: -25.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .switchSpace(.right, consume: true)
    )
    // After 0.35s gap (> phaselessResetGap 0.30s, < oppositeReboundGuard 0.45s), opposite rebound arrives -> blocked AND cleared
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.36, scrollingDeltaY: 25.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .consumeOnly
    )
    // At 5.47s (> 0.45s), tiny +2.0 residual must NOT combine with previously blocked +25.0 to trigger .left
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.47, scrollingDeltaY: 2.0, isContinuous: true, phaseRaw: 0, isInMenuBar: true), config: config),
        .consumeOnly
    )
}

runTest("Wheel: synthetic phased smooth-scroll stream follows wheel inversion, NOT trackpad swipe inversion") {
    let recognizer = ScrollGestureRecognizer()
    // User has wheel vertical inverted, trackpad NOT inverted
    let config = RecognizerConfig(
        invertWheelVertical: true,
        invertWheelHorizontal: false,
        invertSwipeVertical: false,
        invertSwipeHorizontal: false,
        wheelCooldownSeconds: 0.25,
        swipeThresholdPt: 30.0
    )

    // 1. Discrete mouse wheel click (cont=0, dY=-3, ptY=-24, inv=1) -> .right flipped by invertWheelVertical -> .left
    let discrete = ScrollSample(
        timestamp: 0.686,
        scrollingDeltaY: -24.0,
        isContinuous: false,
        isDirectionInvertedFromDevice: true,
        phaseRaw: 0,
        isSyntheticEvent: false,
        isInMenuBar: true
    )
    try expectEqual(recognizer.process(discrete, config: config), .switchSpace(.left, consume: true))

    // 2. Synthetic smooth-scroll burst (LinearMouse in Edge) with forged phaseRaw=1/4/8 (pid != 0, inv=0, ptY=-12, -15)
    // Even with high swipeThresholdPt=30.0, capped synthetic threshold (20pt) ensures -12 + -15 = -27pt triggers .left!
    try expectEqual(
        recognizer.process(
            ScrollSample(timestamp: 2.102, scrollingDeltaY: -12.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 1, isSyntheticEvent: true, isInMenuBar: true),
            config: config
        ),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(
            ScrollSample(timestamp: 2.112, scrollingDeltaY: -15.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 4, isSyntheticEvent: true, isInMenuBar: true),
            config: config
        ),
        .switchSpace(.left, consume: true)
    )
    // Ended + momentum frames must NOT re-trigger
    try expectEqual(
        recognizer.process(
            ScrollSample(timestamp: 2.197, scrollingDeltaY: 0.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 8, isSyntheticEvent: true, isInMenuBar: true),
            config: config
        ),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(
            ScrollSample(timestamp: 2.204, scrollingDeltaY: -268.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, momentumPhaseRaw: 1, isSyntheticEvent: true, isInMenuBar: true),
            config: config
        ),
        .consumeOnly
    )
}

runTest("Wheel: synthetic smooth-scroll momentum fallback triggers ONCE when pre-momentum delta is small (Edge + LinearMouse)") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(invertWheelVertical: true, wheelCooldownSeconds: 0.25, swipeThresholdPt: 45.0)

    // Light single wheel notch: began(-5) -> changed(-4) -> ended(0), then momentumPhase carries -120pt and -80pt
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.00, scrollingDeltaY: -5.0, isContinuous: true, phaseRaw: 1, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.01, scrollingDeltaY: -4.0, isContinuous: true, phaseRaw: 4, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.05, scrollingDeltaY: 0.0, isContinuous: true, phaseRaw: 8, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    // First synthetic momentum frame triggers ONCE (deltaY < 0 -> .right, flipped by invertWheelVertical -> .left)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.06, scrollingDeltaY: -120.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 1, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .switchSpace(.left, consume: true)
    )
    // Subsequent momentum frames MUST NOT re-trigger
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.08, scrollingDeltaY: -80.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 4, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.40, scrollingDeltaY: -80.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 4, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.45, scrollingDeltaY: 0.0, isContinuous: true, phaseRaw: 0, momentumPhaseRaw: 8, isSyntheticEvent: true, isInMenuBar: true), config: config),
        .consumeOnly
    )

    // Real hardware trackpad (isSyntheticEvent: false) MUST STILL NEVER trigger on momentumPhase!
    recognizer.reset()
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 8.00, scrollingDeltaY: -5.0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isSyntheticEvent: false, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 8.02, scrollingDeltaY: 0.0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isSyntheticEvent: false, isInMenuBar: true), config: config),
        .consumeOnly
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 8.03, scrollingDeltaY: -150.0, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 0, momentumPhaseRaw: 1, isSyntheticEvent: false, isInMenuBar: true), config: config),
        .consumeOnly
    )
}

runTest("Direction: 4 independent inversion switches (Mouse V/H & Trackpad V/H) isolate each device+axis") {
    let recognizer = ScrollGestureRecognizer()

    // Case 1: Only Mouse Vertical inverted
    let onlyMouseV = RecognizerConfig(
        invertWheelVertical: true,
        invertWheelHorizontal: false,
        invertSwipeVertical: false,
        invertSwipeHorizontal: false,
        swipeThresholdPt: 15.0
    )
    // Mouse UP (+3) -> flipped to .right
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.0, scrollingDeltaY: 3.0, isContinuous: false, isInMenuBar: true), config: onlyMouseV),
        .switchSpace(.right, consume: true)
    )
    // Mouse LEFT (+3) -> NOT flipped -> .left
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 2.0, scrollingDeltaX: 3.0, isContinuous: false, isInMenuBar: true), config: onlyMouseV),
        .switchSpace(.left, consume: true)
    )
    // Trackpad UP (Natural ON: deltaY=-20 -> physical +20) -> NOT flipped -> .left
    _ = recognizer.process(ScrollSample(timestamp: 3.0, scrollingDeltaY: -5, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: onlyMouseV)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 3.02, scrollingDeltaY: -15, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: onlyMouseV),
        .switchSpace(.left, consume: true)
    )
    _ = recognizer.process(ScrollSample(timestamp: 3.05, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: onlyMouseV)

    // Case 2: Only Mouse Horizontal inverted
    let onlyMouseH = RecognizerConfig(
        invertWheelVertical: false,
        invertWheelHorizontal: true,
        invertSwipeVertical: false,
        invertSwipeHorizontal: false,
        swipeThresholdPt: 15.0
    )
    // Mouse UP (+3) -> NOT flipped -> .left
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 4.0, scrollingDeltaY: 3.0, isContinuous: false, isInMenuBar: true), config: onlyMouseH),
        .switchSpace(.left, consume: true)
    )
    // Mouse LEFT (+3) -> flipped -> .right
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 5.0, scrollingDeltaX: 3.0, isContinuous: false, isInMenuBar: true), config: onlyMouseH),
        .switchSpace(.right, consume: true)
    )
    // Trackpad LEFT (Natural ON: deltaX=-20 -> physical +20) -> NOT flipped -> .left
    _ = recognizer.process(ScrollSample(timestamp: 6.0, scrollingDeltaX: -5, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: onlyMouseH)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 6.02, scrollingDeltaX: -15, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: onlyMouseH),
        .switchSpace(.left, consume: true)
    )
    _ = recognizer.process(ScrollSample(timestamp: 6.05, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: onlyMouseH)

    // Case 3: Only Trackpad Horizontal inverted (Trackpad Vertical NOT inverted)
    let onlySwipeH = RecognizerConfig(
        invertWheelVertical: false,
        invertWheelHorizontal: false,
        invertSwipeVertical: false,
        invertSwipeHorizontal: true,
        swipeThresholdPt: 15.0
    )
    // Trackpad LEFT (Natural ON: deltaX=-20 -> physical +20) -> flipped -> .right
    _ = recognizer.process(ScrollSample(timestamp: 7.0, scrollingDeltaX: -5, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: onlySwipeH)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 7.02, scrollingDeltaX: -15, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: onlySwipeH),
        .switchSpace(.right, consume: true)
    )
    _ = recognizer.process(ScrollSample(timestamp: 7.05, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: onlySwipeH)
    // Trackpad UP (Natural ON: deltaY=-20 -> physical +20) -> NOT flipped -> .left
    _ = recognizer.process(ScrollSample(timestamp: 8.0, scrollingDeltaY: -5, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 1, isInMenuBar: true), config: onlySwipeH)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 8.02, scrollingDeltaY: -15, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 4, isInMenuBar: true), config: onlySwipeH),
        .switchSpace(.left, consume: true)
    )
    _ = recognizer.process(ScrollSample(timestamp: 8.05, isContinuous: true, isDirectionInvertedFromDevice: true, phaseRaw: 8, isInMenuBar: true), config: onlySwipeH)

    // AppSwitcher horizontal wheel uses invertAppSwitchWheelHorizontal independently from Space invertWheelHorizontal
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 9.0, scrollingDeltaX: 3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true), config: onlyMouseH),
        .stepAppSwitcher(.previous, consume: true)
    )
    let onlyAppMouseH = RecognizerConfig(invertAppSwitchWheelHorizontal: true)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 9.2, scrollingDeltaX: 3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: onlyAppMouseH),
        .stepAppSwitcher(.next, consume: true)
    )
}

runTest("EventTapOrderInspector: detects healthy, shadowed by LinearMouse, and missing/disabled states") {
    let scrollMask = EventTapOrderInspector.scrollWheelMask
    let imeOnlyMask: CGEventMask = 1 << CGEventMask(CGEventType.keyDown.rawValue)
    let ownPID: pid_t = 29491

    // 1. IME ahead without scrollWheel mask -> still healthy!
    let healthyTaps = [
        EventTapDescriptor(tappingProcess: 849, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: imeOnlyMask, enabled: true),
        EventTapDescriptor(tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask | imeOnlyMask, enabled: true),
        EventTapDescriptor(tappingProcess: 767, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: true)
    ]
    try expectEqual(EventTapOrderInspector.evaluate(taps: healthyTaps, ownPID: ownPID), .healthy)

    // 2. LinearMouse active HID scroll tap jumps ahead of TopSwitch -> shadowed!
    let shadowedTaps = [
        EventTapDescriptor(tappingProcess: 849, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: imeOnlyMask, enabled: true),
        EventTapDescriptor(tappingProcess: 767, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: true),
        EventTapDescriptor(tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: true)
    ]
    try expectEqual(EventTapOrderInspector.evaluate(taps: shadowedTaps, ownPID: ownPID), .shadowedByOtherScrollTap)

    // 3. Listen-only tap or disabled tap ahead does NOT count as shadowing
    let benignAhead = [
        EventTapDescriptor(tappingProcess: 767, tapPoint: .cghidEventTap, options: .listenOnly, eventsOfInterest: scrollMask, enabled: true),
        EventTapDescriptor(tappingProcess: 768, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: false),
        EventTapDescriptor(tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: true)
    ]
    try expectEqual(EventTapOrderInspector.evaluate(taps: benignAhead, ownPID: ownPID), .healthy)

    // 4. Own tap disabled or missing -> missingOrDisabled
    let disabledOwn = [
        EventTapDescriptor(tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask, enabled: false)
    ]
    try expectEqual(EventTapOrderInspector.evaluate(taps: disabledOwn, ownPID: ownPID), .missingOrDisabled)
}

// MARK: - SkyLight HotKey Bridge Tests

runTest("SkyLight: bridge loads and resolves Space hotkeys safely") {
    let bridge = SkyLightHotKeyBridge.shared
    try expectTrue(bridge.isAvailable, "SkyLight symbols should resolve on macOS")

    let left = bridge.readHotKeyBinding(for: .left)
    let right = bridge.readHotKeyBinding(for: .right)
    try expectTrue(left != nil, "Left space hotkey binding should be readable")
    try expectTrue(right != nil, "Right space hotkey binding should be readable")
    if let left = left, let right = right {
        try expectEqual(left.hotKeyID, 79)
        try expectEqual(right.hotKeyID, 81)
        try expectTrue(left.keyCode != 0xFFFF)
        try expectTrue(right.keyCode != 0xFFFF)
    }
}

runTest("Settings: showInDock defaults to false, persists, and resets cleanly") {
    let suiteName = "com.topswitch.tests.dock.\(UUID().uuidString)"
    guard let suite = UserDefaults(suiteName: suiteName) else {
        throw AssertionError(description: "Failed to create isolated UserDefaults suite")
    }
    defer { suite.removePersistentDomain(forName: suiteName) }

    let settings = TopSwitchSettings(userDefaults: suite)
    try expectEqual(settings.showInDock, false)

    settings.showInDock = true
    let reloaded = TopSwitchSettings(userDefaults: suite)
    try expectEqual(reloaded.showInDock, true)

    reloaded.resetToDefaults()
    try expectEqual(reloaded.showInDock, false)
}

runTest("Direction: Space switching and App switching directions are fully independent") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(
        invertWheelVertical: true,
        invertWheelHorizontal: false,
        invertSwipeVertical: false,
        invertSwipeHorizontal: true,
        invertAppSwitchWheelVertical: false,
        invertAppSwitchWheelHorizontal: true,
        invertAppSwitchSwipeVertical: true,
        invertAppSwitchSwipeHorizontal: false,
        optionScrollSwitchesApps: true
    )

    // Space wheel UP -> inverted to .right
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.0, scrollingDeltaY: 5.0, isContinuous: false, isInMenuBar: true), config: config),
        .switchSpace(.right, consume: true)
    )
    // AppSwitcher wheel UP -> NOT inverted -> .previous
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.5, scrollingDeltaY: 5.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true), config: config),
        .stepAppSwitcher(.previous, consume: true)
    )
    // AppSwitcher wheel HORIZONTAL RIGHT (deltaX < 0) -> inverted to .previous
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 2.0, scrollingDeltaX: -5.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true), config: config),
        .stepAppSwitcher(.previous, consume: true)
    )
}

runTest("Shortcuts: symmetric space/app modifiers, swap, bypass, and persistence") {
    let recognizer = ScrollGestureRecognizer()
    let config = RecognizerConfig(spaceSwitchModifier: .control, scrollBypassModifier: .shift)
    // When spaceSwitchModifier is set and not held (spaceTriggerMatched == false), bare scroll passes through
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.0, scrollingDeltaY: 5.0, isContinuous: false, spaceTriggerMatched: false, isInMenuBar: true), config: config),
        .passThrough
    )
    // When spaceTriggerMatched == true, Space switches normally
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.4, scrollingDeltaY: 5.0, isContinuous: false, spaceTriggerMatched: true, isInMenuBar: true), config: config),
        .switchSpace(.left, consume: true)
    )
    // Bypass modifier passes through
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 1.8, scrollingDeltaY: 5.0, isContinuous: false, bypassKeyHeld: true, isInMenuBar: true), config: config),
        .passThrough
    )
    // Disabling Space switching keeps App switching working while Space scrolling passes through
    let spaceDisabledConfig = RecognizerConfig(enableSpaceSwitching: false, optionScrollSwitchesApps: true)
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 2.2, scrollingDeltaY: 5.0, isContinuous: false, spaceTriggerMatched: true, isInMenuBar: true), config: spaceDisabledConfig),
        .passThrough
    )
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 2.4, scrollingDeltaY: -5.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true), config: spaceDisabledConfig),
        .stepAppSwitcher(.next, consume: true)
    )
    // When Space switching is disabled, App switching may use [] without blocking conflict
    try expectEqual(
        ShortcutConflictDetector.validateAppSwitchModifier([], spaceSwitchModifier: [], spaceSwitchEnabled: false, bypassModifier: []).severity,
        .warning
    )

    let suiteName = "com.topswitch.tests.shortcuts.\(UUID().uuidString)"
    guard let suite = UserDefaults(suiteName: suiteName) else {
        throw AssertionError(description: "Failed to create isolated UserDefaults suite")
    }
    defer { suite.removePersistentDomain(forName: suiteName) }

    let settings = TopSwitchSettings(userDefaults: suite)
    settings.spaceSwitchModifier = .control
    settings.appSwitchModifier = [.control, .option]
    settings.scrollBypassModifier = .shift
    settings.appSwitchCancelKeyCode = 51 // Delete/Backspace
    settings.settingsHotKey = KeyCombo(keyCode: 35, modifiers: [.command, .option]) // ⌥⌘P
    settings.invertAppSwitchWheelVertical = true

    let reloaded = TopSwitchSettings(userDefaults: suite)
    try expectEqual(reloaded.spaceSwitchModifier, .control)
    try expectEqual(reloaded.appSwitchModifier, [.control, .option])
    try expectEqual(reloaded.scrollBypassModifier, .shift)
    try expectEqual(reloaded.appSwitchCancelKeyCode, 51)
    try expectEqual(reloaded.settingsHotKey, KeyCombo(keyCode: 35, modifiers: [.command, .option]))
    try expectEqual(reloaded.invertAppSwitchWheelVertical, true)

    // One-click swap between Space and App modifiers
    reloaded.swapSpaceAndAppModifiers()
    try expectEqual(reloaded.spaceSwitchModifier, [.control, .option])
    try expectEqual(reloaded.appSwitchModifier, .control)

    // Modifier-less app switching and cleared cancel/global shortcuts persist cleanly
    reloaded.appSwitchModifier = []
    reloaded.appSwitchCancelKeyCode = nil
    reloaded.settingsHotKey = nil
    let reloadedCleared = TopSwitchSettings(userDefaults: suite)
    try expectEqual(reloadedCleared.appSwitchModifier, [])
    try expectEqual(reloadedCleared.appSwitchCancelKeyCode, nil)
    try expectEqual(reloadedCleared.settingsHotKey, nil)

    reloadedCleared.resetShortcutsToDefaults()
    try expectEqual(reloadedCleared.spaceSwitchModifier, [])
    try expectEqual(reloadedCleared.appSwitchModifier, .option)
    try expectEqual(reloadedCleared.scrollBypassModifier, [])
    try expectEqual(reloadedCleared.appSwitchCancelKeyCode, 53)
    try expectEqual(reloadedCleared.settingsHotKey, .defaultSettingsHotKey)
    try expectEqual(reloadedCleared.configSnapshot().spaceSwitchModifier, [])
    try expectEqual(reloadedCleared.configSnapshot().appSwitchModifier, .option)

    // Batch reset from swapped triggers never publishes transient equal-modifier snapshot (0, 0)
    reloadedCleared.swapSpaceAndAppModifiers()
    var spaceSnapshots: [RecognizerConfig] = []
    var appSnapshots: [RecognizerConfig] = []
    let spaceSub = reloadedCleared.$spaceSwitchModifier.dropFirst().sink { _ in
        spaceSnapshots.append(reloadedCleared.configSnapshot())
    }
    let appSub = reloadedCleared.$appSwitchModifier.dropFirst().sink { _ in
        appSnapshots.append(reloadedCleared.configSnapshot())
    }
    reloadedCleared.resetShortcutsToDefaults()
    spaceSub.cancel()
    appSub.cancel()
    let allObserved = spaceSnapshots + appSnapshots
    try expectTrue(!spaceSnapshots.isEmpty && !appSnapshots.isEmpty,
                   "Both $spaceSwitchModifier and $appSwitchModifier must fire during batch reset")
    try expectTrue(allObserved.allSatisfy { snap in
        (snap.spaceSwitchModifier == .option && snap.appSwitchModifier == [])
            || (snap.spaceSwitchModifier == [] && snap.appSwitchModifier == .option)
    }, "Batch reset must only expose complete old or new pair, never transient (0, 0)")
    let finalAfterReset = reloadedCleared.configSnapshot()
    try expectEqual(finalAfterReset.spaceSwitchModifier.rawValue, 0)
    try expectEqual(finalAfterReset.appSwitchModifier.rawValue, 2)
}

runTest("Settings: explicit reset clears malformed stored values while preserving unrelated keys") {
    let suiteName = "com.topswitch.tests.malformed-reset.\(UUID().uuidString)"
    guard let suite = UserDefaults(suiteName: suiteName) else {
        throw AssertionError(description: "Failed to create isolated UserDefaults suite")
    }
    defer { suite.removePersistentDomain(forName: suiteName) }

    suite.setPersistentDomain([
        "topswitch.appLanguage": "ja",
        "topswitch.spaceSwitchModifierRaw": 16,
        "topswitch.wheelCooldownSeconds": Double.nan,
        "topswitch.swipeThresholdPt": Double.infinity,
        "com.topswitch.unrelated": "keep"
    ], forName: suiteName)

    let settings = TopSwitchSettings(userDefaults: suite, syncsGlobalLanguage: false)
    // Init normalizes in memory without overwriting malformed disk entries
    try expectEqual(settings.appLanguage, L10n.systemLanguageOption)
    try expectEqual(settings.spaceSwitchModifier.rawValue, 0)
    try expectEqual(settings.wheelCooldownSeconds, 0.25)
    try expectEqual(settings.swipeThresholdPt, 22.0)
    try expectEqual(suite.string(forKey: "topswitch.appLanguage"), "ja")
    try expectEqual(suite.integer(forKey: "topswitch.spaceSwitchModifierRaw"), 16)

    // Shortcut-only reset fixes shortcut key without touching unrelated or non-shortcut preferences
    settings.resetShortcutsToDefaults()
    try expectEqual(suite.integer(forKey: "topswitch.spaceSwitchModifierRaw"), 0)
    try expectEqual(suite.string(forKey: "topswitch.appLanguage"), "ja")
    try expectEqual(suite.string(forKey: "com.topswitch.unrelated"), "keep")

    // Full reset persists canonical defaults for all managed keys and is idempotent
    settings.resetToDefaults()
    settings.resetToDefaults()
    let domain = suite.persistentDomain(forName: suiteName) ?? [:]
    try expectEqual(domain["topswitch.appLanguage"] as? String, "system")
    try expectEqual(domain["topswitch.spaceSwitchModifierRaw"] as? Int, 0)
    try expectEqual(domain["topswitch.wheelCooldownSeconds"] as? Double, 0.25)
    try expectEqual(domain["topswitch.swipeThresholdPt"] as? Double, 22.0)
    try expectEqual(domain["com.topswitch.unrelated"] as? String, "keep")

    let reloaded = TopSwitchSettings(userDefaults: suite, syncsGlobalLanguage: false)
    try expectEqual(reloaded.configSnapshot(), RecognizerConfig())
    try expectEqual(reloaded.appLanguage, "system")
}

runTest("ShortcutConflictDetector: catches internal, dual-trigger, native Cmd+Tab, reserved macOS, and dynamic system conflicts") {
    // 1. Both Space and App set to empty ("无需快捷键") or identical modifier -> blocking
    try expectEqual(
        ShortcutConflictDetector.validateAppSwitchModifier([], spaceSwitchModifier: [], bypassModifier: []).severity,
        .blocking
    )
    try expectEqual(
        ShortcutConflictDetector.validateSpaceSwitchModifier(.option, appSwitchModifier: .option, appSwitchEnabled: true, bypassModifier: []).severity,
        .blocking
    )
    // App disabled -> Space may freely match appSwitchModifier
    try expectEqual(
        ShortcutConflictDetector.validateSpaceSwitchModifier(.option, appSwitchModifier: .option, appSwitchEnabled: false, bypassModifier: []).severity,
        .none
    )
    // Swapped mode: Space = .option, App = [] (modifier-less) -> allowed with soft tip
    try expectEqual(
        ShortcutConflictDetector.validateAppSwitchModifier([], spaceSwitchModifier: .option, bypassModifier: []).severity,
        .warning
    )
    // Both with distinct modifiers: Space = .control, App = .option -> clean
    try expectEqual(
        ShortcutConflictDetector.validateSpaceSwitchModifier(.control, appSwitchModifier: .option, appSwitchEnabled: true, bypassModifier: []).severity,
        .none
    )
    // Conflict with bypassModifier -> blocking
    try expectEqual(
        ShortcutConflictDetector.validateAppSwitchModifier(.control, spaceSwitchModifier: [], bypassModifier: .control).severity,
        .blocking
    )
    try expectEqual(
        ShortcutConflictDetector.validateBypassModifier(.control, spaceSwitchModifier: .control, appSwitchModifier: .option, appSwitchEnabled: true).severity,
        .blocking
    )
    try expectEqual(
        ShortcutConflictDetector.validateAppSwitchModifier(.command, spaceSwitchModifier: [], bypassModifier: []).severity,
        .warning
    )

    // 2. Native Cmd+Tab reserved keys for cancel key
    try expectEqual(ShortcutConflictDetector.validateCancelKeyCode(48).severity, .blocking) // Tab
    try expectEqual(ShortcutConflictDetector.validateCancelKeyCode(12).severity, .blocking) // Q
    try expectEqual(ShortcutConflictDetector.validateCancelKeyCode(4).severity, .blocking)  // H
    try expectEqual(ShortcutConflictDetector.validateCancelKeyCode(53).severity, .none)     // Esc
    try expectEqual(ShortcutConflictDetector.validateCancelKeyCode(51).severity, .none)     // Backspace

    // 3. Global settings hotkey validation
    let bareLetter = ShortcutConflictDetector.validateGlobalSettingsHotKey(KeyCombo(keyCode: 0, modifiers: []), systemHotKeys: [])
    try expectEqual(bareLetter.severity, .blocking)
    let shiftOnly = ShortcutConflictDetector.validateGlobalSettingsHotKey(KeyCombo(keyCode: 0, modifiers: [.shift]), systemHotKeys: [])
    try expectEqual(shiftOnly.severity, .blocking)
    let reservedQuit = ShortcutConflictDetector.validateGlobalSettingsHotKey(KeyCombo(keyCode: 12, modifiers: [.command]), systemHotKeys: [])
    try expectEqual(reservedQuit.severity, .blocking)
    let dynamicSystem = [SystemHotKeyEntry(name: "向左移动一个桌面空间", combo: KeyCombo(keyCode: 123, modifiers: [.control]))]
    let sysHit = ShortcutConflictDetector.validateGlobalSettingsHotKey(KeyCombo(keyCode: 123, modifiers: [.control]), systemHotKeys: dynamicSystem)
    try expectEqual(sysHit.severity, .blocking)
    let validDefault = ShortcutConflictDetector.validateGlobalSettingsHotKey(.defaultSettingsHotKey, systemHotKeys: dynamicSystem)
    try expectEqual(validDefault.severity, .none)
    let validF9 = ShortcutConflictDetector.validateGlobalSettingsHotKey(KeyCombo(keyCode: 101, modifiers: []), systemHotKeys: dynamicSystem)
    try expectEqual(validF9.severity, .none)

    // 4. Unified pure modifier conflict rules & runtime precedence (bypass > app > space)
    try expectEqual(
        ShortcutConflictDetector.triggerConflict(for: .option, against: .option, otherEnabled: true, bypassModifier: []),
        .sameAsOtherTrigger
    )
    try expectEqual(
        ShortcutConflictDetector.triggerConflict(for: .option, against: .option, otherEnabled: false, bypassModifier: []),
        nil
    )
    try expectEqual(
        ShortcutConflictDetector.triggerConflict(for: [.control, .option], against: [], otherEnabled: true, bypassModifier: .control),
        .maskedByBypass
    )
    let legacyDuplicate = RecognizerConfig(
        enableSpaceSwitching: true, optionScrollSwitchesApps: true,
        spaceSwitchModifier: .option, appSwitchModifier: .option, scrollBypassModifier: []
    )
    let duplicateBlocked = ShortcutConflictDetector.runtimeBlockedTriggers(in: legacyDuplicate)
    try expectEqual(duplicateBlocked.spaceBlocked, .sameAsOtherTrigger)
    try expectEqual(duplicateBlocked.appBlocked, nil)
    try expectEqual(ShortcutConflictDetector.runtimeTriggerConflict(forApps: false, in: legacyDuplicate)?.severity, .blocking)
    try expectEqual(ShortcutConflictDetector.runtimeTriggerConflict(forApps: true, in: legacyDuplicate), nil)

    // Bypass takes precedence over same-trigger conflict for BOTH spaces and apps at runtime
    let duplicateWithBypass = RecognizerConfig(
        enableSpaceSwitching: true, optionScrollSwitchesApps: true,
        spaceSwitchModifier: .option, appSwitchModifier: .option, scrollBypassModifier: .option
    )
    let bothBlocked = ShortcutConflictDetector.runtimeBlockedTriggers(in: duplicateWithBypass)
    try expectEqual(bothBlocked.spaceBlocked, .maskedByBypass)
    try expectEqual(bothBlocked.appBlocked, .maskedByBypass)
    let spaceBypassMsg = ShortcutConflictDetector.runtimeTriggerConflict(forApps: false, in: duplicateWithBypass)
    let appBypassMsg = ShortcutConflictDetector.runtimeTriggerConflict(forApps: true, in: duplicateWithBypass)
    try expectEqual(spaceBypassMsg?.severity, .blocking)
    try expectEqual(spaceBypassMsg, appBypassMsg)

    // Superset bypass, disabled side, and clean config
    let supersetBypass = RecognizerConfig(
        enableSpaceSwitching: true, optionScrollSwitchesApps: true,
        spaceSwitchModifier: [.control, .option], appSwitchModifier: [.shift, .option], scrollBypassModifier: .option
    )
    let supersetBlocked = ShortcutConflictDetector.runtimeBlockedTriggers(in: supersetBypass)
    try expectEqual(supersetBlocked.spaceBlocked, .maskedByBypass)
    try expectEqual(supersetBlocked.appBlocked, .maskedByBypass)

    let spaceDisabledSame = RecognizerConfig(
        enableSpaceSwitching: false, optionScrollSwitchesApps: true,
        spaceSwitchModifier: .option, appSwitchModifier: .option, scrollBypassModifier: []
    )
    let spaceDisabledStatus = ShortcutConflictDetector.runtimeBlockedTriggers(in: spaceDisabledSame)
    try expectEqual(spaceDisabledStatus.spaceBlocked, nil)
    try expectEqual(spaceDisabledStatus.appBlocked, nil)

    let appDisabledSame = RecognizerConfig(
        enableSpaceSwitching: true, optionScrollSwitchesApps: false,
        spaceSwitchModifier: .option, appSwitchModifier: .option, scrollBypassModifier: []
    )
    let appDisabledStatus = ShortcutConflictDetector.runtimeBlockedTriggers(in: appDisabledSame)
    try expectEqual(appDisabledStatus.spaceBlocked, nil)
    try expectEqual(appDisabledStatus.appBlocked, nil)

    let cleanStatus = ShortcutConflictDetector.runtimeBlockedTriggers(in: RecognizerConfig())
    try expectEqual(cleanStatus.spaceBlocked, nil)
    try expectEqual(cleanStatus.appBlocked, nil)

    // 5. KeyCodeFormatter function key SSOT (F1-F15)
    let expectedFnKeys: Set<UInt32> = [96, 97, 98, 99, 100, 101, 103, 105, 107, 109, 111, 113, 118, 120, 122]
    for code in UInt32(0)...127 {
        let isFn = KeyCodeFormatter.isFunctionKey(code)
        try expectEqual(isFn, expectedFnKeys.contains(code), "isFunctionKey mismatch for keyCode=\(code)")
        if isFn {
            try expectTrue(KeyCodeFormatter.displaySymbol(for: code).hasPrefix("F"), "Function key must have F-symbol")
        }
    }
}

runTest("Localization: resolves system languages, supports future .lproj bundles, and verifies 100% key/placeholder parity") {
    let currentAvail = ["en", "zh-Hans"]
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["zh-Hans-CN", "en-US"], availableLocalizations: currentAvail), "zh-Hans")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["zh-Hant-TW"], availableLocalizations: currentAvail), "zh-Hans")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["zh_CN"], availableLocalizations: currentAvail), "zh-Hans")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["zh"], availableLocalizations: currentAvail), "zh-Hans")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["en-US", "zh-Hans-CN"], availableLocalizations: currentAvail), "en")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["en-GB"], availableLocalizations: currentAvail), "en")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["ja-JP", "zh-Hans-CN"], availableLocalizations: currentAvail), "en")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["fr-FR"], availableLocalizations: currentAvail), "en")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: [], availableLocalizations: currentAvail), "en")

    // Adding future .lproj bundles works with zero Swift code changes
    let futureAvail = ["en", "zh-Hans", "zh-Hant", "ja", "de"]
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["ja-JP", "en-US"], availableLocalizations: futureAvail), "ja")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["de-DE"], availableLocalizations: futureAvail), "de")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["zh-Hant-HK"], availableLocalizations: futureAvail), "zh-Hant")
    try expectEqual(L10n.resolveLocalizationCode(preferredLanguages: ["es-ES"], availableLocalizations: futureAvail), "en")

    // Verify all bundled .lproj/Localizable.strings exist and match en.lproj keys & %@ placeholders 100%
    // Note: classic SwiftPM llbuild lowercases .lproj directory names (zh-hans.lproj), while SwiftBuild preserves zh-Hans.lproj.
    let installed = L10n.availableLocalizations
    try expectTrue(
        installed.contains { $0.caseInsensitiveCompare("en") == .orderedSame },
        "en.lproj must be bundled"
    )
    try expectTrue(
        installed.contains { $0.caseInsensitiveCompare("zh-Hans") == .orderedSame },
        "zh-Hans.lproj must be bundled"
    )
    try expectTrue(L10n.stringsDictionary(forLocalization: "zh-Hans") != nil, "zh-Hans lookup must be case-insensitive")

    guard let enDict = L10n.stringsDictionary(forLocalization: "en"), !enDict.isEmpty else {
        throw AssertionError(description: "Failed to load en.lproj/Localizable.strings")
    }
    let enKeys = Set(enDict.keys)
    func countPlaceholders(_ s: String) -> Int {
        s.components(separatedBy: "%@").count - 1
    }

    for lang in installed where lang.caseInsensitiveCompare("en") != .orderedSame {
        guard let dict = L10n.stringsDictionary(forLocalization: lang) else {
            throw AssertionError(description: "Failed to load \(lang).lproj/Localizable.strings")
        }
        let keys = Set(dict.keys)
        let missing = enKeys.subtracting(keys).sorted()
        let extra = keys.subtracting(enKeys).sorted()
        try expectEqual(missing, [], "\(lang).lproj missing keys")
        try expectEqual(extra, [], "\(lang).lproj extra orphan keys")
        for key in enKeys {
            let expectedCount = countPlaceholders(enDict[key] ?? "")
            let actualCount = countPlaceholders(dict[key] ?? "")
            try expectEqual(actualCount, expectedCount, "\(lang).lproj placeholder mismatch for key \(key)")
        }
    }

    // Verify runtime lookup in both English and Simplified Chinese
    defer { L10n.overrideLanguageCodeForTesting = nil }
    L10n.overrideLanguageCodeForTesting = "en"
    try expectEqual(ModifierKeyMask([]).displayName, "No Shortcut")
    try expectEqual(SpaceDirection.left.displayName, "Left Space")
    let enConflict = ShortcutConflictDetector.validateCancelKeyCode(48)
    try expectEqual(enConflict.severity, .blocking)
    try expectTrue(enConflict.message?.contains("Tab") == true)

    L10n.overrideLanguageCodeForTesting = "zh-Hans"
    try expectEqual(ModifierKeyMask([]).displayName, "无需快捷键")
    try expectEqual(SpaceDirection.left.displayName, "左桌面")
}

runTest("Localization: manual language switching, canonicalization, native names, and persistence") {
    try expectEqual(L10n.canonicalCode("zh-hans"), "zh-Hans")
    try expectEqual(L10n.canonicalCode("zh_hant_tw"), "zh-Hant-TW")
    try expectEqual(L10n.canonicalCode("pt_br"), "pt-BR")
    try expectEqual(L10n.canonicalCode("EN"), "en")

    let options = L10n.bundledLanguageOptions
    try expectEqual(options.map(\.code), ["en", "zh-Hans"])
    try expectEqual(options.map(\.displayName), ["English", "简体中文"])

    try expectEqual(L10n.normalizedAppLanguageSetting(nil), L10n.systemLanguageOption)
    try expectEqual(L10n.normalizedAppLanguageSetting("system"), L10n.systemLanguageOption)
    try expectEqual(L10n.normalizedAppLanguageSetting("zh-hans"), "zh-Hans")
    try expectEqual(L10n.normalizedAppLanguageSetting("xx-Unknown"), L10n.systemLanguageOption)

    let suiteName = "com.topswitch.tests.language.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer {
        L10n.preferredLanguageOverride = nil
        defaults.removePersistentDomain(forName: suiteName)
    }

    let settings = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: true)
    try expectEqual(settings.appLanguage, L10n.systemLanguageOption)
    try expectEqual(L10n.preferredLanguageOverride, nil)

    settings.appLanguage = "en"
    try expectEqual(settings.appLanguage, "en")
    try expectEqual(L10n.preferredLanguageOverride, "en")
    try expectEqual(L10n.currentLanguageCode, "en")
    try expectEqual(L10n.string("general.language.title"), "Language")

    settings.appLanguage = "zh-hans"
    try expectEqual(settings.appLanguage, "zh-Hans")
    try expectEqual(L10n.preferredLanguageOverride, "zh-Hans")
    try expectEqual(L10n.currentLanguageCode, "zh-Hans")
    try expectEqual(L10n.string("general.language.title"), "界面语言")

    let reloaded = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: false)
    try expectEqual(reloaded.appLanguage, "zh-Hans")

    settings.appLanguage = "nonexistent-lang"
    try expectEqual(settings.appLanguage, L10n.systemLanguageOption)
    try expectEqual(L10n.preferredLanguageOverride, nil)

    settings.appLanguage = "en"
    settings.resetToDefaults()
    try expectEqual(settings.appLanguage, L10n.systemLanguageOption)
    try expectEqual(L10n.preferredLanguageOverride, nil)
}

runTest("Hot-path performance guardrails: TapAutoRestartThrottle & 0-heap-allocation recognizer") {
    var throttle = TapAutoRestartThrottle(windowSeconds: 60, maxRestarts: 3)
    try expectTrue(throttle.shouldAllowRestart(at: 10), "1st restart allowed")
    try expectTrue(throttle.shouldAllowRestart(at: 20), "2nd restart allowed")
    try expectTrue(throttle.shouldAllowRestart(at: 30), "3rd restart allowed")
    try expectFalse(throttle.shouldAllowRestart(at: 40), "4th restart within 60s must throttle")
    try expectTrue(throttle.shouldAllowRestart(at: 71), "Restart allowed after window expiry")
    throttle.reset()
    try expectTrue(throttle.shouldAllowRestart(at: 72), "Reset clears throttle")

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
            timestamp: ts, scrollingDeltaX: 0, scrollingDeltaY: 12,
            fixedPtDeltaX: 0, fixedPtDeltaY: 0, isContinuous: false,
            isDirectionInvertedFromDevice: false, phaseRaw: 0, momentumPhaseRaw: 0,
            isSyntheticEvent: false, spaceTriggerMatched: true, optionKeyHeld: false,
            bypassKeyHeld: false, isInMenuBar: true, isAppSwitchSessionActive: false
        )
        _ = recognizer.process(sample, config: config)
    }
    if let allocs = countThreadHeapAllocations({
        var i = 0
        while i < 2_000 {
            _ = MenuBarHitTester.isPointInMenuBar(CGPoint(x: Double(i % 1500), y: 400), regions: regions)
            ts += 0.30
            let sample = ScrollSample(
                timestamp: ts, scrollingDeltaX: 0, scrollingDeltaY: 12,
                fixedPtDeltaX: 0, fixedPtDeltaY: 0, isContinuous: false,
                isDirectionInvertedFromDevice: false, phaseRaw: 0, momentumPhaseRaw: 0,
                isSyntheticEvent: false, spaceTriggerMatched: true, optionKeyHeld: false,
                bypassKeyHeld: false, isInMenuBar: true, isAppSwitchSessionActive: false
            )
            _ = recognizer.process(sample, config: config)
            i &+= 1
        }
    }) {
        try expectEqual(allocs, 0, "Pure scroll hot-path (menubar hit + recognizer) must perform 0 heap allocations")
    }
}

print("\nSummary: \(passedCount) passed, \(failedCount) failed")
if failedCount > 0 {
    exit(1)
}
