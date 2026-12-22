import CoreGraphics
import Foundation

/// 每次应用切换选取独立持有状态，排队中的旧操作不能改变下一次按键处理。
/// 仅在 `EventTapService.inputState` 锁保护内读写。
final class AppSwitchSelection: @unchecked Sendable {
    enum Phase {
        case pending
        case ready
        case discarded
    }

    var phase: Phase = .pending
}

/// 应用切换异步动作类型
enum AppSwitchAction: Sendable {
    case step(AppSwitchDirection)
    case commit
    case cancel
}

/// 应用切换会话结束方式
enum AppSwitchSessionEnd {
    case commit
    case cancel
    case click
}

/// 在锁内计算完成、于锁外派发执行的动作载荷（消除锁内深层嵌套与回调重入）
struct PendingAppAction: Sendable {
    let action: AppSwitchAction
    let revision: UInt64
    let selection: AppSwitchSelection
}

/// 应用切换会话状态机（纯锁内状态结构，所有 mutating 方法均在 `OSAllocatedUnfairLock` 保护下执行）
struct AppSwitchSessionState: @unchecked Sendable {
    /// 无修饰键直接滚动切应用时，停止滚动后自动确认切换的延迟时间
    static let modifierlessAutoCommitSeconds: TimeInterval = 0.85
    /// 点击原生切换栏图标后留给系统处理点击的延迟时间
    static let clickCommitDelayMilliseconds: Int = 30
    /// 物理修饰键看门狗轮询间隔
    static let watchdogIntervalMilliseconds: Int = 100

    var isActive: Bool = false
    var activeTriggerModifier: ModifierKeyMask = RecognizerConfig.defaultAppSwitchModifier
    var actionRevision: UInt64 = 0
    var timerRevision: UInt64 = 0
    var selection = AppSwitchSelection()
    var watchdogTimer: DispatchSourceTimer?
    var idleCommitWorkItem: DispatchWorkItem?
    var idleCommitDeadline: DispatchTime = .distantFuture
    var pendingClickCommit: DispatchWorkItem?

    var hasPendingTimersOrSession: Bool {
        isActive || pendingClickCommit != nil
    }

    /// 开启或延续应用切换会话并返回需异步派发的动作列表
    mutating func beginOrStep(
        _ direction: AppSwitchDirection,
        triggerModifier: ModifierKeyMask,
        watchdogQueue: DispatchQueue,
        onWatchdogExpired: @escaping @Sendable (UInt64, ModifierKeyMask) -> Void
    ) -> (activated: Bool, actions: [PendingAppAction]) {
        var actions: [PendingAppAction] = []
        var activated = false
        if !isActive {
            if let flushed = flushPendingClick() {
                actions.append(flushed)
            }
            selection = AppSwitchSelection()
            isActive = true
            activeTriggerModifier = triggerModifier
            activated = true
            if !triggerModifier.isEmpty {
                startWatchdog(on: watchdogQueue, onExpired: onWatchdogExpired)
            }
        }
        actions.append(makeAction(.step(direction)))
        return (activated, actions)
    }

    /// 清除当前选取会话与关联定时器（不含点击延迟确认），并重置识别器的应用切换边界
    mutating func clearSelection(recognizer: ScrollGestureRecognizer) {
        isActive = false
        stopWatchdog()
        cancelIdleAutoCommit()
        recognizer.resetAppSwitchState()
    }

    /// 首步尚未成功时，普通按键和点击仍属于前台应用。阻止未发送的步进稍后抢占焦点。
    mutating func interruptSelection(
        recognizer: ScrollGestureRecognizer,
        watchdogQueue: DispatchQueue,
        onClickCommit: @escaping @Sendable (UInt64) -> Void
    ) -> PendingAppAction? {
        if selection.phase == .pending {
            selection.phase = .discarded
            clearSelection(recognizer: recognizer)
            return nil
        }
        return finishSession(
            .cancel, recognizer: recognizer, watchdogQueue: watchdogQueue, onClickCommit: onClickCommit)
    }

    /// 在同一把锁内结束会话并生成动作载荷，防止下一个会话的首步插到本次确认之前。
    mutating func finishSession(
        _ end: AppSwitchSessionEnd,
        recognizer: ScrollGestureRecognizer,
        watchdogQueue: DispatchQueue,
        onClickCommit: @escaping @Sendable (UInt64) -> Void
    ) -> PendingAppAction? {
        clearSelection(recognizer: recognizer)
        switch end {
        case .cancel:
            return makeAction(.cancel)
        case .commit:
            return makeAction(.commit)
        case .click:
            let revision = timerRevision
            let work = DispatchWorkItem { onClickCommit(revision) }
            pendingClickCommit = work
            watchdogQueue.asyncAfter(
                deadline: .now() + .milliseconds(Self.clickCommitDelayMilliseconds),
                execute: work
            )
            return nil
        }
    }

    /// 立即结清待执行的延迟点击确认
    mutating func flushPendingClick() -> PendingAppAction? {
        guard let work = pendingClickCommit else { return nil }
        work.cancel()
        pendingClickCommit = nil
        return makeAction(.commit)
    }

    /// 失效全部进行中的会话、定时器与排队动作
    mutating func invalidateAll() {
        actionRevision &+= 1
        stopWatchdog()
        cancelIdleAutoCommit()
        pendingClickCommit?.cancel()
        pendingClickCommit = nil
        isActive = false
    }

    /// 启动物理修饰键看门狗（避免漏收 flagsChanged 导致 Command 卡死）
    mutating func startWatchdog(
        on watchdogQueue: DispatchQueue,
        onExpired: @escaping @Sendable (UInt64, ModifierKeyMask) -> Void
    ) {
        stopWatchdog()
        timerRevision &+= 1
        let revision = timerRevision
        let trigger = activeTriggerModifier
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(
            deadline: .now() + .milliseconds(Self.watchdogIntervalMilliseconds),
            repeating: .milliseconds(Self.watchdogIntervalMilliseconds),
            leeway: .milliseconds(5)
        )
        timer.setEventHandler {
            onExpired(revision, trigger)
        }
        watchdogTimer = timer
        timer.resume()
    }

    mutating func stopWatchdog() {
        watchdogTimer?.cancel()
        watchdogTimer = nil
    }

    /// 高频触控板帧只更新截止时间，整段滑动同时只保留一个待执行回调。
    mutating func scheduleIdleAutoCommit(
        on watchdogQueue: DispatchQueue,
        onFire: @escaping @Sendable (UInt64) -> Void
    ) {
        idleCommitDeadline = .now() + Self.modifierlessAutoCommitSeconds
        guard idleCommitWorkItem == nil else { return }
        timerRevision &+= 1
        let revision = timerRevision
        let work = DispatchWorkItem { onFire(revision) }
        idleCommitWorkItem = work
        watchdogQueue.asyncAfter(deadline: idleCommitDeadline, execute: work)
    }

    mutating func cancelIdleAutoCommit() {
        timerRevision &+= 1
        idleCommitWorkItem?.cancel()
        idleCommitWorkItem = nil
    }

    func makeAction(_ action: AppSwitchAction) -> PendingAppAction {
        PendingAppAction(action: action, revision: actionRevision, selection: selection)
    }
}

/// 应用切换异步队列与看门狗执行器
final class AppSwitchSessionCoordinator: @unchecked Sendable {
    let appSwitchQueue = DispatchQueue(label: "com.topswitch.app-switcher", qos: .userInteractive)
    let watchdogQueue = DispatchQueue(label: "com.topswitch.app-switch-watchdog", qos: .utility)

    private let appSwitcher: any AppSwitching
    private let port: any EventTapSystemPort

    init(appSwitcher: any AppSwitching, port: any EventTapSystemPort) {
        self.appSwitcher = appSwitcher
        self.port = port
    }

    func enqueueReset() {
        appSwitchQueue.async { [appSwitcher] in
            appSwitcher.resetIfNeeded()
        }
    }

    func enqueue(
        _ pending: PendingAppAction,
        shouldRun: @escaping @Sendable (UInt64, AppSwitchSelection) -> Bool,
        markReady: @escaping @Sendable (AppSwitchSelection) -> Bool,
        onStepFailed: @escaping @Sendable (UInt64, AppSwitchSelection) -> Void
    ) {
        appSwitchQueue.async { [appSwitcher] in
            guard shouldRun(pending.revision, pending.selection) else { return }
            switch pending.action {
            case .commit:
                appSwitcher.commit()
            case .cancel:
                appSwitcher.cancel()
            case .step(let direction):
                if appSwitcher.requestStep(direction) {
                    // 发送首步期间用户已开始输入。先在串行队列上释放本次按键，再处理下一轮。
                    if markReady(pending.selection) {
                        appSwitcher.cancel()
                    }
                    return
                }
                onStepFailed(pending.revision, pending.selection)
            }
        }
    }

    func isModifierPhysicallyHeld(_ trigger: ModifierKeyMask) -> Bool {
        port.isModifierPhysicallyHeld(trigger)
    }

    func drainOnMainThreadIfNeeded() {
        guard Thread.isMainThread else { return }
        appSwitchQueue.sync {}
        appSwitcher.flushPendingPosts()
    }
}
