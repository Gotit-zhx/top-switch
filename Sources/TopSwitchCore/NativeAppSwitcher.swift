import CoreGraphics
import Foundation
import os

/// 应用切换抽象协议
public protocol AppSwitching: Sendable {
    /// 步进切换应用（忽略返回值）
    func step(_ direction: AppSwitchDirection)
    /// 返回是否发出了完整步进请求，失败时调用方应结束本次会话。
    func requestStep(_ direction: AppSwitchDirection) -> Bool
    /// 释放 Command 确认当前选中的应用
    func commit()
    /// 发送 Esc 并释放 Command 取消当前应用切换
    func cancel()
    /// 若存在未结束会话则安全重置
    func resetIfNeeded()
    /// 等待已排队的异步键盘事件投递完成（仅用于应用退出前收尾或测试）
    func flushPendingPosts()
}

public extension AppSwitching {
    /// 默认桥接至 `step`
    func requestStep(_ direction: AppSwitchDirection) -> Bool {
        step(direction)
        return true
    }

    /// 默认空实现
    func flushPendingPosts() {}
}

/// 非阻塞顺序事件投递器：在不持锁、不睡眠的前提下，严格按 FIFO 顺序与最小间隔向系统投递预构造的键盘事件。
private final class AsyncEventPostScheduler: @unchecked Sendable {
    struct ScheduledEvent: @unchecked Sendable {
        let event: CGEvent
        var delayBeforeNanoseconds: UInt64
    }

    private struct QueueState: @unchecked Sendable {
        var pending: [ScheduledEvent] = []
        var isDraining = false
    }

    private let state = OSAllocatedUnfairLock(initialState: QueueState())
    private let queue = DispatchQueue(label: "com.topswitch.native-app-switcher-post", qos: .userInteractive)
    private let idleGroup = DispatchGroup()
    private let post: @Sendable (CGEvent) -> Void

    init(post: @escaping @Sendable (CGEvent) -> Void) {
        self.post = post
    }

    func enqueue(_ batch: [ScheduledEvent]) {
        guard !batch.isEmpty else { return }
        let shouldStart: Bool = state.withLock { queueState in
            queueState.pending.append(contentsOf: batch)
            if queueState.isDraining {
                return false
            }
            queueState.isDraining = true
            idleGroup.enter()
            return true
        }
        if shouldStart {
            // 显式强持有自身直到队列排空，确保 NativeAppSwitcher 析构时最终的 commandUp 必定送达。
            queue.async {
                self.drain()
            }
        }
    }

    func waitUntilIdle(timeout: DispatchTime = .now() + 1.0) {
        _ = idleGroup.wait(timeout: timeout)
    }

    private func drain() {
        while true {
            let nextAction: DrainAction = state.withLock { queueState in
                guard !queueState.pending.isEmpty else {
                    queueState.isDraining = false
                    idleGroup.leave()
                    return .finished
                }
                if queueState.pending[0].delayBeforeNanoseconds > 0 {
                    let delay = queueState.pending[0].delayBeforeNanoseconds
                    queueState.pending[0].delayBeforeNanoseconds = 0
                    return .delay(delay)
                }
                return .post(queueState.pending.removeFirst().event)
            }

            switch nextAction {
            case .finished:
                return
            case .delay(let nanoseconds):
                queue.asyncAfter(deadline: .now() + .nanoseconds(Int(nanoseconds))) {
                    self.drain()
                }
                return
            case .post(let event):
                // 会话可持续数秒，时间戳必须对应实际提交时刻。
                event.timestamp = MonotonicClock.uptimeNanoseconds()
                post(event)
            }
        }
    }

    private enum DrainAction: @unchecked Sendable {
        case finished
        case delay(UInt64)
        case post(CGEvent)
    }
}

/// 维持 Command 按住态，通过 Tab / Shift+Tab 调用原生应用切换栏。
public final class NativeAppSwitcher: AppSwitching, @unchecked Sendable {
    private enum Timing {
        /// 留给 WindowServer / Dock 建立 Command 按住态的非阻塞前置间隔（2ms）
        static let commandHoldLeadNanoseconds: UInt64 = 2_000_000
        /// 取消或确认后释放 Command 前的非阻塞间隔（1ms）
        static let commandReleaseDelayNanoseconds: UInt64 = 1_000_000
    }

    /// 首次按下 Command 前备齐正常和异常退出所需的事件，收尾时不再分配。
    private struct Session: @unchecked Sendable {
        let source: CGEventSource
        let escapeDown: CGEvent
        let escapeUp: CGEvent
        let commandUp: CGEvent
    }

    private let sessionLock = OSAllocatedUnfairLock<Session?>(initialState: nil)
    private let scheduler: AsyncEventPostScheduler
    private let makeSource: @Sendable () -> CGEventSource?
    private let makeEvent: @Sendable (CGEventSource, CGKeyCode, Bool) -> CGEvent?

    /// 创建默认向系统 HID 层投递事件的原生应用切换器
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
        self.scheduler = AsyncEventPostScheduler(post: post)
    }

    deinit {
        resetIfNeeded()
    }

    /// 步进切换应用（忽略返回值）
    public func step(_ direction: AppSwitchDirection) {
        _ = requestStep(direction)
    }

    /// 同步校验并构造按键序列，异步非阻塞投递至系统
    public func requestStep(_ direction: AppSwitchDirection) -> Bool {
        let (succeeded, batch): (Bool, [AsyncEventPostScheduler.ScheduledEvent]) = sessionLock.withLock { session in
            guard let source = session?.source ?? makeSource() else {
                TopSwitchLog.switcher.error("Failed to create private CGEventSource for app switch")
                return (false, [])
            }
            guard let stepKeys = stepEvents(direction, source: source) else {
                TopSwitchLog.switcher.error("Failed to construct step keyboard events; cancelling active session")
                return (false, takeFinishBatch(from: &session, cancel: true))
            }

            var scheduled: [AsyncEventPostScheduler.ScheduledEvent] = []
            if session == nil {
                guard let commandDown = key(source, CGKeyCode(VirtualKeyCode.leftCommand), true, .maskCommand),
                    let commandUp = key(source, CGKeyCode(VirtualKeyCode.leftCommand), false, []),
                    let escapeDown = key(source, CGKeyCode(VirtualKeyCode.escape), true, .maskCommand),
                    let escapeUp = key(source, CGKeyCode(VirtualKeyCode.escape), false, .maskCommand)
                else {
                    TopSwitchLog.switcher.error("Failed to preallocate session teardown events")
                    return (false, [])
                }
                session = Session(source: source, escapeDown: escapeDown, escapeUp: escapeUp, commandUp: commandUp)
                scheduled.append(.init(event: commandDown, delayBeforeNanoseconds: 0))
                for (index, event) in stepKeys.enumerated() {
                    let delay = index == 0 ? Timing.commandHoldLeadNanoseconds : 0
                    scheduled.append(.init(event: event, delayBeforeNanoseconds: delay))
                }
            } else {
                for event in stepKeys {
                    scheduled.append(.init(event: event, delayBeforeNanoseconds: 0))
                }
            }
            return (true, scheduled)
        }

        scheduler.enqueue(batch)
        return succeeded
    }

    /// 释放 Command 确认当前选中的应用
    public func commit() {
        let batch = sessionLock.withLock { takeFinishBatch(from: &$0, cancel: false) }
        scheduler.enqueue(batch)
    }

    /// 发送 Esc 并释放 Command 取消当前应用切换
    public func cancel() {
        let batch = sessionLock.withLock { takeFinishBatch(from: &$0, cancel: true) }
        scheduler.enqueue(batch)
    }

    /// 若存在活跃会话则执行取消重置
    public func resetIfNeeded() {
        cancel()
    }

    /// 等待所有已排队的按键投递完成
    public func flushPendingPosts() {
        scheduler.waitUntilIdle()
    }

    // MARK: - Private Helpers

    private func takeFinishBatch(
        from session: inout Session?,
        cancel: Bool
    ) -> [AsyncEventPostScheduler.ScheduledEvent] {
        guard let active = session else { return [] }
        session = nil
        var batch: [AsyncEventPostScheduler.ScheduledEvent] = []
        if cancel {
            batch.append(.init(event: active.escapeDown, delayBeforeNanoseconds: 0))
            batch.append(.init(event: active.escapeUp, delayBeforeNanoseconds: 0))
        }
        batch.append(.init(event: active.commandUp, delayBeforeNanoseconds: Timing.commandReleaseDelayNanoseconds))
        return batch
    }

    private func stepEvents(_ direction: AppSwitchDirection, source: CGEventSource) -> [CGEvent]? {
        let flags: CGEventFlags = direction == .previous ? [.maskCommand, .maskShift] : .maskCommand
        guard let tabDown = key(source, CGKeyCode(VirtualKeyCode.tab), true, flags),
            let tabUp = key(source, CGKeyCode(VirtualKeyCode.tab), false, flags)
        else {
            return nil
        }
        if direction == .next { return [tabDown, tabUp] }
        guard let shiftDown = key(source, CGKeyCode(VirtualKeyCode.leftShift), true, flags),
            let shiftUp = key(source, CGKeyCode(VirtualKeyCode.leftShift), false, .maskCommand)
        else {
            return nil
        }
        return [shiftDown, tabDown, tabUp, shiftUp]
    }

    private func key(
        _ source: CGEventSource,
        _ keyCode: CGKeyCode,
        _ down: Bool,
        _ flags: CGEventFlags
    ) -> CGEvent? {
        guard let event = makeEvent(source, keyCode, down) else { return nil }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: TopSwitchConstants.syntheticEventUserData)
        return event
    }
}
