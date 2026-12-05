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
    public let isAppSwitchSessionActive: Bool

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
        isInMenuBar: Bool,
        isAppSwitchSessionActive: Bool = false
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
        self.isAppSwitchSessionActive = isAppSwitchSessionActive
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
    /// Option + 滚动步进切换应用
    case stepAppSwitcher(AppSwitchDirection, consume: Bool)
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

    // 桌面切换状态
    private var gestureOrigin: GestureOrigin = .unknown
    private var lastEndedGestureWasMenuBar: Bool = false
    private var accX: Double = 0
    private var accY: Double = 0
    private var switchedInCurrentGesture: Bool = false
    private var currentContinuousHasPhase: Bool = false
    private var lastSwitchTimestamp: TimeInterval = -.infinity
    private var lastSpaceSwitchDirection: SpaceDirection?
    private var lastDiscreteWheelTimestamp: TimeInterval = -.infinity
    private var lastSameDirectionWheelTimestamp: TimeInterval = -.infinity
    private var lastContinuousTimestamp: TimeInterval = -.infinity

    // Option + 滚动应用切换状态
    private var appGestureOrigin: GestureOrigin = .unknown
    private var appAccX: Double = 0
    private var appAccY: Double = 0
    private var currentAppContinuousHasPhase: Bool = false
    private var lastAppStepTimestamp: TimeInterval = -.infinity
    private var lastAppContinuousTimestamp: TimeInterval = -.infinity

    /// 无相位连续设备（如 Mos 等平滑滚动驱动）的两次手势空闲重置间隔
    private let phaselessResetGap: TimeInterval = 0.30
    /// 收到物理离散滚轮后，忽略第三方平滑工具派生无相位回声的窗口期
    private let discreteToPhaselessEchoWindow: TimeInterval = 0.65
    /// 滚轮/无相位平滑流切换桌面后的反向微弱回弹抑制窗口
    private let oppositeReboundGuardSeconds: TimeInterval = 0.45
    /// 连续手势触发后的最小保护冷却时间（切桌面）
    private let continuousMinimumCooldown: TimeInterval = 0.15
    /// 离散鼠标滚轮切换应用时的微去抖间隔（灵敏逐格切换）
    private let appWheelDebounceSeconds: TimeInterval = 0.08

    public init() {}

    public func reset() {
        gestureOrigin = .unknown
        lastEndedGestureWasMenuBar = false
        accX = 0
        accY = 0
        switchedInCurrentGesture = false
        currentContinuousHasPhase = false
        lastSwitchTimestamp = -.infinity
        lastSpaceSwitchDirection = nil
        lastDiscreteWheelTimestamp = -.infinity
        lastSameDirectionWheelTimestamp = -.infinity
        lastContinuousTimestamp = -.infinity
        resetAppSwitchState()
    }

    public func resetAppSwitchState() {
        appGestureOrigin = .unknown
        appAccX = 0
        appAccY = 0
        currentAppContinuousHasPhase = false
        lastAppStepTimestamp = -.infinity
        lastAppContinuousTimestamp = -.infinity
    }

    public func process(_ sample: ScrollSample, config: RecognizerConfig) -> ScrollDecision {
        guard config.isEnabled else {
            resetGestureTrackingOnly()
            resetAppSwitchState()
            return .passThrough
        }

        // 将滚动增量归一化为物理设备方向（抵消系统“自然滚动”翻转）
        // physicalY > 0: 物理滚轮向上 / 手指向上推
        // physicalY < 0: 物理滚轮向下 / 手指向下拉
        // physicalX > 0: 手指物理向左滑 / 滚轮左倾
        // physicalX < 0: 手指物理向右滑 / 滚轮右倾
        let sign: Double = sample.isDirectionInvertedFromDevice ? -1.0 : 1.0
        // 成对回退：仅当 scrollingDeltaX 与 scrollingDeltaY 均为 0 时才回退到 fixedPtDelta，避免垂直滚轮混入水平轴残留噪声
        let hasPrimaryDelta = abs(sample.scrollingDeltaX) > 0.0001 || abs(sample.scrollingDeltaY) > 0.0001
        let rawX = hasPrimaryDelta ? sample.scrollingDeltaX : sample.fixedPtDeltaX
        let rawY = hasPrimaryDelta ? sample.scrollingDeltaY : sample.fixedPtDeltaY
        let physicalX = rawX * sign
        let physicalY = rawY * sign

        // Option 键支路：应用切换或透传
        if sample.optionKeyHeld {
            if config.optionScrollSwitchesApps {
                return processOptionAppSwitch(
                    sample: sample,
                    physicalX: physicalX,
                    physicalY: physicalY,
                    config: config
                )
            } else {
                resetAppSwitchState()
                if config.bypassWithOptionKey {
                    return .passThrough
                }
            }
        }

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

    // MARK: - Option + 滚动切换应用

    private func processOptionAppSwitch(
        sample: ScrollSample,
        physicalX: Double,
        physicalY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        // 入口守卫：仅当在菜单栏中或应用切换会话已展开时才接管，避免影响设计软件/浏览器 Option+滚轮缩放
        let eligible = sample.isInMenuBar || sample.isAppSwitchSessionActive
        guard eligible else {
            return .passThrough
        }

        if !sample.isContinuous {
            let dominant = abs(physicalY) >= abs(physicalX) ? physicalY : physicalX
            guard abs(dominant) >= 0.01 else {
                return .passThrough
            }

            if sample.timestamp - lastAppStepTimestamp < appWheelDebounceSeconds {
                return .consumeOnly
            }

            // 向下滚 / 向右倾 (dominant < 0) -> 下一个应用 (.next)
            // 向上滚 / 向左倾 (dominant > 0) -> 上一个应用 (.previous)
            var direction: AppSwitchDirection = dominant < 0 ? .next : .previous
            if config.invertAppSwitchWheelDirection {
                direction = direction.flipped
            }

            lastAppStepTimestamp = sample.timestamp
            return .stepAppSwitcher(direction, consume: true)
        }

        // 连续触控板/妙控鼠标/平滑鼠标滚轮（如 Mos）：忽略惯性滚动
        if sample.momentumPhaseRaw != 0 {
            return (sample.isAppSwitchSessionActive || sample.isInMenuBar || appGestureOrigin == .menuBar)
                ? .consumeOnly
                : .passThrough
        }

        let isBegan = (sample.phaseRaw & (PhaseMask.began | PhaseMask.mayBegin)) != 0
        let isEndedOrCancelled = (sample.phaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
        let isPhaseless = sample.phaseRaw == 0

        if isBegan {
            appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
            appAccX = 0
            appAccY = 0
            currentAppContinuousHasPhase = true
        } else if isPhaseless {
            if sample.timestamp - lastAppContinuousTimestamp > phaselessResetGap {
                appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
                appAccX = 0
                appAccY = 0
                currentAppContinuousHasPhase = false
            }
        } else {
            currentAppContinuousHasPhase = true
            if appGestureOrigin == .unknown {
                appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
                appAccX = 0
                appAccY = 0
            }
        }

        lastAppContinuousTimestamp = sample.timestamp

        if isEndedOrCancelled {
            appGestureOrigin = .unknown
            appAccX = 0
            appAccY = 0
            currentAppContinuousHasPhase = false
            return .consumeOnly
        }

        guard appGestureOrigin == .menuBar || sample.isAppSwitchSessionActive else {
            return .passThrough
        }

        appAccX += physicalX
        appAccY += physicalY

        let stepPt = max(14.0, config.swipeThresholdPt)
        guard max(abs(appAccX), abs(appAccY)) >= stepPt else {
            return .consumeOnly
        }

        var direction: AppSwitchDirection
        if abs(appAccX) >= abs(appAccY) {
            direction = appAccX < 0 ? .next : .previous
            appAccX += (appAccX < 0 ? stepPt : -stepPt)
            appAccY = 0
        } else {
            direction = appAccY < 0 ? .next : .previous
            appAccY += (appAccY < 0 ? stepPt : -stepPt)
            appAccX = 0
        }

        // 带相位事件归属触控板手势开关；无相位平滑插值事件（如 Mos）归属鼠标滚轮开关
        let shouldInvertAppSwitch = currentAppContinuousHasPhase
            ? config.invertAppSwitchSwipeDirection
            : config.invertAppSwitchWheelDirection
        if shouldInvertAppSwitch {
            direction = direction.flipped
        }

        lastAppStepTimestamp = sample.timestamp
        return .stepAppSwitcher(direction, consume: true)
    }

    // MARK: - 普通桌面切换（滚轮与手势）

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

        lastDiscreteWheelTimestamp = sample.timestamp
        // 清理连续手势累加器，避免历史残留位移在后续无相位平滑流中触发反方向切屏
        resetGestureTrackingOnly()

        var direction: SpaceDirection = dominant > 0 ? .left : .right
        if config.invertWheelDirection {
            direction = direction.flipped
        }

        let elapsed = sample.timestamp - lastSwitchTimestamp
        if elapsed < config.wheelCooldownSeconds {
            if direction == lastSpaceSwitchDirection {
                lastSameDirectionWheelTimestamp = sample.timestamp
            }
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        // 防止鼠标滚轮机械止动回弹：
        // 1) 微弱亚格回弹（< 0.6 行）在 oppositeReboundGuardSeconds 内一律拦截；
        // 2) 连续多格快滚刚停手后的单格（<= 1.0 行）机械回弹在 0.18s 内拦截（不干扰正常停顿后的有意反向切换）。
        if let lastDir = lastSpaceSwitchDirection,
           direction != lastDir {
            let withinWeakGuard = elapsed < max(config.wheelCooldownSeconds, oppositeReboundGuardSeconds)
                && abs(dominant) < 0.6
            let withinBurstDetentGuard = (sample.timestamp - lastSameDirectionWheelTimestamp) < 0.18
                && abs(dominant) <= 1.0
            if withinWeakGuard || withinBurstDetentGuard {
                return config.consumeScrollEvent ? .consumeOnly : .passThrough
            }
        }

        lastSwitchTimestamp = sample.timestamp
        lastSameDirectionWheelTimestamp = sample.timestamp
        lastSpaceSwitchDirection = direction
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

        // 若刚处理过物理离散滚轮事件，抑制 Mos 等第三方平滑工具在 0.65s 内派生的无相位合成回声，
        // 同时彻底重置连续手势状态，防止回声窗口结束后残留旧状态引发误切换
        if isPhaseless && (sample.timestamp - lastDiscreteWheelTimestamp < discreteToPhaselessEchoWindow) {
            resetGestureTrackingOnly()
            return (sample.isInMenuBar && config.consumeScrollEvent) ? .consumeOnly : .passThrough
        }

        if isBegan {
            gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
            lastEndedGestureWasMenuBar = false
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
            currentContinuousHasPhase = true
        } else if isPhaseless {
            if sample.timestamp - lastContinuousTimestamp > phaselessResetGap {
                gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
                lastEndedGestureWasMenuBar = false
                accX = 0
                accY = 0
                switchedInCurrentGesture = false
                currentContinuousHasPhase = false
            }
        } else {
            currentContinuousHasPhase = true
            if isChanged && gestureOrigin == .unknown {
                // 未收到 began 时按当前位置归属，已标记为 outsideMenuBar 的手势滑入菜单栏不会误触发
                gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
                accX = 0
                accY = 0
                switchedInCurrentGesture = false
            }
        }

        lastContinuousTimestamp = sample.timestamp

        if isEndedOrCancelled {
            let wasMenuBar = (gestureOrigin == .menuBar)
            lastEndedGestureWasMenuBar = wasMenuBar
            gestureOrigin = .unknown
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
            currentContinuousHasPhase = false
            return (wasMenuBar && config.consumeScrollEvent) ? .consumeOnly : .passThrough
        }

        guard gestureOrigin == .menuBar else {
            return .passThrough
        }

        // 单次手势锁：同一次滑动最多只切一个桌面
        if switchedInCurrentGesture {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        // 无相位流若在达到阈值前发生方向反转，立即清零旧方向残留累加，避免新旧方向互相干扰
        if isPhaseless {
            if (accX > 0 && physicalX < 0) || (accX < 0 && physicalX > 0) {
                accX = 0
            }
            if (accY > 0 && physicalY < 0) || (accY < 0 && physicalY > 0) {
                accY = 0
            }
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
        let shouldInvert = currentContinuousHasPhase ? config.invertSwipeDirection : config.invertWheelDirection
        if shouldInvert {
            direction = direction.flipped
        }

        // 无相位平滑滚轮流的反向尾流回弹保护：拦截时必须清零累加器，避免窗口期一过立刻爆发反向误切
        if !currentContinuousHasPhase,
           let lastDir = lastSpaceSwitchDirection,
           direction != lastDir,
           (sample.timestamp - lastSwitchTimestamp) < oppositeReboundGuardSeconds {
            accX = 0
            accY = 0
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        switchedInCurrentGesture = true
        lastSwitchTimestamp = sample.timestamp
        lastSpaceSwitchDirection = direction
        return .switchSpace(direction, consume: config.consumeScrollEvent)
    }

    private func resetGestureTrackingOnly() {
        gestureOrigin = .unknown
        lastEndedGestureWasMenuBar = false
        accX = 0
        accY = 0
        switchedInCurrentGesture = false
        currentContinuousHasPhase = false
    }
}
