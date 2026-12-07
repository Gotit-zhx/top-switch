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
    /// 是否满足桌面切换触发修饰键（默认无需修饰键）
    public let spaceTriggerMatched: Bool
    /// 是否满足应用切换触发修饰键（默认 Option，支持设为无需快捷键或自定义修饰键）
    public let optionKeyHeld: Bool
    /// 是否按住了「临时跳过菜单栏切屏」修饰键
    public let bypassKeyHeld: Bool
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
        spaceTriggerMatched: Bool = true,
        optionKeyHeld: Bool = false,
        bypassKeyHeld: Bool = false,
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
        self.spaceTriggerMatched = spaceTriggerMatched
        self.optionKeyHeld = optionKeyHeld
        self.bypassKeyHeld = bypassKeyHeld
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

    private enum ScrollAxis {
        case vertical
        case horizontal
    }

    // 桌面切换状态
    private var gestureOrigin: GestureOrigin = .unknown
    private var lastEndedGestureWasMenuBar: Bool = false
    private var lastEndedGestureSwitched: Bool = false
    private var lastEndedGestureWasSynthetic: Bool = false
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
    private var lastEndedAppGestureWasMenuBar: Bool = false
    private var lastEndedAppGestureSwitched: Bool = false
    private var lastEndedAppGestureWasSynthetic: Bool = false
    private var appSwitchedInCurrentGesture: Bool = false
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
    /// 软件合成平滑滚轮触发阈值上限，避免高触控板阈值阻塞鼠标单格平滑滚动
    private let syntheticWheelMaxThresholdPt: Double = 20.0

    public init() {}

    /// 是否正在追踪源于顶部菜单栏的手势/惯性尾波（用于 EventTap 菜单栏外极速短路）
    public var hasActiveMenuBarTracking: Bool {
        gestureOrigin == .menuBar
            || lastEndedGestureWasMenuBar
            || appGestureOrigin == .menuBar
            || lastEndedAppGestureWasMenuBar
    }

    /// 当前是否已锁定为菜单栏外起手的连续手势（用于 120Hz 普通网页滚动零开销短路）
    public var isTrackingOutsideMenuBarGesture: Bool {
        gestureOrigin == .outsideMenuBar && !hasActiveMenuBarTracking
    }

    public func reset() {
        gestureOrigin = .unknown
        lastEndedGestureWasMenuBar = false
        lastEndedGestureSwitched = false
        lastEndedGestureWasSynthetic = false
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
        lastEndedAppGestureWasMenuBar = false
        lastEndedAppGestureSwitched = false
        lastEndedAppGestureWasSynthetic = false
        appSwitchedInCurrentGesture = false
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

        // 临时跳过修饰键：按住时在菜单栏滚动直接透传，不触发切桌面也不触发切应用
        if sample.bypassKeyHeld && !sample.isAppSwitchSessionActive {
            resetGestureTrackingOnly()
            resetAppSwitchState()
            return .passThrough
        }

        let (normX, normY) = normalizedDeltas(for: sample)

        // 应用切换触发支路（支持按住自定义修饰键或设为无需快捷键直接滚动）
        if sample.optionKeyHeld || sample.isAppSwitchSessionActive {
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

        // 桌面切换开关与触发守卫：未开启桌面切换或未按住配置的修饰键时直接透传
        guard config.enableSpaceSwitching && sample.spaceTriggerMatched else {
            resetGestureTrackingOnly()
            return .passThrough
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
        axis: ScrollAxis,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> SpaceDirection {
        var direction: SpaceDirection = dominant > 0 ? .left : .right
        let shouldInvert: Bool
        switch (isPhasedTrackpad, axis) {
        case (false, .vertical):
            shouldInvert = config.invertWheelVertical
        case (false, .horizontal):
            shouldInvert = config.invertWheelHorizontal
        case (true, .vertical):
            shouldInvert = config.invertSwipeVertical
        case (true, .horizontal):
            shouldInvert = config.invertSwipeHorizontal
        }
        if shouldInvert {
            direction = direction.flipped
        }
        return direction
    }

    /// 独立的应用切换方向解析（dominant > 0 -> .previous，dominant < 0 -> .next，使用独立应用切换反转开关）
    private func resolveAppSwitchDirection(
        dominant: Double,
        axis: ScrollAxis,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> AppSwitchDirection {
        var direction: AppSwitchDirection = dominant > 0 ? .previous : .next
        let shouldInvert: Bool
        switch (isPhasedTrackpad, axis) {
        case (false, .vertical):
            shouldInvert = config.invertAppSwitchWheelVertical
        case (false, .horizontal):
            shouldInvert = config.invertAppSwitchWheelHorizontal
        case (true, .vertical):
            shouldInvert = config.invertAppSwitchSwipeVertical
        case (true, .horizontal):
            shouldInvert = config.invertAppSwitchSwipeHorizontal
        }
        if shouldInvert {
            direction = direction.flipped
        }
        return direction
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
            let axis: ScrollAxis
            let dominant: Double
            if abs(deltaY) >= abs(deltaX) {
                axis = .vertical
                dominant = deltaY
            } else {
                guard abs(deltaX) >= 0.5 else {
                    return .passThrough
                }
                axis = .horizontal
                dominant = deltaX
            }
            guard abs(dominant) >= 0.01 else {
                return .passThrough
            }

            lastAppDiscreteWheelTimestamp = sample.timestamp
            appAccX = 0
            appAccY = 0
            appSwitchedInCurrentGesture = false
            lastEndedAppGestureSwitched = false

            if sample.timestamp - lastAppStepTimestamp < appWheelDebounceSeconds {
                return .consumeOnly
            }

            let direction = resolveAppSwitchDirection(
                dominant: dominant,
                axis: axis,
                isPhasedTrackpad: false,
                config: config
            )
            lastAppStepTimestamp = sample.timestamp
            return .stepAppSwitcher(direction, consume: true)
        }

        // 连续手势/平滑滚轮：真实触控板严格忽略惯性滚动；
        // 软件合成平滑滚轮若在 began/changed 阶段未达阈值即进入 momentumPhase，则允许在首波惯性中补触发一次并立即锁定余尾。
        if sample.momentumPhaseRaw != 0 {
            let fromEligible = sample.isAppSwitchSessionActive || sample.isInMenuBar || appGestureOrigin == .menuBar || lastEndedAppGestureWasMenuBar
            let momentumFinished = (sample.momentumPhaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
            if momentumFinished {
                lastEndedAppGestureWasMenuBar = false
                lastEndedAppGestureSwitched = false
                lastEndedAppGestureWasSynthetic = false
                appAccX = 0
                appAccY = 0
                return fromEligible ? .consumeOnly : .passThrough
            }

            if sample.isSyntheticEvent,
               fromEligible,
               !appSwitchedInCurrentGesture,
               !lastEndedAppGestureSwitched {
                if sample.timestamp - lastAppStepTimestamp < 0.09 {
                    return .consumeOnly
                }
                if (appAccX > 0 && deltaX < 0) || (appAccX < 0 && deltaX > 0) {
                    appAccX = 0
                }
                if (appAccY > 0 && deltaY < 0) || (appAccY < 0 && deltaY > 0) {
                    appAccY = 0
                }
                appAccX += deltaX
                appAccY += deltaY

                let stepPt = min(max(12.0, config.swipeThresholdPt), syntheticWheelMaxThresholdPt)
                if max(abs(appAccX), abs(appAccY)) >= stepPt {
                    let axis: ScrollAxis = abs(appAccX) >= abs(appAccY) ? .horizontal : .vertical
                    let dominant = axis == .horizontal ? appAccX : appAccY
                    let direction = resolveAppSwitchDirection(
                        dominant: dominant,
                        axis: axis,
                        isPhasedTrackpad: false,
                        config: config
                    )
                    appAccX = 0
                    appAccY = 0
                    appSwitchedInCurrentGesture = true
                    lastEndedAppGestureSwitched = true
                    lastAppStepTimestamp = sample.timestamp
                    return .stepAppSwitcher(direction, consume: true)
                }
            }

            return fromEligible ? .consumeOnly : .passThrough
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
            lastEndedAppGestureWasMenuBar = false
            lastEndedAppGestureSwitched = false
            lastEndedAppGestureWasSynthetic = sample.isSyntheticEvent
            appSwitchedInCurrentGesture = false
            appAccX = 0
            appAccY = 0
            currentAppContinuousHasPhase = !sample.isSyntheticEvent
        } else if isPhaseless {
            if sample.timestamp - lastAppContinuousTimestamp > phaselessResetGap {
                appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
                lastEndedAppGestureWasMenuBar = false
                lastEndedAppGestureSwitched = false
                lastEndedAppGestureWasSynthetic = sample.isSyntheticEvent
                appSwitchedInCurrentGesture = false
                appAccX = 0
                appAccY = 0
                currentAppContinuousHasPhase = false
            }
        } else {
            currentAppContinuousHasPhase = !sample.isSyntheticEvent
            if appGestureOrigin == .unknown {
                appGestureOrigin = eligible ? .menuBar : .outsideMenuBar
                appSwitchedInCurrentGesture = false
                appAccX = 0
                appAccY = 0
            }
        }

        lastAppContinuousTimestamp = sample.timestamp

        if isEndedOrCancelled {
            lastEndedAppGestureWasMenuBar = (appGestureOrigin == .menuBar) || sample.isAppSwitchSessionActive
            lastEndedAppGestureSwitched = appSwitchedInCurrentGesture
            lastEndedAppGestureWasSynthetic = sample.isSyntheticEvent
            appGestureOrigin = .unknown
            appAccX = 0
            appAccY = 0
            appSwitchedInCurrentGesture = false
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

        // 真实触控板（带相位）保持细腻步进；软件合成平滑滚轮上限受控避免卡死；无相位连续滚轮流提高单步阈值并加微节流
        let stepPt: Double
        if currentAppContinuousHasPhase {
            stepPt = max(14.0, config.swipeThresholdPt)
        } else if sample.isSyntheticEvent {
            stepPt = min(max(14.0, config.swipeThresholdPt), syntheticWheelMaxThresholdPt)
        } else {
            stepPt = max(34.0, config.swipeThresholdPt * 1.5)
        }
        guard max(abs(appAccX), abs(appAccY)) >= stepPt else {
            return .consumeOnly
        }

        if !currentAppContinuousHasPhase && (sample.timestamp - lastAppStepTimestamp < 0.09) {
            appAccX = 0
            appAccY = 0
            return .consumeOnly
        }

        let axis: ScrollAxis
        let dominant: Double
        if abs(appAccX) >= abs(appAccY) {
            axis = .horizontal
            dominant = appAccX
            appAccX = currentAppContinuousHasPhase ? (appAccX + (appAccX < 0 ? stepPt : -stepPt)) : 0
            appAccY = 0
        } else {
            axis = .vertical
            dominant = appAccY
            appAccY = currentAppContinuousHasPhase ? (appAccY + (appAccY < 0 ? stepPt : -stepPt)) : 0
            appAccX = 0
        }

        let direction = resolveAppSwitchDirection(
            dominant: dominant,
            axis: axis,
            isPhasedTrackpad: currentAppContinuousHasPhase,
            config: config
        )

        appSwitchedInCurrentGesture = true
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
        let axis: ScrollAxis
        let dominant: Double
        if abs(deltaY) >= abs(deltaX) {
            axis = .vertical
            dominant = deltaY
        } else {
            guard abs(deltaX) >= 0.5 else {
                return .passThrough
            }
            axis = .horizontal
            dominant = deltaX
        }
        guard abs(dominant) >= 0.01 else {
            return .passThrough
        }

        lastDiscreteWheelTimestamp = sample.timestamp
        resetGestureTrackingOnly()

        let direction = resolveSpaceDirection(
            dominant: dominant,
            axis: axis,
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
        // 1. 惯性滚动阶段：
        // - 真实触控板（!isSyntheticEvent）：绝不触发桌面切换，仅按配置吞掉菜单栏手势余尾；
        // - 软件合成平滑滚轮（isSyntheticEvent，如 LinearMouse / Mos 在 Edge 开启平滑滚动）：
        //   若前序 began/changed 阶段位移偏小尚未触发切换即结束并转入 momentumPhase，则允许在首波惯性中补触发一次并立即锁定余尾，
        //   已触发过的手势绝不重复触发。
        if sample.momentumPhaseRaw != 0 {
            let fromMenuBar = (gestureOrigin == .menuBar) || lastEndedGestureWasMenuBar
            let momentumFinished = (sample.momentumPhaseRaw & (PhaseMask.ended | PhaseMask.cancelled)) != 0
            if momentumFinished {
                lastEndedGestureWasMenuBar = false
                lastEndedGestureSwitched = false
                lastEndedGestureWasSynthetic = false
                accX = 0
                accY = 0
                return (fromMenuBar && config.consumeScrollEvent) ? .consumeOnly : .passThrough
            }

            if sample.isSyntheticEvent,
               fromMenuBar,
               !switchedInCurrentGesture,
               !lastEndedGestureSwitched {
                let effectiveCooldown = max(continuousMinimumCooldown, config.wheelCooldownSeconds)
                if sample.timestamp - lastSwitchTimestamp < effectiveCooldown {
                    return config.consumeScrollEvent ? .consumeOnly : .passThrough
                }

                if (accX > 0 && deltaX < 0) || (accX < 0 && deltaX > 0) {
                    accX = 0
                }
                if (accY > 0 && deltaY < 0) || (accY < 0 && deltaY > 0) {
                    accY = 0
                }
                accX += deltaX
                accY += deltaY

                let threshold = min(max(6.0, config.swipeThresholdPt), syntheticWheelMaxThresholdPt)
                if max(abs(accX), abs(accY)) >= threshold {
                    let axis: ScrollAxis = abs(accX) >= abs(accY) ? .horizontal : .vertical
                    let dominant = axis == .horizontal ? accX : accY
                    let direction = resolveSpaceDirection(
                        dominant: dominant,
                        axis: axis,
                        isPhasedTrackpad: false,
                        config: config
                    )

                    if let lastDir = lastSpaceSwitchDirection,
                       direction != lastDir,
                       (sample.timestamp - lastSwitchTimestamp) < oppositeReboundGuardSeconds {
                        accX = 0
                        accY = 0
                        return config.consumeScrollEvent ? .consumeOnly : .passThrough
                    }

                    accX = 0
                    accY = 0
                    switchedInCurrentGesture = true
                    lastEndedGestureSwitched = true
                    lastSwitchTimestamp = sample.timestamp
                    lastSpaceSwitchDirection = direction
                    return .switchSpace(direction, consume: config.consumeScrollEvent)
                }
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
            lastEndedGestureSwitched = false
            lastEndedGestureWasSynthetic = sample.isSyntheticEvent
            accX = 0
            accY = 0
            switchedInCurrentGesture = false
            currentContinuousHasPhase = !sample.isSyntheticEvent
        } else if isPhaseless {
            if sample.timestamp - lastContinuousTimestamp > phaselessResetGap {
                gestureOrigin = sample.isInMenuBar ? .menuBar : .outsideMenuBar
                lastEndedGestureWasMenuBar = false
                lastEndedGestureSwitched = false
                lastEndedGestureWasSynthetic = sample.isSyntheticEvent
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
            lastEndedGestureSwitched = switchedInCurrentGesture
            lastEndedGestureWasSynthetic = sample.isSyntheticEvent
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

        let threshold = sample.isSyntheticEvent
            ? min(max(6.0, config.swipeThresholdPt), syntheticWheelMaxThresholdPt)
            : max(6.0, config.swipeThresholdPt)
        guard max(abs(accX), abs(accY)) >= threshold else {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        let effectiveCooldown = currentContinuousHasPhase
            ? continuousMinimumCooldown
            : max(continuousMinimumCooldown, config.wheelCooldownSeconds)
        if sample.timestamp - lastSwitchTimestamp < effectiveCooldown {
            return config.consumeScrollEvent ? .consumeOnly : .passThrough
        }

        let axis: ScrollAxis = abs(accX) >= abs(accY) ? .horizontal : .vertical
        let dominant = axis == .horizontal ? accX : accY
        let direction = resolveSpaceDirection(
            dominant: dominant,
            axis: axis,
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
        lastEndedGestureSwitched = false
        lastEndedGestureWasSynthetic = false
        accX = 0
        accY = 0
        switchedInCurrentGesture = false
        currentContinuousHasPhase = false
    }
}
