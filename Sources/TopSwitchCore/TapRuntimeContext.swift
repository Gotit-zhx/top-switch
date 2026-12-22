import CoreGraphics
import Foundation
import os

/// `TapRuntimeContext` 向 `EventTapService` 回调的最小契约（弱引用，避免析构期 UAF）
protocol TapEventHandling: AnyObject, Sendable {
    var isFeatureEnabled: Bool { get }
    var isAppSwitchSessionActive: Bool { get }
    func isBusyForPriorityReinstall(at now: TimeInterval) -> Bool
    func handlePrimaryScrollEvent(type: CGEventType, event: CGEvent, primaryIsHid: Bool) -> Unmanaged<CGEvent>?
    func handleFallbackScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>?
    func handleInteractionEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>?
    func handleInputInvalidation(appsOnly: Bool, markInputPaused: Bool?)
    func handleInputEnabled()
    func handleInterruption(revoked: Bool)
}

/// 独立高优先级 EventTap 运行时上下文（线程、RunLoop、三路 MachPort 安装、自愈与健康巡检）。
///
/// 生命周期与 `EventTapService` 解耦：`CFMachPort` 的 `userInfo` 指向 `TapRuntimeContext`，
/// 且 `stop()` 在 `CFRunLoopPerformBlock` 中强持有 `self` 直至所有端口失效并停止 RunLoop，
/// 彻底杜绝 `EventTapService.deinit` 期间 `[weak self]` 失效导致的悬空指针 UAF。
final class TapRuntimeContext: @unchecked Sendable {
    private enum HealthConstants {
        static let minCheckInterval: TimeInterval = 10.0
        static let timerIntervalSeconds: TimeInterval = 30.0
        static let minPriorityReinstallInterval: TimeInterval = 8.0
        static let priorityReinstallWindowSeconds: TimeInterval = 60.0
        static let maxPriorityReinstallsPerWindow: Int = 3
        static let startWaitTimeoutSeconds: TimeInterval = 1.5
        static let stopWaitTimeoutSeconds: TimeInterval = 1.0
    }

    private struct SendableBox<Value>: @unchecked Sendable {
        let value: Value
    }

    private struct LifecycleState: @unchecked Sendable {
        var pendingStart: DispatchGroup?
        var tapThread: Thread?
        var tapRunLoop: CFRunLoop?
        var tapActive: Bool = false
        var isPausedState: Bool = false
        var isStopped: Bool = false

        var isPausedOrStopped: Bool { isPausedState || isStopped }

        mutating func finishPendingStart() {
            guard let request = pendingStart else { return }
            pendingStart = nil
            if tapRunLoop == nil { tapThread = nil }
            request.leave()
        }
    }

    private let port: any EventTapSystemPort
    private let lifecycleLock = OSAllocatedUnfairLock(initialState: LifecycleState())
    weak var handler: (any TapEventHandling)?

    // 以下 Tap 句柄仅在 tapRunLoop 线程内读写：
    var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    var primaryIsHidTap: Bool = false
    private var primaryRecoveryFailed = false
    private var fallbackRecoveryFailed = false
    private var primaryAutoRestartThrottle = TapAutoRestartThrottle()
    private var fallbackAutoRestartThrottle = TapAutoRestartThrottle()
    var sessionScrollTap: CFMachPort?
    private var sessionScrollRunLoopSource: CFRunLoopSource?
    var appSwitchInteractionTap: CFMachPort?
    private var appSwitchInteractionRunLoopSource: CFRunLoopSource?

    // Tap 健康与优先级自愈状态（仅在 healthQueue 串行访问）
    let healthQueue = DispatchQueue(label: "com.topswitch.tap-health", qos: .utility)
    var healthTimer: DispatchSourceTimer?
    private var lastHealthCheckTimestamp: TimeInterval = -.infinity
    private var priorityReinstallHistory: [TimeInterval] = []
    private var priorityPromotionDisabled: Bool = false

    init(port: any EventTapSystemPort) {
        self.port = port
    }

    var isRunning: Bool {
        lifecycleLock.withLock { $0.tapActive }
    }

    func isPaused() -> Bool {
        lifecycleLock.withLock { $0.isPausedOrStopped }
    }

    func currentTapRunLoop() -> CFRunLoop? {
        lifecycleLock.withLock { $0.tapRunLoop.map(SendableBox.init) }?.value
    }

    /// 启动全局监听并返回是否成功激活
    @discardableResult
    func start() -> Bool {
        guard port.isAccessibilityTrusted() else { return false }

        enum StartAction: @unchecked Sendable {
            case alreadyActive
            case rejected
            case wait(DispatchGroup)
            case scheduleOnExisting(DispatchGroup, CFRunLoop)
            case spawnThread(DispatchGroup)
        }

        let action: StartAction = lifecycleLock.withLock { state in
            guard !state.isPausedState else { return .rejected }
            if state.tapActive { return .alreadyActive }
            if let existing = state.pendingStart { return .wait(existing) }
            // 旧线程正在卸载，不能让迟到的 teardown 触及新监听。
            guard state.tapRunLoop != nil || state.tapThread == nil else { return .rejected }
            state.isStopped = false
            let request = DispatchGroup()
            request.enter()
            state.pendingStart = request
            if let loop = state.tapRunLoop {
                return .scheduleOnExisting(request, loop)
            }
            return .spawnThread(request)
        }

        switch action {
        case .rejected:
            return false
        case .alreadyActive:
            ensureHealthyAndPrioritized(forceReinstall: false)
            return true
        case .wait(let request):
            return awaitStartResult(request)
        case .scheduleOnExisting(let request, let loop):
            handler?.handleInputEnabled()
            scheduleInstall(request, on: loop)
            return awaitStartResult(request)
        case .spawnThread(let request):
            handler?.handleInputEnabled()
            spawnTapThread(for: request)
            return awaitStartResult(request)
        }
    }

    /// 暂停或恢复全部 EventTap 及健康检查
    func setPaused(_ paused: Bool) {
        struct PauseTransition: @unchecked Sendable {
            let changed: Bool
            let runLoop: CFRunLoop?
            let active: Bool
        }

        let transition: PauseTransition = lifecycleLock.withLock { state in
            if state.isPausedState == paused && (paused || state.tapActive) {
                return PauseTransition(changed: false, runLoop: nil, active: state.tapActive)
            }
            state.isPausedState = paused
            if paused { state.finishPendingStart() }
            return PauseTransition(changed: true, runLoop: state.tapRunLoop, active: state.tapActive)
        }
        guard transition.changed else { return }

        if paused {
            applyPause(on: transition.runLoop)
        } else {
            applyResume(wasActive: transition.active, on: transition.runLoop)
        }
    }

    /// 停止并释放全部 EventTap 及专用线程（析构期安全，强持有 `self` 直至卸载完成）
    func stop() {
        let existingRunLoop: CFRunLoop? = lifecycleLock.withLock { state in
            let loop = state.tapRunLoop.map(SendableBox.init)
            state.isStopped = true
            state.finishPendingStart()
            state.tapRunLoop = nil
            state.tapActive = false
            return loop
        }?.value

        stopHealthTimer()
        handler?.handleInputInvalidation(appsOnly: false, markInputPaused: true)

        guard let runLoop = existingRunLoop else { return }
        if CFRunLoopGetCurrent() === runLoop {
            teardownTaps(on: runLoop, resetInput: false)
            CFRunLoopStop(runLoop)
            lifecycleLock.withLock { $0.tapThread = nil }
            return
        }

        let semaphore = DispatchSemaphore(value: 0)
        // 强捕获 self 确保在 EventTapService.deinit 中也能完整注销全部 MachPort 并退出 RunLoop。
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
            self.teardownTaps(on: runLoop, resetInput: false)
            CFRunLoopStop(runLoop)
            self.lifecycleLock.withLock { $0.tapThread = nil }
            semaphore.signal()
        }
        CFRunLoopWakeUp(runLoop)
        _ = semaphore.wait(timeout: .now() + HealthConstants.stopWaitTimeoutSeconds)
    }

    /// 按需同步交互监听端口的启停状态
    func syncInteractionTap() {
        guard let runLoop = currentTapRunLoop() else { return }
        let update = { [weak self] in
            guard let self,
                self.currentTapRunLoop() === runLoop,
                let tap = self.appSwitchInteractionTap
            else {
                return
            }
            let sessionActive = self.handler?.isAppSwitchSessionActive ?? false
            let shouldEnable = sessionActive && !self.isPaused()
            if shouldEnable != self.port.isTapEnabled(tap) {
                self.port.setTapEnabled(tap, enabled: shouldEnable)
                if shouldEnable && !self.port.isTapEnabled(tap) {
                    TopSwitchLog.tap.error("Failed to enable app-switch interaction tap; resetting active session")
                    self.handler?.handleInputInvalidation(appsOnly: true, markInputPaused: nil)
                }
            }
        }
        if CFRunLoopGetCurrent() === runLoop {
            update()
        } else {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, update)
            CFRunLoopWakeUp(runLoop)
        }
    }

    /// 异步执行健康与优先级检查
    func ensureHealthyAndPrioritized(forceReinstall: Bool) {
        healthQueue.async { [weak self] in
            self?.performHealthCheckOnHealthQueue(forceReinstall: forceReinstall)
        }
    }

    /// 在指定 RunLoop 上尝试重新拉起被系统停用的滚轮监听
    @discardableResult
    func restoreScrollTaps(on loop: CFRunLoop) -> Bool {
        guard currentTapRunLoop() === loop, isRunning, !isPaused(), handler?.isFeatureEnabled == true else {
            return false
        }
        func enable(_ tap: CFMachPort) -> Bool {
            if port.isTapEnabled(tap) { return true }
            port.setTapEnabled(tap, enabled: true)
            return port.isTapEnabled(tap)
        }
        let primaryEnabled = eventTap.map(enable) ?? false
        let fallbackEnabled = sessionScrollTap.map(enable) ?? false
        guard primaryEnabled || fallbackEnabled else {
            TopSwitchLog.tap.error("Both primary and fallback scroll taps failed to re-enable; reporting interruption")
            teardownTaps(on: loop)
            reportInterruption(on: loop, revoked: false)
            return false
        }
        primaryRecoveryFailed = !primaryEnabled
        fallbackRecoveryFailed = !fallbackEnabled
        if primaryEnabled { primaryAutoRestartThrottle.reset() }
        if fallbackEnabled { fallbackAutoRestartThrottle.reset() }
        return true
    }

    /// 当主/备用滚轮 Tap 收到超时或系统停用通知时执行限流恢复
    func recoverScrollTap(primary: Bool) {
        guard let tap = primary ? eventTap : sessionScrollTap,
            !isPaused(),
            !port.isTapEnabled(tap),
            !(primary ? primaryRecoveryFailed : fallbackRecoveryFailed),
            handler?.isFeatureEnabled == true
        else {
            return
        }
        let now = MonotonicClock.uptimeSeconds()
        let allowed =
            primary
            ? primaryAutoRestartThrottle.shouldAllowRestart(at: now)
            : fallbackAutoRestartThrottle.shouldAllowRestart(at: now)
        guard allowed else {
            TopSwitchLog.tap.warning("Scroll tap auto-restart throttled (primary=\(primary, privacy: .public))")
            markRecoveryFailure(primary: primary)
            return
        }
        if primary {
            handler?.handleInputInvalidation(appsOnly: false, markInputPaused: nil)
            syncInteractionTap()
        }
        port.setTapEnabled(tap, enabled: true)
        if !port.isTapEnabled(tap) {
            TopSwitchLog.tap.warning("Scroll tap re-enable rejected by OS (primary=\(primary, privacy: .public))")
            if primary { primaryRecoveryFailed = true } else { fallbackRecoveryFailed = true }
        }
    }

    /// 检查交互 Tap 是否在被系统停用时仍处于禁用态
    func isInteractionTapStillEnabled() -> Bool {
        guard let tap = appSwitchInteractionTap else { return false }
        return port.isTapEnabled(tap)
    }

    /// 彻底卸载并释放当前线程上的全部 EventTap
    func teardownTaps(on runLoop: CFRunLoop, resetInput: Bool = true) {
        if resetInput {
            handler?.handleInputInvalidation(appsOnly: false, markInputPaused: nil)
        }
        teardownPort(&appSwitchInteractionTap, source: &appSwitchInteractionRunLoopSource, on: runLoop)
        teardownPort(&sessionScrollTap, source: &sessionScrollRunLoopSource, on: runLoop)
        teardownPort(&eventTap, source: &runLoopSource, on: runLoop)
        primaryIsHidTap = false
        primaryRecoveryFailed = false
        fallbackRecoveryFailed = false
        primaryAutoRestartThrottle.reset()
        fallbackAutoRestartThrottle.reset()
        lifecycleLock.withLock { $0.tapActive = false }
    }

    /// 异步在 Tap 线程执行重装（若当前正处于活跃手势或选取会话则延后）
    func reinstallTapsAsync(on runLoop: CFRunLoop, verifyPriorityAfterward: Bool) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            self?.performReinstallOnTapThread(on: runLoop, verifyPriorityAfterward: verifyPriorityAfterward)
        }
        CFRunLoopWakeUp(runLoop)
    }

    // MARK: - Private Pause / Resume / Thread Lifecycle

    private func awaitStartResult(_ request: DispatchGroup) -> Bool {
        let result = request.wait(timeout: .now() + HealthConstants.startWaitTimeoutSeconds)
        return lifecycleLock.withLock { state in
            if result == .timedOut, state.pendingStart === request, state.tapRunLoop == nil {
                state.finishPendingStart()
            }
            return state.tapActive && !state.isPausedOrStopped
        }
    }

    private func applyPause(on runLoop: CFRunLoop?) {
        stopHealthTimer()
        if let rl = runLoop {
            CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                guard let self, self.currentTapRunLoop() === rl, self.isPaused() else { return }
                if !self.isRunning {
                    self.releaseIdleLoop(rl)
                    return
                }
                for tap in [self.eventTap, self.sessionScrollTap, self.appSwitchInteractionTap].compactMap({ $0 })
                where self.port.isTapEnabled(tap) {
                    self.port.setTapEnabled(tap, enabled: false)
                }
            }
            CFRunLoopWakeUp(rl)
        }
        handler?.handleInputInvalidation(appsOnly: false, markInputPaused: true)
    }

    private func applyResume(wasActive: Bool, on runLoop: CFRunLoop?) {
        guard port.isAccessibilityTrusted() else {
            if wasActive { stop() }
            return
        }
        handler?.handleInputEnabled()
        if wasActive, let rl = runLoop {
            CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                guard let self, self.currentTapRunLoop() === rl, !self.isPaused() else { return }
                guard self.restoreScrollTaps(on: rl) else { return }
                self.syncInteractionTap()
                self.ensureHealthyAndPrioritized(forceReinstall: false)
            }
            CFRunLoopWakeUp(rl)
            startHealthTimer()
        } else {
            _ = start()
        }
    }

    private func spawnTapThread(for request: DispatchGroup) {
        let port = self.port
        let thread = Thread { [weak self] in
            port.onTapThreadEnter()
            defer { port.onTapThreadExit() }

            let loop = CFRunLoopGetCurrent()
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 60 * 60 * 24 * 365 * 10,
                0,
                0,
                0
            ) { _ in }
            if let timer { CFRunLoopAddTimer(loop, timer, .commonModes) }
            defer { if let timer { CFRunLoopTimerInvalidate(timer) } }

            guard let loop, self?.publishRunLoop(loop, for: request) == true else { return }
            port.onBeforeRunLoopRun()
            CFRunLoopRun()
        }
        thread.name = "com.topswitch.event-tap"
        thread.qualityOfService = .userInteractive
        let threadBox = SendableBox(value: thread)
        lifecycleLock.withLock { $0.tapThread = threadBox.value }
        thread.start()
    }

    private func publishRunLoop(_ loop: CFRunLoop, for request: DispatchGroup) -> Bool {
        let loopBox = SendableBox(value: loop)
        let published: Bool = lifecycleLock.withLock { state in
            guard state.pendingStart === request, !state.isPausedOrStopped else { return false }
            state.tapRunLoop = loopBox.value
            return true
        }
        if published {
            scheduleInstall(request, on: loop)
        }
        return published
    }

    private func scheduleInstall(_ request: DispatchGroup, on loop: CFRunLoop) {
        let loopBox = SendableBox(value: loop)
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self, self.lifecycleLock.withLock({ $0.pendingStart === request }) else { return }
            if self.installTaps(on: loopBox.value, starting: request) {
                self.startHealthTimer()
            }
            self.lifecycleLock.withLock { state in
                guard state.pendingStart === request else { return }
                if !state.tapActive {
                    state.tapRunLoop = nil
                    CFRunLoopStop(loopBox.value)
                }
                state.finishPendingStart()
            }
        }
        CFRunLoopWakeUp(loop)
    }

    private func releaseIdleLoop(_ loop: CFRunLoop) {
        let loopBox = SendableBox(value: loop)
        lifecycleLock.withLock { state in
            guard state.tapRunLoop === loopBox.value, !state.tapActive, state.pendingStart == nil else { return }
            state.tapRunLoop = nil
            state.tapThread = nil
            CFRunLoopStop(loopBox.value)
        }
    }

    // MARK: - Tap Installation

    private func installTaps(on runLoop: CFRunLoop, starting request: DispatchGroup? = nil) -> Bool {
        if eventTap != nil {
            teardownTaps(on: runLoop)
        }
        guard installScrollTaps(on: runLoop) else {
            lifecycleLock.withLock { $0.tapActive = false }
            return false
        }
        guard installInteractionTap(on: runLoop) else {
            teardownTaps(on: runLoop)
            return false
        }
        return finalizeTapActivation(on: runLoop, starting: request)
    }

    private func installScrollTaps(on runLoop: CFRunLoop) -> Bool {
        let scrollOnlyMask = EventTapOrderInspector.scrollWheelMask
        let hid = createAndAttachTap(
            location: .cghidEventTap,
            mask: scrollOnlyMask,
            callback: Self.primaryTapCallback,
            enabled: true,
            on: runLoop
        )
        let primary =
            hid
            ?? createAndAttachTap(
                location: .cgSessionEventTap,
                mask: scrollOnlyMask,
                callback: Self.primaryTapCallback,
                enabled: true,
                on: runLoop
            )
        guard let (tap, source) = primary else {
            TopSwitchLog.tap.error("Failed to create primary scroll event tap at HID and Session locations")
            return false
        }
        eventTap = tap
        runLoopSource = source
        primaryIsHidTap = hid != nil

        // 有些工具吞掉 HID 原始滚轮后只向 Session 投递平滑滚动。
        if primaryIsHidTap,
            let (fallback, fallbackSource) = createAndAttachTap(
                location: .cgSessionEventTap,
                mask: scrollOnlyMask,
                callback: Self.sessionFallbackTapCallback,
                enabled: true,
                on: runLoop
            )
        {
            sessionScrollTap = fallback
            sessionScrollRunLoopSource = fallbackSource
        }
        return true
    }

    private func installInteractionTap(on runLoop: CFRunLoop) -> Bool {
        let interactionMaskBits: UInt64 =
            (1 << UInt64(CGEventType.flagsChanged.rawValue))
            | (1 << UInt64(CGEventType.keyDown.rawValue))
            | (1 << UInt64(CGEventType.keyUp.rawValue))
            | (1 << UInt64(CGEventType.leftMouseDown.rawValue))
            | (1 << UInt64(CGEventType.leftMouseUp.rawValue))
        let interactionMask = CGEventMask(interactionMaskBits)
        let primaryLocation: CGEventTapLocation = primaryIsHidTap ? .cghidEventTap : .cgSessionEventTap

        let preferred = createAndAttachTap(
            location: primaryLocation,
            mask: interactionMask,
            callback: Self.interactionTapCallback,
            enabled: false,
            on: runLoop
        )
        let resolved =
            preferred
            ?? (primaryIsHidTap
                ? createAndAttachTap(
                    location: .cgSessionEventTap,
                    mask: interactionMask,
                    callback: Self.interactionTapCallback,
                    enabled: false,
                    on: runLoop
                )
                : nil)

        guard let (tap, source) = resolved else {
            TopSwitchLog.tap.error("Failed to create on-demand app-switch interaction tap")
            return false
        }
        appSwitchInteractionTap = tap
        appSwitchInteractionRunLoopSource = source
        return true
    }

    private func finalizeTapActivation(on runLoop: CFRunLoop, starting request: DispatchGroup?) -> Bool {
        let primaryEnabled = eventTap.map { port.isTapEnabled($0) } ?? false
        let loopBox = SendableBox(value: runLoop)
        let installed: Bool = lifecycleLock.withLock { state in
            guard state.tapRunLoop === loopBox.value,
                !state.isPausedOrStopped,
                primaryEnabled,
                request == nil || state.pendingStart === request
            else {
                return false
            }
            state.tapActive = true
            return true
        }
        if !installed {
            teardownTaps(on: runLoop, resetInput: false)
        }
        return installed
    }

    private func createAndAttachTap(
        location: CGEventTapLocation,
        mask: CGEventMask,
        callback: CGEventTapCallBack,
        enabled: Bool,
        on runLoop: CFRunLoop
    ) -> (CFMachPort, CFRunLoopSource)? {
        guard !isPaused(), handler?.isFeatureEnabled == true else { return nil }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard
            let tap = port.createTap(
                location: location,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: callback,
                userInfo: refcon
            )
        else {
            return nil
        }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return nil
        }
        CFRunLoopAddSource(runLoop, source, .commonModes)
        port.setTapEnabled(tap, enabled: enabled)
        guard port.isTapEnabled(tap) == enabled else {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
            CFMachPortInvalidate(tap)
            return nil
        }
        return (tap, source)
    }

    private func teardownPort(_ tap: inout CFMachPort?, source: inout CFRunLoopSource?, on runLoop: CFRunLoop) {
        if let existingTap = tap {
            port.setTapEnabled(existingTap, enabled: false)
            CFMachPortInvalidate(existingTap)
        }
        if let existingSource = source {
            CFRunLoopRemoveSource(runLoop, existingSource, .commonModes)
        }
        tap = nil
        source = nil
    }

    private func markRecoveryFailure(primary: Bool) {
        if primary {
            handler?.handleInputInvalidation(appsOnly: false, markInputPaused: nil)
            syncInteractionTap()
            primaryRecoveryFailed = true
        } else {
            fallbackRecoveryFailed = true
        }
    }

    // MARK: - Health Monitoring

    private func startHealthTimer() {
        healthQueue.async { [weak self] in
            guard let self, self.isRunning, !self.isPaused(), self.healthTimer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.healthQueue)
            timer.schedule(
                deadline: .now() + HealthConstants.timerIntervalSeconds,
                repeating: HealthConstants.timerIntervalSeconds,
                leeway: .seconds(5)
            )
            timer.setEventHandler { [weak self] in
                self?.performHealthCheckOnHealthQueue(forceReinstall: false)
            }
            self.healthTimer = timer
            timer.resume()
        }
    }

    private func stopHealthTimer() {
        healthQueue.async { [weak self] in
            guard let self, !self.isRunning || self.isPaused() else { return }
            self.healthTimer?.cancel()
            self.healthTimer = nil
        }
    }

    private func performHealthCheckOnHealthQueue(forceReinstall: Bool) {
        guard isRunning, !isPaused(), handler?.isFeatureEnabled == true else { return }
        let now = MonotonicClock.uptimeSeconds()
        if !forceReinstall && (now - lastHealthCheckTimestamp) < HealthConstants.minCheckInterval {
            return
        }
        lastHealthCheckTimestamp = now

        guard let runLoop = currentTapRunLoop(), isRunning else { return }
        if !port.isAccessibilityTrusted() {
            scheduleRevocationTeardown(on: runLoop)
            return
        }

        let health = EventTapOrderInspector.evaluate(taps: port.currentSystemTaps(), ownPID: port.ownProcessID())
        if health == .missingOrDisabled {
            reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: false)
            return
        }
        if health == .shadowedByOtherScrollTap, !priorityPromotionDisabled,
            shouldAttemptPriorityPromotion(at: now, force: forceReinstall)
        {
            priorityReinstallHistory.append(now)
            reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: true)
            return
        }

        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            self?.restoreScrollTaps(on: runLoop)
        }
        CFRunLoopWakeUp(runLoop)
    }

    private func shouldAttemptPriorityPromotion(at now: TimeInterval, force: Bool) -> Bool {
        priorityReinstallHistory.removeAll { now - $0 > HealthConstants.priorityReinstallWindowSeconds }
        let withinWindowLimit = priorityReinstallHistory.count < HealthConstants.maxPriorityReinstallsPerWindow
        let pastCooldown =
            priorityReinstallHistory.last.map {
                now - $0 >= HealthConstants.minPriorityReinstallInterval
            } ?? true
        return withinWindowLimit && (force || pastCooldown)
    }

    private func scheduleRevocationTeardown(on runLoop: CFRunLoop) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused() else { return }
            TopSwitchLog.tap.notice("Accessibility permission revoked during health check; tearing down taps")
            self.teardownTaps(on: runLoop)
            self.reportInterruption(on: runLoop, revoked: true)
        }
        CFRunLoopWakeUp(runLoop)
    }

    private func performReinstallOnTapThread(on runLoop: CFRunLoop, verifyPriorityAfterward: Bool) {
        guard currentTapRunLoop() === runLoop, !isPaused(), handler?.isFeatureEnabled == true else { return }
        let busy = handler?.isBusyForPriorityReinstall(at: MonotonicClock.uptimeSeconds()) ?? false
        if let tap = eventTap, CFMachPortIsValid(tap), !primaryIsHidTap || !verifyPriorityAfterward || busy {
            restoreScrollTaps(on: runLoop)
            return
        }

        // 先彻底卸载旧 Tap，再创建新 Tap，确保 CGEvent.tapCreate 期间无活跃 Tap 与 WindowServer 形成重入等待
        teardownTaps(on: runLoop)
        guard port.isAccessibilityTrusted(), installTaps(on: runLoop) else {
            reportInterruption(on: runLoop, revoked: !port.isAccessibilityTrusted())
            return
        }

        if verifyPriorityAfterward {
            healthQueue.async { [weak self] in
                guard let self else { return }
                let postHealth = EventTapOrderInspector.evaluate(
                    taps: self.port.currentSystemTaps(),
                    ownPID: self.port.ownProcessID()
                )
                if postHealth == .shadowedByOtherScrollTap {
                    self.priorityPromotionDisabled = true
                }
            }
        }
    }

    private func reportInterruption(on loop: CFRunLoop, revoked: Bool) {
        stopHealthTimer()
        releaseIdleLoop(loop)
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPaused(), !self.isRunning else { return }
            self.handler?.handleInterruption(revoked: revoked)
        }
    }

    // MARK: - C Tap Callbacks

    private static let primaryTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let runtime = Unmanaged<TapRuntimeContext>.fromOpaque(userInfo).takeUnretainedValue()
        return runtime.dispatchPrimaryScrollEvent(type: type, event: event)
    }

    private static let sessionFallbackTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let runtime = Unmanaged<TapRuntimeContext>.fromOpaque(userInfo).takeUnretainedValue()
        return runtime.dispatchFallbackScrollEvent(type: type, event: event)
    }

    private static let interactionTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let runtime = Unmanaged<TapRuntimeContext>.fromOpaque(userInfo).takeUnretainedValue()
        return runtime.dispatchInteractionEvent(type: type, event: event)
    }

    private func dispatchPrimaryScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverScrollTap(primary: true)
            return Unmanaged.passUnretained(event)
        }
        guard let handler else { return Unmanaged.passUnretained(event) }
        return handler.handlePrimaryScrollEvent(type: type, event: event, primaryIsHid: primaryIsHidTap)
    }

    private func dispatchFallbackScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverScrollTap(primary: false)
            return Unmanaged.passUnretained(event)
        }
        guard let handler else { return Unmanaged.passUnretained(event) }
        return handler.handleFallbackScrollEvent(type: type, event: event)
    }

    private func dispatchInteractionEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard let handler else { return Unmanaged.passUnretained(event) }
        return handler.handleInteractionEvent(type: type, event: event)
    }
}
