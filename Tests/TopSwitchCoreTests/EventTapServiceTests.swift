import AppKit
import Combine
import CoreGraphics
import Foundation
import Testing
import os

@testable import TopSwitchCore

private final class RecordingSwitcher: AppSwitching, SpaceSwitching, @unchecked Sendable {
    private struct State: Sendable {
        var steps: [String] = []
        var rejectNext = false
        var beforeStep: (@Sendable () -> Void)?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func beforeNextStep(_ block: @escaping @Sendable () -> Void) {
        state.withLock { $0.beforeStep = block }
    }

    func failNextStep() {
        state.withLock { $0.rejectNext = true }
    }

    func requestStep(_ direction: AppSwitchDirection) -> Bool {
        let hook: (@Sendable () -> Void)? = state.withLock { st in
            defer { st.beforeStep = nil }
            return st.beforeStep
        }
        hook?()
        let failed: Bool = state.withLock { st in
            defer { st.rejectNext = false }
            return st.rejectNext
        }
        if failed {
            record("failed")
        } else {
            step(direction)
        }
        return !failed
    }

    private func record(_ action: String) {
        state.withLock { $0.steps.append(action) }
    }

    var actions: [String] { state.withLock { $0.steps } }
    func step(_ direction: AppSwitchDirection) { record(direction == .previous ? "prev" : "next") }
    func commit() { record("commit") }
    func cancel() { record("cancel") }
    func resetIfNeeded() { record("reset") }
    func switchSpace(_ direction: SpaceDirection, atPoint point: CGPoint?) {
        record("\(direction.rawValue)@\(Int(point?.x ?? -1)),\(Int(point?.y ?? -1))")
    }
}

private final class MockEventTapSystemPort: EventTapSystemPort, @unchecked Sendable {
    struct State: @unchecked Sendable {
        var threadGate: DispatchSemaphore?
        var createGate: DispatchSemaphore?
        var publishedGate: DispatchSemaphore?
        var trusted = true
        var accepting = true
        var modifierDown = true
        var threads = 0
        var created = 0
        var writes = 0
        var enabled: Set<mach_port_t> = []
        var rejectNextEnable = false
        var rejectHIDInteraction = false
    }

    let state = OSAllocatedUnfairLock(initialState: State())
    let defaultTaps = [
        EventTapDescriptor(
            tappingProcess: getpid(),
            tapPoint: .cghidEventTap,
            options: .defaultTap,
            eventsOfInterest: EventTapOrderInspector.scrollWheelMask,
            enabled: true
        )
    ]

    var activeCount: Int { state.withLock { $0.enabled.count } }
    var liveThreads: Int { state.withLock { $0.threads } }
    var writeAttempts: Int { state.withLock { $0.writes } }
    var createdCount: Int { state.withLock { $0.created } }

    func isAccessibilityTrusted() -> Bool { state.withLock { $0.trusted } }
    func currentSystemTaps() -> [EventTapDescriptor] { defaultTaps }
    func ownProcessID() -> pid_t { getpid() }
    func isModifierPhysicallyHeld(_ trigger: ModifierKeyMask) -> Bool { state.withLock { $0.modifierDown } }

    func onTapThreadEnter() {
        let gate: DispatchSemaphore? = state.withLock { st in
            st.threads += 1
            defer { st.threadGate = nil }
            return st.threadGate
        }
        gate?.wait()
    }

    func onBeforeRunLoopRun() {
        let gate: DispatchSemaphore? = state.withLock { st in
            defer { st.publishedGate = nil }
            return st.publishedGate
        }
        gate?.wait()
    }

    func onTapThreadExit() {
        state.withLock { $0.threads -= 1 }
    }

    func createTap(
        location: CGEventTapLocation,
        place: CGEventTapPlacement,
        options: CGEventTapOptions,
        eventsOfInterest: CGEventMask,
        callback: CGEventTapCallBack,
        userInfo: UnsafeMutableRawPointer?
    ) -> CFMachPort? {
        if location == .cghidEventTap
            && eventsOfInterest != EventTapOrderInspector.scrollWheelMask
            && state.withLock({ $0.rejectHIDInteraction })
        {
            return nil
        }
        let gate: DispatchSemaphore? = state.withLock { st in
            st.created += 1
            defer { st.createGate = nil }
            return st.createGate
        }
        gate?.wait()
        return CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
    }

    func setTapEnabled(_ tap: CFMachPort, enabled: Bool) {
        let id = CFMachPortGetPort(tap)
        state.withLock { st in
            st.writes += 1
            if enabled && st.rejectNextEnable {
                st.rejectNextEnable = false
                st.enabled.remove(id)
                return
            }
            if enabled && st.accepting {
                st.enabled.insert(id)
            } else {
                st.enabled.remove(id)
            }
        }
    }

    func isTapEnabled(_ tap: CFMachPort) -> Bool {
        let id = CFMachPortGetPort(tap)
        return state.withLock { $0.enabled.contains(id) }
    }
}

@MainActor
private final class EventTapReplay {
    let suite = "com.topswitch.tests.events.\(UUID().uuidString)"
    let defaults: UserDefaults
    let port: MockEventTapSystemPort
    let recorder = RecordingSwitcher()
    let settings: TopSwitchSettings
    let tap: EventTapService

    init(direct: Bool = false, port: MockEventTapSystemPort = MockEventTapSystemPort()) {
        guard let isolatedDefaults = UserDefaults(suiteName: suite) else {
            preconditionFailure("Unable to create isolated UserDefaults suite \(suite)")
        }
        self.defaults = isolatedDefaults
        self.port = port
        self.settings = TopSwitchSettings(userDefaults: defaults)
        if direct { settings.swapSpaceAndAppModifiers() }
        self.tap = EventTapService(
            settings: settings,
            spaceSwitcher: recorder,
            appSwitcher: recorder,
            port: port
        )
        self.tap.updateMenuBarRegions([
            ScreenMenuBarRegion(menuBarQuartzRect: CGRect(x: -1000, y: 0, width: 1000, height: 24)),
            ScreenMenuBarRegion(menuBarQuartzRect: CGRect(x: 0, y: 0, width: 1440, height: 24))
        ])
        self.tap.runtime.primaryIsHidTap = true
    }

    deinit {
        tap.stop()
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    func failNextStep() { recorder.failNextStep() }
    func beforeNextStep(_ block: @escaping @Sendable () -> Void) { recorder.beforeNextStep(block) }

    var trace: [String] {
        tap.sessionCoordinator.appSwitchQueue.sync {}
        tap.switchQueue.sync {}
        return recorder.actions
    }

    @discardableResult
    func scroll(
        _ flags: CGEventFlags = [],
        x: Int = 50,
        y: Int = 10,
        delta: Int64 = 30,
        phase: CGScrollPhase? = nil,
        momentum: Int64 = 0,
        session: Bool = false,
        timestamp: UInt64? = nil,
        synthetic: Bool = false,
        stopWatchdog: Bool = true,
        edit: ((CGEvent) -> Void)? = nil
    ) -> Bool {
        guard
            let event = CGEvent(
                scrollWheelEvent2Source: nil,
                units: .pixel,
                wheelCount: 1,
                wheel1: Int32(delta),
                wheel2: 0,
                wheel3: 0
            )
        else {
            preconditionFailure("Unable to create synthetic scroll CGEvent")
        }
        event.flags = flags
        event.location = CGPoint(x: x, y: y)
        if let timestamp { event.timestamp = timestamp }
        event.setIntegerValueField(.eventSourceUnixProcessID, value: synthetic ? 123 : 0)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: delta)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: phase == nil && momentum == 0 ? 0 : 1)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
        edit?(event)
        let result =
            session
            ? tap.handleFallbackScrollEvent(type: .scrollWheel, event: event)
            : tap.handlePrimaryScrollEvent(type: .scrollWheel, event: event, primaryIsHid: tap.runtime.primaryIsHidTap)
        if stopWatchdog {
            tap.inputState.withLock { $0.session.stopWatchdog() }
        }
        return result != nil
    }

    @discardableResult
    func interact(
        _ type: CGEventType,
        code: Int64 = 0,
        flags: CGEventFlags = [],
        own: Bool = false
    ) -> CGEventFlags? {
        guard let event = CGEvent(source: nil) else {
            preconditionFailure("Unable to create synthetic interaction CGEvent")
        }
        event.type = type
        event.flags = flags
        event.setIntegerValueField(.keyboardEventKeycode, value: code)
        if own {
            event.setIntegerValueField(.eventSourceUserData, value: TopSwitchConstants.syntheticEventUserData)
        }
        return tap.handleInteractionEvent(type: type, event: event) == nil ? nil : event.flags
    }

    func onTapThread(_ work: @escaping () -> Void) {
        guard let loop = tap.runtime.currentTapRunLoop() else {
            preconditionFailure("Expected active tap run loop")
        }
        let done = DispatchSemaphore(value: 0)
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) {
            work()
            done.signal()
        }
        CFRunLoopWakeUp(loop)
        #expect(done.wait(timeout: .now() + 2) == .success)
    }
}

@Suite("EventTapService and Topology", .serialized)
struct EventTapServiceTests {
    private static func waitFor(_ timeout: TimeInterval = 2.0, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return condition()
    }

    @Test("EventTapOrderInspector detects healthy, shadowed, and missing/disabled states")
    func eventTapOrderInspector() {
        let ownPID: pid_t = 100
        let linearMousePID: pid_t = 200
        let scrollMask = EventTapOrderInspector.scrollWheelMask

        let ownTap = EventTapDescriptor(
            tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask,
            enabled: true)
        let otherTap = EventTapDescriptor(
            tappingProcess: linearMousePID, tapPoint: .cghidEventTap, options: .defaultTap,
            eventsOfInterest: scrollMask, enabled: true)
        let passiveTap = EventTapDescriptor(
            tappingProcess: linearMousePID, tapPoint: .cghidEventTap, options: .listenOnly,
            eventsOfInterest: scrollMask, enabled: true)
        let disabledOwn = EventTapDescriptor(
            tappingProcess: ownPID, tapPoint: .cghidEventTap, options: .defaultTap, eventsOfInterest: scrollMask,
            enabled: false)

        #expect(EventTapOrderInspector.evaluate(taps: [ownTap, otherTap], ownPID: ownPID) == .healthy)
        #expect(EventTapOrderInspector.evaluate(taps: [passiveTap, ownTap], ownPID: ownPID) == .healthy)
        #expect(EventTapOrderInspector.evaluate(taps: [otherTap, ownTap], ownPID: ownPID) == .shadowedByOtherScrollTap)
        #expect(EventTapOrderInspector.evaluate(taps: [disabledOwn], ownPID: ownPID) == .missingOrDisabled)
        #expect(EventTapOrderInspector.evaluate(taps: [], ownPID: ownPID) == .missingOrDisabled)
    }

    @Test("TapAutoRestartThrottle enforces sliding window limit and reset")
    func tapAutoRestartThrottle() {
        var throttle = TapAutoRestartThrottle(windowSeconds: 60, maxRestarts: 3)
        let r1 = throttle.shouldAllowRestart(at: 10)
        let r2 = throttle.shouldAllowRestart(at: 20)
        let r3 = throttle.shouldAllowRestart(at: 30)
        let r4 = throttle.shouldAllowRestart(at: 40)
        let r5 = throttle.shouldAllowRestart(at: 71)
        throttle.reset()
        let r6 = throttle.shouldAllowRestart(at: 72)
        #expect(r1 && r2 && r3 && !r4 && r5 && r6)
    }

    @Test("Event pipeline modifiers, dedup, interaction transfer, and cancellation (E01-E12, E20-E28)")
    @MainActor
    func eventPipelineCoreScenarios() {
        let option = CGEventFlags.maskAlternate
        let masks = (0..<16).map { ModifierKeyMask(rawValue: UInt32($0)).cgEventFlags }

        // E01: outside menu bar passes through all 16 masks
        do {
            let r = EventTapReplay()
            #expect(masks.allSatisfy { r.scroll($0, y: 150) })
            #expect(r.trace.isEmpty)
        }

        // E02: inside menu bar across all 16 masks
        for flags in masks {
            let r = EventTapReplay()
            let forwarded = r.scroll(flags)
            if flags.isEmpty {
                #expect(!forwarded && r.trace == ["left@50,10"])
            } else if flags == option {
                #expect(!forwarded && r.trace == ["prev"])
            } else {
                #expect(forwarded && r.trace.isEmpty)
            }
        }

        // E03-E06
        do {
            let r = EventTapReplay()
            r.settings.consumeScrollEvent = false
            #expect(r.scroll(x: -50))
            #expect(r.trace == ["left@-50,10"])
        }
        do {
            let r = EventTapReplay()
            r.settings.isEnabled = false
            #expect(r.scroll())
            #expect(r.scroll(option))
            #expect(r.trace.isEmpty)
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 1, phase: .began, timestamp: 10)
            r.scroll(delta: 11, phase: .changed, timestamp: 11)
            #expect(r.scroll(delta: 11, phase: .changed, session: true, timestamp: 11))
            #expect(r.trace.isEmpty)
            r.scroll(delta: 10, phase: .changed, session: true, timestamp: 12)
            #expect(r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            #expect(!r.scroll(session: true))
            #expect(r.trace == ["left@50,10"])
        }

        // E07-E12
        do {
            let r = EventTapReplay()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.interact(.flagsChanged)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            #expect(r.interact(.keyDown, code: 53, flags: option) == nil)
            r.interact(.flagsChanged)
            #expect(r.trace == ["prev", "cancel"])
        }
        do {
            let r = EventTapReplay()
            r.settings.appSwitchModifier = [.control, .option]
            r.scroll([.maskControl, option])
            _ = r.trace
            let flags = r.interact(.flagsChanged, flags: [.maskControl, option, .maskShift])
            #expect(r.trace == ["prev"] && flags == [.maskCommand, .maskShift])
            r.interact(.flagsChanged, flags: option)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            _ = r.trace
            let flags = [12, 4, 48].flatMap { code in
                [CGEventType.keyDown, .keyUp].map { r.interact($0, code: Int64(code), flags: option) }
            }
            #expect(flags.allSatisfy { $0 == .maskCommand } && r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            #expect(r.interact(.keyDown, code: 53, flags: .maskCommand, own: true) == .maskCommand)
            #expect(r.trace == ["prev"])
        }
        for code in [36, 76] {
            let r = EventTapReplay(direct: true)
            r.scroll()
            #expect(r.interact(.keyDown, code: Int64(code)) == nil)
            r.interact(.keyDown, code: Int64(code))
            #expect(r.trace == ["prev", "commit"])
            #expect(r.tap.inputState.withLock { $0.session.idleCommitWorkItem == nil })
        }

        // E20-E28
        do {
            let r = EventTapReplay()
            let trigger: ModifierKeyMask = [.control, .option]
            let validation = ShortcutConflictDetector.validateAppSwitchModifier(
                trigger, spaceSwitchModifier: [], spaceSwitchEnabled: true, bypassModifier: .option
            )
            r.settings.scrollBypassModifier = .option
            r.settings.appSwitchModifier = trigger
            r.scroll(trigger.cgEventFlags)
            #expect(validation.severity == .blocking || r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay(direct: true)
            let blocked = ShortcutConflictDetector.validateCancelKeyCode(36).severity == .blocking
            r.settings.appSwitchCancelKeyCode = 36
            r.scroll()
            r.interact(.keyDown, code: 36)
            #expect(blocked || r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll()
            r.settings.isEnabled = false
            r.tap.setPaused(true)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(r.trace == ["reset"])
        }
        do {
            let r = EventTapReplay()
            r.settings.appSwitchCancelKeyCode = 51
            r.scroll(option)
            r.interact(.keyDown, code: 51, flags: option)
            r.interact(.flagsChanged)
            #expect(r.trace == ["prev", "cancel"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll()
            _ = r.trace
            let down = r.interact(.leftMouseDown)
            let up = r.interact(.leftMouseUp)
            #expect(down == .maskCommand && up == .maskCommand)
            #expect(Self.waitFor(1.5) { r.trace == ["prev", "commit"] })
        }
        do {
            let r = EventTapReplay()
            r.settings.isEnabled = false
            let settings = TopSwitchSettings(userDefaults: r.defaults)
            var published: Bool?
            var snapshot: Bool?
            let token = settings.$isEnabled.dropFirst().sink { enabled in
                published = enabled
                snapshot = settings.configSnapshot().isEnabled
            }
            settings.isEnabled = true
            token.cancel()
            #expect(published == true && snapshot == true && settings.configSnapshot().isEnabled)
        }
        do {
            let r = EventTapReplay()
            #expect(r.scroll(option, y: 120, delta: 2, phase: .began))
            #expect(r.scroll(option, phase: .changed))
            #expect(r.trace.isEmpty)
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, phase: .began)
            r.interact(.flagsChanged)
            _ = r.trace
            r.scroll(phase: .changed)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, phase: .began)
            r.interact(.keyDown, code: 53, flags: option)
            r.scroll(option, phase: .changed)
            #expect(r.trace == ["prev", "cancel"])
        }
    }

    @Test("Modifierless idle auto-commit, click deferral, and teardown cleanup (E13-E19)")
    @MainActor
    func idleAutoCommitAndClickDeferral() {
        // Immediate cancel, pause, and teardown paths (isolated from wall-clock auto-commit budgets)
        let escape = EventTapReplay(direct: true)
        escape.scroll()
        escape.interact(.keyDown, code: 53)
        #expect(escape.trace == ["prev", "cancel"])

        let pause = EventTapReplay(direct: true)
        pause.scroll()
        _ = pause.trace
        pause.settings.isEnabled = false
        pause.tap.setPaused(true)
        #expect(pause.trace == ["prev", "reset"] && !pause.tap.isAppSwitchSessionActive)

        let teardown = EventTapReplay(direct: true)
        teardown.scroll()
        _ = teardown.trace
        teardown.tap.runtime.teardownTaps(on: CFRunLoopGetCurrent())
        #expect(!teardown.tap.isAppSwitchSessionActive)
        #expect(teardown.tap.inputState.withLock { $0.session.idleCommitWorkItem == nil })
        #expect(teardown.trace == ["prev", "cancel"] || teardown.trace == ["prev", "reset"])

        // E13 & E15: idle auto-commits after 0.85s while periodic tiny frames keep small alive past idle's commit
        let idle = EventTapReplay(direct: true)
        let small = EventTapReplay(direct: true)
        idle.scroll()
        small.scroll(phase: .began)
        #expect(idle.trace == ["prev"])
        var lastPulse = Date()
        var pulseIndex = 0
        let idleCommitted = Self.waitFor(2.5) {
            let now = Date()
            if now.timeIntervalSince(lastPulse) >= 0.15 {
                lastPulse = now
                pulseIndex += 1
                small.scroll(delta: pulseIndex.isMultiple(of: 2) ? -1 : 1, phase: .changed)
            }
            return idle.trace == ["prev", "commit"]
        }
        #expect(idleCommitted)
        #expect(small.trace == ["prev"])
        small.interact(.keyDown, code: 53)

        // E14: an additional scroll extends idleCommitDeadline and commits after the extended deadline
        let more = EventTapReplay(direct: true)
        more.settings.wheelCooldownSeconds = RecognizerConfig.wheelCooldownRange.lowerBound
        more.scroll()
        let firstDeadline = more.tap.inputState.withLock { $0.session.idleCommitDeadline }
        Thread.sleep(forTimeInterval: 0.15)
        #expect(more.trace == ["prev"])
        more.scroll()
        let extendedDeadline = more.tap.inputState.withLock { $0.session.idleCommitDeadline }
        #expect(extendedDeadline > firstDeadline)
        #expect(more.trace == ["prev", "prev"])
        #expect(Self.waitFor(2.5) { more.trace == ["prev", "prev", "commit"] })

        // E17: rapid restart after click flushes pending click commit first
        let rapid = EventTapReplay(direct: true)
        rapid.scroll()
        _ = rapid.trace
        rapid.interact(.leftMouseDown)
        rapid.interact(.leftMouseUp)
        rapid.scroll()
        Thread.sleep(forTimeInterval: 0.08)
        #expect(rapid.trace == ["prev", "commit", "prev"] && rapid.tap.isAppSwitchSessionActive)
    }

    @Test("Queue races, cross-source isolation, dedup window, and raw-delta handling (E29-E76)")
    @MainActor
    func eventPipelineEdgeCasesE29ToE76() {
        let option = CGEventFlags.maskAlternate

        // E29-E35
        do {
            let r = EventTapReplay(direct: true)
            r.scroll()
            _ = r.trace
            r.tap.sessionCoordinator.watchdogQueue.suspend()
            r.interact(.leftMouseUp)
            r.tap.setPaused(true)
            r.tap.sessionCoordinator.watchdogQueue.resume()
            Thread.sleep(forTimeInterval: 0.08)
            #expect(r.trace == ["prev", "reset"])
            #expect(r.tap.inputState.withLock { $0.session.pendingClickCommit == nil })
        }
        do {
            let r = EventTapReplay()
            r.tap.switchQueue.suspend()
            r.scroll()
            r.tap.setPaused(true)
            r.tap.switchQueue.resume()
            #expect(r.trace == ["reset"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll()
            let oldTimer = r.tap.inputState.withLock { $0.session.timerRevision }
            r.interact(.keyDown, code: 53)
            r.scroll()
            r.tap.commitIfCurrent(oldTimer)
            #expect(r.trace == ["prev", "cancel", "prev"] && r.tap.isAppSwitchSessionActive)
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll(phase: .began)
            let initial = r.tap.inputState.withLock { $0.session.idleCommitDeadline }
            r.scroll(delta: 0, phase: .changed)
            r.scroll(phase: .ended)
            #expect(r.tap.inputState.withLock { $0.session.idleCommitDeadline == initial })
            #expect(r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay()
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll(option)
            r.settings.enableAppSwitching = false
            r.tap.cancelAppSwitching()
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(r.trace == ["reset"] && !r.tap.isAppSwitchSessionActive)
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 5, phase: .began)
            r.settings.enableAppSwitching = false
            r.tap.cancelAppSwitching()
            _ = r.trace
            r.scroll(delta: 19, phase: .changed)
            #expect(r.trace == ["reset", "left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.tap.switchQueue.suspend()
            r.scroll()
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.settings.enableSpaceSwitching = true
            r.tap.switchQueue.resume()
            #expect(r.trace.isEmpty)
        }

        // E36: raw scroll & momentum phases match AppKit NSEvent bridge
        func matchesSystem(_ field: CGEventField, _ raw: Int64) -> Bool {
            guard
                let event = CGEvent(
                    scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0
                )
            else {
                return false
            }
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event.setIntegerValueField(field, value: raw)
            guard let ns = NSEvent(cgEvent: event) else { return false }
            return field == .scrollWheelEventScrollPhase
                ? ns.phase == ScrollFrame.scrollPhase(raw)
                : ns.momentumPhase == ScrollFrame.momentumPhase(raw)
        }
        #expect([0, 1, 2, 4, 8, 128].allSatisfy { matchesSystem(.scrollWheelEventScrollPhase, $0) })
        #expect([0, 1, 2, 3].allSatisfy { matchesSystem(.scrollWheelEventMomentumPhase, $0) })

        // E37-E47
        do {
            let r = EventTapReplay()
            r.scroll(option, delta: 1, phase: .began)
            r.scroll(option, delta: 21, phase: .changed)
            r.scroll(option, delta: 0, phase: .ended)
            r.interact(.flagsChanged)
            for phase: Int64 in [1, 2, 3] { r.scroll(momentum: phase) }
            #expect(r.trace == ["prev", "commit"])
            #expect(r.tap.inputState.withLock { !$0.recognizer.hasActiveMenuBarTracking })
        }
        do {
            let r = EventTapReplay()
            r.tap.stop()
            let pass = r.scroll(option)
            #expect(pass && r.trace == ["reset"] && !r.tap.isAppSwitchSessionActive)
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, phase: .began)
            _ = r.trace
            r.tap.runtime.teardownTaps(on: CFRunLoopGetCurrent())
            _ = r.trace
            r.scroll(phase: .changed)
            r.scroll(phase: .ended)
            r.scroll(phase: .began)
            #expect(r.trace == ["prev", "reset", "left@50,10"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll(phase: .began)
            let (firstID, deadline) = r.tap.inputState.withLock {
                ($0.session.idleCommitWorkItem.map(ObjectIdentifier.init), $0.session.idleCommitDeadline)
            }
            for _ in 0..<10 { r.scroll(delta: 1, phase: .changed) }
            let extended = r.tap.inputState.withLock {
                firstID != nil
                    && firstID == $0.session.idleCommitWorkItem.map(ObjectIdentifier.init)
                    && $0.session.idleCommitDeadline > deadline
            }
            r.interact(.keyDown, code: 53)
            #expect(extended && r.trace == ["prev", "cancel"])
            #expect(r.tap.inputState.withLock { $0.session.idleCommitWorkItem == nil })
        }
        do {
            let r = EventTapReplay(direct: true)
            r.failNextStep()
            r.scroll(phase: .began)
            _ = r.trace
            let keyboard = r.interact(.keyDown, code: 0)
            r.scroll(phase: .changed)
            #expect(r.trace == ["failed"] && keyboard == [] && !r.tap.isAppSwitchSessionActive)
            #expect(r.tap.inputState.withLock { $0.session.idleCommitWorkItem == nil })
        }
        do {
            let r = EventTapReplay(direct: true)
            r.failNextStep()
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll(phase: .began)
            r.scroll(phase: .changed)
            r.interact(.keyDown, code: 36)
            r.scroll(phase: .began)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            _ = r.trace
            r.interact(.keyDown, code: 36)
            #expect(r.trace == ["failed", "prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, phase: .began)
            _ = r.trace
            r.tap.setPaused(true)
            r.tap.setPaused(true)
            #expect(r.scroll(option, phase: .changed) && r.trace == ["prev", "reset"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll()
            _ = r.trace
            r.interact(.tapDisabledByTimeout)
            let input = r.interact(.keyDown, code: 13)
            #expect(r.trace == ["prev", "reset"] && input == [] && !r.tap.isAppSwitchSessionActive)
            #expect(r.tap.inputState.withLock { $0.session.idleCommitWorkItem == nil })
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            _ = r.trace
            guard let disabledEvent = CGEvent(source: nil) else {
                Issue.record("Unable to create CGEvent")
                return
            }
            _ = r.tap.handlePrimaryScrollEvent(
                type: .tapDisabledByUserInput, event: disabledEvent, primaryIsHid: true)
            r.interact(.flagsChanged)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll()
            _ = r.trace
            let down = r.interact(.keyDown, code: 13)
            let up = r.interact(.keyUp, code: 13)
            #expect(r.trace == ["prev", "cancel"] && down == [] && up == [] && !r.tap.isAppSwitchSessionActive)
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            _ = r.trace
            let down = r.interact(.keyDown, code: 1, flags: [option, .maskShift])
            #expect(r.trace == ["prev", "cancel"] && down == [option, .maskShift])
        }

        // E48-E59
        do {
            let r = EventTapReplay()
            guard let event = CGEvent(source: nil) else {
                Issue.record("Unable to create CGEvent")
                return
            }
            for i in 0..<10_000 {
                _ = r.tap.handleInteractionEvent(
                    type: i.isMultiple(of: 2) ? .tapDisabledByUserInput : .tapDisabledByTimeout,
                    event: event
                )
            }
            #expect(r.trace.isEmpty && r.tap.inputState.withLock { $0.session.actionRevision == 0 })
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            _ = r.trace
            r.interact(.tapDisabledByUserInput)
            r.interact(.tapDisabledByTimeout)
            r.interact(.flagsChanged)
            r.scroll(option)
            r.interact(.flagsChanged)
            #expect(r.trace == ["prev", "reset", "prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.interact(.tapDisabledByUserInput)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            _ = r.trace
            r.interact(.leftMouseUp)
            r.interact(.tapDisabledByUserInput)
            let rev = r.tap.inputState.withLock { $0.session.timerRevision }
            r.tap.flushClickIfCurrent(rev)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            for ts in 1...65 { r.scroll(y: 150, timestamp: UInt64(ts)) }
            let recent = r.scroll(session: true, timestamp: 65)
            let older = r.scroll(session: true, timestamp: 2)
            let expired = r.scroll(session: true, timestamp: 1)
            #expect(recent && older && !expired && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            let start = ScrollSample(
                timestamp: 0, scrollingDeltaY: 5, isContinuous: true, phaseRaw: 1, isInMenuBar: false)
            _ = r.tap.inputState.withLock { $0.recognizer.process(start, config: r.settings.configSnapshot()) }
            #expect(r.scroll(y: 120, phase: .changed) && r.scroll(phase: .changed) && r.trace.isEmpty)
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 18, phase: .began)
            let stray = r.scroll(delta: -40, phase: .changed, session: true, synthetic: true)
            let notYet = r.trace.isEmpty
            r.scroll(delta: 4, phase: .changed)
            #expect(stray && notYet && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, delta: 12, phase: .began, session: true, synthetic: true)
            let stray = r.scroll(option, delta: 0, phase: .ended)
            r.scroll(option, delta: 8, phase: .changed, session: true, synthetic: true)
            #expect(stray && r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 20, phase: .began)
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.settings.enableSpaceSwitching = true
            let tail = r.scroll(delta: 2, phase: .changed)
            let notYet = r.trace.isEmpty
            r.scroll(delta: -22, phase: .began)
            #expect(tail && notYet && r.trace == ["right@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, delta: 20, phase: .began)
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.scroll(option, delta: 2, phase: .changed)
            #expect(r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.scroll(delta: 22, phase: .began)
            let deadline = r.tap.inputState.withLock { $0.session.idleCommitDeadline }
            let stray = r.scroll(delta: -30, phase: .changed, session: true, synthetic: true)
            let unchanged = r.tap.inputState.withLock { $0.session.idleCommitDeadline == deadline }
            r.scroll(delta: 1, phase: .changed)
            let extended = r.tap.inputState.withLock { $0.session.idleCommitDeadline > deadline }
            #expect(!stray && unchanged && extended && r.trace == ["prev"])
        }
        do {
            let r = EventTapReplay()
            let first = r.scroll(y: 300, delta: 5, phase: .began, session: true, synthetic: true)
            let second = r.scroll(y: 300, delta: 1, phase: .began)
            let outside = r.scroll(y: 300, delta: 5, phase: .changed, session: true, synthetic: true)
            r.scroll(y: 300, delta: 0, phase: .ended)
            let entering = r.scroll(delta: 30, phase: .changed, session: true, synthetic: true)
            let fresh = r.scroll(delta: -30, phase: .began, session: true, synthetic: true)
            #expect(first && second && outside && entering && !fresh && r.trace == ["right@50,10"])
        }

        // E60-E76
        do {
            let r = EventTapReplay(direct: true)
            r.failNextStep()
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll()
            let q = r.interact(.keyDown, code: 12)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(q == [] && !r.tap.isAppSwitchSessionActive && r.trace.isEmpty)
        }
        for key in [4, 12, 48, 49, 123, 124, 125, 126] {
            let r = EventTapReplay()
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll(option)
            let held = r.interact(.flagsChanged, flags: [option, .maskShift])
            let down = r.interact(.keyDown, code: Int64(key), flags: option)
            let up = r.interact(.keyUp, code: Int64(key), flags: option)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(held == [option, .maskShift] && down == option && up == option && r.trace.isEmpty)
        }
        do {
            let r = EventTapReplay(direct: true)
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll()
            let down = r.interact(.leftMouseDown)
            let up = r.interact(.leftMouseUp)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(down == [] && up == [] && r.trace.isEmpty && !r.tap.isAppSwitchSessionActive)
            #expect(r.tap.inputState.withLock { $0.session.pendingClickCommit == nil })
        }
        do {
            let r = EventTapReplay(direct: true)
            let entered = DispatchSemaphore(value: 0)
            let allow = DispatchSemaphore(value: 0)
            r.beforeNextStep {
                entered.signal()
                _ = allow.wait(timeout: .now() + 2)
            }
            r.scroll(phase: .began)
            let started = entered.wait(timeout: .now() + 1) == .success
            let q = r.interact(.keyDown, code: 12)
            r.scroll(phase: .began)
            allow.signal()
            _ = r.trace
            let transferred = r.interact(.keyDown, code: 4)
            r.interact(.keyDown, code: 36)
            #expect(started && q == [] && transferred == .maskCommand)
            #expect(r.trace == ["prev", "cancel", "prev", "commit"])
        }
        do {
            let r = EventTapReplay(direct: true)
            r.tap.sessionCoordinator.appSwitchQueue.suspend()
            r.scroll()
            let first = r.interact(.keyDown, code: 36)
            r.scroll()
            let second = r.interact(.keyDown, code: 4)
            r.tap.sessionCoordinator.appSwitchQueue.resume()
            #expect(first == nil && second == [] && r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 1, phase: .began, timestamp: 0)
            r.scroll(delta: 11, phase: .changed, timestamp: 0)
            let copy = r.scroll(delta: 11, phase: .changed, session: true, timestamp: 0)
            let waiting = r.trace.isEmpty
            r.scroll(delta: 11, phase: .changed, session: true, timestamp: 0)
            #expect(copy && waiting && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 2, phase: .began, timestamp: 99)
            r.scroll(delta: 20, phase: .changed, session: true, timestamp: 99)
            #expect(r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: -40) { $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: 0.25) }
            #expect(r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option, delta: 30, session: true) {
                $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis2, value: -1)
            }
            #expect(r.trace == ["next"])
        }
        do {
            let r = EventTapReplay()
            let omitPrecision = { (e: CGEvent) in e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0) }
            r.scroll(y: 300, delta: 1, phase: .began, edit: omitPrecision)
            let moved = r.scroll(phase: .changed, edit: omitPrecision)
            let tail = r.scroll(momentum: 1, edit: omitPrecision)
            #expect(moved && tail && r.trace.isEmpty)
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 20, phase: .began) { $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: -1) }
            let waiting = r.trace.isEmpty
            r.scroll(delta: 2, phase: .changed)
            #expect(waiting && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.scroll(delta: -30, phase: .began, session: true, synthetic: true)
            r.scroll(delta: -90, momentum: 1, session: true, synthetic: true)
            #expect(r.trace == ["prev", "commit"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 15, phase: .began, session: true, synthetic: true)
            r.scroll(delta: 5, phase: .changed, session: true, synthetic: true) {
                $0.setIntegerValueField(.eventSourceUnixProcessID, value: 321)
            }
            let waiting = r.trace.isEmpty
            r.scroll(delta: 5, phase: .changed, session: true, synthetic: true)
            #expect(waiting && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 2, phase: .began, timestamp: 77)
            r.scroll(delta: 10, phase: .changed, timestamp: 78)
            let rewritten = r.scroll(delta: -50, phase: .changed, session: true, timestamp: 78)
            let waiting = r.trace.isEmpty
            r.scroll(delta: 10, phase: .changed, timestamp: 79)
            #expect(rewritten && waiting && r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: 11, phase: .began)
            r.scroll(delta: 11, phase: .changed) {
                $0.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
                $0.setDoubleValueField(.scrollWheelEventAcceleratedDeltaAxis1, value: 11.25)
            }
            #expect(r.trace == ["left@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll(delta: -30) { $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: .nan) }
            #expect(r.trace == ["right@50,10"])
        }
        do {
            let r = EventTapReplay()
            r.scroll()
            _ = r.trace
            r.scroll(option, delta: 12, phase: .began)
            r.scroll(delta: 50, phase: .began, session: true, synthetic: true)
            r.scroll(option, delta: 10, phase: .changed)
            #expect(r.trace == ["left@50,10", "prev"])
        }
    }

    @Test("TapEnergy: thread lifecycle, races, fallback degradation, watchdog, pause/resume, and revocation")
    @MainActor
    func tapEnergyLifecycleAndResilience() async {
        func idle(_ port: MockEventTapSystemPort) -> Bool {
            Self.waitFor { port.liveThreads == 0 && port.activeCount == 0 }
        }

        // 1. Delayed thread startup timeout -> stale thread exits, retry leaves single tap set
        do {
            let r = EventTapReplay()
            let gate = DispatchSemaphore(value: 0)
            r.port.state.withLock { $0.threadGate = gate }
            #expect(!r.tap.start())
            #expect(r.tap.runtime.currentTapRunLoop() == nil)
            let started = r.tap.start()
            gate.signal()
            #expect(started && Self.waitFor { r.port.liveThreads == 1 && r.port.activeCount == 2 })
            r.tap.stop()
            #expect(idle(r.port))
        }

        // 2. Pause or stop cancels unpublished thread cleanly
        for pause in [true, false] {
            let r = EventTapReplay()
            let gate = DispatchSemaphore(value: 0)
            let finished = OSAllocatedUnfairLock(initialState: false)
            r.port.state.withLock { $0.threadGate = gate }
            DispatchQueue.global().async {
                _ = r.tap.start()
                finished.withLock { $0 = true }
            }
            #expect(Self.waitFor { r.port.liveThreads == 1 })
            if pause { r.tap.setPaused(true) } else { r.tap.stop() }
            gate.signal()
            #expect(Self.waitFor { finished.withLock { $0 } })
            #expect(idle(r.port) && !r.tap.isRunning)
        }

        // 3. Pause before tap installation exits idle thread without creating ports, resume recovers
        do {
            let r = EventTapReplay()
            let gate = DispatchSemaphore(value: 0)
            let before = r.port.state.withLock { st -> Int in
                st.publishedGate = gate
                return st.created
            }
            DispatchQueue.global().async { _ = r.tap.start() }
            #expect(Self.waitFor { r.port.state.withLock { $0.publishedGate == nil } })
            r.tap.setPaused(true)
            gate.signal()
            #expect(idle(r.port) && r.tap.runtime.currentTapRunLoop() == nil && r.port.createdCount == before)
            r.tap.setPaused(false)
            #expect(r.tap.isRunning && r.port.activeCount == 2)
            r.tap.stop()
            #expect(idle(r.port))
        }

        // 4. Pause mid-installation aborts late activation and health timer
        do {
            let r = EventTapReplay()
            let gate = DispatchSemaphore(value: 0)
            r.port.state.withLock { $0.createGate = gate }
            DispatchQueue.global().async { _ = r.tap.start() }
            #expect(Self.waitFor { r.port.state.withLock { $0.createGate == nil } })
            r.tap.setPaused(true)
            gate.signal()
            #expect(idle(r.port) && !r.tap.isRunning)
            #expect(r.tap.runtime.healthQueue.sync { r.tap.runtime.healthTimer == nil })
        }

        // 5. Repeated startup failures leak zero worker threads
        do {
            let r = EventTapReplay()
            r.port.state.withLock { $0.accepting = false }
            for _ in 0..<8 { #expect(!r.tap.start()) }
            r.port.state.withLock { $0.accepting = true }
            #expect(idle(r.port) && !r.tap.isRunning)
        }

        // 6. HID tap enable failure falls back to single Session tap without duplicate events
        do {
            let r = EventTapReplay()
            r.port.state.withLock { $0.rejectNextEnable = true }
            #expect(r.tap.start() && r.port.activeCount == 1)
            r.onTapThread {
                #expect(!r.tap.runtime.primaryIsHidTap)
                #expect(!r.scroll())
            }
            #expect(r.trace == ["left@50,10"])
            r.tap.stop()
            #expect(idle(r.port))
        }

        // 7. HID interaction tap unavailable falls back to Session interaction tap, preserves selection during reinstall
        do {
            let r = EventTapReplay()
            r.port.state.withLock { $0.rejectHIDInteraction = true }
            #expect(r.tap.start() && r.port.activeCount == 2)
            r.port.state.withLock { $0.rejectHIDInteraction = false }
            r.onTapThread {
                r.scroll(.maskAlternate)
                r.tap.runtime.reinstallTapsAsync(on: CFRunLoopGetCurrent(), verifyPriorityAfterward: true)
            }
            r.onTapThread {}
            #expect(r.trace == ["prev"] && r.port.activeCount == 3)
            r.onTapThread {
                r.interact(.flagsChanged)
                guard let primaryTap = r.tap.runtime.eventTap else {
                    Issue.record("Expected primary eventTap")
                    return
                }
                r.port.setTapEnabled(primaryTap, enabled: false)
                r.port.state.withLock { $0.rejectNextEnable = true }
                #expect(r.tap.runtime.restoreScrollTaps(on: CFRunLoopGetCurrent()) && r.port.activeCount == 1)
                #expect(r.tap.runtime.restoreScrollTaps(on: CFRunLoopGetCurrent()) && r.port.activeCount == 2)
            }
            #expect(r.trace == ["prev", "commit"])
            r.onTapThread {
                r.port.state.withLock { $0.rejectNextEnable = true }
                r.scroll(.maskAlternate)
            }
            #expect(r.trace.last == "reset" && !r.tap.isAppSwitchSessionActive && r.port.activeCount == 2)
            r.tap.stop()
            #expect(idle(r.port))
        }

        // 8. Concurrent starts, 100x pause/resume storm, timeout storms, watchdog, and revocation
        let r = EventTapReplay()
        let tap = r.tap
        let before = r.port.createdCount
        DispatchQueue.concurrentPerform(iterations: 16) { _ in #expect(tap.start()) }
        #expect(r.port.liveThreads == 1 && r.port.activeCount == 2 && r.port.createdCount == before + 3)

        for _ in 0..<100 {
            tap.setPaused(true)
            tap.setPaused(false)
        }
        r.onTapThread {}
        #expect(r.port.liveThreads == 1 && r.port.activeCount == 2)
        #expect(tap.runtime.healthQueue.sync { tap.runtime.healthTimer != nil })

        func notifications(_ count: Int) {
            guard let event = CGEvent(source: nil) else {
                Issue.record("Unable to create CGEvent")
                return
            }
            for i in 0..<count {
                let type: CGEventType = i.isMultiple(of: 2) ? .tapDisabledByTimeout : .tapDisabledByUserInput
                _ = tap.handlePrimaryScrollEvent(type: type, event: event, primaryIsHid: tap.runtime.primaryIsHidTap)
                _ = tap.handleFallbackScrollEvent(type: type, event: event)
            }
        }
        func select() {
            r.onTapThread { r.scroll(.maskAlternate, stopWatchdog: false) }
            _ = r.trace
        }
        func watching() -> Bool { tap.inputState.withLock { $0.session.watchdogTimer != nil } }

        select()
        let original = r.trace
        let writes = r.port.writeAttempts
        r.onTapThread { notifications(10_000) }
        #expect(r.port.writeAttempts == writes && r.trace == original && watching())

        r.onTapThread {
            guard let sessionTap = tap.runtime.sessionScrollTap else {
                Issue.record("Expected sessionScrollTap")
                return
            }
            r.port.setTapEnabled(sessionTap, enabled: false)
            notifications(100)
        }
        #expect(r.port.writeAttempts == writes + 2 && r.trace == original && watching())

        r.onTapThread {
            guard let primaryTap = tap.runtime.eventTap else {
                Issue.record("Expected primary eventTap")
                return
            }
            r.port.setTapEnabled(primaryTap, enabled: false)
            notifications(100)
        }
        #expect(r.trace == original + ["reset"] && r.port.activeCount == 2 && !watching())

        r.onTapThread {
            r.port.state.withLock { $0.accepting = false }
            guard let primaryTap = tap.runtime.eventTap, let sessionTap = tap.runtime.sessionScrollTap else {
                Issue.record("Expected both scroll taps")
                return
            }
            r.port.setTapEnabled(primaryTap, enabled: false)
            r.port.setTapEnabled(sessionTap, enabled: false)
            let attempts = r.port.writeAttempts
            notifications(1_000)
            #expect(r.port.writeAttempts == attempts + 2)
            r.port.state.withLock { $0.accepting = true }
            _ = tap.runtime.restoreScrollTaps(on: CFRunLoopGetCurrent())
        }

        // Watchdog auto-commits when physical modifier release was missed
        select()
        let active = r.trace
        r.port.state.withLock { $0.modifierDown = false }
        #expect(Self.waitFor { !watching() && r.port.activeCount == 2 })
        #expect(r.trace == active + ["commit"])

        // Normal flagsChanged release immediately ends watchdog
        r.port.state.withLock { $0.modifierDown = true }
        select()
        r.onTapThread { _ = r.interact(.flagsChanged) }
        #expect(!watching() && r.trace.last == "commit")

        // Pause turns off all taps, health timer, and watchdog
        select()
        tap.setPaused(true)
        r.onTapThread { notifications(1_000) }
        #expect(r.port.activeCount == 0 && !watching())
        #expect(tap.runtime.healthQueue.sync { tap.runtime.healthTimer == nil })

        // Resume restores cleanly
        tap.setPaused(false)
        r.onTapThread {}
        #expect(r.port.activeCount == 2)

        // Resume rejected by OS releases worker thread and allows later start
        tap.setPaused(true)
        r.onTapThread {}
        r.port.state.withLock { $0.accepting = false }
        tap.setPaused(false)
        #expect(idle(r.port) && !tap.isRunning)
        r.port.state.withLock { $0.accepting = true }
        #expect(tap.start() && r.port.activeCount == 2)

        // Revocation tears down taps and notifies UI after teardown
        let announced = OSAllocatedUnfairLock(initialState: false)
        tap.onAccessibilityRevoked = { [weak tap, port = r.port] in
            if tap?.isRunning == false && port.activeCount == 0 {
                announced.withLock { $0 = true }
            }
        }
        r.port.state.withLock { $0.trusted = false }
        tap.ensureHealthyAndPrioritized(forceReinstall: true)
        #expect(idle(r.port) && !tap.isRunning)
        r.port.state.withLock { $0.trusted = true }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(announced.withLock { $0 })
        #expect(tap.start() && r.port.activeCount == 2)
        tap.stop()
        #expect(idle(r.port))
    }
}
