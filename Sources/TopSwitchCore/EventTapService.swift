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
        let hidScrollTaps = taps.filter { tap in
            tap.tapPoint == .cghidEventTap
                && tap.options == .defaultTap
                && tap.enabled
                && (tap.eventsOfInterest & scrollWheelMask) != 0
        }

        guard let ownIndex = hidScrollTaps.firstIndex(where: { $0.tappingProcess == ownPID }) else {
            return .missingOrDisabled
        }

        let hasOtherScrollTapAhead = hidScrollTaps[..<ownIndex].contains { $0.tappingProcess != ownPID }
        return hasOtherScrollTapAhead ? .shadowedByOtherScrollTap : .healthy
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

        if isRunning {
            ensureHealthyAndPrioritized()
            return true
        }

        guard let runLoop = ensureTapRunLoop() else {
            return false
        }

        let semaphore = DispatchSemaphore(value: 0)
        var started = false
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            if let self = self {
                started = self.installTaps(on: runLoop)
            }
            semaphore.signal()
        }
        CFRunLoopWakeUp(runLoop)
        _ = semaphore.wait(timeout: .now() + 1.5)

        if started {
            startHealthTimer()
        } else {
            stopTapRunLoopIfIdle()
        }
        return started
    }

    /// 暂停或恢复监听：暂停时彻底禁用所有 EventTap 并停掉健康定时器，达到 0% CPU 与 0 唤醒
    public func setPaused(_ paused: Bool) {
        tapLifecycleLock.lock()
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
            stateLock.lock()
            stopWatchdogLocked()
            cancelIdleAutoCommitLocked()
            appSwitchSessionActive = false
            recognizer.reset()
            stateLock.unlock()
            appSwitcher.resetIfNeeded()
        } else {
            if active, let rl = runLoop {
                CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                    guard let self = self else { return }
                    if let tap = self.eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
                    if let tap = self.sessionScrollTap { CGEvent.tapEnable(tap: tap, enable: true) }
                    if let tap = self.appSwitchInteractionTap { CGEvent.tapEnable(tap: tap, enable: false) }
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
        tapRunLoop = nil
        tapThread = nil
        tapActive = false
        tapLifecycleLock.unlock()

        if let runLoop = existingRunLoop {
            let semaphore = DispatchSemaphore(value: 0)
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                self?.teardownTaps(on: runLoop)
                CFRunLoopStop(runLoop)
                semaphore.signal()
            }
            CFRunLoopWakeUp(runLoop)
            _ = semaphore.wait(timeout: .now() + 1.0)
        }

        stateLock.lock()
        stopWatchdogLocked()
        cancelIdleAutoCommitLocked()
        appSwitchSessionActive = false
        recentHidScrollTimestamps = Array(repeating: 0, count: 64)
        recentHidTimestampWriteIndex = 0
        recognizer.reset()
        stateLock.unlock()

        appSwitcher.resetIfNeeded()
    }

    /// 手动触发一次桌面切换
    public func triggerSwitch(_ direction: SpaceDirection) {
        switchQueue.async { [spaceSwitcher] in
            spaceSwitcher.switchSpace(direction)
        }
        DispatchQueue.main.async { [weak self] in
            self?.onSpaceSwitched?(direction)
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
        }

        setTapActive(true)
        return true
    }

    private func isPaused() -> Bool {
        tapLifecycleLock.lock()
        defer { tapLifecycleLock.unlock() }
        return isPausedState
    }

    private func teardownTaps(on runLoop: CFRunLoop) {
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

    private func setAppSwitchInteractionTapEnabled(_ enabled: Bool) {
        if let runLoop = currentTapRunLoop() {
            if CFRunLoopGetCurrent() === runLoop {
                if let tap = appSwitchInteractionTap {
                    CGEvent.tapEnable(tap: tap, enable: enabled)
                }
            } else {
                CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                    if let tap = self?.appSwitchInteractionTap {
                        CGEvent.tapEnable(tap: tap, enable: enabled)
                    }
                }
                CFRunLoopWakeUp(runLoop)
            }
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
                guard let self = self else { return }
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
            guard let self = self else { return }
            // 先彻底卸载旧 Tap，再创建新 Tap，确保 CGEvent.tapCreate 期间无活跃 Tap 与 WindowServer 形成重入等待
            self.teardownTaps(on: runLoop)
            guard Self.isAccessibilityTrusted() else { return }
            _ = self.installTaps(on: runLoop)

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
            if let tap = eventTap, settings.configSnapshot().isEnabled && !isPaused() {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        if primaryIsHidTap {
            recordHidScrollTimestamp(event.timestamp)
        }
        return handleScrollWheel(event)
    }

    private func handleAppSwitchInteractionEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            stateLock.lock()
            let active = appSwitchSessionActive
            stateLock.unlock()
            if active, let tap = appSwitchInteractionTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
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

    private func recordHidScrollTimestamp(_ timestamp: CGEventTimestamp) {
        guard timestamp != 0 else { return }
        stateLock.lock()
        recentHidScrollTimestamps[recentHidTimestampWriteIndex] = timestamp
        recentHidTimestampWriteIndex = (recentHidTimestampWriteIndex + 1) % recentHidScrollTimestamps.count
        stateLock.unlock()
    }

    private func hasSeenHidScrollTimestamp(_ timestamp: CGEventTimestamp) -> Bool {
        stateLock.lock()
        let found = recentHidScrollTimestamps.contains(timestamp)
        stateLock.unlock()
        return found
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        let triggerMod = activeAppSwitchTriggerModifier
        // 无修饰键模式下不因 flagsChanged 自动提交，由停止滚动自动确认 / 点击 / 回车 / 取消键控制
        let shouldCommitOnRelease = active && !triggerMod.isEmpty && !triggerMod.isHeld(in: event.flags)
        if shouldCommitOnRelease {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            cancelIdleAutoCommitLocked()
            recognizer.resetAppSwitchState()
        }
        stateLock.unlock()

        if active {
            if shouldCommitOnRelease {
                setAppSwitchInteractionTapEnabled(false)
                appSwitchQueue.async { [appSwitcher] in
                    appSwitcher.commit()
                }
            } else if !triggerMod.isEmpty {
                rewriteTriggerModifiersToCommand(event, trigger: triggerMod)
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleKeyEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let cancelKeyCode = settings.configSnapshot().appSwitchCancelKeyCode.map { Int64($0) }
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        stateLock.lock()
        let active = appSwitchSessionActive
        let triggerMod = activeAppSwitchTriggerModifier
        if active && type == .keyDown, let cancelKeyCode = cancelKeyCode, keyCode == cancelKeyCode {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            cancelIdleAutoCommitLocked()
            recognizer.resetAppSwitchState()
            stateLock.unlock()

            setAppSwitchInteractionTapEnabled(false)
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.cancel()
            }
            return nil
        }
        // 无修饰键切应用期间按回车（Return=36 / Enter=76）立即确认切换
        if active && triggerMod.isEmpty && type == .keyDown && (keyCode == 36 || keyCode == 76) {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            cancelIdleAutoCommitLocked()
            recognizer.resetAppSwitchState()
            stateLock.unlock()

            setAppSwitchInteractionTapEnabled(false)
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.commit()
            }
            return nil
        }
        stateLock.unlock()

        if active {
            rewriteTriggerModifiersToCommand(event, trigger: triggerMod)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        let triggerMod = activeAppSwitchTriggerModifier
        if active && type == .leftMouseUp {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            cancelIdleAutoCommitLocked()
            recognizer.resetAppSwitchState()
        }
        stateLock.unlock()

        if active {
            rewriteTriggerModifiersToCommand(event, trigger: triggerMod)
            if type == .leftMouseUp {
                setAppSwitchInteractionTapEnabled(false)
                appSwitchQueue.asyncAfter(deadline: .now() + .milliseconds(30)) { [appSwitcher] in
                    appSwitcher.commit()
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleScrollWheel(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let config = settings.configSnapshot()
        guard config.isEnabled else {
            return Unmanaged.passUnretained(event)
        }

        let location = event.location

        // 极速热路径短路：先判断坐标是否落在顶部菜单栏内，99% 的普通窗口内滚动在此直接跳过后续字段解析与状态机运算
        stateLock.lock()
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
            let phaseQuick = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventScrollPhase))
            // 120Hz 普通网页触控板滑动中段（.changed = 4 且已标记窗口外起手）：直接透传，零计算开销
            if trackingOutside && phaseQuick == 4 {
                return Unmanaged.passUnretained(event)
            }
        }

        let pointDeltaX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let pointDeltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let fixedPtDeltaX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let fixedPtDeltaY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let lineDeltaX = event.getDoubleValueField(.scrollWheelEventDeltaAxis2)
        let lineDeltaY = event.getDoubleValueField(.scrollWheelEventDeltaAxis1)

        // 纯 CoreGraphics 字段读取（零 AppKit/NSEvent 跨线程开销）：
        // 统一以 pointDelta 为第一权威方向源；仅当 pointDelta 双轴均为 0 时回退至 lineDelta 与 fixedPtDelta。
        let hasPointDelta = abs(pointDeltaX) > 0.0001 || abs(pointDeltaY) > 0.0001
        let scrollingDeltaX = hasPointDelta ? pointDeltaX : lineDeltaX
        let scrollingDeltaY = hasPointDelta ? pointDeltaY : lineDeltaY
        let isInverted = Self.scrollDirectionInvertedField.map { event.getIntegerValueField($0) != 0 } ?? false
        let phaseRaw = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventScrollPhase))
        let momentumPhaseRaw = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventMomentumPhase))
        let isSyntheticEvent = event.getIntegerValueField(.eventSourceUnixProcessID) != 0
        let activeMods = ModifierKeyMask.from(cgEventFlags: event.flags)

        let decision: ScrollDecision
        var activatedAppSwitchSession = false
        stateLock.lock()
        let triggerMod = appSwitchSessionActive ? activeAppSwitchTriggerModifier : config.appSwitchModifier
        let triggerHeld: Bool
        if !config.optionScrollSwitchesApps {
            triggerHeld = false
        } else if appSwitchSessionActive {
            triggerHeld = triggerMod.isEmpty ? true : triggerMod.isHeld(in: event.flags)
        } else {
            triggerHeld = triggerMod.isEmpty ? activeMods.isEmpty : triggerMod.matchesExactly(event.flags)
        }

        let spaceTriggerMatched = config.spaceSwitchModifier.isEmpty
            ? activeMods.isEmpty
            : config.spaceSwitchModifier.matchesExactly(event.flags)

        let bypassHeld = !appSwitchSessionActive
            && !config.scrollBypassModifier.isEmpty
            && config.scrollBypassModifier.isHeld(in: event.flags)

        let sample = ScrollSample(
            timestamp: monotonicUptimeSeconds(),
            scrollingDeltaX: scrollingDeltaX,
            scrollingDeltaY: scrollingDeltaY,
            fixedPtDeltaX: fixedPtDeltaX,
            fixedPtDeltaY: fixedPtDeltaY,
            isContinuous: isContinuous,
            isDirectionInvertedFromDevice: isInverted,
            phaseRaw: phaseRaw,
            momentumPhaseRaw: momentumPhaseRaw,
            isSyntheticEvent: isSyntheticEvent,
            spaceTriggerMatched: spaceTriggerMatched,
            optionKeyHeld: triggerHeld,
            bypassKeyHeld: bypassHeld,
            isInMenuBar: inMenuBar,
            isAppSwitchSessionActive: appSwitchSessionActive
        )
        decision = recognizer.process(sample, config: config)
        if case .stepAppSwitcher = decision {
            if !appSwitchSessionActive {
                appSwitchSessionActive = true
                activeAppSwitchTriggerModifier = config.appSwitchModifier
                activatedAppSwitchSession = true
                if !config.appSwitchModifier.isEmpty {
                    startWatchdogLocked()
                }
            }
            if activeAppSwitchTriggerModifier.isEmpty {
                scheduleIdleAutoCommitLocked()
            }
        }
        stateLock.unlock()

        if activatedAppSwitchSession {
            setAppSwitchInteractionTapEnabled(true)
        }

        switch decision {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .consumeOnly:
            return nil
        case let .switchSpace(direction, consume):
            switchQueue.async { [spaceSwitcher] in
                spaceSwitcher.switchSpace(direction, atPoint: location)
            }
            if let callback = onSpaceSwitched {
                DispatchQueue.main.async {
                    callback(direction)
                }
            }
            return consume ? nil : Unmanaged.passUnretained(event)
        case let .stepAppSwitcher(direction, consume):
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.step(direction)
            }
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
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            self?.checkPhysicalTriggerModifierRelease()
        }
        appSwitchWatchdog = timer
        timer.resume()
    }

    private func stopWatchdogLocked() {
        appSwitchWatchdog?.cancel()
        appSwitchWatchdog = nil
    }

    private func scheduleIdleAutoCommitLocked() {
        appSwitchIdleCommitWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.commitModifierlessAppSwitchIfActive()
        }
        appSwitchIdleCommitWorkItem = work
        watchdogQueue.asyncAfter(deadline: .now() + modifierlessAppSwitchAutoCommitSeconds, execute: work)
    }

    private func cancelIdleAutoCommitLocked() {
        appSwitchIdleCommitWorkItem?.cancel()
        appSwitchIdleCommitWorkItem = nil
    }

    private func commitModifierlessAppSwitchIfActive() {
        var shouldCommit = false
        stateLock.lock()
        if appSwitchSessionActive && activeAppSwitchTriggerModifier.isEmpty {
            appSwitchSessionActive = false
            appSwitchIdleCommitWorkItem = nil
            recognizer.resetAppSwitchState()
            shouldCommit = true
        }
        stateLock.unlock()

        if shouldCommit {
            setAppSwitchInteractionTapEnabled(false)
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.commit()
            }
        }
    }

    private func checkPhysicalTriggerModifierRelease() {
        stateLock.lock()
        let active = appSwitchSessionActive
        let triggerMod = activeAppSwitchTriggerModifier
        stateLock.unlock()

        guard active, !triggerMod.isEmpty else { return }
        guard !triggerMod.isPhysicallyHeld() else { return }

        var shouldCommit = false
        stateLock.lock()
        if appSwitchSessionActive {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            recognizer.resetAppSwitchState()
            shouldCommit = true
        }
        stateLock.unlock()

        if shouldCommit {
            setAppSwitchInteractionTapEnabled(false)
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.commit()
            }
        }
    }
}
