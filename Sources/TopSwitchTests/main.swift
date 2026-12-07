import CoreGraphics
import Foundation
import TopSwitchCore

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

    // Unified invertWheelVertical = true swaps BOTH Space (.left -> .right) and AppSwitcher (.previous -> .next)
    let invertedWheelConfig = RecognizerConfig(invertWheelVertical: true, optionScrollSwitchesApps: true)
    let upInverted = ScrollSample(timestamp: 1.30, scrollingDeltaY: 3.0, isContinuous: false, isDirectionInvertedFromDevice: false, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(upInverted, config: invertedWheelConfig), .stepAppSwitcher(.next, consume: true))

    // Phaseless continuous smooth wheel follows unified invertWheelVertical with anti-overshoot pacing
    let smoothWheelUp = ScrollSample(timestamp: 2.10, scrollingDeltaY: 36.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(smoothWheelUp, config: invertedWheelConfig), .stepAppSwitcher(.next, consume: true))

    // Immediate next smooth frame within 90ms pacing window must NOT overshoot a second app
    let smoothWheelOvershoot = ScrollSample(timestamp: 2.13, scrollingDeltaY: 40.0, isContinuous: true, isDirectionInvertedFromDevice: false, phaseRaw: 0, optionKeyHeld: true, isInMenuBar: true, isAppSwitchSessionActive: true)
    try expectEqual(recognizer.process(smoothWheelOvershoot, config: invertedWheelConfig), .consumeOnly)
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

    // Phased trackpad with invertSwipeVertical = true flips DOWN -> .previous
    let invertedSwipeConfig = RecognizerConfig(invertSwipeVertical: true, swipeThresholdPt: 20.0, optionScrollSwitchesApps: true)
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

    // Option+Scroll horizontal wheel also honors invertWheelHorizontal independently
    try expectEqual(
        recognizer.process(ScrollSample(timestamp: 9.0, scrollingDeltaX: 3.0, isContinuous: false, optionKeyHeld: true, isInMenuBar: true), config: onlyMouseH),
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

print("\nSummary: \(passedCount) passed, \(failedCount) failed")
if failedCount > 0 {
    exit(1)
}
