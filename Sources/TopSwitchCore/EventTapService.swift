import ApplicationServices
import CoreGraphics
import Foundation
import os

/// 全局滚轮/手势及修饰键 CGEventTap 监听服务（独立高优先级 HID 线程 + HID/Session 双链路 + 权限吊销自动卸载）
public final class EventTapService: EventTapControlling, TapEventHandling, @unchecked Sendable {
    struct InputState: @unchecked Sendable {
        let recognizer = ScrollGestureRecognizer()
        var menuBarRegions: [ScreenMenuBarRegion] = []
        var hidHistory = ScrollDeliveryHistory()
        var spaceRevision: UInt64 = 0
        var isAcceptingInput: Bool = true
        var session = AppSwitchSessionState()
    }

    private struct Callbacks: Sendable {
        var onAccessibilityRevoked: (@Sendable () -> Void)?
        var onServiceInterrupted: (@Sendable () -> Void)?
    }

    private let settings: TopSwitchSettings
    private let spaceSwitcher: any SpaceSwitching
    let runtime: TapRuntimeContext
    let sessionCoordinator: AppSwitchSessionCoordinator
    let inputState = OSAllocatedUnfairLock(initialState: InputState())
    private let callbacks = OSAllocatedUnfairLock(initialState: Callbacks())
    let switchQueue = DispatchQueue(label: "com.topswitch.switcher", qos: .userInteractive)

    /// 当运行中检测到辅助功能权限被吊销并自动卸载 EventTap 后在主线程回调
    public var onAccessibilityRevoked: (@Sendable () -> Void)? {
        get { callbacks.withLock { $0.onAccessibilityRevoked } }
        set { callbacks.withLock { $0.onAccessibilityRevoked = newValue } }
    }

    /// 当运行中监听异常中断且无法自动恢复并在卸载后于主线程回调
    public var onServiceInterrupted: (@Sendable () -> Void)? {
        get { callbacks.withLock { $0.onServiceInterrupted } }
        set { callbacks.withLock { $0.onServiceInterrupted = newValue } }
    }

    /// 全局事件监听当前是否处于运行状态
    public var isRunning: Bool { runtime.isRunning }

    /// 使用默认系统端口创建全局事件监听服务
    public convenience init(
        settings: TopSwitchSettings,
        spaceSwitcher: any SpaceSwitching = SystemSpaceSwitcher(),
        appSwitcher: any AppSwitching = NativeAppSwitcher()
    ) {
        self.init(
            settings: settings,
            spaceSwitcher: spaceSwitcher,
            appSwitcher: appSwitcher,
            port: LiveEventTapSystemPort()
        )
    }

    /// 支持注入操作系统端口的内部构造器（供单元测试替代真实 CGEventTap 与 AX 检查）
    package init(
        settings: TopSwitchSettings,
        spaceSwitcher: any SpaceSwitching = SystemSpaceSwitcher(),
        appSwitcher: any AppSwitching = NativeAppSwitcher(),
        port: any EventTapSystemPort
    ) {
        self.settings = settings
        self.spaceSwitcher = spaceSwitcher
        self.runtime = TapRuntimeContext(port: port)
        self.sessionCoordinator = AppSwitchSessionCoordinator(appSwitcher: appSwitcher, port: port)
        self.runtime.handler = self
    }

    deinit {
        stop()
    }

    /// 检查是否已授予“辅助功能”权限
    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// 线程安全更新多屏菜单栏区域快照（应在主线程获取后传入）
    public func updateMenuBarRegions(_ regions: [ScreenMenuBarRegion]) {
        inputState.withLock { $0.menuBarRegions = regions }
    }

    /// 启动全局 CGEventTap（独立高优先级线程：主 HID Tap + Session 滚轮兜底 Tap），返回是否成功激活
    @discardableResult
    public func start() -> Bool {
        runtime.start()
    }

    /// 暂停时禁用所有 EventTap，停止健康检查并取消未完成的切换。
    public func setPaused(_ paused: Bool) {
        runtime.setPaused(paused)
    }

    /// 异步检查 Tap 启用状态、权限有效性与 `.cghidEventTap` 优先级（绝不阻塞主线程或 EventTap 回调线程）
    public func ensureHealthyAndPrioritized(forceReinstall: Bool = false) {
        runtime.ensureHealthyAndPrioritized(forceReinstall: forceReinstall)
    }

    /// 停止并释放全局 CGEventTap 及专用线程
    public func stop() {
        runtime.stop()
        // 应用退出前等待模拟修饰键释放。事件回调和后台队列不做同步等待。
        sessionCoordinator.drainOnMainThreadIfNeeded()
    }

    /// 关闭应用切换时保留正在进行的桌面手势及去重记录。
    public func cancelAppSwitching() {
        invalidateInput(appsOnly: true, markInputPaused: nil)
        runtime.syncInteractionTap()
    }

    /// 关闭桌面切换时放弃未结算的桌面位移与排队请求，保留应用切换状态。
    public func cancelSpaceSwitching() {
        inputState.withLock { state in
            state.spaceRevision &+= 1
            state.recognizer.resetSpaceSwitchState()
        }
    }

    // MARK: - TapEventHandling

    var isFeatureEnabled: Bool {
        settings.configSnapshot().isEnabled
    }

    var isAppSwitchSessionActive: Bool {
        inputState.withLock { $0.session.isActive }
    }

    func isBusyForPriorityReinstall(at now: TimeInterval) -> Bool {
        inputState.withLock { state in
            state.session.hasPendingTimersOrSession || state.recognizer.hasRecentGesture(at: now)
        }
    }

    func handleInputInvalidation(appsOnly: Bool, markInputPaused: Bool?) {
        invalidateInput(appsOnly: appsOnly, markInputPaused: markInputPaused)
    }

    func handleInputEnabled() {
        inputState.withLock { state in
            state.isAcceptingInput = true
            state.hidHistory = ScrollDeliveryHistory()
        }
    }

    func handleInterruption(revoked: Bool) {
        let callback = callbacks.withLock {
            revoked ? $0.onAccessibilityRevoked : $0.onServiceInterrupted
        }
        callback?()
    }

    func handlePrimaryScrollEvent(type: CGEventType, event: CGEvent, primaryIsHid: Bool) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            runtime.recoverScrollTap(primary: true)
            return Unmanaged.passUnretained(event)
        }
        guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
        return handleScrollWheel(event, fallback: false, primaryIsHid: primaryIsHid)
    }

    func handleFallbackScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            runtime.recoverScrollTap(primary: false)
            return Unmanaged.passUnretained(event)
        }
        guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
        return handleScrollWheel(event, fallback: true, primaryIsHid: runtime.primaryIsHidTap)
    }

    func handleInteractionEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            return handleInteractionTapDisabled(event)
        }

        // 放行本应用自身合成的键盘事件（Space 切换与 Command+Tab），避免自环干扰
        if event.getIntegerValueField(.eventSourceUserData) == TopSwitchConstants.syntheticEventUserData {
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .keyDown, .keyUp:
            return handleKeyEvent(type: type, event: event)
        case .leftMouseDown, .leftMouseUp:
            return handleMouseClick(type: type, event: event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    // MARK: - Scroll Event Pipeline

    private struct ScrollClassification {
        let duplicate: Bool
        let actionRevision: UInt64
        let spaceRevision: UInt64
        let inMenuBar: Bool
        let fastPassThrough: Bool
    }

    private struct ScrollOutcome {
        let decision: ScrollDecision
        let activatedSession: Bool
        let pendingActions: [PendingAppAction]
    }

    private func handleScrollWheel(
        _ event: CGEvent,
        fallback: Bool,
        primaryIsHid: Bool
    ) -> Unmanaged<CGEvent>? {
        let now = MonotonicClock.uptimeSeconds()
        let location = event.location
        let header = ScrollFrame.Header(event)
        let key = ScrollDeliveryHistory.Key(event, header: header)

        let classification = classifyScrollEvent(
            event, header: header, key: key, location: location, now: now, fallback: fallback,
            primaryIsHid: primaryIsHid
        )
        if classification.duplicate || classification.fastPassThrough {
            return Unmanaged.passUnretained(event)
        }

        let config = settings.configSnapshot()
        guard config.isEnabled else { return Unmanaged.passUnretained(event) }

        let frame = ScrollFrame(event, header: header)
        let activeMods = ModifierKeyMask.from(cgEventFlags: event.flags)
        let outcome = evaluateScrollFrame(
            frame,
            activeMods: activeMods,
            config: config,
            classification: classification,
            now: now
        )

        return dispatchScrollOutcome(
            outcome,
            event: event,
            location: location,
            spaceRevision: classification.spaceRevision
        )
    }

    private func classifyScrollEvent(
        _ event: CGEvent,
        header: ScrollFrame.Header,
        key: ScrollDeliveryHistory.Key,
        location: CGPoint,
        now: TimeInterval,
        fallback: Bool,
        primaryIsHid: Bool
    ) -> ScrollClassification {
        let sourcePID = event.getIntegerValueField(.eventSourceUnixProcessID)
        return inputState.withLock { state in
            if fallback {
                if state.hidHistory.takeCopy(key, at: now) {
                    return ScrollClassification(
                        duplicate: true, actionRevision: 0, spaceRevision: 0, inMenuBar: false, fastPassThrough: true
                    )
                }
            } else if primaryIsHid {
                state.hidHistory.record(key, at: now)
            }

            let inMenuBar = MenuBarHitTester.isPointInMenuBar(location, regions: state.menuBarRegions)
            let sessionActive = state.session.isActive
            let trackingMenuBar = state.recognizer.hasActiveMenuBarTracking
            let trackingOutside =
                !inMenuBar && !sessionActive && header.phase == .changed
                && state.recognizer.noteOutsideScroll(
                    at: now,
                    source: ScrollSource(pid: sourcePID, phased: true)
                )
            let fastPassThrough =
                !inMenuBar && !sessionActive && !trackingMenuBar
                && (!header.continuous || !header.momentum.isEmpty || trackingOutside)

            return ScrollClassification(
                duplicate: false,
                actionRevision: state.session.actionRevision,
                spaceRevision: state.spaceRevision,
                inMenuBar: inMenuBar,
                fastPassThrough: fastPassThrough
            )
        }
    }

    private func evaluateScrollFrame(
        _ frame: ScrollFrame,
        activeMods: ModifierKeyMask,
        config: RecognizerConfig,
        classification: ScrollClassification,
        now: TimeInterval
    ) -> ScrollOutcome {
        inputState.withLock { state in
            guard state.isAcceptingInput,
                state.session.actionRevision == classification.actionRevision,
                state.spaceRevision == classification.spaceRevision
            else {
                return ScrollOutcome(decision: .passThrough, activatedSession: false, pendingActions: [])
            }

            let sessionActive = state.session.isActive
            let triggerMod = sessionActive ? state.session.activeTriggerModifier : config.appSwitchModifier
            let triggerHeld: Bool
            if !config.enableAppSwitching {
                triggerHeld = false
            } else if sessionActive {
                triggerHeld = activeMods.isSuperset(of: triggerMod)
            } else {
                triggerHeld = activeMods == triggerMod
            }

            let spaceTriggerMatched = activeMods == config.spaceSwitchModifier
            let bypassHeld =
                !sessionActive
                && !config.scrollBypassModifier.isEmpty
                && activeMods.isSuperset(of: config.scrollBypassModifier)

            let sample = frame.sample(
                at: now,
                spaceTriggerMatched: spaceTriggerMatched,
                appSwitchTriggerHeld: triggerHeld,
                bypassKeyHeld: bypassHeld,
                isInMenuBar: classification.inMenuBar,
                isAppSwitchSessionActive: sessionActive
            )
            let decision = state.recognizer.process(sample, config: config)

            var activatedSession = false
            var pendingActions: [PendingAppAction] = []
            if case .stepAppSwitcher(let direction, _) = decision {
                let result = state.session.beginOrStep(
                    direction,
                    triggerModifier: config.appSwitchModifier,
                    watchdogQueue: sessionCoordinator.watchdogQueue
                ) { [weak self] revision, trigger in
                    self?.handleWatchdogTick(revision: revision, trigger: trigger)
                }
                activatedSession = result.activated
                pendingActions = result.actions
            }

            // 停滚计时从最后一次主动移动起算。未达步进阈值的缓慢滑动仍算活动，静止和惯性不续期。
            if state.session.isActive && state.session.activeTriggerModifier.isEmpty {
                let moving =
                    frame.header.momentum.isEmpty
                    && (frame.header.phase.isEmpty || frame.header.phase == .began || frame.header.phase == .changed)
                    && frame.delta != .zero
                if activatedSession || (moving && state.recognizer.belongsToAppSelection(sample)) {
                    state.session.scheduleIdleAutoCommit(on: sessionCoordinator.watchdogQueue) { [weak self] revision in
                        self?.commitIfCurrent(revision)
                    }
                }
            }

            return ScrollOutcome(
                decision: decision,
                activatedSession: activatedSession,
                pendingActions: pendingActions
            )
        }
    }

    private func dispatchScrollOutcome(
        _ outcome: ScrollOutcome,
        event: CGEvent,
        location: CGPoint,
        spaceRevision: UInt64
    ) -> Unmanaged<CGEvent>? {
        for action in outcome.pendingActions {
            dispatchAppAction(action)
        }
        if outcome.activatedSession {
            runtime.syncInteractionTap()
        }

        switch outcome.decision {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .consumeOnly:
            return nil
        case .switchSpace(let direction, let consume):
            queueSpaceSwitch(direction, at: location, revision: spaceRevision)
            return consume ? nil : Unmanaged.passUnretained(event)
        case .stepAppSwitcher(_, let consume):
            return consume ? nil : Unmanaged.passUnretained(event)
        }
    }

    // MARK: - Interaction Event Handlers

    private func handleInteractionTapDisabled(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        // 主动关闭也可能收到停用通知。只收尾仍在进行且确实中断的会话，不回写监听状态。
        guard inputState.withLock({ $0.session.isActive }), !runtime.isPaused() else {
            return Unmanaged.passUnretained(event)
        }
        if runtime.isInteractionTapStillEnabled() {
            return Unmanaged.passUnretained(event)
        }
        invalidateInput(appsOnly: true, markInputPaused: nil)
        return Unmanaged.passUnretained(event)
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let eventFlags = event.flags
        let result: (released: Bool, ready: Bool, trigger: ModifierKeyMask, action: PendingAppAction?) =
            inputState.withLock { state in
                let active = state.session.isActive
                let ready = active && state.session.selection.phase == .ready
                let trigger = state.session.activeTriggerModifier
                let released = active && !trigger.isEmpty && !trigger.isHeld(in: eventFlags)
                var action: PendingAppAction?
                if released {
                    action = state.session.finishSession(
                        .commit,
                        recognizer: state.recognizer,
                        watchdogQueue: sessionCoordinator.watchdogQueue
                    ) { [weak self] revision in
                        self?.flushClickIfCurrent(revision)
                    }
                }
                return (released, ready, trigger, action)
            }

        if let action = result.action {
            dispatchAppAction(action)
        }
        if result.released {
            runtime.syncInteractionTap()
        } else if result.ready && !result.trigger.isEmpty {
            rewriteTriggerModifiersToCommand(event, trigger: result.trigger)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleKeyEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let cancelKeyCode = settings.configSnapshot().appSwitchCancelKeyCode.map { Int64($0) }
        let code = event.getIntegerValueField(.keyboardEventKeycode)

        let outcome:
            (
                consume: Bool,
                transfer: Bool,
                stopForTyping: Bool,
                trigger: ModifierKeyMask,
                action: PendingAppAction?
            ) = inputState.withLock { state in
                let active = state.session.isActive
                let trigger = state.session.activeTriggerModifier
                // 即使读取到旧版的冲突偏好，直接滚动时两种回车仍只负责确认。
                let confirm = trigger.isEmpty && VirtualKeyCode.confirmKeyCodes.contains(code)
                if active && type == .keyDown && (confirm || code == cancelKeyCode) {
                    let action = state.session.finishSession(
                        confirm ? .commit : .cancel,
                        recognizer: state.recognizer,
                        watchdogQueue: sessionCoordinator.watchdogQueue
                    ) { [weak self] revision in
                        self?.flushClickIfCurrent(revision)
                    }
                    return (true, false, false, trigger, action)
                }

                // 保留原生切换栏导航、退出和隐藏。普通打字不能被转换为 ⌘W、⌘S 等应用命令。
                let nativeKey = VirtualKeyCode.nativeAppSwitcherKeys.contains(code)
                let transfer = active && state.session.selection.phase == .ready && nativeKey
                let stopForTyping = active && !transfer && type == .keyDown
                var action: PendingAppAction?
                if stopForTyping {
                    action = state.session.interruptSelection(
                        recognizer: state.recognizer,
                        watchdogQueue: sessionCoordinator.watchdogQueue
                    ) { [weak self] revision in
                        self?.flushClickIfCurrent(revision)
                    }
                }
                return (false, transfer, stopForTyping, trigger, action)
            }

        if let action = outcome.action {
            dispatchAppAction(action)
        }
        if outcome.consume {
            runtime.syncInteractionTap()
            return nil
        }
        if outcome.stopForTyping {
            runtime.syncInteractionTap()
        }
        if outcome.transfer {
            rewriteTriggerModifiersToCommand(event, trigger: outcome.trigger)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let outcome:
            (
                active: Bool,
                ready: Bool,
                trigger: ModifierKeyMask,
                action: PendingAppAction?
            ) = inputState.withLock { state in
                let active = state.session.isActive
                let trigger = state.session.activeTriggerModifier
                let ready = active && state.session.selection.phase == .ready
                var action: PendingAppAction?
                if active && !ready {
                    action = state.session.interruptSelection(
                        recognizer: state.recognizer,
                        watchdogQueue: sessionCoordinator.watchdogQueue
                    ) { [weak self] revision in
                        self?.flushClickIfCurrent(revision)
                    }
                } else if ready && type == .leftMouseUp {
                    action = state.session.finishSession(
                        .click,
                        recognizer: state.recognizer,
                        watchdogQueue: sessionCoordinator.watchdogQueue
                    ) { [weak self] revision in
                        self?.flushClickIfCurrent(revision)
                    }
                }
                return (active, ready, trigger, action)
            }

        if let action = outcome.action {
            dispatchAppAction(action)
        }
        if outcome.ready {
            rewriteTriggerModifiersToCommand(event, trigger: outcome.trigger)
        }
        if outcome.active && (!outcome.ready || type == .leftMouseUp) {
            runtime.syncInteractionTap()
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - Session & Queue Coordination

    private func invalidateInput(appsOnly: Bool, markInputPaused: Bool?) {
        inputState.withLock { state in
            if let markInputPaused {
                state.isAcceptingInput = !markInputPaused
            }
            state.session.invalidateAll()
            if appsOnly {
                state.recognizer.resetAppSwitchState()
            } else {
                state.spaceRevision &+= 1
                state.hidHistory = ScrollDeliveryHistory()
                state.recognizer.interrupt()
            }
        }
        // 与 step/commit 在同一队列串行收尾。已经开始的 step 也会先完成再释放按键。
        sessionCoordinator.enqueueReset()
    }

    private func dispatchAppAction(_ pending: PendingAppAction) {
        sessionCoordinator.enqueue(
            pending,
            shouldRun: { [weak self] revision, selection in
                guard let self else { return false }
                return self.inputState.withLock { state in
                    state.session.actionRevision == revision && selection.phase != .discarded
                }
            },
            markReady: { [weak self] selection in
                guard let self else { return true }
                return self.inputState.withLock { _ in
                    guard selection.phase != .discarded else { return true }
                    selection.phase = .ready
                    return false
                }
            },
            onStepFailed: { [weak self] revision, selection in
                guard let self else { return }
                // 系统无法构造完整按键序列时，撤销本次选择，不能把后续键盘输入改写成 Command 组合。
                self.inputState.withLock { state in
                    selection.phase = .discarded
                    guard state.session.selection === selection, state.session.actionRevision == revision else {
                        return
                    }
                    state.session.pendingClickCommit?.cancel()
                    state.session.pendingClickCommit = nil
                    state.session.clearSelection(recognizer: state.recognizer)
                }
                self.runtime.syncInteractionTap()
            }
        )
    }

    private func queueSpaceSwitch(_ direction: SpaceDirection, at point: CGPoint?, revision: UInt64) {
        switchQueue.async { [weak self, spaceSwitcher] in
            guard let self else { return }
            let stillValid = self.inputState.withLock { $0.isAcceptingInput && $0.spaceRevision == revision }
            guard stillValid, !self.runtime.isPaused() else { return }
            let config = self.settings.configSnapshot()
            guard config.isEnabled, config.enableSpaceSwitching else { return }
            _ = spaceSwitcher.requestSwitch(direction, atPoint: point)
        }
    }

    private func handleWatchdogTick(revision: UInt64, trigger: ModifierKeyMask) {
        if !sessionCoordinator.isModifierPhysicallyHeld(trigger) {
            commitIfCurrent(revision)
        }
    }

    func commitIfCurrent(_ revision: UInt64) {
        enum CommitResult: @unchecked Sendable {
            case noop
            case reschedule(DispatchWorkItem, DispatchTime)
            case commit(PendingAppAction?)
        }

        let result: CommitResult = inputState.withLock { state in
            guard state.isAcceptingInput, state.session.isActive, state.session.timerRevision == revision else {
                return .noop
            }
            if let work = state.session.idleCommitWorkItem, DispatchTime.now() < state.session.idleCommitDeadline {
                return .reschedule(work, state.session.idleCommitDeadline)
            }
            let action = state.session.finishSession(
                .commit,
                recognizer: state.recognizer,
                watchdogQueue: sessionCoordinator.watchdogQueue
            ) { [weak self] clickRev in
                self?.flushClickIfCurrent(clickRev)
            }
            return .commit(action)
        }

        switch result {
        case .noop:
            return
        case .reschedule(let work, let deadline):
            sessionCoordinator.watchdogQueue.asyncAfter(deadline: deadline, execute: work)
        case .commit(let action):
            if let action { dispatchAppAction(action) }
            runtime.syncInteractionTap()
        }
    }

    func flushClickIfCurrent(_ revision: UInt64) {
        let action: PendingAppAction? = inputState.withLock { state in
            guard state.session.timerRevision == revision else { return nil }
            return state.session.flushPendingClick()
        }
        if let action {
            dispatchAppAction(action)
        }
    }

    private func rewriteTriggerModifiersToCommand(_ event: CGEvent, trigger: ModifierKeyMask) {
        var flags = event.flags
        let nonCommandTriggers = trigger.subtracting(.command)
        flags.subtract(nonCommandTriggers.cgEventFlags)
        flags.insert(.maskCommand)
        event.flags = flags
    }
}
