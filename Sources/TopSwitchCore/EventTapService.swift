import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// 全局滚轮/手势及修饰键 CGEventTap 监听服务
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

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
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

    /// 启动全局 CGEventTap，返回是否成功激活
    @discardableResult
    public func start() -> Bool {
        if eventTap != nil {
            return true
        }

        let maskBits: UInt64 =
            (1 << UInt64(CGEventType.scrollWheel.rawValue))
            | (1 << UInt64(CGEventType.flagsChanged.rawValue))
            | (1 << UInt64(CGEventType.keyDown.rawValue))
            | (1 << UInt64(CGEventType.keyUp.rawValue))
            | (1 << UInt64(CGEventType.leftMouseDown.rawValue))
            | (1 << UInt64(CGEventType.leftMouseUp.rawValue))
        let mask = CGEventMask(maskBits)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo = userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
            return service.handleTapEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) else {
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }

        self.eventTap = tap
        self.runLoopSource = source

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// 停止并释放全局 CGEventTap
    public func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil

        stateLock.lock()
        stopWatchdogLocked()
        appSwitchSessionActive = false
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

    private func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // 放行本应用自身合成的 Command+Tab 键盘事件，避免自环干扰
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

        return handleScrollWheel(event)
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
