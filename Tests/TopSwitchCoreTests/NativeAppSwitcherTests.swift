import CoreGraphics
import Foundation
import Testing
import os

@testable import TopSwitchCore

private final class NativeEventCapture: Sendable {
    typealias Key = (Int64, CGEventType, CGEventFlags)

    struct CapturedEvent: Sendable {
        let keyCode: Int64
        let type: CGEventType
        let flags: CGEventFlags
        let userData: Int64
        let sourceStateID: Int64
        let timestamp: CGEventTimestamp
    }

    private struct State: Sendable {
        var events: [CapturedEvent] = []
        var failAt: Int?
        var attempts = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var failAt: Int? {
        get { state.withLock { $0.failAt } }
        set { state.withLock { $0.failAt = newValue } }
    }

    var attempts: Int { state.withLock { $0.attempts } }
    var events: [CapturedEvent] { state.withLock { $0.events } }

    func makeSwitcher() -> NativeAppSwitcher {
        NativeAppSwitcher(
            makeEvent: { source, key, down in
                let shouldFail: Bool = self.state.withLock { st in
                    st.attempts += 1
                    return st.attempts == st.failAt
                }
                if shouldFail { return nil }
                let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
                event?.timestamp = 1
                return event
            },
            post: { event in
                let captured = CapturedEvent(
                    keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                    type: event.type,
                    flags: event.flags,
                    userData: event.getIntegerValueField(.eventSourceUserData),
                    sourceStateID: event.getIntegerValueField(.eventSourceStateID),
                    timestamp: event.timestamp
                )
                self.state.withLock { $0.events.append(captured) }
            }
        )
    }

    func matches(_ expected: [Key]) -> Bool {
        let captured = state.withLock { $0.events }
        guard captured.count == expected.count else { return false }
        return zip(captured, expected).allSatisfy { event, key in
            event.keyCode == key.0
                && event.type == key.1
                && event.flags == key.2
                && event.userData == TopSwitchConstants.syntheticEventUserData
        }
    }
}

@Suite("NativeAppSwitcher")
struct NativeAppSwitcherTests {
    private let command: [NativeEventCapture.Key] = [(Int64(VirtualKeyCode.leftCommand), .flagsChanged, .maskCommand)]
    private let next: [NativeEventCapture.Key] = [
        (Int64(VirtualKeyCode.tab), .keyDown, .maskCommand),
        (Int64(VirtualKeyCode.tab), .keyUp, .maskCommand)
    ]
    private let previous: [NativeEventCapture.Key] = [
        (Int64(VirtualKeyCode.leftShift), .flagsChanged, [.maskCommand, .maskShift]),
        (Int64(VirtualKeyCode.tab), .keyDown, [.maskCommand, .maskShift]),
        (Int64(VirtualKeyCode.tab), .keyUp, [.maskCommand, .maskShift]),
        (Int64(VirtualKeyCode.leftShift), .flagsChanged, .maskCommand)
    ]
    private let commit: [NativeEventCapture.Key] = [(Int64(VirtualKeyCode.leftCommand), .flagsChanged, [])]
    private var cancel: [NativeEventCapture.Key] {
        [
            (Int64(VirtualKeyCode.escape), .keyDown, .maskCommand),
            (Int64(VirtualKeyCode.escape), .keyUp, .maskCommand)
        ] + commit
    }

    @Test("Forward step, commit, and idempotent end calls (N01)")
    func forwardStepAndIdempotentEnd() {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        #expect(switcher.requestStep(.next))
        switcher.commit()
        switcher.cancel()
        switcher.resetIfNeeded()
        switcher.flushPendingPosts()
        #expect(capture.matches(command + next + commit))
    }

    @Test("Alternating steps keep single Command hold and preserve non-blocking timing order (N02-N03)")
    func alternatingStepsAndNonBlockingTiming() {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        switcher.step(.previous)
        switcher.step(.next)
        switcher.step(.previous)
        switcher.flushPendingPosts()
        let beforeCancel = MonotonicClock.uptimeNanoseconds()
        switcher.cancel()
        switcher.flushPendingPosts()

        let keys = command + previous + next + previous + cancel
        let sources = Set(capture.events.map(\.sourceStateID))
        #expect(capture.matches(keys))
        #expect(sources.count == 1)

        let timestamps = capture.events.map(\.timestamp)
        #expect(timestamps.count == keys.count)
        #expect(timestamps == timestamps.sorted())
        #expect(timestamps[0] > 1)
        #expect(timestamps[1] - timestamps[0] >= 1_800_000)
        #expect(timestamps.suffix(3).allSatisfy { $0 >= beforeCancel })
        #expect(timestamps[keys.count - 1] - timestamps[keys.count - 2] >= 800_000)
    }

    @Test("Unavailable event source posts zero events (N04)")
    func unavailableEventSource() {
        let capture = NativeEventCapture()
        let switcher = NativeAppSwitcher(
            makeSource: { nil },
            post: { event in
                _ = capture.events
                _ = event
            }
        )
        #expect(!switcher.requestStep(.previous))
        switcher.resetIfNeeded()
        switcher.flushPendingPosts()
        #expect(capture.events.isEmpty)
    }

    @Test("Failure at every construction point rolls back cleanly and allows retry (N05-N07)")
    func eventConstructionFailureRollback() {
        for direction in [AppSwitchDirection.next, .previous] {
            let steps = direction == .next ? next : previous
            for failure in 1...(steps.count + 4) {
                let capture = NativeEventCapture()
                capture.failAt = failure
                let switcher = capture.makeSwitcher()
                #expect(!switcher.requestStep(direction))
                switcher.resetIfNeeded()
                switcher.flushPendingPosts()
                #expect(capture.events.isEmpty)
                #expect(capture.attempts == failure)

                capture.failAt = nil
                #expect(switcher.requestStep(direction))
                switcher.commit()
                switcher.flushPendingPosts()
                #expect(capture.matches(command + steps + commit))
            }
        }

        // N07: failure during an active session cancels via pre-built cancel events
        for offset in 1...4 {
            let capture = NativeEventCapture()
            let switcher = capture.makeSwitcher()
            #expect(switcher.requestStep(.next))
            capture.failAt = capture.attempts + offset
            #expect(!switcher.requestStep(.previous))
            switcher.commit()
            switcher.flushPendingPosts()
            #expect(capture.matches(command + next + cancel))
            #expect(capture.attempts == capture.failAt)
        }
    }

    @Test("Explicit reset and deinit always release Command without leaving stuck modifiers (N08)")
    func resetAndDeinitReleaseCommand() {
        let capture = NativeEventCapture()
        var switcher: NativeAppSwitcher? = capture.makeSwitcher()
        switcher?.step(.next)
        switcher?.resetIfNeeded()
        switcher?.resetIfNeeded()
        switcher?.step(.previous)
        switcher?.flushPendingPosts()
        switcher = nil
        // Allow async deinit cancel sequence (1ms key-up delay) to finish draining
        let deadline = Date().addingTimeInterval(1.0)
        let expected = (command + next + cancel) + (command + previous + cancel)
        while capture.events.count < expected.count && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.005)
        }
        #expect(capture.matches(expected))
    }

    @Test("16 concurrent threads serialize Shift+Tab sequences without interleaving (N09)")
    func concurrentStepsSerializeCleanly() {
        let capture = NativeEventCapture()
        let switcher = capture.makeSwitcher()
        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            switcher.step(.previous)
        }
        switcher.commit()
        switcher.flushPendingPosts()
        let steps = Array(repeating: previous, count: 16).flatMap { $0 }
        #expect(capture.matches(command + steps + commit))
    }
}
