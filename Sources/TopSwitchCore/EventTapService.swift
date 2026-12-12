import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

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
    /// CoreGraphics 未公开枚举字段：触控板/滚轮自然滚动方向反转标志（等价于 NSEvent.isDirectionInvertedFromDevice）
    private static let scrollDirectionInvertedField = CGEventField(rawValue: 137)

    private let settings: TopSwitchSettings
    private let spaceSwitcher: SpaceSwitching
    private let appSwitcher: AppSwitching
    private let stateLock = NSLock()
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
    private var selectionID: UInt64 = 0
    private var failedSelectionID: UInt64?
    private var spaceRevision: UInt64 = 0
    private var timerRevision: UInt64 = 0
    private var pendingClickCommit: DispatchWorkItem?
    /// 无修饰键直接滚动切应用时，停止滚动后自动确认切换的延迟时间
    private let modifierlessAppSwitchAutoCommitSeconds: TimeInterval = 0.85

    // 主 HID Tap 与 Session 滚轮兜底 Tap 的事件去重环形缓冲（不篡改任何第三方事件的 userData）
    private var recentHidScrollTimestamps: [CGEventTimestamp] = Array(repeating: 0, count: 64)
    private var recentHidTimestampWriteIndex: Int = 0

    // 独立高优先级 EventTap 专用线程及其 CFRunLoop（与主 UI 线程彻底隔离，避免 UI/TCC 阻塞全系统键鼠输入）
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

        tapLifecycleLock.withLock { isStopped = false }
        if isRunning {
            ensureHealthyAndPrioritized()
            return true
        }

        guard let runLoop = ensureTapRunLoop() else {
            return false
        }

        let semaphore = DispatchSemaphore(value: 0)
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            defer { semaphore.signal() }
            guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused(), !self.isRunning else { return }
            if self.installTaps(on: runLoop), !self.isPaused() {
                self.startHealthTimer()
            }
        }
        CFRunLoopWakeUp(runLoop)
        // 只有收到明确的失败结果才释放线程。若系统调用稍后才完成，下一次轮询能复用它。
        guard semaphore.wait(timeout: .now() + 1.5) == .success else { return false }
        if !isRunning { stopTapRunLoopIfIdle() }
        return isRunning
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
        let runLoop = tapRunLoop
        let active = tapActive
        tapLifecycleLock.unlock()

        if paused {
            stopHealthTimer()
            if let rl = runLoop {
                CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                    guard let self = self else { return }
                    if let tap = self.eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
                    if let tap = self.sessionScrollTap { CGEvent.tapEnable(tap: tap, enable: false) }
                    if let tap = self.appSwitchInteractionTap { CGEvent.tapEnable(tap: tap, enable: false) }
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
                    if let tap = self.eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
                    if let tap = self.sessionScrollTap { CGEvent.tapEnable(tap: tap, enable: true) }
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
        stopHealthTimer()

        let existingRunLoop: CFRunLoop?
        tapLifecycleLock.lock()
        existingRunLoop = tapRunLoop
        isStopped = true
        tapRunLoop = nil
        tapThread = nil
        tapActive = false
        tapLifecycleLock.unlock()

        invalidateInput()
        if let runLoop = existingRunLoop {
            let semaphore = DispatchSemaphore(value: 0)
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                self?.teardownTaps(on: runLoop, resetInput: false)
                CFRunLoopStop(runLoop)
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
        stateLock.withLock { spaceRevision &+= 1 }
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
            recentHidScrollTimestamps = Array(repeating: 0, count: 64)
            recentHidTimestampWriteIndex = 0
            recognizer.interrupt()
        }
        // 与 step/commit 在同一队列串行收尾。已经开始的 step 也会先完成再释放按键。
        appSwitchQueue.async { [appSwitcher] in appSwitcher.resetIfNeeded() }
    }

    private enum AppAction { case step(AppSwitchDirection), commit, cancel }

    private func enqueueAppActionLocked(_ action: AppAction) {
        let revision = actionRevision
        let id = selectionID
        appSwitchQueue.async { [weak self, appSwitcher] in
            guard let self, self.stateLock.withLock({
                self.actionRevision == revision && self.failedSelectionID != id
            }) else { return }

            switch action {
            case .commit: appSwitcher.commit()
            case .cancel: appSwitcher.cancel()
            case .step(let direction):
                guard !appSwitcher.requestStep(direction) else { return }
                // 系统无法构造完整按键序列时，撤销本次选择，不能把后续键盘输入改写成 Command 组合。
                // 同一串行队列中的失败会话剩余动作作废，较新的独立会话不受影响。
                self.stateLock.withLock {
                    self.failedSelectionID = id
                    guard self.selectionID == id, self.actionRevision == revision else { return }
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

    private func ensureTapRunLoop() -> CFRunLoop? {
        tapLifecycleLock.lock()
        if let existing = tapRunLoop {
            tapLifecycleLock.unlock()
            return existing
        }
        tapLifecycleLock.unlock()

        let readySemaphore = DispatchSemaphore(value: 0)
        var createdRunLoop: CFRunLoop?

        let thread = Thread {
            let currentRL = CFRunLoopGetCurrent()
            // 添加远期保活定时器，防止在 teardown -> install 切换瞬间 RunLoop 提前退出
            let keepAliveTimer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 60 * 60 * 24 * 365 * 10,
                60 * 60 * 24 * 365,
                0,
                0
            ) { _ in }
            if let timer = keepAliveTimer {
                CFRunLoopAddTimer(currentRL, timer, .commonModes)
            }

            createdRunLoop = currentRL
            readySemaphore.signal()
            CFRunLoopRun()

            if let timer = keepAliveTimer {
                CFRunLoopTimerInvalidate(timer)
            }
        }
        thread.name = "com.topswitch.event-tap"
        thread.qualityOfService = .userInteractive
        thread.start()

        guard readySemaphore.wait(timeout: .now() + 1.5) == .success, let rl = createdRunLoop else {
            return nil
        }

        tapLifecycleLock.lock()
        tapThread = thread
        tapRunLoop = rl
        tapLifecycleLock.unlock()
        return rl
    }

    private func currentTapRunLoop() -> CFRunLoop? {
        tapLifecycleLock.lock()
        defer { tapLifecycleLock.unlock() }
        return tapRunLoop
    }

    private func stopTapRunLoopIfIdle() {
        tapLifecycleLock.lock()
        guard !tapActive, let rl = tapRunLoop else {
            tapLifecycleLock.unlock()
            return
        }
        tapRunLoop = nil
        tapThread = nil
        tapLifecycleLock.unlock()

        CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) {
            CFRunLoopStop(rl)
        }
        CFRunLoopWakeUp(rl)
    }

    private func setTapActive(_ active: Bool) {
        tapLifecycleLock.lock()
        tapActive = active
        tapLifecycleLock.unlock()
    }

    private func installTaps(on runLoop: CFRunLoop) -> Bool {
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

        var isHid = true
        let createdTap: CFMachPort?
        if let hidTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: scrollOnlyMask,
            callback: primaryCallback,
            userInfo: refcon
        ) {
            createdTap = hidTap
        } else {
            isHid = false
            createdTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: scrollOnlyMask,
                callback: primaryCallback,
                userInfo: refcon
            )
        }

        guard let tap = createdTap else {
            setTapActive(false)
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            setTapActive(false)
            return false
        }

        self.eventTap = tap
        self.runLoopSource = source
        self.primaryIsHidTap = isHid

        let shouldEnableNow = settings.configSnapshot().isEnabled && !isPaused()
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: shouldEnableNow)

        // 当主 Tap 挂载在 .cghidEventTap 时，额外挂载仅监听滚轮的 .cgSessionEventTap 作为兜底：
        // 若第三方鼠标工具（如 LinearMouse / Mos）在特定应用（如 Edge）抢先吞掉原始 HID 滚轮并直接向
        // .cgSessionEventTap 投递合成平滑滚动事件，兜底 Tap 可无缝接管且自动去重。
        if isHid {
            let sessionCallback: CGEventTapCallBack = { _, type, event, userInfo in
                guard let userInfo = userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handleSessionFallbackScrollEvent(type: type, event: event)
            }
            if let fallbackTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: scrollOnlyMask,
                callback: sessionCallback,
                userInfo: refcon
            ),
            let fallbackSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, fallbackTap, 0) {
                self.sessionScrollTap = fallbackTap
                self.sessionScrollRunLoopSource = fallbackSource
                CFRunLoopAddSource(runLoop, fallbackSource, .commonModes)
                CGEvent.tapEnable(tap: fallbackTap, enable: shouldEnableNow)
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
        let interactionLocation: CGEventTapLocation = isHid ? .cghidEventTap : .cgSessionEventTap
        if let interactionTap = CGEvent.tapCreate(
            tap: interactionLocation,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: interactionMask,
            callback: interactionCallback,
            userInfo: refcon
        ),
        let interactionSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, interactionTap, 0) {
            self.appSwitchInteractionTap = interactionTap
            self.appSwitchInteractionRunLoopSource = interactionSource
            CFRunLoopAddSource(runLoop, interactionSource, .commonModes)
            CGEvent.tapEnable(tap: interactionTap, enable: false)
        } else {
            // 无法接收取消、确认或松键时，不能让用户进入无法正常退出的应用切换栏。
            teardownTaps(on: runLoop)
            return false
        }

        return tapLifecycleLock.withLock {
            guard tapRunLoop === runLoop, !isStopped else { return false }
            tapActive = true
            return true
        }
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
        setTapActive(false)
    }

    private func syncInteractionTap() {
        guard let runLoop = currentTapRunLoop() else { return }
        // 非 Tap 线程发起的更新可能晚于下一次起手，执行时以最新会话为准。
        let update = { [weak self] in
            guard let self, let tap = self.appSwitchInteractionTap else { return }
            let active = self.stateLock.withLock { self.appSwitchSessionActive }
            CGEvent.tapEnable(tap: tap, enable: active && !self.isPaused())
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
            guard let self = self else { return }
            self.healthTimer?.cancel()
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
            self?.healthTimer?.cancel()
            self?.healthTimer = nil
        }
    }

    private func performHealthCheckOnHealthQueue(forceReinstall: Bool) {
        let now = monotonicUptimeSeconds()
        if !forceReinstall && (now - lastHealthCheckTimestamp) < minHealthCheckInterval {
            return
        }
        lastHealthCheckTimestamp = now

        guard settings.configSnapshot().isEnabled && !isPaused() else { return }

        // 若辅助功能权限在运行中被吊销（例如被外部 tccutil 重置），立即卸载所有已挂载的 EventTap，
        // 绝不在 WindowServer 中残留无权限的全局键鼠钩子，同时通知上层更新状态并恢复轮询。
        if !Self.isAccessibilityTrusted() {
            if isRunning {
                healthTimer?.cancel()
                healthTimer = nil
                if let runLoop = currentTapRunLoop() {
                    CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                        self?.teardownTaps(on: runLoop)
                    }
                    CFRunLoopWakeUp(runLoop)
                } else {
                    self.invalidateInput()
                    setTapActive(false)
                }
                DispatchQueue.main.async { [weak self] in
                    self?.onAccessibilityRevoked?()
                }
            }
            return
        }

        guard let runLoop = currentTapRunLoop(), isRunning else {
            return
        }

        // 在后台 healthQueue 查询系统 Tap 列表，绝不阻塞主 UI 线程或 EventTap 回调线程
        let health = EventTapOrderInspector.evaluate(
            taps: EventTapOrderInspector.currentSystemTaps(),
            ownPID: getpid()
        )

        switch health {
        case .healthy:
            // 确保双 Tap 处于启用态（若曾被系统临时禁用则静默恢复）
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused(),
                      self.settings.configSnapshot().isEnabled else { return }
                if let tap = self.eventTap, !CGEvent.tapIsEnabled(tap: tap) {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                if let fallbackTap = self.sessionScrollTap, !CGEvent.tapIsEnabled(tap: fallbackTap) {
                    CGEvent.tapEnable(tap: fallbackTap, enable: true)
                }
            }
            CFRunLoopWakeUp(runLoop)

        case .missingOrDisabled:
            reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: false)

        case .shadowedByOtherScrollTap:
            guard !priorityPromotionDisabled else { return }
            priorityReinstallHistory.removeAll { now - $0 > priorityReinstallWindowSeconds }

            let withinWindowLimit = priorityReinstallHistory.count < maxPriorityReinstallsPerWindow
            let pastCooldown = priorityReinstallHistory.last.map { now - $0 >= minPriorityReinstallInterval } ?? true
            if withinWindowLimit && (forceReinstall || pastCooldown) {
                priorityReinstallHistory.append(now)
                reinstallTapsAsync(on: runLoop, verifyPriorityAfterward: true)
            }
        }
    }

    private func reinstallTapsAsync(on runLoop: CFRunLoop, verifyPriorityAfterward: Bool) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self, self.currentTapRunLoop() === runLoop, !self.isPaused(),
                  self.settings.configSnapshot().isEnabled else { return }
            // 降级至 Session 的主监听不会出现在 HID 排序中，无需每次巡检都中断手势。
            if !self.primaryIsHidTap, let tap = self.eventTap, CGEvent.tapIsEnabled(tap: tap) { return }
            // 先彻底卸载旧 Tap，再创建新 Tap，确保 CGEvent.tapCreate 期间无活跃 Tap 与 WindowServer 形成重入等待
            self.teardownTaps(on: runLoop)
            guard Self.isAccessibilityTrusted(), self.installTaps(on: runLoop) else {
                self.stopHealthTimer()
                DispatchQueue.main.async { [weak self] in self?.onServiceInterrupted?() }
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

    private func handlePrimaryScrollTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if !isPaused() {
                invalidateInput()
                syncInteractionTap()
            }
            if let tap = eventTap, settings.configSnapshot().isEnabled && !isPaused() {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        return handleScrollWheel(event, hidTimestamp: primaryIsHidTap ? event.timestamp : 0)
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
            if let tap = sessionScrollTap, settings.configSnapshot().isEnabled && !isPaused() {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        // 若该事件已经过主 .cghidEventTap 处理（按非零纳秒时间戳精确去重），直接透传避免重复识别
        let ts = event.timestamp
        if ts != 0 && hasSeenHidScrollTimestamp(ts) {
            return Unmanaged.passUnretained(event)
        }

        return handleScrollWheel(event)
    }

    private func hasSeenHidScrollTimestamp(_ timestamp: CGEventTimestamp) -> Bool {
        stateLock.withLock {
            // 通常紧跟同一帧的 HID 回调。乱序到达时仍检查完整的 64 帧。
            let last = recentHidTimestampWriteIndex == 0 ? recentHidScrollTimestamps.count - 1 : recentHidTimestampWriteIndex - 1
            return recentHidScrollTimestamps[last] == timestamp || recentHidScrollTimestamps.contains(timestamp)
        }
    }

    private enum SessionEnd { case commit, cancel, click }

    private func clearSelectionLocked() {
        appSwitchSessionActive = false
        stopWatchdogLocked()
        cancelIdleAutoCommitLocked()
        recognizer.resetAppSwitchState()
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
        let trigger = activeAppSwitchTriggerModifier
        let released = active && !trigger.isEmpty && !trigger.isHeld(in: event.flags)
        if released { finishSessionLocked(.commit) }
        stateLock.unlock()

        if released {
            syncInteractionTap()
        } else if active && !trigger.isEmpty {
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
        let stopForTyping = active && !nativeKey && type == .keyDown
        if stopForTyping { finishSessionLocked(.cancel) }
        stateLock.unlock()

        if stopForTyping { syncInteractionTap() }
        if active && nativeKey { rewriteTriggerModifiersToCommand(event, trigger: trigger) }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        let trigger = activeAppSwitchTriggerModifier
        if active && type == .leftMouseUp { finishSessionLocked(.click) }
        stateLock.unlock()

        if active {
            rewriteTriggerModifiersToCommand(event, trigger: trigger)
            if type == .leftMouseUp { syncInteractionTap() }
        }
        return Unmanaged.passUnretained(event)
    }

    // CGEvent 两个字段的原始值与 NSEvent.Phase 不同，例如 CG 的 changed=2 在 AppKit 中是 stationary。
    // 只换算字段，不在高频回调中创建 NSEvent。
    private static func scrollPhase(_ raw: Int64) -> NSEvent.Phase {
        switch CGScrollPhase(rawValue: UInt32(truncatingIfNeeded: raw)) {
        case .began: return .began
        case .changed: return .changed
        case .ended: return .ended
        case .cancelled: return .cancelled
        case .mayBegin: return .mayBegin
        default: return []
        }
    }

    private static func momentumPhase(_ raw: Int64) -> NSEvent.Phase {
        switch raw {
        case Int64(CGMomentumScrollPhase.begin.rawValue): return .began
        case 2: return .changed // kCGMomentumScrollPhaseContinue
        case Int64(CGMomentumScrollPhase.end.rawValue): return .ended
        default: return []
        }
    }

    private func handleScrollWheel(_ event: CGEvent, hidTimestamp: CGEventTimestamp = 0) -> Unmanaged<CGEvent>? {
        let location = event.location

        // 在同一临界区记录主监听时间戳和读取手势状态。提前透传的帧也要去重。
        stateLock.lock()
        if hidTimestamp != 0 {
            recentHidScrollTimestamps[recentHidTimestampWriteIndex] = hidTimestamp
            recentHidTimestampWriteIndex = (recentHidTimestampWriteIndex + 1) % recentHidScrollTimestamps.count
        }
        let revision = actionRevision
        let desktopRevision = spaceRevision
        let inMenuBar = MenuBarHitTester.isPointInMenuBar(location, regions: menuBarRegions)
        let sessionActive = appSwitchSessionActive
        let trackingMenuBar = recognizer.hasActiveMenuBarTracking
        let trackingOutside = recognizer.isTrackingOutsideMenuBarGesture
        stateLock.unlock()

        let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0

        if !inMenuBar && !sessionActive && !trackingMenuBar {
            if !isContinuous {
                // 普通窗口内离散鼠标滚轮：直接透传，零多余 C API 调用
                return Unmanaged.passUnretained(event)
            }
            let momentumQuick = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventMomentumPhase))
            if momentumQuick != 0 {
                // 普通窗口内惯性滚动：直接透传
                return Unmanaged.passUnretained(event)
            }
            // 普通窗口内已透传的触控板滑动中段，无需再解析位移。
            if trackingOutside && event.getIntegerValueField(.scrollWheelEventScrollPhase) == Int64(CGScrollPhase.changed.rawValue) {
                return Unmanaged.passUnretained(event)
            }
        }

        let config = settings.configSnapshot()
        guard config.isEnabled else { return Unmanaged.passUnretained(event) }

        let pointDeltaX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let pointDeltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)

        // 纯 CoreGraphics 字段读取（零 AppKit/NSEvent 跨线程开销）：
        // 统一以 pointDelta 为第一权威方向源；仅当 pointDelta 双轴均为 0 时回退至 lineDelta 与 fixedPtDelta。
        let hasPointDelta = abs(pointDeltaX) > 0.0001 || abs(pointDeltaY) > 0.0001
        let scrollingDeltaX = hasPointDelta ? pointDeltaX : event.getDoubleValueField(.scrollWheelEventDeltaAxis2)
        let scrollingDeltaY = hasPointDelta ? pointDeltaY : event.getDoubleValueField(.scrollWheelEventDeltaAxis1)
        let fixedPtDeltaX = hasPointDelta ? 0 : event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let fixedPtDeltaY = hasPointDelta ? 0 : event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let isInverted = Self.scrollDirectionInvertedField.map { event.getIntegerValueField($0) != 0 } ?? false
        let phase = Self.scrollPhase(event.getIntegerValueField(.scrollWheelEventScrollPhase))
        let momentum = Self.momentumPhase(event.getIntegerValueField(.scrollWheelEventMomentumPhase))
        let isSyntheticEvent = event.getIntegerValueField(.eventSourceUnixProcessID) != 0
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

        let sample = ScrollSample(
            timestamp: monotonicUptimeSeconds(),
            scrollingDeltaX: scrollingDeltaX,
            scrollingDeltaY: scrollingDeltaY,
            fixedPtDeltaX: fixedPtDeltaX,
            fixedPtDeltaY: fixedPtDeltaY,
            isContinuous: isContinuous,
            isDirectionInvertedFromDevice: isInverted,
            phaseRaw: UInt64(phase.rawValue),
            momentumPhaseRaw: UInt64(momentum.rawValue),
            isSyntheticEvent: isSyntheticEvent,
            spaceTriggerMatched: spaceTriggerMatched,
            optionKeyHeld: triggerHeld,
            bypassKeyHeld: bypassHeld,
            isInMenuBar: inMenuBar,
            isAppSwitchSessionActive: appSwitchSessionActive
        )
        decision = recognizer.process(sample, config: config)
        if case let .stepAppSwitcher(direction, _) = decision {
            if !appSwitchSessionActive {
                flushClickLocked()
                selectionID &+= 1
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
            let moving = momentum.isEmpty && (phase.isEmpty || phase == .began || phase == .changed)
                && max(abs(scrollingDeltaX), abs(scrollingDeltaY), abs(fixedPtDeltaX), abs(fixedPtDeltaY)) > 0.0001
            if activatedAppSwitchSession || moving { scheduleIdleAutoCommitLocked() }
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

    /// 纯 C 单调时钟（纳秒级，零 Objective-C ProcessInfo 消息派发开销）
    @inline(__always)
    private func monotonicUptimeSeconds() -> TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000.0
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
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100))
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
        guard appSwitchSessionActive && timerRevision == revision else {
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
