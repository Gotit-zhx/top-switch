import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// 全局滚轮/手势 CGEventTap 监听服务
public final class EventTapService {
    private let settings: TopSwitchSettings
    private let spaceSwitcher: SpaceSwitching
    private let stateLock = NSLock()
    private let recognizer = ScrollGestureRecognizer()
    private var menuBarRegions: [ScreenMenuBarRegion] = []

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let switchQueue = DispatchQueue(label: "com.topswitch.switcher", qos: .userInteractive)

    public var onSpaceSwitched: ((SpaceDirection) -> Void)?

    public var isRunning: Bool {
        eventTap != nil
    }

    public init(
        settings: TopSwitchSettings,
        spaceSwitcher: SpaceSwitching = SystemSpaceSwitcher()
    ) {
        self.settings = settings
        self.spaceSwitcher = spaceSwitcher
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

        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo = userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let service = Unmanaged<EventTapService>.fromOpaque(userInfo).takeUnretainedValue()
            return service.handleTapEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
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
        recognizer.reset()
        stateLock.unlock()
    }

    /// 手动触发一次桌面切换（用于快捷菜单与设置页测试按钮）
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

        guard type == .scrollWheel else {
            return Unmanaged.passUnretained(event)
        }

        let config = settings.configSnapshot()
        guard config.isEnabled else {
            return Unmanaged.passUnretained(event)
        }

        let location = event.location
        let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        let fixedPtDeltaX = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        let fixedPtDeltaY = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let fallbackPhase = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventScrollPhase))
        let fallbackMomentum = UInt64(bitPattern: event.getIntegerValueField(.scrollWheelEventMomentumPhase))

        let nsEvent = NSEvent(cgEvent: event)
        let scrollingDeltaX = nsEvent.map { Double($0.scrollingDeltaX) }
            ?? event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let scrollingDeltaY = nsEvent.map { Double($0.scrollingDeltaY) }
            ?? event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let isInverted = nsEvent?.isDirectionInvertedFromDevice ?? false
        let phaseRaw = nsEvent.map { UInt64($0.phase.rawValue) } ?? fallbackPhase
        let momentumPhaseRaw = nsEvent.map { UInt64($0.momentumPhase.rawValue) } ?? fallbackMomentum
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
            optionKeyHeld: optionHeld,
            isInMenuBar: inMenuBar
        )
        decision = recognizer.process(sample, config: config)
        stateLock.unlock()

        switch decision {
        case .passThrough:
            return Unmanaged.passUnretained(event)
        case .consumeOnly:
            return nil
        case let .switchSpace(direction, consume):
            switchQueue.async { [spaceSwitcher] in
                spaceSwitcher.switchSpace(direction)
            }
            DispatchQueue.main.async { [weak self] in
                self?.onSpaceSwitched?(direction)
            }
            return consume ? nil : Unmanaged.passUnretained(event)
        }
    }
}
