import CoreGraphics
import Darwin
import Foundation

/// 应用切换抽象协议
public protocol AppSwitching: Sendable {
    func step(_ direction: AppSwitchDirection)
    /// 返回是否发出了完整步进请求，失败时调用方应结束本次会话。
    func requestStep(_ direction: AppSwitchDirection) -> Bool
    func commit()
    func cancel()
    func resetIfNeeded()
}

public extension AppSwitching {
    func requestStep(_ direction: AppSwitchDirection) -> Bool {
        step(direction)
        return true
    }
}

/// 维持 Command 按住态，通过 Tab / Shift+Tab 调用原生应用切换栏。
public final class NativeAppSwitcher: AppSwitching, @unchecked Sendable {
    public static let syntheticEventUserData: Int64 = 0x5453_5748 // 'TSWH'

    private enum VirtualKey {
        static let tab: CGKeyCode = 0x30
        static let escape: CGKeyCode = 0x35
        static let command: CGKeyCode = 0x37
        static let shift: CGKeyCode = 0x38
    }

    /// 首次按下 Command 前备齐正常和异常退出所需的事件，收尾时不再分配。
    private struct Session {
        let source: CGEventSource
        let escapeDown: CGEvent
        let escapeUp: CGEvent
        let commandUp: CGEvent
    }

    private let lock = NSLock()
    private var session: Session?
    private let makeSource: @Sendable () -> CGEventSource?
    private let makeEvent: @Sendable (CGEventSource, CGKeyCode, Bool) -> CGEvent?
    private let post: @Sendable (CGEvent) -> Void

    public convenience init() {
        self.init(post: { $0.post(tap: .cghidEventTap) })
    }

    /// 注入测试必须明确指定提交目标，避免向系统投递事件。
    package init(
        makeSource: @escaping @Sendable () -> CGEventSource? = { CGEventSource(stateID: .privateState) },
        makeEvent: @escaping @Sendable (CGEventSource, CGKeyCode, Bool) -> CGEvent? = {
            CGEvent(keyboardEventSource: $0, virtualKey: $1, keyDown: $2)
        },
        post: @escaping @Sendable (CGEvent) -> Void
    ) {
        self.makeSource = makeSource
        self.makeEvent = makeEvent
        self.post = post
    }

    deinit { resetIfNeeded() }

    public func step(_ direction: AppSwitchDirection) {
        _ = requestStep(direction)
    }

    public func requestStep(_ direction: AppSwitchDirection) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard let source = session?.source ?? makeSource() else { return false }
        guard let events = stepEvents(direction, source: source) else {
            finishLocked(cancel: true)
            return false
        }
        if session == nil {
            guard let commandDown = key(source, VirtualKey.command, true, .maskCommand),
                  let commandUp = key(source, VirtualKey.command, false, []),
                  let escapeDown = key(source, VirtualKey.escape, true, .maskCommand),
                  let escapeUp = key(source, VirtualKey.escape, false, .maskCommand) else { return false }
            session = Session(source: source, escapeDown: escapeDown, escapeUp: escapeUp, commandUp: commandUp)
            send(commandDown)
            usleep(2000) // 留给 WindowServer / Dock 建立 Command 按住态。
        }
        for event in events { send(event) }
        return true
    }

    private func stepEvents(_ direction: AppSwitchDirection, source: CGEventSource) -> [CGEvent]? {
        let flags: CGEventFlags = direction == .previous ? [.maskCommand, .maskShift] : .maskCommand
        guard let tabDown = key(source, VirtualKey.tab, true, flags),
              let tabUp = key(source, VirtualKey.tab, false, flags) else { return nil }
        if direction == .next { return [tabDown, tabUp] }
        guard let shiftDown = key(source, VirtualKey.shift, true, flags),
              let shiftUp = key(source, VirtualKey.shift, false, .maskCommand) else { return nil }
        return [shiftDown, tabDown, tabUp, shiftUp]
    }

    public func commit() {
        lock.withLock { finishLocked(cancel: false) }
    }

    public func cancel() {
        lock.withLock { finishLocked(cancel: true) }
    }

    public func resetIfNeeded() { cancel() }

    private func finishLocked(cancel: Bool) {
        guard let session else { return }
        self.session = nil
        if cancel {
            send(session.escapeDown)
            send(session.escapeUp)
        }
        usleep(1000)
        send(session.commandUp)
    }

    private func key(_ source: CGEventSource, _ keyCode: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) -> CGEvent? {
        guard let event = makeEvent(source, keyCode, down) else { return nil }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventUserData)
        return event
    }

    private func send(_ event: CGEvent) {
        // 会话可持续数秒，时间戳必须对应实际提交时刻。
        event.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        post(event)
    }
}
