import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

/// 全局单调时钟（单一数据源，消除重复的 `clock_gettime_nsec_np` 调用）
package enum MonotonicClock {
    /// 单调递增纳秒时间戳（`CLOCK_UPTIME_RAW`）
    @inline(__always)
    package static func uptimeNanoseconds() -> UInt64 {
        clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
    }

    /// 单调递增秒级时间戳（供事件监听与手势练习共用）
    @inline(__always)
    package static func uptimeSeconds() -> TimeInterval {
        TimeInterval(uptimeNanoseconds()) / 1_000_000_000.0
    }
}

/// EventTap 自动重拉起熔断器（窗口期内连续超时重启超限即冷却）
public struct TapAutoRestartThrottle: Equatable, Sendable {
    /// 统计窗口长度（秒）
    public let windowSeconds: TimeInterval
    /// 窗口期内允许的最大自动重启次数
    public let maxRestarts: Int
    private var timestamps: [TimeInterval] = []

    /// 初始化自动重启熔断器
    public init(windowSeconds: TimeInterval = 60.0, maxRestarts: Int = 3) {
        self.windowSeconds = windowSeconds
        self.maxRestarts = maxRestarts
    }

    /// 记录当前时刻并判断是否允许执行自动重启
    public mutating func shouldAllowRestart(at now: TimeInterval) -> Bool {
        let cutoff = now - windowSeconds
        timestamps.removeAll { $0 <= cutoff }
        guard timestamps.count < maxRestarts else { return false }
        timestamps.append(now)
        return true
    }

    /// 重置熔断记录
    public mutating func reset() {
        timestamps.removeAll(keepingCapacity: true)
    }
}

/// 系统事件监听链路中的单个 Tap 描述（纯值类型，便于单元测试）
public struct EventTapDescriptor: Equatable, Sendable {
    /// 安装此监听的进程 PID
    public let tappingProcess: pid_t
    /// 监听挂载层级（HID 或 Session）
    public let tapPoint: CGEventTapLocation
    /// 监听选项（默认拦截或只读监听）
    public let options: CGEventTapOptions
    /// 关注的事件位掩码
    public let eventsOfInterest: CGEventMask
    /// 当前是否处于启用态
    public let enabled: Bool

    /// 初始化系统 Tap 描述符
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
    /// 主滚轮监听健康且位于最前优先级
    case healthy
    /// 主滚轮监听缺失或被系统禁用
    case missingOrDisabled
    /// 其他滚轮工具位于 TopSwitch 之前，可能拦截或改写原始事件
    case shadowedByOtherScrollTap
}

/// 检测 TopSwitch 的 `.cghidEventTap` 是否失效或被其他鼠标/平滑滚动工具抢占到前方
public enum EventTapOrderInspector {
    /// 滚轮事件掩码
    public static let scrollWheelMask: CGEventMask = 1 << CGEventMask(CGEventType.scrollWheel.rawValue)

    /// 评估指定进程在系统 Tap 列表中的健康与优先级状态
    public static func evaluate(taps: [EventTapDescriptor], ownPID: pid_t) -> EventTapHealthState {
        var hasEarlierTap = false
        for tap in taps
        where tap.tapPoint == .cghidEventTap && tap.options == .defaultTap
            && tap.enabled && (tap.eventsOfInterest & scrollWheelMask) != 0
        {
            if tap.tappingProcess == ownPID {
                return hasEarlierTap ? .shadowedByOtherScrollTap : .healthy
            }
            hasEarlierTap = true
        }
        return .missingOrDisabled
    }

    /// 读取当前 macOS 系统中已注册的全部事件监听列表
    public static func currentSystemTaps() -> [EventTapDescriptor] {
        var count: UInt32 = 0
        let countStatus = CGGetEventTapList(0, nil, &count)
        guard countStatus == .success else {
            TopSwitchLog.tap.error("CGGetEventTapList count query failed: \(countStatus.rawValue, privacy: .public)")
            return []
        }
        guard count > 0 else { return [] }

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
        let listStatus = CGGetEventTapList(count, &rawList, &actualCount)
        guard listStatus == .success else {
            TopSwitchLog.tap.error("CGGetEventTapList fetch failed: \(listStatus.rawValue, privacy: .public)")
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

/// EventTap 服务控制抽象协议（供 App 层依赖注入与单元测试隔离）
public protocol EventTapControlling: AnyObject, Sendable {
    /// 监听当前是否处于运行状态
    var isRunning: Bool { get }
    /// 运行中检测到辅助功能权限被吊销并在卸载后回调（主线程）
    var onAccessibilityRevoked: (@Sendable () -> Void)? { get set }
    /// 运行中检测到监听无法恢复并在卸载后回调（主线程）
    var onServiceInterrupted: (@Sendable () -> Void)? { get set }
    /// 启动全局监听
    @discardableResult
    func start() -> Bool
    /// 暂停或恢复监听
    func setPaused(_ paused: Bool)
    /// 停止监听并回收专用线程与端口
    func stop()
    /// 更新多显示器菜单栏区域快照
    func updateMenuBarRegions(_ regions: [ScreenMenuBarRegion])
    /// 异步检查监听健康与优先级
    func ensureHealthyAndPrioritized(forceReinstall: Bool)
    /// 取消进行中的应用切换会话（保留桌面切换状态）
    func cancelAppSwitching()
    /// 取消进行中的桌面切换手势（保留应用切换状态）
    func cancelSpaceSwitching()
}

public extension EventTapControlling {
    /// 按默认非强制模式检查监听健康与优先级
    func ensureHealthyAndPrioritized() {
        ensureHealthyAndPrioritized(forceReinstall: false)
    }
}

/// EventTap 操作系统边界端口协议（用于隔离 CGEventTap / AX / HID 物理按键检查）
package protocol EventTapSystemPort: Sendable {
    func isAccessibilityTrusted() -> Bool
    func isModifierPhysicallyHeld(_ mask: ModifierKeyMask) -> Bool
    func currentSystemTaps() -> [EventTapDescriptor]
    func ownProcessID() -> pid_t
    func createTap(
        location: CGEventTapLocation,
        place: CGEventTapPlacement,
        options: CGEventTapOptions,
        eventsOfInterest: CGEventMask,
        callback: CGEventTapCallBack,
        userInfo: UnsafeMutableRawPointer?
    ) -> CFMachPort?
    func setTapEnabled(_ tap: CFMachPort, enabled: Bool)
    func isTapEnabled(_ tap: CFMachPort) -> Bool
    func onTapThreadEnter()
    func onBeforeRunLoopRun()
    func onTapThreadExit()
}

extension EventTapSystemPort {
    package func onTapThreadEnter() {}
    package func onBeforeRunLoopRun() {}
    package func onTapThreadExit() {}
}

/// 默认生产环境 EventTap 系统端口实现
package struct LiveEventTapSystemPort: EventTapSystemPort {
    package init() {}

    package func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    package func isModifierPhysicallyHeld(_ mask: ModifierKeyMask) -> Bool {
        mask.isPhysicallyHeld()
    }

    package func currentSystemTaps() -> [EventTapDescriptor] {
        EventTapOrderInspector.currentSystemTaps()
    }

    package func ownProcessID() -> pid_t {
        getpid()
    }

    package func createTap(
        location: CGEventTapLocation,
        place: CGEventTapPlacement,
        options: CGEventTapOptions,
        eventsOfInterest: CGEventMask,
        callback: CGEventTapCallBack,
        userInfo: UnsafeMutableRawPointer?
    ) -> CFMachPort? {
        CGEvent.tapCreate(
            tap: location,
            place: place,
            options: options,
            eventsOfInterest: eventsOfInterest,
            callback: callback,
            userInfo: userInfo
        )
    }

    package func setTapEnabled(_ tap: CFMachPort, enabled: Bool) {
        CGEvent.tapEnable(tap: tap, enable: enabled)
    }

    package func isTapEnabled(_ tap: CFMachPort) -> Bool {
        CGEvent.tapIsEnabled(tap: tap)
    }
}
