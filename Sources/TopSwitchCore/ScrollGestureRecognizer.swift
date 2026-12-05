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
    public let isSyntheticEvent: Bool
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
        isSyntheticEvent: Bool = false,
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
        self.isSyntheticEvent = isSyntheticEvent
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

/// 滚轮与触控板/妙控鼠标手势识别状态机（桌面切换与应用切换共用统一滚动方向逻辑）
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
    private var lastAppDiscreteWheelTimestamp: TimeInterval = -.infinity
    private var lastAppContinuousTimestamp: TimeInterval = -.infinity

    /// 无相位连续滚轮流的两次手势空闲重置间隔
    private let phaselessResetGap: TimeInterval = 0.30
    /// 收到物理离散滚轮后，抑制平滑工具派生无相位回声的窗口期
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
        lastAppDiscreteWheelTimestamp = -.infinity
        lastAppContinuousTimestamp = -.infinity
    }

    public func process(_ sample: ScrollSample, config: RecognizerConfig) -> ScrollDecision {
        guard config.isEnabled else {
            resetGestureTrackingOnly()
            resetAppSwitchState()
            return .passThrough
        }

        let (normX, normY) = normalizedDeltas(for: sample)

        // Option 键支路：应用切换或透传（与桌面切换共用完全一致的方向归一化与反转开关）
        if sample.optionKeyHeld {
            if config.optionScrollSwitchesApps {
                return processOptionAppSwitch(
                    sample: sample,
                    deltaX: normX,
                    deltaY: normY,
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
                deltaX: normX,
                deltaY: normY,
                config: config
            )
        } else {
            return processContinuousGesture(
                sample: sample,
                deltaX: normX,
                deltaY: normY,
                config: config
            )
        }
    }

    // MARK: - 统一方向归一化与映射

    /// 判断是否为真实硬件触控板/妙控鼠标手势（排除用户态软件合成的带相位平滑滚轮事件）
    private func isRealTrackpadSample(_ sample: ScrollSample) -> Bool {
        sample.isContinuous
            && !sample.isSyntheticEvent
            && (sample.phaseRaw != 0 || sample.momentumPhaseRaw != 0)
    }

    /// 统一归一化滚动增量：
    /// - 真实硬件多点触控手势（isRealTrackpadSample）：根据 isDirectionInvertedFromDevice 归一化为物理手指方向；
    /// - 鼠标滚轮（!isContinuous）及任何平滑/合成滚轮流（phase == 0 或 isSyntheticEvent）：
    ///   不乘以 isDirectionInvertedFromDevice，保持离散帧与平滑帧符号完全一致。
    private func normalizedDeltas(for sample: ScrollSample) -> (x: Double, y: Double) {
        let hasPrimaryDelta = abs(sample.scrollingDeltaX) > 0.0001 || abs(sample.scrollingDeltaY) > 0.0001
        let rawX = hasPrimaryDelta ? sample.scrollingDeltaX : sample.fixedPtDeltaX
        let rawY = hasPrimaryDelta ? sample.scrollingDeltaY : sample.fixedPtDeltaY

        let sign: Double = (isRealTrackpadSample(sample) && sample.isDirectionInvertedFromDevice) ? -1.0 : 1.0
        return (rawX * sign, rawY * sign)
    }

    /// 统一的桌面切换方向解析（dominant > 0 -> .left，dominant < 0 -> .right）
    private func resolveSpaceDirection(
        dominant: Double,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> SpaceDirection {
        var direction: SpaceDirection = dominant > 0 ? .left : .right
        let shouldInvert = isPhasedTrackpad ? config.invertSwipeDirection : config.invertWheelDirection
        if shouldInvert {
            direction = direction.flipped
        }
        return direction
    }

    /// 统一的应用切换方向解析（与桌面切换完全一致：左 = 上一个 .previous，右 = 下一个 .next）
    private func resolveAppSwitchDirection(
        dominant: Double,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> AppSwitchDirection {
        let spaceDir = resolveSpaceDirection(
            dominant: dominant,
            isPhasedTrackpad: isPhasedTrackpad,
            config: config
        )
        return spaceDir == .left ? .previous : .next
    }

    // MARK: - Option + 滚动切换应用

    private func processOptionAppSwitch(
        sample: ScrollSample,
        deltaX: Double,
        deltaY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        // 入口守卫：仅当在菜单栏中或应用切换会话已展开时才接管，避免影响普通窗口内的 Option+滚轮缩放
        let eligible = sample.isInMenuBar || sample.isAppSwitchSessionActive
        guard eligible else {
            return .passThrough
        }

        if !sample.isContinuous {
            let dominant: Double
            if abs(deltaY) >= abs(deltaX) {
                dominant = deltaY
            } else {
                guard abs(deltaX) >= 0.5 else {
                    return .passThrough
                }
                dominant = deltaX
            }
            guard abs(dominant) >= 0.01 else {
                return .passThrough
            }

            lastAppDiscreteWheelTimestamp = sample.timestamp
            appAccX = 0
            appAccY = 0

            if sample.timestamp - lastAppStepTimestamp < appWheelDebounceSeconds {
                return .consumeOnly
            }

            let direction = resolveAppSwitchDirection(
                dominant: dominant,
                isPhasedTrackpad: false,
                config: config
            )
            lastAppStepTimestamp = sample.timestamp
            return .stepAppSwitcher(direction, consume: true)
        }

        // 连续手势/平滑滚轮：忽略惯性滚动
        if sample.momentumPhaseRaw != 0 {
            return (sample.isAppSwitchSessionActive || sample.isInMenuBar || appGestureOrigin == .menuBar)
                ? .consumeOnly
                : .passThrough
        }

        let isBegan = (sample.phaseRaw & (PhaseMask.began | PhaseMask.mayBegin)) != 0
        let isEndedOrCancelled = (sample.phaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
        let isPhaseless = sample.phaseRaw == 0

        if isPhaseless && (sample.timestamp - lastAppDiscreteWheelTimestamp < discreteToPhaselessEchoWindow) {
            appAccX = 0
            appAccY = 0
            return .consumeOnly
        }

        if isBegan {
            appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
            appAccX = 0
            appAccY = 0
            currentAppContinuousHasPhase = !sample.isSyntheticEvent
        } else if isPhaseless {
            if sample.timestamp - lastAppContinuousTimestamp > phaselessResetGap {
                appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
                appAccX = 0
                appAccY = 0
                currentAppContinuousHasPhase = false
            }
        } else {
            currentAppContinuousHasPhase = !sample.isSyntheticEvent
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

        if isPhaseless {
            if (appAccX > 0 && deltaX < 0) || (appAccX < 0 && deltaX > 0) {
                appAccX = 0
            }
            if (appAccY > 0 && deltaY < 0) || (appAccY < 0 && deltaY > 0) {
                appAccY = 0
            }
        }

        appAccX += deltaX
        appAccY += deltaY

        // 真实触控板（带相位）保持细腻步进；无相位平滑滚轮流提高单步阈值并加微节流，避免一次轻滚连跳多个应用
        let stepPt = currentAppContinuousHasPhase
            ? max(14.0, config.swipeThresholdPt)
            : max(34.0, config.swipeThresholdPt * 1.5)
        guard max(abs(appAccX), abs(appAccY)) >= stepPt else {
            return .consumeOnly
        }

        if !currentAppContinuousHasPhase && (sample.timestamp - lastAppStepTimestamp < 0.09) {
            appAccX = 0
            appAccY = 0
            return .consumeOnly
        }

        let dominant: Double
        if abs(appAccX) >= abs(appAccY) {
            dominant = appAccX
            appAccX = currentAppContinuousHasPhase ? (appAccX + (appAccX < 0 ? stepPt : -stepPt)) : 0
            appAccY = 0
        } else {
            dominant = appAccY
            appAccY = currentAppContinuousHasPhase ? (appAccY + (appAccY < 0 ? stepPt : -stepPt)) : 0
            appAccX = 0
        }

        let direction = resolveAppSwitchDirection(
            dominant: dominant,
            isPhasedTrackpad: currentAppContinuousHasPhase,
            config: config
        )

        lastAppStepTimestamp = sample.timestamp
        return .stepAppSwitcher(direction, consume: true)
    }

    // MARK: - 普通桌面切换（滚轮与手势）

    private func processDiscreteWheel(
        sample: ScrollSample,
        deltaX: Double,
        deltaY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        guard sample.isInMenuBar else {
            return .passThrough
        }

        // 垂直鼠标滚轮优先；若仅出现极微弱水平抖动则忽略，避免误触方向
        let dominant: Double
        if abs(deltaY) >= abs(deltaX) {
            dominant = deltaY
        } else {
            guard abs(deltaX) >= 0.5 else {
                return .passThrough
            }
            dominant = deltaX
        }
        guard abs(dominant) >= 0.01 else {
            return .passThrough
        }

        lastDiscreteWheelTimestamp = sample.timestamp
        resetGestureTrackingOnly()

        let direction = resolveSpaceDirection(
            dominant: dominant,
            isPhasedTrackpad: false,
            config: config
        )

        let elapsed = sample.timestamp - lastSwitchTimestamp
        if elapsed < config.wheelCooldownSeconds {
            if direction == lastSpaceSwitchDirection {
                lastSameDirectionWheelTimestamp = sample.timestamp
            }
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        // 防止鼠标滚轮机械止动回弹：
        // 1) 微弱亚格回弹（< 0.6）在 oppositeReboundGuardSeconds 内一律拦截；
        // 2) 连续多格快滚刚停手后（冷却期内出现过同向续帧）0.20s 内的轻幅反向机械回弹一律拦截，
        //    同时兼容行单位（<= 1 行）与像素单位（pointDelta <= 15 pt），不干扰正常停顿后的有意反向切换。
        if let lastDir = lastSpaceSwitchDirection,
           direction != lastDir {
            let withinWeakGuard = elapsed < max(config.wheelCooldownSeconds, oppositeReboundGuardSeconds)
                && abs(dominant) < 0.6
            let hadSameDirectionBurst = lastSameDirectionWheelTimestamp > lastSwitchTimestamp
            let withinBurstDetentGuard = hadSameDirectionBurst
                && (sample.timestamp - lastSameDirectionWheelTimestamp) < 0.20
                && abs(dominant) <= 15.0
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
        deltaX: Double,
        deltaY: Double,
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

        // 收到物理离散滚轮后，抑制 0.65s 内派生的无相位平滑回声并重置状态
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
            currentContinuousHasPhase = !sample.isSyntheticEvent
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
            currentContinuousHasPhase = !sample.isSyntheticEvent
            if isChanged && gestureOrigin == .unknown {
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

        if switchedInCurrentGesture {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        if isPhaseless {
            if (accX > 0 && deltaX < 0) || (accX < 0 && deltaX > 0) {
                accX = 0
            }
            if (accY > 0 && deltaY < 0) || (accY < 0 && deltaY > 0) {
                accY = 0
            }
        }

        accX += deltaX
        accY += deltaY

        let threshold = max(6.0, config.swipeThresholdPt)
        guard max(abs(accX), abs(accY)) >= threshold else {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        let effectiveCooldown = currentContinuousHasPhase
            ? continuousMinimumCooldown
            : max(continuousMinimumCooldown, config.wheelCooldownSeconds)
        if sample.timestamp - lastSwitchTimestamp < effectiveCooldown {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        let dominant = abs(accX) >= abs(accY) ? accX : accY
        let direction = resolveSpaceDirection(
            dominant: dominant,
            isPhasedTrackpad: currentContinuousHasPhase,
            config: config
        )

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
