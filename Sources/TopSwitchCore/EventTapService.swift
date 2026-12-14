import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import os

/// 轻量级非公平自旋互斥锁封装（较 NSLock 少一次 ObjC 分发，适合 EventTap 热路径）
private final class UnfairLock {
    private var raw = os_unfair_lock_s()

    @inline(__always)
    func lock() {
        os_unfair_lock_lock(&raw)
    }

    @inline(__always)
    func unlock() {
        os_unfair_lock_unlock(&raw)
    }

    @inline(__always)
    func withLock<T>(_ body: () -> T) -> T {
        lock()
        defer { unlock() }
        return body()
    }
}

/// EventTap 自动重拉起熔断器（参考 Mos Interceptor 防自锁设计：窗口期内连续超时重启超限即冷却）
public struct TapAutoRestartThrottle: Equatable, Sendable {
    public let windowSeconds: TimeInterval
    public let maxRestarts: Int
    private var timestamps: [TimeInterval] = []

    public init(windowSeconds: TimeInterval = 60.0, maxRestarts: Int = 3) {
        self.windowSeconds = windowSeconds
        self.maxRestarts = maxRestarts
    }

    public mutating func shouldAllowRestart(at now: TimeInterval) -> Bool {
        let cutoff = now - windowSeconds
        timestamps.removeAll { $0 <= cutoff }
        guard timestamps.count < maxRestarts else { return false }
        timestamps.append(now)
        return true
    }

    public mutating func reset() {
        timestamps.removeAll(keepingCapacity: true)
    }
}

/// 全局监听与练习区均以接收滚动时的单调时钟计时，单位为秒。
@inline(__always)
package func monotonicUptimeSeconds() -> TimeInterval {
    TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000.0
}

/// 系统事件监听链路中的单个 Tap 描述（纯值类型，便于单元测试）
public struct EventTapDescriptor: Equatable, Sendable {
    public let tappingProcess: pid_t
    public let tapPoint: CGEventTapLocation
    public let options: CGEventTapOptions
    public let eventsOfInterest: CGEventMask
    public let enabled: Bool

    public init(
        tappingProcess: pid_t,
        tapPoint: CGEventTapLocation,
        options: CGEventTapOptions,
        eventsOfInterest: CGEventMask,
        enabled: Bool
    ) {
        self.tappingProcess = tappingProcess
        self.tapPoint = tapPoint
        self.options = options
        self.eventsOfInterest = eventsOfInterest
        self.enabled = enabled
    }
}

/// TopSwitch 主 HID EventTap 的健康与优先级状态
public enum EventTapHealthState: Equatable, Sendable {
    case healthy
    case missingOrDisabled
    case shadowedByOtherScrollTap
}

/// 检测 TopSwitch 的 `.cghidEventTap` 是否失效或被其他鼠标/平滑滚动工具抢占到前方
public enum EventTapOrderInspector {
    public static let scrollWheelMask: CGEventMask = 1 << CGEventMask(CGEventType.scrollWheel.rawValue)

    public static func evaluate(taps: [EventTapDescriptor], ownPID: pid_t) -> EventTapHealthState {
        var hasEarlierTap = false
        for tap in taps where tap.tapPoint == .cghidEventTap && tap.options == .defaultTap
            && tap.enabled && (tap.eventsOfInterest & scrollWheelMask) != 0 {
            if tap.tappingProcess == ownPID {
                return hasEarlierTap ? .shadowedByOtherScrollTap : .healthy
            }
            hasEarlierTap = true
        }
        return .missingOrDisabled
    }

    public static func currentSystemTaps() -> [EventTapDescriptor] {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else {
            return []
        }

        let emptyInfo = CGEventTapInformation(
            eventTapID: 0,
            tapPoint: .cghidEventTap,
            options: .defaultTap,
            eventsOfInterest: 0,
            tappingProcess: 0,
            processBeingTapped: 0,
            enabled: false,
            minUsecLatency: 0,
            avgUsecLatency: 0,
            maxUsecLatency: 0
        )
        var rawList = [CGEventTapInformation](repeating: emptyInfo, count: Int(count))
        var actualCount: UInt32 = 0
        guard CGGetEventTapList(count, &rawList, &actualCount) == .success else {
            return []
        }

        return rawList.prefix(Int(actualCount)).map { info in
            EventTapDescriptor(
                tappingProcess: info.tappingProcess,
                tapPoint: info.tapPoint,
                options: info.options,
                eventsOfInterest: info.eventsOfInterest,
                enabled: info.enabled
            )
        }
    }
}

/// 全局滚轮/手势及修饰键 CGEventTap 监听服务（独立高优先级 HID 线程 + HID/Session 双链路 + 权限吊销自动卸载）
public final class EventTapService {
    private let settings: TopSwitchSettings
    private let spaceSwitcher: SpaceSwitching
    private let appSwitcher: AppSwitching
    private let stateLock = UnfairLock()
    private let tapLifecycleLock = NSLock()
    private let recognizer = ScrollGestureRecognizer()
    private var menuBarRegions: [ScreenMenuBarRegion] = []
    private var appSwitchSessionActive: Bool = false
    private var activeAppSwitchTriggerModifier: ModifierKeyMask = RecognizerConfig.defaultAppSwitchModifier
    private var appSwitchWatchdog: DispatchSourceTimer?
    private var appSwitchIdleCommitWorkItem: DispatchWorkItem?
    private var idleCommitDeadline: DispatchTime = .distantFuture
    // 以下序号由 stateLock 保护。停止监听时作废排队动作，重排定时器时作废已开始的旧回调。
    private var actionRevision: UInt64 = 0
    // 每次选取独立持有状态，排队中的旧操作不能改变下一次的按键处理。仅在 stateLock 内访问。
    private final class AppSelection: @unchecked Sendable {
        enum Phase { case pending, ready, discarded }
        var phase: Phase = .pending
    }
    private var selection = AppSelection()
    private var spaceRevision: UInt64 = 0
    private var timerRevision: UInt64 = 0
    private var pendingClickCommit: DispatchWorkItem?
    /// 无修饰键直接滚动切应用时，停止滚动后自动确认切换的延迟时间
    private let modifierlessAppSwitchAutoCommitSeconds: TimeInterval = 0.85

    private var hidHistory = ScrollDeliveryHistory()

    // 独立高优先级 EventTap 专用线程及其 CFRunLoop（与主 UI 线程彻底隔离，避免 UI/TCC 阻塞全系统键鼠输入）
    // 在途启动共用一次结果。未就绪的线程只有持有当前请求时才能发布自己的 RunLoop。
    private var pendingStart: DispatchGroup?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var tapActive: Bool = false

    // 以下 Tap 句柄仅在 tapRunLoop 线程内读写：
    // - eventTap：常驻主 Tap，仅监听 scrollWheel（普通打字/点击/修饰键 0 Mach IPC 唤醒）
    // - sessionScrollTap：仅监听 scrollWheel 的 Session 兜底 Tap
    // - appSwitchInteractionTap：按需启用的交互 Tap（flagsChanged/key/click），仅在 Option+滚动 切应用会话期间开启，结束立即关闭
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var primaryIsHidTap: Bool = false
    private var primaryRecoveryFailed = false
    private var fallbackRecoveryFailed = false
    private var primaryAutoRestartThrottle = TapAutoRestartThrottle()
    private var fallbackAutoRestartThrottle = TapAutoRestartThrottle()
    private var sessionScrollTap: CFMachPort?
    private var sessionScrollRunLoopSource: CFRunLoopSource?
    private var appSwitchInteractionTap: CFMachPort?
    private var appSwitchInteractionRunLoopSource: CFRunLoopSource?
    private var isPausedState: Bool = false
    private var isStopped = false

    // Tap 健康与优先级自愈状态（仅在 healthQueue 串行访问，绝不阻塞主线程或 EventTap 线程）
    private let healthQueue = DispatchQueue(label: "com.topswitch.tap-health", qos: .utility)
    private var healthTimer: DispatchSourceTimer?
    private var lastHealthCheckTimestamp: TimeInterval = -.infinity
    private var priorityReinstallHistory: [TimeInterval] = []
    private var priorityPromotionDisabled: Bool = false
    private let minHealthCheckInterval: TimeInterval = 10.0
    private let healthTimerIntervalSeconds: TimeInterval = 30.0
    private let minPriorityReinstallInterval: TimeInterval = 8.0
    private let priorityReinstallWindowSeconds: TimeInterval = 60.0
    private let maxPriorityReinstallsPerWindow: Int = 3

    private let switchQueue = DispatchQueue(label: "com.topswitch.switcher", qos: .userInteractive)
    private let appSwitchQueue = DispatchQueue(label: "com.topswitch.app-switcher", qos: .userInteractive)
    private let watchdogQueue = DispatchQueue(label: "com.topswitch.option-watchdog", qos: .utility)

    public var onSpaceSwitched: ((SpaceDirection) -> Void)?
    /// 当运行中检测到辅助功能权限被吊销并自动卸载 EventTap 后在主线程回调
    public var onAccessibilityRevoked: (() -> Void)?
    public var onServiceInterrupted: (() -> Void)?

    public var isRunning: Bool {
        tapLifecycleLock.lock()
        defer { tapLifecycleLock.unlock() }
        return tapActive
    }

    public init(
        settings: TopSwitchSettings,
        spaceSwitcher: SpaceSwitching = SystemSpaceSwitcher(),
        appSwitcher: AppSwitching = NativeAppSwitcher()
    ) {
        self.settings = settings
        self.spaceSwitcher = spaceSwitcher
        self.appSwitcher = appSwitcher
    }

    deinit {
        stop()
    }

    /// 检查是否已授予“辅助功能”权限
    public static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// 检查辅助功能权限并在未授权时弹出系统提示
    @discardableResult
    public static func requestAccessibilityPrompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// 线程安全更新多屏菜单栏区域快照（应在主线程获取后传入）
    public func updateMenuBarRegions(_ regions: [ScreenMenuBarRegion]) {
        stateLock.lock()
        menuBarRegions = regions
        stateLock.unlock()
    }

    /// 启动全局 CGEventTap（独立高优先级线程：主 HID Tap + Session 滚轮兜底 Tap），返回是否成功激活
    @discardableResult
    public func start() -> Bool {
        guard Self.isAccessibilityTrusted() else {
            return false
        }

        tapLifecycleLock.lock()
        guard !isPausedState else {
            tapLifecycleLock.unlock()
            return false
        }
        if tapActive {
            tapLifecycleLock.unlock()
            ensureHealthyAndPrioritized()
            return true
        }

        let request: DispatchGroup
        if let existing = pendingStart {
            request = existing
        } else {
            // 旧线程正在卸载，不能让迟到的 teardown 触及新监听。
            guard tapRunLoop != nil || tapThread == nil else {
                tapLifecycleLock.unlock()
                return false
            }
            isStopped = false
            request = DispatchGroup()
            request.enter()
            pendingStart = request
            if let loop = tapRunLoop {
                scheduleInstall(request, on: loop)
            } else {
                startTapThreadLocked(request)
            }
        }
        tapLifecycleLock.unlock()

        // 线程尚未发布时作废请求。若系统安装调用已开始，则让后续重试复用同一结果。
        let result = request.wait(timeout: .now() + 1.5)
        return tapLifecycleLock.withLock {
            if result == .timedOut, pendingStart === request, tapRunLoop == nil {
                finishStartLocked()
            }
            return tapActive && !isPausedState && !isStopped
        }
    }

    /// 暂停时禁用所有 EventTap，停止健康检查并取消未完成的切换。
    public func setPaused(_ paused: Bool) {
        tapLifecycleLock.lock()
        // 打开设置、重复的前台通知和权限刷新都不应重启正在工作的监听。
        if isPausedState == paused && (paused || tapActive) {
            tapLifecycleLock.unlock()
            return
        }
        isPausedState = paused
        if paused { finishStartLocked() }
        let runLoop = tapRunLoop
        let active = tapActive
        tapLifecycleLock.unlock()

        if paused {
            stopHealthTimer()
            if let rl = runLoop {
                CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                    guard let self, self.currentTapRunLoop() === rl, self.isPaused() else { return }
                    if !self.isRunning {
                        self.releaseIdleLoop(rl)
                        return
                    }
                    for tap in [self.eventTap, self.sessionScrollTap, self.appSwitchInteractionTap].compactMap({ $0 })
                        where CGEvent.tapIsEnabled(tap: tap) {
                        CGEvent.tapEnable(tap: tap, enable: false)
                    }
                }
                CFRunLoopWakeUp(rl)
            }
            invalidateInput()
        } else {
            guard Self.isAccessibilityTrusted() else {
                if active { stop() }
                return
            }
            if active, let rl = runLoop {
                CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                    guard let self, self.currentTapRunLoop() === rl, !self.isPaused() else { return }
                    guard self.restoreScrollTaps(on: rl) else { return }
                    self.syncInteractionTap()
                    self.ensureHealthyAndPrioritized()
                }
                CFRunLoopWakeUp(rl)
                startHealthTimer()
            } else {
                _ = start()
            }
        }
    }

    /// 异步检查 Tap 启用状态、权限有效性与 `.cghidEventTap` 优先级（绝不阻塞主线程或 EventTap 回调线程）
    public func ensureHealthyAndPrioritized(forceReinstall: Bool = false) {
        healthQueue.async { [weak self] in
            self?.performHealthCheckOnHealthQueue(forceReinstall: forceReinstall)
        }
    }

    /// 停止并释放全局 CGEventTap 及专用线程
    public func stop() {
        let existingRunLoop: CFRunLoop?
        tapLifecycleLock.lock()
        existingRunLoop = tapRunLoop
        isStopped = true
        finishStartLocked()
        tapRunLoop = nil
        tapActive = false
        tapLifecycleLock.unlock()

        stopHealthTimer()
        invalidateInput()
        if let runLoop = existingRunLoop {
            let semaphore = DispatchSemaphore(value: 0)
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                self?.teardownTaps(on: runLoop, resetInput: false)
                CFRunLoopStop(runLoop)
                self?.tapLifecycleLock.withLock { self?.tapThread = nil }
                semaphore.signal()
            }
            CFRunLoopWakeUp(runLoop)
            _ = semaphore.wait(timeout: .now() + 1.0)
        }

        // 应用退出前等待模拟修饰键释放。事件回调和后台队列不做同步等待。
        if Thread.isMainThread { appSwitchQueue.sync {} }
    }

    /// 关闭应用切换时保留正在进行的桌面手势及去重记录。
    public func cancelAppSwitching() {
        invalidateInput(appsOnly: true)
        syncInteractionTap()
    }

    public func cancelSpaceSwitching() {
        stateLock.withLock {
            spaceRevision &+= 1
            recognizer.resetSpaceSwitchState()
        }
    }

    private func invalidateInput(appsOnly: Bool = false) {
        stateLock.lock()
        defer { stateLock.unlock() }
        actionRevision &+= 1
        stopWatchdogLocked()
        cancelIdleAutoCommitLocked()
        pendingClickCommit?.cancel()
        pendingClickCommit = nil
        appSwitchSessionActive = false
        if appsOnly {
            recognizer.resetAppSwitchState()
        } else {
            spaceRevision &+= 1
            hidHistory = ScrollDeliveryHistory()
            recognizer.interrupt()
        }
        // 与 step/commit 在同一队列串行收尾。已经开始的 step 也会先完成再释放按键。
        appSwitchQueue.async { [appSwitcher] in appSwitcher.resetIfNeeded() }
    }

    private enum AppAction { case step(AppSwitchDirection), commit, cancel }

    private func enqueueAppActionLocked(_ action: AppAction) {
        let revision = actionRevision
        appSwitchQueue.async { [weak self, appSwitcher, selection] in
            guard let self, self.stateLock.withLock({
                self.actionRevision == revision && selection.phase != .discarded
            }) else { return }

            switch action {
            case .commit: appSwitcher.commit()
            case .cancel: appSwitcher.cancel()
            case .step(let direction):
                if appSwitcher.requestStep(direction) {
                    let interrupted = self.stateLock.withLock {
                        guard selection.phase != .discarded else { return true }
                        selection.phase = .ready
                        return false
                    }
                    // 发送首步期间用户已开始输入。先在串行队列上释放本次按键，再处理下一轮。
                    if interrupted { appSwitcher.cancel() }
                    return
                }
                // 系统无法构造完整按键序列时，撤销本次选择，不能把后续键盘输入改写成 Command 组合。
                // 同一串行队列中的失败会话剩余动作作废，较新的独立会话不受影响。
                self.stateLock.withLock {
                    selection.phase = .discarded
                    guard self.selection === selection, self.actionRevision == revision else { return }
                    self.pendingClickCommit?.cancel()
                    self.pendingClickCommit = nil
                    self.clearSelectionLocked()
                }
                self.syncInteractionTap()
            }
        }
    }

    /// 手动触发一次桌面切换
    public func triggerSwitch(_ direction: SpaceDirection) {
        queueSpaceSwitch(direction, at: nil, revision: stateLock.withLock { spaceRevision })
    }

    private func queueSpaceSwitch(_ direction: SpaceDirection, at point: CGPoint?, revision: UInt64) {
        switchQueue.async { [weak self, spaceSwitcher] in
            guard let self, self.stateLock.withLock({ self.spaceRevision == revision }), !self.isPaused() else { return }
            let config = self.settings.configSnapshot()
            guard config.isEnabled, config.enableSpaceSwitching,
                  spaceSwitcher.requestSwitch(direction, atPoint: point) else { return }
            if let callback = self.onSpaceSwitched {
                DispatchQueue.main.async { callback(direction) }
            }
        }
    }

    // MARK: - 独立高优先级 EventTap 线程管理

    private func finishStartLocked() {
        guard let request = pendingStart else { return }
        pendingStart = nil
        if tapRunLoop == nil { tapThread = nil }
        request.leave()
    }

    private func startTapThreadLocked(_ request: DispatchGroup) {
        let thread = Thread { [weak self] in
            let loop: CFRunLoop = CFRunLoopGetCurrent()
            // 安装前和更换监听时仍需保活，避免暂时没有 Source 导致 RunLoop 退出。
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 60 * 60 * 24 * 365 * 10,
                0, 0, 0
            ) { _ in }
            if let timer { CFRunLoopAddTimer(loop, timer, .commonModes) }
            defer { if let timer { CFRunLoopTimerInvalidate(timer) } }
            guard self?.publishRunLoop(loop, for: request) == true else { return }
            CFRunLoopRun()
        }
        thread.name = "com.topswitch.event-tap"
        thread.qualityOfService = .userInteractive
        tapThread = thread
        thread.start()
    }

    private func publishRunLoop(_ loop: CFRunLoop, for request: DispatchGroup) -> Bool {
        tapLifecycleLock.withLock {
            guard pendingStart === request, !isStopped, !isPausedState else { return false }
            tapRunLoop = loop
            scheduleInstall(request, on: loop)
            return true
        }
    }

    private func scheduleInstall(_ request: DispatchGroup, on loop: CFRunLoop) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self, self.tapLifecycleLock.withLock({ self.pendingStart === request }) else { return }
            if self.installTaps(on: loop, starting: request) { self.startHealthTimer() }
            self.tapLifecycleLock.withLock {
                guard self.pendingStart === request else { return }
                if !self.tapActive {
                    self.tapRunLoop = nil
                    CFRunLoopStop(loop)
                }
                self.finishStartLocked()
            }
        }
        CFRunLoopWakeUp(loop)
    }

    // 仅由所属线程调用。遇到同时到来的启动请求时交给它复用。
    private func releaseIdleLoop(_ loop: CFRunLoop) {
        tapLifecycleLock.withLock {
            guard tapRunLoop === loop, !tapActive, pendingStart == nil else { return }
            tapRunLoop = nil
            tapThread = nil
            CFRunLoopStop(loop)
        }
    }

    private func currentTapRunLoop() -> CFRunLoop? {
        tapLifecycleLock.lock()
        defer { tapLifecycleLock.unlock() }
        return tapRunLoop
    }

    private func setTapActive(_ active: Bool) {
        tapLifecycleLock.lock()
        tapActive = active
        tapLifecycleLock.unlock()
    }

    private func installTaps(on runLoop: CFRunLoop, starting request: DispatchGroup? = nil) -> Bool {
        if eventTap != nil {
            teardownTaps(on: runLoop)
        }

        // 常驻主 Tap 仅监听 scrollWheel：打字、点击、修饰键全程 0 Mach IPC 唤醒，CPU 与上下文切换降至极限
        let scrollOnlyMask = CGEventMask(1 << UInt64(CGEventType.scrollWheel.rawValue))
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let primaryCallback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo = userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
            return service.handlePrimaryScrollTapEvent(type: type, event: event)
        }

        // 创建成功也可能未获准启用。只有端口、RunLoop 源和启用状态全部正常才选用这一层。
        func install(_ location: CGEventTapLocation, mask: CGEventMask, callback: CGEventTapCallBack,
                     enabled: Bool = true) -> (CFMachPort, CFRunLoopSource)? {
            guard !isPaused(), settings.configSnapshot().isEnabled,
                  let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: mask, callback: callback, userInfo: refcon) else { return nil }
            guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
                CFMachPortInvalidate(tap)
                return nil
            }
            CFRunLoopAddSource(runLoop, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: enabled)
            guard CGEvent.tapIsEnabled(tap: tap) == enabled else {
                CFRunLoopRemoveSource(runLoop, source, .commonModes)
                CFMachPortInvalidate(tap)
                return nil
            }
            return (tap, source)
        }

        let hid = install(.cghidEventTap, mask: scrollOnlyMask, callback: primaryCallback)
        guard let (tap, source) = hid ?? install(.cgSessionEventTap, mask: scrollOnlyMask, callback: primaryCallback) else {
            setTapActive(false)
            return false
        }
        eventTap = tap
        runLoopSource = source
        primaryIsHidTap = hid != nil

        // 有些工具吞掉 HID 原始滚轮后只向 Session 投递平滑滚动。
        if primaryIsHidTap {
            let sessionCallback: CGEventTapCallBack = { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handleSessionFallbackScrollEvent(type: type, event: event)
            }
            if let (fallback, source) = install(.cgSessionEventTap, mask: scrollOnlyMask, callback: sessionCallback) {
                sessionScrollTap = fallback
                sessionScrollRunLoopSource = source
            }
        }

        // 按需交互 Tap：默认处于禁用态（0 唤醒），仅在 Option+滚动 呼出原生 ⌘+Tab 期间瞬时开启，结束立即关闭
        let interactionMaskBits: UInt64 =
            (1 << UInt64(CGEventType.flagsChanged.rawValue))
            | (1 << UInt64(CGEventType.keyDown.rawValue))
            | (1 << UInt64(CGEventType.keyUp.rawValue))
            | (1 << UInt64(CGEventType.leftMouseDown.rawValue))
            | (1 << UInt64(CGEventType.leftMouseUp.rawValue))
        let interactionMask = CGEventMask(interactionMaskBits)
        let interactionCallback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo = userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
            return service.handleAppSwitchInteractionEvent(type: type, event: event)
        }
        let interactionLocation: CGEventTapLocation = primaryIsHidTap ? .cghidEventTap : .cgSessionEventTap
        let interaction = install(interactionLocation, mask: interactionMask, callback: interactionCallback, enabled: false)
        guard let (interactionTap, interactionSource) = interaction ?? (primaryIsHidTap
            ? install(.cgSessionEventTap, mask: interactionMask, callback: interactionCallback, enabled: false) : nil) else {
            // 无法接收取消、确认或松键时，不能让用户进入无法正常退出的应用切换栏。
            teardownTaps(on: runLoop)
            return false
        }
        appSwitchInteractionTap = interactionTap
        appSwitchInteractionRunLoopSource = interactionSource

        let enabled = CGEvent.tapIsEnabled(tap: tap)
        let installed = tapLifecycleLock.withLock {
            guard tapRunLoop === runLoop, !isStopped, !isPausedState, enabled,
                  request == nil || pendingStart === request else { return false }
            tapActive = true
            return true
        }
        if !installed { teardownTaps(on: runLoop, resetInput: false) }
        return installed
    }

    private func isPaused() -> Bool {
        tapLifecycleLock.lock()
        defer { tapLifecycleLock.unlock() }
        return isPausedState || isStopped
    }

    private func teardownTaps(on runLoop: CFRunLoop, resetInput: Bool = true) {
        if resetInput { invalidateInput() }
        if let tap = appSwitchInteractionTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = appSwitchInteractionRunLoopSource {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
        }
        appSwitchInteractionTap = nil
        appSwitchInteractionRunLoopSource = nil

        if let tap = sessionScrollTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = sessionScrollRunLoopSource {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
        }
        sessionScrollTap = nil
        sessionScrollRunLoopSource = nil

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        primaryIsHidTap = false
        primaryRecoveryFailed = false
        fallbackRecoveryFailed = false
        primaryAutoRestartThrottle.reset()
        fallbackAutoRestartThrottle.reset()
        setTapActive(false)
    }

    private func syncInteractionTap() {
        guard let runLoop = currentTapRunLoop() else { return }
        // 非 Tap 线程发起的更新可能晚于下一次起手，执行时以最新会话为准。
        let update = { [weak self] in
            guard let self, self.currentTapRunLoop() === runLoop, let tap = self.appSwitchInteractionTap else { return }
            let active = self.stateLock.withLock { self.appSwitchSessionActive } && !self.isPaused()
            if active != CGEvent.tapIsEnabled(tap: tap) {
                CGEvent.tapEnable(tap: tap, enable: active)
                if active && !CGEvent.tapIsEnabled(tap: tap) { self.invalidateInput(appsOnly: true) }
            }
        }
        if CFRunLoopGetCurrent() === runLoop {
            update()
        } else {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, update)
            CFRunLoopWakeUp(runLoop)
        }
    }

    private func startHealthTimer() {
        healthQueue.async { [weak self] in
            guard let self, self.isRunning, !self.isPaused(), self.healthTimer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.healthQueue)
            // 30 秒周期 + 5 秒时间合并弹性（Timer Coalescing），显著降低后台空闲唤醒与电量消耗
            timer.schedule(
                deadline: .now() + self.healthTimerIntervalSeconds,
                repeating: self.healthTimerIntervalSeconds,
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
        guard isRunning, !isPaused(), settings.configSnapshot().isEnabled else { return }
        let now = monotonicUptimeSeconds()
        if !forceReinstall && (now - lastHealthCheckTimestamp) < minHealthCheckInterval {
            return
        }
        lastHealthCheckTimestamp = now

        guard let runLoop = currentTapRunLoop(), isRunning else { return }
        if !Self.isAccessibilityTrusted() {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused() else { return }
                self.teardownTaps(on: runLoop)
                self.reportInterruption(on: runLoop, revoked: true)
            }
            CFRunLoopWakeUp(runLoop)
            return
        }

        // 在后台 healthQueue 查询系统 Tap 列表，绝不阻塞主 UI 线程或 EventTap 回调线程
        let health = EventTapOrderInspector.evaluate(
            taps: EventTapOrderInspector.currentSystemTaps(),
            ownPID: getpid()
        )

        if health == .missingOrDisabled {
            reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: false)
            return
        }
        if health == .shadowedByOtherScrollTap, !priorityPromotionDisabled {
            priorityReinstallHistory.removeAll { now - $0 > priorityReinstallWindowSeconds }
            let withinWindowLimit = priorityReinstallHistory.count < maxPriorityReinstallsPerWindow
            let pastCooldown = priorityReinstallHistory.last.map { now - $0 >= minPriorityReinstallInterval } ?? true
            if withinWindowLimit && (forceReinstall || pastCooldown) {
                priorityReinstallHistory.append(now)
                reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: true)
                return
            }
        }
        // 即使不再争抢主监听优先级，也要检查备用监听。
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            self?.restoreScrollTaps(on: runLoop)
        }
        CFRunLoopWakeUp(runLoop)
    }

    // 必须在卸载后通知 UI，以免恢复授权时读到旧的运行状态而错过重新启动。
    private func reportInterruption(on loop: CFRunLoop, revoked: Bool = false) {
        stopHealthTimer()
        releaseIdleLoop(loop)
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPaused(), !self.isRunning else { return }
            if revoked { self.onAccessibilityRevoked?() } else { self.onServiceInterrupted?() }
        }
    }

    private func reinstallTapsAsync(on runLoop: CFRunLoop, verifyPriorityAfterward: Bool) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused(),
                  self.settings.configSnapshot().isEnabled else { return }
            // 排序调整可等下一轮巡检。不能为了抢到其他鼠标工具之前，取消正在进行的选择或手势。
            let busy = self.stateLock.withLock {
                self.appSwitchSessionActive || self.pendingClickCommit != nil
                    || self.recognizer.hasRecentGesture(at: monotonicUptimeSeconds())
            }
            if let tap = self.eventTap, CFMachPortIsValid(tap),
               !self.primaryIsHidTap || !verifyPriorityAfterward || busy {
                self.restoreScrollTaps(on: runLoop)
                return
            }
            // 先彻底卸载旧 Tap，再创建新 Tap，确保 CGEvent.tapCreate 期间无活跃 Tap 与 WindowServer 形成重入等待
            self.teardownTaps(on: runLoop)
            guard Self.isAccessibilityTrusted(), self.installTaps(on: runLoop) else {
                self.reportInterruption(on: runLoop)
                return
            }

            if verifyPriorityAfterward {
                self.healthQueue.async { [weak self] in
                    guard let self = self else { return }
                    let postHealth = EventTapOrderInspector.evaluate(
                        taps: EventTapOrderInspector.currentSystemTaps(),
                        ownPID: getpid()
                    )
                    if postHealth == .shadowedByOtherScrollTap {
                        self.priorityPromotionDisabled = true
                    }
                }
            }
        }
        CFRunLoopWakeUp(runLoop)
    }

    // 只在恢复或定期检查时重试被系统拒绝的启用，避免停用通知形成反馈循环。
    @discardableResult
    private func restoreScrollTaps(on loop: CFRunLoop) -> Bool {
        guard currentTapRunLoop() === loop, isRunning, !isPaused(), settings.configSnapshot().isEnabled else {
            return false
        }
        func enable(_ tap: CFMachPort) -> Bool {
            if CGEvent.tapIsEnabled(tap: tap) { return true }
            CGEvent.tapEnable(tap: tap, enable: true)
            return CGEvent.tapIsEnabled(tap: tap)
        }
        let primaryEnabled = eventTap.map(enable) ?? false
        let fallbackEnabled = sessionScrollTap.map(enable) ?? false
        guard primaryEnabled || fallbackEnabled else {
            teardownTaps(on: loop)
            reportInterruption(on: loop)
            return false
        }
        primaryRecoveryFailed = !primaryEnabled
        fallbackRecoveryFailed = !fallbackEnabled
        if primaryEnabled { primaryAutoRestartThrottle.reset() }
        if fallbackEnabled { fallbackAutoRestartThrottle.reset() }
        return true
    }

    private func recoverScrollTap(primary: Bool) {
        guard let tap = primary ? eventTap : sessionScrollTap,
              !isPaused(), !CGEvent.tapIsEnabled(tap: tap),
              !(primary ? primaryRecoveryFailed : fallbackRecoveryFailed),
              settings.configSnapshot().isEnabled else { return }
        let now = monotonicUptimeSeconds()
        let allowed = primary
            ? primaryAutoRestartThrottle.shouldAllowRestart(at: now)
            : fallbackAutoRestartThrottle.shouldAllowRestart(at: now)
        guard allowed else {
            if primary {
                invalidateInput()
                syncInteractionTap()
                primaryRecoveryFailed = true
            } else {
                fallbackRecoveryFailed = true
            }
            return
        }
        if primary {
            invalidateInput()
            syncInteractionTap()
        }
        CGEvent.tapEnable(tap: tap, enable: true)
        if !CGEvent.tapIsEnabled(tap: tap) {
            if primary { primaryRecoveryFailed = true } else { fallbackRecoveryFailed = true }
        }
    }

    private func handlePrimaryScrollTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverScrollTap(primary: true)
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        return handleScrollWheel(event, fallback: false)
    }

    private func handleAppSwitchInteractionEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // 主动关闭也可能收到停用通知。此时再调用 tapEnable(false) 会不断触发同一回调，
            // 还会撤销刚排队的确认。只收尾仍在进行且确实中断的会话，不回写监听状态。
            guard stateLock.withLock({ appSwitchSessionActive }), !isPaused() else {
                return Unmanaged.passUnretained(event)
            }
            if let tap = appSwitchInteractionTap, CGEvent.tapIsEnabled(tap: tap) {
                // 上一轮的停用通知到达时，新一轮已经启用。
                return Unmanaged.passUnretained(event)
            }
            invalidateInput(appsOnly: true)
            return Unmanaged.passUnretained(event)
        }

        // 放行本应用自身合成的键盘事件（Space 切换与 Command+Tab），避免自环干扰
        if event.getIntegerValueField(.eventSourceUserData) == NativeAppSwitcher.syntheticEventUserData {
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            return handleFlagsChanged(event)
        }

        if type == .keyDown || type == .keyUp {
            return handleKeyEvent(type: type, event: event)
        }

        if type == .leftMouseDown || type == .leftMouseUp {
            return handleMouseClick(type: type, event: event)
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleSessionFallbackScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverScrollTap(primary: false)
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        return handleScrollWheel(event, fallback: true)
    }

    private enum SessionEnd { case commit, cancel, click }

    private func clearSelectionLocked() {
        appSwitchSessionActive = false
        stopWatchdogLocked()
        cancelIdleAutoCommitLocked()
        recognizer.resetAppSwitchState()
    }

    /// 首步尚未成功时，普通按键和点击仍属于前台应用。阻止未发送的步进稍后抢占焦点。
    private func interruptSelectionLocked() {
        if selection.phase == .pending {
            selection.phase = .discarded
            clearSelectionLocked()
        } else {
            finishSessionLocked(.cancel)
        }
    }

    /// 在同一把锁内结束会话并排入动作，防止下一个会话的首步插到本次确认之前。
    private func finishSessionLocked(_ end: SessionEnd) {
        clearSelectionLocked()
        switch end {
        case .cancel:
            enqueueAppActionLocked(.cancel)
        case .commit:
            enqueueAppActionLocked(.commit)
        case .click:
            // 给原生切换栏留出处理点击的时间。若先收到下一次操作，先结清这次点击。
            let revision = timerRevision
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.stateLock.withLock {
                    if self.timerRevision == revision { self.flushClickLocked() }
                }
            }
            pendingClickCommit = work
            watchdogQueue.asyncAfter(deadline: .now() + .milliseconds(30), execute: work)
        }
    }

    private func flushClickLocked() {
        guard let pendingClickCommit else { return }
        pendingClickCommit.cancel()
        self.pendingClickCommit = nil
        enqueueAppActionLocked(.commit)
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        let ready = active && selection.phase == .ready
        let trigger = activeAppSwitchTriggerModifier
        let released = active && !trigger.isEmpty && !trigger.isHeld(in: event.flags)
        if released { finishSessionLocked(.commit) }
        stateLock.unlock()

        if released {
            syncInteractionTap()
        } else if ready && !trigger.isEmpty {
            rewriteTriggerModifiersToCommand(event, trigger: trigger)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleKeyEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let cancelKeyCode = settings.configSnapshot().appSwitchCancelKeyCode.map { Int64($0) }
        let code = event.getIntegerValueField(.keyboardEventKeycode)

        stateLock.lock()
        let active = appSwitchSessionActive
        let trigger = activeAppSwitchTriggerModifier
        // 即使读取到旧版的冲突偏好，直接滚动时两种回车仍只负责确认。
        let confirm = trigger.isEmpty && (code == 36 || code == 76)
        if active && type == .keyDown && (confirm || code == cancelKeyCode) {
            finishSessionLocked(confirm ? .commit : .cancel)
            stateLock.unlock()
            syncInteractionTap()
            return nil
        }
        // 保留原生切换栏导航、退出和隐藏。普通打字不能被转换为 ⌘W、⌘S 等应用命令。
        let nativeKey: Bool
        switch code {
        case 4, 12, 36, 48, 49, 50, 53, 76, 123...126: nativeKey = true
        default: nativeKey = false
        }
        let transfer = active && selection.phase == .ready && nativeKey
        let stopForTyping = active && !transfer && type == .keyDown
        if stopForTyping { interruptSelectionLocked() }
        stateLock.unlock()

        if stopForTyping { syncInteractionTap() }
        if transfer { rewriteTriggerModifiersToCommand(event, trigger: trigger) }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        let trigger = activeAppSwitchTriggerModifier
        let ready = active && selection.phase == .ready
        if active && !ready { interruptSelectionLocked() }
        else if ready && type == .leftMouseUp { finishSessionLocked(.click) }
        stateLock.unlock()

        if ready { rewriteTriggerModifiersToCommand(event, trigger: trigger) }
        if active && (!ready || type == .leftMouseUp) { syncInteractionTap() }
        return Unmanaged.passUnretained(event)
    }

    private func handleScrollWheel(_ event: CGEvent, fallback: Bool) -> Unmanaged<CGEvent>? {
        let now = monotonicUptimeSeconds()
        let location = event.location
        let header = ScrollFrame.Header(event)
        let key = ScrollDeliveryHistory.Key(event, header: header)

        // 包括窗口外的提前透传帧；重复帧不再更新手势、冷却和停滚计时。
        stateLock.lock()
        if fallback {
            if hidHistory.takeCopy(key, at: now) {
                stateLock.unlock()
                return Unmanaged.passUnretained(event)
            }
        } else if primaryIsHidTap {
            hidHistory.record(key, at: now)
        }
        let revision = actionRevision
        let desktopRevision = spaceRevision
        let inMenuBar = MenuBarHitTester.isPointInMenuBar(location, regions: menuBarRegions)
        let sessionActive = appSwitchSessionActive
        let trackingMenuBar = recognizer.hasActiveMenuBarTracking
        let trackingOutside = !inMenuBar && !sessionActive && header.phase == .changed
            && recognizer.noteOutsideScroll(at: now, source: ScrollSource(
                pid: event.getIntegerValueField(.eventSourceUnixProcessID), phased: true
            ))
        stateLock.unlock()

        if !inMenuBar && !sessionActive && !trackingMenuBar
            && (!header.continuous || !header.momentum.isEmpty || trackingOutside) {
            return Unmanaged.passUnretained(event)
        }

        let config = settings.configSnapshot()
        guard config.isEnabled else { return Unmanaged.passUnretained(event) }
        let frame = ScrollFrame(event, header: header)
        let activeMods = ModifierKeyMask.from(cgEventFlags: event.flags)

        let decision: ScrollDecision
        var activatedAppSwitchSession = false
        stateLock.lock()
        guard actionRevision == revision, spaceRevision == desktopRevision, !isPaused() else {
            stateLock.unlock()
            return Unmanaged.passUnretained(event)
        }
        let triggerMod = appSwitchSessionActive ? activeAppSwitchTriggerModifier : config.appSwitchModifier
        let triggerHeld: Bool
        if !config.optionScrollSwitchesApps {
            triggerHeld = false
        } else if appSwitchSessionActive {
            triggerHeld = activeMods.isSuperset(of: triggerMod)
        } else {
            triggerHeld = activeMods == triggerMod
        }

        let spaceTriggerMatched = activeMods == config.spaceSwitchModifier

        let bypassHeld = !appSwitchSessionActive
            && !config.scrollBypassModifier.isEmpty
            && activeMods.isSuperset(of: config.scrollBypassModifier)

        let sample = frame.sample(
            at: now, spaceTriggerMatched: spaceTriggerMatched, optionKeyHeld: triggerHeld,
            bypassKeyHeld: bypassHeld, isInMenuBar: inMenuBar, isAppSwitchSessionActive: appSwitchSessionActive
        )
        decision = recognizer.process(sample, config: config)
        if case let .stepAppSwitcher(direction, _) = decision {
            if !appSwitchSessionActive {
                flushClickLocked()
                selection = AppSelection()
                appSwitchSessionActive = true
                activeAppSwitchTriggerModifier = config.appSwitchModifier
                activatedAppSwitchSession = true
                if !config.appSwitchModifier.isEmpty {
                    startWatchdogLocked()
                }
            }
            enqueueAppActionLocked(.step(direction))
        }
        // 停滚计时从最后一次主动移动起算。未达步进阈值的缓慢滑动仍算活动，静止和惯性不续期。
        if appSwitchSessionActive && activeAppSwitchTriggerModifier.isEmpty {
            let moving = header.momentum.isEmpty && (header.phase.isEmpty || header.phase == .began || header.phase == .changed)
                && frame.delta != .zero
            if activatedAppSwitchSession || (moving && recognizer.belongsToAppSelection(sample)) {
                scheduleIdleAutoCommitLocked()
            }
        }
        stateLock.unlock()

        if activatedAppSwitchSession { syncInteractionTap() }

        switch decision {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .consumeOnly:
            return nil
        case let .switchSpace(direction, consume):
            queueSpaceSwitch(direction, at: location, revision: desktopRevision)
            return consume ? nil : Unmanaged.passUnretained(event)
        case let .stepAppSwitcher(_, consume):
            return consume ? nil : Unmanaged.passUnretained(event)
        }
    }

    private func rewriteTriggerModifiersToCommand(_ event: CGEvent, trigger: ModifierKeyMask) {
        var flags = event.flags
        let nonCommandTriggers = trigger.subtracting(.command)
        flags.subtract(nonCommandTriggers.cgEventFlags)
        flags.insert(.maskCommand)
        event.flags = flags
    }

    private func startWatchdogLocked() {
        stopWatchdogLocked()
        timerRevision &+= 1
        let revision = timerRevision
        let trigger = activeAppSwitchTriggerModifier
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100), leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in
            if !trigger.isPhysicallyHeld() { self?.commitIfCurrent(revision) }
        }
        appSwitchWatchdog = timer
        timer.resume()
    }

    private func stopWatchdogLocked() {
        appSwitchWatchdog?.cancel()
        appSwitchWatchdog = nil
    }

    private func scheduleIdleAutoCommitLocked() {
        idleCommitDeadline = .now() + modifierlessAppSwitchAutoCommitSeconds
        // 高频触控板帧只更新截止时间，整段滑动同时只保留一个待执行回调。
        guard appSwitchIdleCommitWorkItem == nil else { return }
        timerRevision &+= 1
        let revision = timerRevision
        let work = DispatchWorkItem { [weak self] in self?.commitIfCurrent(revision) }
        appSwitchIdleCommitWorkItem = work
        watchdogQueue.asyncAfter(deadline: idleCommitDeadline, execute: work)
    }

    private func cancelIdleAutoCommitLocked() {
        timerRevision &+= 1
        appSwitchIdleCommitWorkItem?.cancel()
        appSwitchIdleCommitWorkItem = nil
    }

    private func commitIfCurrent(_ revision: UInt64) {
        stateLock.lock()
        guard appSwitchSessionActive && timerRevision == revision && !isPaused() else {
            stateLock.unlock()
            return
        }
        if let work = appSwitchIdleCommitWorkItem, DispatchTime.now() < idleCommitDeadline {
            watchdogQueue.asyncAfter(deadline: idleCommitDeadline, execute: work)
            stateLock.unlock()
            return
        }
        finishSessionLocked(.commit)
        stateLock.unlock()
        syncInteractionTap()
    }
}
