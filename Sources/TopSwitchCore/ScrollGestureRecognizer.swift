import Foundation

/// 滚轮/触控板手势采样数据（纯值类型，供状态机与单元测试使用）
public struct ScrollSample: Equatable, Sendable {
    public let timestamp: TimeInterval
    public let scrollingDeltaX: Double
    public let scrollingDeltaY: Double
    public let fixedPtDeltaX: Double
    public let fixedPtDeltaY: Double
    public let isContinuous: Bool
    public let isDirectionInvertedFromDevice: Bool
    public let phaseRaw: UInt64
    public let momentumPhaseRaw: UInt64
    public let optionKeyHeld: Bool
    public let isInMenuBar: Bool

    public init(
        timestamp: TimeInterval,
        scrollingDeltaX: Double = 0,
        scrollingDeltaY: Double = 0,
        fixedPtDeltaX: Double = 0,
        fixedPtDeltaY: Double = 0,
        isContinuous: Bool,
        isDirectionInvertedFromDevice: Bool = false,
        phaseRaw: UInt64 = 0,
        momentumPhaseRaw: UInt64 = 0,
        optionKeyHeld: Bool = false,
        isInMenuBar: Bool
    ) {
        self.timestamp = timestamp
        self.scrollingDeltaX = scrollingDeltaX
        self.scrollingDeltaY = scrollingDeltaY
        self.fixedPtDeltaX = fixedPtDeltaX
        self.fixedPtDeltaY = fixedPtDeltaY
        self.isContinuous = isContinuous
        self.isDirectionInvertedFromDevice = isDirectionInvertedFromDevice
        self.phaseRaw = phaseRaw
        self.momentumPhaseRaw = momentumPhaseRaw
        self.optionKeyHeld = optionKeyHeld
        self.isInMenuBar = isInMenuBar
    }
}

/// 状态机输出决策
public enum ScrollDecision: Equatable, Sendable {
    /// 透传事件给系统
    case passThrough
    /// 吞掉事件但不切换桌面（冷却中、已切换锁定、或菜单栏内微动/惯性）
    case consumeOnly
    /// 触发切换桌面
    case switchSpace(SpaceDirection, consume: Bool)
}

/// 滚轮与触控板/妙控鼠标手势识别状态机
public final class ScrollGestureRecognizer {
    private enum PhaseMask {
        static let began: UInt64 = 1 << 0       // NSEvent.Phase.began = 1
        static let stationary: UInt64 = 1 << 1  // NSEvent.Phase.stationary = 2
        static let changed: UInt64 = 1 << 2     // NSEvent.Phase.changed = 4
        static let ended: UInt64 = 1 << 3       // NSEvent.Phase.ended = 8
        static let cancelled: UInt64 = 1 << 4   // NSEvent.Phase.cancelled = 16
        static let mayBegin: UInt64 = 1 << 5    // NSEvent.Phase.mayBegin = 32
    }

    private enum GestureOrigin {
        case unknown
        case menuBar
        case outsideMenuBar
    }

    private var gestureOrigin: GestureOrigin = .unknown
    private var lastEndedGestureWasMenuBar: Bool = false
    private var accX: Double = 0
    private var accY: Double = 0
    private var switchedInCurrentGesture: Bool = false
    private var lastSwitchTimestamp: TimeInterval = -.infinity
    private var lastContinuousTimestamp: TimeInterval = -.infinity

    /// 无相位连续设备（如部分 Magic Mouse / 第三方平滑驱动）的两次手势空闲重置间隔
    private let phaselessResetGap: TimeInterval = 0.18
    /// 连续手势触发后的最小保护冷却时间
    private let continuousMinimumCooldown: TimeInterval = 0.15

    public init() {}

    public func reset() {
        gestureOrigin = .unknown
        lastEndedGestureWasMenuBar = false
        accX = 0
        accY = 0
        switchedInCurrentGesture = false
        lastSwitchTimestamp = -.infinity
        lastContinuousTimestamp = -.infinity
    }

    public func process(_ sample: ScrollSample, config: RecognizerConfig) -> ScrollDecision {
        guard config.isEnabled else {
            resetGestureTrackingOnly()
            return .passThrough
        }

        if config.bypassWithOptionKey && sample.optionKeyHeld {
            return .passThrough
        }

        // 将滚动增量归一化为物理设备方向（抵消系统“自然滚动”翻转）
        // physicalY > 0: 物理滚轮向上 / 手指向上推
        // physicalY < 0: 物理滚轮向下 / 手指向下拉
        // physicalX > 0: 手指物理向左滑 / 滚轮左倾
        // physicalX < 0: 手指物理向右滑 / 滚轮右倾
        let sign: Double = sample.isDirectionInvertedFromDevice ? -1.0 : 1.0
        let rawX = abs(sample.scrollingDeltaX) > 0.0001 ? sample.scrollingDeltaX : sample.fixedPtDeltaX
        let rawY = abs(sample.scrollingDeltaY) > 0.0001 ? sample.scrollingDeltaY : sample.fixedPtDeltaY
        let physicalX = rawX * sign
        let physicalY = rawY * sign

        if !sample.isContinuous {
            return processDiscreteWheel(
                sample: sample,
                physicalX: physicalX,
                physicalY: physicalY,
                config: config
            )
        } else {
            return processContinuousGesture(
                sample: sample,
                physicalX: physicalX,
                physicalY: physicalY,
                config: config
            )
        }
    }

    private func processDiscreteWheel(
        sample: ScrollSample,
        physicalX: Double,
        physicalY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        guard sample.isInMenuBar else {
            return .passThrough
        }

        let dominant = abs(physicalY) >= abs(physicalX) ? physicalY : physicalX
        guard abs(dominant) >= 0.01 else {
            return .passThrough
        }

        var direction: SpaceDirection = dominant > 0 ? .left : .right
        if config.invertWheelDirection {
            direction = direction.flipped
        }

        if sample.timestamp - lastSwitchTimestamp < config.wheelCooldownSeconds {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        lastSwitchTimestamp = sample.timestamp
        return .switchSpace(direction, consume: config.consumeScrollEvent)
    }

    private func processContinuousGesture(
        sample: ScrollSample,
        physicalX: Double,
        physicalY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        // 1. 惯性滚动阶段：绝不触发桌面切换，但若源于菜单栏手势则按配置吞掉
        if sample.momentumPhaseRaw != 0 {
            let fromMenuBar = (gestureOrigin == .menuBar) || lastEndedGestureWasMenuBar
            let momentumFinished = (sample.momentumPhaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
            if momentumFinished {
                lastEndedGestureWasMenuBar = false
            }
            return (fromMenuBar && config.consumeScrollEvent) ? .consumeOnly : .passThrough
        }

        let isBegan = (sample.phaseRaw & (PhaseMask.began | PhaseMask.mayBegin)) != 0
        let isEndedOrCancelled = (sample.phaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
        let isChanged = (sample.phaseRaw & PhaseMask.changed) != 0
        let isPhaseless = sample.phaseRaw == 0

        if isBegan {
            gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
            lastEndedGestureWasMenuBar = false
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
        } else if isPhaseless {
            if sample.timestamp - lastContinuousTimestamp > phaselessResetGap {
                gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
                lastEndedGestureWasMenuBar = false
                accX = 0
                accY = 0
                switchedInCurrentGesture = false
            }
        } else if isChanged && gestureOrigin == .unknown {
            // 未收到 began 时按当前位置归属，已标记为 outsideMenuBar 的手势滑入菜单栏不会误触发
            gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
        }

        lastContinuousTimestamp = sample.timestamp

        if isEndedOrCancelled {
            let wasMenuBar = (gestureOrigin == .menuBar)
            lastEndedGestureWasMenuBar = wasMenuBar
            gestureOrigin = .unknown
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
            return (wasMenuBar && config.consumeScrollEvent) ? .consumeOnly : .passThrough
        }

        guard gestureOrigin == .menuBar else {
            return .passThrough
        }

        // 单次手势锁：同一次滑动最多只切一个桌面
        if switchedInCurrentGesture {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        accX += physicalX
        accY += physicalY

        let threshold = max(6.0, config.swipeThresholdPt)
        guard max(abs(accX), abs(accY)) >= threshold else {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        // 防止无相位平滑滚动设备在极短时间连续抖动触发
        if sample.timestamp - lastSwitchTimestamp < continuousMinimumCooldown {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        let dominant = abs(accX) >= abs(accY) ? accX : accY
        var direction: SpaceDirection = dominant > 0 ? .left : .right
        if config.invertSwipeDirection {
            direction = direction.flipped
        }

        switchedInCurrentGesture = true
        lastSwitchTimestamp = sample.timestamp
        return .switchSpace(direction, consume: config.consumeScrollEvent)
    }

    private func resetGestureTrackingOnly() {
        gestureOrigin = .unknown
        lastEndedGestureWasMenuBar = false
        accX = 0
        accY = 0
        switchedInCurrentGesture = false
    }
}
