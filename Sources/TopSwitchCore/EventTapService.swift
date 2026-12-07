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

/// 全局滚轮/手势及修饰键 CGEventTap 监听服务（支持 HID 头插 + Session 兜底双链路及优先级自愈）
public final class EventTapService {
    private enum HardwareOptionKey {
        static let leftOption: CGKeyCode = 0x3A
        static let rightOption: CGKeyCode = 0x3D
    }

    private let settings: TopSwitchSettings
    private let spaceSwitcher: SpaceSwitching
    private let appSwitcher: AppSwitching
    private let stateLock = NSLock()
    private let recognizer = ScrollGestureRecognizer()
    private var menuBarRegions: [ScreenMenuBarRegion] = []
    private var appSwitchSessionActive: Bool = false
    private var appSwitchWatchdog: DispatchSourceTimer?

    // 主 HID Tap 与 Session 滚轮兜底 Tap 的事件去重环形缓冲（不篡改任何第三方事件的 userData）
    private var recentHidScrollTimestamps: [CGEventTimestamp] = Array(repeating: 0, count: 64)
    private var recentHidTimestampWriteIndex: Int = 0

    // 主 Tap（优先 .cghidEventTap，失败回退 .cgSessionEventTap）与辅助 Session 滚轮兜底 Tap
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var primaryIsHidTap: Bool = false
    private var sessionScrollTap: CFMachPort?
    private var sessionScrollRunLoopSource: CFRunLoopSource?

    // Tap 健康与优先级自愈状态（带严格防震荡节流，避免与其它鼠标工具互相抢头死循环）
    private var healthTimer: Timer?
    private var priorityReinstallHistory: [TimeInterval] = []
    private var priorityPromotionDisabled: Bool = false
    private let minPriorityReinstallInterval: TimeInterval = 8.0
    private let priorityReinstallWindowSeconds: TimeInterval = 60.0
    private let maxPriorityReinstallsPerWindow: Int = 3

    private let switchQueue = DispatchQueue(label: "com.topswitch.switcher", qos: .userInteractive)
    private let appSwitchQueue = DispatchQueue(label: "com.topswitch.app-switcher", qos: .userInteractive)
    private let watchdogQueue = DispatchQueue(label: "com.topswitch.option-watchdog", qos: .utility)

    public var onSpaceSwitched: ((SpaceDirection) -> Void)?

    public var isRunning: Bool {
        eventTap != nil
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

    /// 启动全局 CGEventTap（主 HID Tap + Session 滚轮兜底 Tap），返回是否成功激活
    @discardableResult
    public func start() -> Bool {
        if eventTap != nil {
            ensureHealthyAndPrioritized()
            return true
        }

        guard installTaps() else {
            return false
        }

        startHealthTimer()
        return true
    }

    /// 检查 Tap 启用状态与 `.cghidEventTap` 优先级，必要时自动恢复或重排至链路头部
    public func ensureHealthyAndPrioritized(forceReinstall: Bool = false) {
        if Thread.isMainThread {
            performHealthCheckOnMain(forceReinstall: forceReinstall)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.performHealthCheckOnMain(forceReinstall: forceReinstall)
            }
        }
    }

    /// 停止并释放全局 CGEventTap
    public func stop() {
        stopHealthTimer()
        teardownTaps()

        stateLock.lock()
        stopWatchdogLocked()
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

    private func installTaps() -> Bool {
        let maskBits: UInt64 =
            (1 << UInt64(CGEventType.scrollWheel.rawValue))
            | (1 << UInt64(CGEventType.flagsChanged.rawValue))
            | (1 << UInt64(CGEventType.keyDown.rawValue))
            | (1 << UInt64(CGEventType.keyUp.rawValue))
            | (1 << UInt64(CGEventType.leftMouseDown.rawValue))
            | (1 << UInt64(CGEventType.leftMouseUp.rawValue))
        let mask = CGEventMask(maskBits)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let primaryCallback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo = userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
            return service.handlePrimaryTapEvent(type: type, event: event)
        }

        var isHid = true
        let createdTap: CFMachPort?
        if let hidTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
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
                eventsOfInterest: mask,
                callback: primaryCallback,
                userInfo: refcon
            )
        }

        guard let tap = createdTap else {
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }

        self.eventTap = tap
        self.runLoopSource = source
        self.primaryIsHidTap = isHid

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        // 当主 Tap 挂载在 .cghidEventTap 时，额外挂载仅监听滚轮的 .cgSessionEventTap 作为兜底：
        // 若第三方鼠标工具（如 LinearMouse / Mos）在特定应用（如 Edge）抢先吞掉原始 HID 滚轮并直接向
        // .cgSessionEventTap 投递合成平滑滚动事件，兜底 Tap 可无缝接管且自动去重。
        if isHid {
            let scrollOnlyMask = CGEventMask(1 << UInt64(CGEventType.scrollWheel.rawValue))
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
                CFRunLoopAddSource(CFRunLoopGetMain(), fallbackSource, .commonModes)
                CGEvent.tapEnable(tap: fallbackTap, enable: true)
            }
        }

        return true
    }

    private func teardownTaps() {
        if let tap = sessionScrollTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = sessionScrollRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        sessionScrollTap = nil
        sessionScrollRunLoopSource = nil

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        primaryIsHidTap = false
    }

    private func reinstallTaps() {
        teardownTaps()
        _ = installTaps()
    }

    private func startHealthTimer() {
        stopHealthTimer()
        let timer = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.performHealthCheckOnMain(forceReinstall: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        healthTimer = timer
    }

    private func stopHealthTimer() {
        healthTimer?.invalidate()
        healthTimer = nil
    }

    private func performHealthCheckOnMain(forceReinstall: Bool) {
        guard settings.configSnapshot().isEnabled else { return }
        guard Self.isAccessibilityTrusted() else { return }

        guard let tap = eventTap else {
            _ = installTaps()
            return
        }

        if !CGEvent.tapIsEnabled(tap: tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        if let fallbackTap = sessionScrollTap, !CGEvent.tapIsEnabled(tap: fallbackTap) {
            CGEvent.tapEnable(tap: fallbackTap, enable: true)
        }

        guard primaryIsHidTap else {
            if forceReinstall {
                reinstallTaps()
            }
            return
        }

        let health = EventTapOrderInspector.evaluate(
            taps: EventTapOrderInspector.currentSystemTaps(),
            ownPID: getpid()
        )

        switch health {
        case .healthy:
            return
        case .missingOrDisabled:
            reinstallTaps()
        case .shadowedByOtherScrollTap:
            guard !priorityPromotionDisabled else { return }
            let now = ProcessInfo.processInfo.systemUptime
            priorityReinstallHistory.removeAll { now - $0 > priorityReinstallWindowSeconds }

            let withinWindowLimit = priorityReinstallHistory.count < maxPriorityReinstallsPerWindow
            let pastCooldown = priorityReinstallHistory.last.map { now - $0 >= minPriorityReinstallInterval } ?? true
            if withinWindowLimit && (forceReinstall || pastCooldown) {
                priorityReinstallHistory.append(now)
                reinstallTaps()
                // 立即校验重建后是否已真正位于链路头部；若系统列表顺序相反或前置 Tap 不可超越，则停止后续优先级重建，交由 Session 兜底与合成平滑识别接管
                let postHealth = EventTapOrderInspector.evaluate(
                    taps: EventTapOrderInspector.currentSystemTaps(),
                    ownPID: getpid()
                )
                if postHealth == .shadowedByOtherScrollTap {
                    priorityPromotionDisabled = true
                }
            }
        }
    }

    private func handlePrimaryTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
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

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        if primaryIsHidTap {
            recordHidScrollTimestamp(event.timestamp)
        }
        return handleScrollWheel(event)
    }

    private func handleSessionFallbackScrollEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = sessionScrollTap {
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
        let optionStillHeld = event.flags.contains(.maskAlternate)

        stateLock.lock()
        let active = appSwitchSessionActive
        if active && !optionStillHeld {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            recognizer.resetAppSwitchState()
        }
        stateLock.unlock()

        if active {
            if !optionStillHeld {
                appSwitchQueue.async { [appSwitcher] in
                    appSwitcher.commit()
                }
            } else {
                rewriteOptionToCommand(event)
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func handleKeyEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        if active && type == .keyDown && event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            recognizer.resetAppSwitchState()
            stateLock.unlock()

            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.cancel()
            }
            return nil
        }
        stateLock.unlock()

        if active {
            rewriteOptionToCommand(event)
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleMouseClick(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        stateLock.lock()
        let active = appSwitchSessionActive
        if active && type == .leftMouseUp {
            appSwitchSessionActive = false
            stopWatchdogLocked()
            recognizer.resetAppSwitchState()
        }
        stateLock.unlock()

        if active {
            rewriteOptionToCommand(event)
            if type == .leftMouseUp {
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
        let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        let pointDeltaX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let pointDeltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let fixedPtDeltaX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let fixedPtDeltaY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let fallbackPhase = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventScrollPhase))
        let fallbackMomentum = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventMomentumPhase))

        let nsEvent = NSEvent(cgEvent: event)
        let nsScrollX = nsEvent.map { Double($0.scrollingDeltaX) } ?? 0
        let nsScrollY = nsEvent.map { Double($0.scrollingDeltaY) } ?? 0
        // 统一以 pointDelta 为第一权威方向源（快滚、慢滚、平滑帧均读取同一字段，避免不同字段符号打架）；
        // 仅当 pointDelta 双轴均为 0 时，才依次成对回退到 NSEvent.scrollingDelta 与 fixedPtDelta。
        let hasPointDelta = abs(pointDeltaX) > 0.0001 || abs(pointDeltaY) > 0.0001
        let scrollingDeltaX = hasPointDelta ? pointDeltaX : nsScrollX
        let scrollingDeltaY = hasPointDelta ? pointDeltaY : nsScrollY
        let isInverted = nsEvent?.isDirectionInvertedFromDevice ?? false
        let phaseRaw = nsEvent.map { UInt64($0.phase.rawValue) } ?? fallbackPhase
        let momentumPhaseRaw = nsEvent.map { UInt64($0.momentumPhase.rawValue) } ?? fallbackMomentum
        let isSyntheticEvent = event.getIntegerValueField(.eventSourceUnixProcessID) != 0
        let optionHeld = event.flags.contains(.maskAlternate)

        let decision: ScrollDecision
        stateLock.lock()
        let inMenuBar = MenuBarHitTester.isPointInMenuBar(location, regions: menuBarRegions)
        let sample = ScrollSample(
            timestamp: ProcessInfo.processInfo.systemUptime,
            scrollingDeltaX: scrollingDeltaX,
            scrollingDeltaY: scrollingDeltaY,
            fixedPtDeltaX: fixedPtDeltaX,
            fixedPtDeltaY: fixedPtDeltaY,
            isContinuous: isContinuous,
            isDirectionInvertedFromDevice: isInverted,
            phaseRaw: phaseRaw,
            momentumPhaseRaw: momentumPhaseRaw,
            isSyntheticEvent: isSyntheticEvent,
            optionKeyHeld: optionHeld,
            isInMenuBar: inMenuBar,
            isAppSwitchSessionActive: appSwitchSessionActive
        )
        decision = recognizer.process(sample, config: config)
        if case .stepAppSwitcher = decision {
            if !appSwitchSessionActive {
                appSwitchSessionActive = true
                startWatchdogLocked()
            }
        }
        stateLock.unlock()

        switch decision {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .consumeOnly:
            return nil
        case let .switchSpace(direction, consume):
            switchQueue.async { [spaceSwitcher] in
                spaceSwitcher.switchSpace(direction, atPoint: location)
            }
            DispatchQueue.main.async { [weak self] in
                self?.onSpaceSwitched?(direction)
            }
            return consume ? nil : Unmanaged.passUnretained(event)
        case let .stepAppSwitcher(direction, consume):
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.step(direction)
            }
            return consume ? nil : Unmanaged.passUnretained(event)
        }
    }

    private func rewriteOptionToCommand(_ event: CGEvent) {
        var flags = event.flags
        flags.remove(.maskAlternate)
        flags.insert(.maskCommand)
        event.flags = flags
    }

    private func startWatchdogLocked() {
        stopWatchdogLocked()
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            self?.checkPhysicalOptionKeyRelease()
        }
        appSwitchWatchdog = timer
        timer.resume()
    }

    private func stopWatchdogLocked() {
        appSwitchWatchdog?.cancel()
        appSwitchWatchdog = nil
    }

    private func checkPhysicalOptionKeyRelease() {
        let physicalOptionHeld =
            CGEventSource.keyState(.hidSystemState, key: HardwareOptionKey.leftOption)
            || CGEventSource.keyState(.hidSystemState, key: HardwareOptionKey.rightOption)

        guard !physicalOptionHeld else { return }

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
            appSwitchQueue.async { [appSwitcher] in
                appSwitcher.commit()
            }
        }
    }
}
