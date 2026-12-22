import Foundation

/// 仅以事件携带的信息区分输入流，不枚举或保存设备。
enum ScrollSource: Equatable, Sendable {
    case touch
    case smoothWheel
    case software(Int64)

    init(pid: Int64, phased: Bool) {
        self = pid != 0 ? .software(pid) : (phased ? .touch : .smoothWheel)
    }
}

/// 滚轮/触控板手势采样数据（纯值类型，供状态机与单元测试使用）
public struct ScrollSample: Equatable, Sendable {
    /// 接收样本时的单调时钟时间戳（秒）
    public let timestamp: TimeInterval
    /// 水平滚动主增量
    public let scrollingDeltaX: Double
    /// 垂直滚动主增量
    public let scrollingDeltaY: Double
    /// 水平滚动定点回退增量
    public let fixedPtDeltaX: Double
    /// 垂直滚动定点回退增量
    public let fixedPtDeltaY: Double
    /// 是否为连续像素滚动流
    public let isContinuous: Bool
    /// 设备是否上报自然滚动方向反转
    public let isDirectionInvertedFromDevice: Bool
    /// `NSEvent.Phase` 原始阶段位掩码
    public let phaseRaw: UInt64
    /// `NSEvent.Phase` 惯性阶段位掩码
    public let momentumPhaseRaw: UInt64
    /// 是否为用户态软件合成的滚动事件
    public let isSyntheticEvent: Bool
    let source: ScrollSource
    /// 是否满足桌面切换触发修饰键（默认无需修饰键）
    public let spaceTriggerMatched: Bool
    /// 是否满足应用切换触发修饰键（默认 Option，支持设为无需快捷键或自定义修饰键）
    public let appSwitchTriggerHeld: Bool
    /// 是否按住了「临时跳过菜单栏切屏」修饰键
    public let bypassKeyHeld: Bool
    /// 指针是否位于任一显示器菜单栏区域内
    public let isInMenuBar: Bool
    /// 当前是否已处于应用切换会话中
    public let isAppSwitchSessionActive: Bool

    /// 初始化滚动手势采样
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
        sourcePID: Int64 = 0,
        spaceTriggerMatched: Bool = true,
        appSwitchTriggerHeld: Bool = false,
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
        self.isSyntheticEvent = isSyntheticEvent || sourcePID != 0
        self.source =
            isSyntheticEvent
            ? .software(sourcePID)
            : ScrollSource(pid: sourcePID, phased: phaseRaw != 0 || momentumPhaseRaw != 0)
        self.spaceTriggerMatched = spaceTriggerMatched
        self.appSwitchTriggerHeld = appSwitchTriggerHeld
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
    /// 触发步进切换应用
    case stepAppSwitcher(AppSwitchDirection, consume: Bool)
}

/// 滚轮与触控板/妙控鼠标手势识别状态机（桌面切换与应用切换共用统一滚动方向逻辑）
public final class ScrollGestureRecognizer {
    private enum PhaseMask {
        static let began: UInt64 = 1 << 0
        static let stationary: UInt64 = 1 << 1
        static let changed: UInt64 = 1 << 2
        static let ended: UInt64 = 1 << 3
        static let cancelled: UInt64 = 1 << 4
        static let mayBegin: UInt64 = 1 << 5
    }

    private enum Constants {
        /// 无相位连续滚轮流的两次手势空闲重置间隔
        static let phaselessResetGap: TimeInterval = 0.30
        /// 有相位的手势允许中途停顿，仅在长时间无帧且仅收到 changed 时推断新起手
        static let phasedResetGap: TimeInterval = 0.80
        /// 收到物理离散滚轮后，抑制平滑工具派生无相位回声的窗口期
        static let discreteToPhaselessEchoWindow: TimeInterval = 0.65
        /// 滚轮/无相位平滑流切换桌面后的反向微弱回弹抑制窗口
        static let oppositeReboundGuardSeconds: TimeInterval = 0.45
        /// 连续手势触发后的最小保护冷却时间（切桌面）
        static let continuousMinimumCooldown: TimeInterval = 0.15
        /// 离散鼠标滚轮切换应用时的微去抖间隔
        static let appWheelDebounceSeconds: TimeInterval = 0.08
        /// 软件合成平滑滚轮触发阈值上限，避免高触控板阈值阻塞鼠标单格平滑滚动
        static let syntheticWheelMaxThresholdPt: Double = 20.0
        /// 离散水平滚轮过滤微抖的最小有效增量
        static let discreteHorizontalMinDelta: Double = 0.5
        /// 离散滚轮主轴最小有效增量
        static let discreteDominantMinDelta: Double = 0.01
        /// 机械止动弱反向回弹判定阈值
        static let weakReboundMaxDelta: Double = 0.6
        /// 连滚急停后反向止动回弹保护窗口（秒）
        static let burstDetentGuardSeconds: TimeInterval = 0.20
        /// 连滚急停后反向止动回弹最大幅度
        static let burstDetentMaxDelta: Double = 15.0
        /// 同时记住被替代滚动流来源的最大数量
        static let maxDisplacedSources: Int = 8
        /// 合成平滑滚轮惯性补选应用的最小步距
        static let syntheticAppMomentumMinStepPt: Double = 12.0
        /// 合成平滑滚轮主动选应用的最小步距
        static let syntheticAppActiveMinStepPt: Double = 14.0
        /// 无相位平滑滚轮选应用的最小步距与阈值倍率
        static let smoothWheelAppMinStepPt: Double = 34.0
        static let smoothWheelAppThresholdMultiplier: Double = 1.5
        /// 非硬件触控板连续流切应用防连跳最小步进间隔
        static let nonTrackpadAppPacingSeconds: TimeInterval = 0.09
    }

    private enum ScrollAxis {
        case vertical
        case horizontal
    }

    /// 同一手势只能有一个目标。按键或光标位置变化都不能将余帧转交给另一项切换。
    private enum Target {
        case passThrough
        case space
        case app
        case suppressed
    }

    private struct Gesture {
        var target: Target
        var lastTimestamp: TimeInterval
        let source: ScrollSource
        var ended = false
        var switched = false
        var x: Double = 0
        var y: Double = 0

        mutating func accumulate(_ dx: Double, _ dy: Double, discardReversal: Bool) {
            if discardReversal {
                if x * dx < 0 { x = 0 }
                if y * dy < 0 { y = 0 }
            }
            x += dx
            y += dy
        }
    }

    private struct ContinuousFrameFlags {
        let momentum: Bool
        let phaseless: Bool
        let began: Bool
        let finished: Bool
        let momentumFinished: Bool
        let changed: Bool
        let cancelled: Bool
        let stationary: Bool

        init(sample: ScrollSample) {
            momentum = sample.momentumPhaseRaw != 0
            phaseless = !momentum && sample.phaseRaw == 0
            began = sample.phaseRaw & (PhaseMask.began | PhaseMask.mayBegin) != 0
            finished = sample.phaseRaw & (PhaseMask.ended | PhaseMask.cancelled) != 0
            momentumFinished = sample.momentumPhaseRaw & (PhaseMask.ended | PhaseMask.cancelled) != 0
            changed = sample.phaseRaw == PhaseMask.changed
            cancelled = sample.phaseRaw & PhaseMask.cancelled != 0
            stationary = sample.phaseRaw & PhaseMask.stationary != 0
        }

        func isIdle(at timestamp: TimeInterval, since lastTimestamp: TimeInterval) -> Bool {
            let gap = timestamp - lastTimestamp
            return (phaseless && gap > Constants.phaselessResetGap)
                || (changed && gap > Constants.phasedResetGap)
        }
    }

    private var gesture: Gesture?
    // 多个平滑进程可能交错转发。只保留被替代的来源和余帧边界，不恢复旧目标或位移。
    private var displaced: [(source: ScrollSource, lastTimestamp: TimeInterval)] = []

    private var lastSwitchTimestamp: TimeInterval = -.infinity
    private var lastSpaceSwitchDirection: SpaceDirection?
    private var lastDiscreteWheelTimestamp: TimeInterval = -.infinity
    private var lastSameDirectionWheelTimestamp: TimeInterval = -.infinity
    private var lastAppStepTimestamp: TimeInterval = -.infinity

    /// 创建全新的滚动手势识别器
    public init() {}

    /// 当前手势主轴尚未消耗的位移，供设置页的独立练习识别器显示滑动进度。
    public var pendingSwipeDistance: Double {
        guard let gesture else { return 0 }
        return max(abs(gesture.x), abs(gesture.y))
    }

    /// 供 EventTap 判断是否需要处理移出菜单栏的手势及其惯性。
    public var hasActiveMenuBarTracking: Bool {
        guard let gesture else { return false }
        return gesture.target != .passThrough
    }

    /// 已透传的连续手势可跳过窗口内后续 `.changed` 帧的解析。
    public var isTrackingOutsideMenuBarGesture: Bool {
        guard let gesture else { return false }
        return gesture.target == .passThrough && !gesture.ended
    }

    func hasRecentGesture(at now: TimeInterval) -> Bool {
        guard let gesture, !gesture.ended else { return false }
        return now - gesture.lastTimestamp <= Constants.phasedResetGap
    }

    /// 窗口内快速透传时也保留最近活动时间，避免长滑动进入菜单栏时被误判为新手势。
    func noteOutsideScroll(at timestamp: TimeInterval, source: ScrollSource) -> Bool {
        guard isTrackingOutsideMenuBarGesture, gesture?.source == source else { return false }
        gesture?.lastTimestamp = timestamp
        return true
    }

    /// 在处理完当前帧后调用。未达到下一步阈值的同源移动仍算活动，异源余帧不能续期。
    func belongsToAppSelection(_ sample: ScrollSample) -> Bool {
        !sample.isContinuous || (gesture?.target == .app && gesture?.source == sample.source)
    }

    /// 清空全部手势、位移与冷却计时状态
    public func reset() {
        gesture = nil
        displaced.removeAll(keepingCapacity: true)
        lastSwitchTimestamp = -.infinity
        lastSpaceSwitchDirection = nil
        lastDiscreteWheelTimestamp = -.infinity
        lastSameDirectionWheelTimestamp = -.infinity
        lastAppStepTimestamp = -.infinity
    }

    /// 暂停或重装监听时放弃累计位移。恢复后只透传未抬手的余帧，新的起手立即可用。
    func interrupt() {
        let previous = gesture
        let previousDisplaced = displaced
        let wheelTimestamp = lastDiscreteWheelTimestamp
        reset()
        displaced = previousDisplaced
        // 暂停前已处理的物理滚轮仍可能收到平滑工具的延迟回声。
        lastDiscreteWheelTimestamp = wheelTimestamp
        if let previous, !previous.ended {
            gesture = Gesture(target: .passThrough, lastTimestamp: previous.lastTimestamp, source: previous.source)
        }
    }

    /// 结束应用切换会话后抑制当前手势余帧，直到抬手、新起手或出现空闲间隔
    public func resetAppSwitchState() {
        if gesture?.target == .app { gesture?.target = .suppressed }
        lastAppStepTimestamp = -.infinity
    }

    /// 分项关闭时丢弃未结算的桌面位移，继续透传余帧；不打断另一项的选取或滚轮去重。
    func resetSpaceSwitchState() {
        if let current = gesture, current.target == .space {
            gesture = Gesture(
                target: .passThrough,
                lastTimestamp: current.lastTimestamp,
                source: current.source,
                ended: current.ended
            )
        }
        lastSwitchTimestamp = -.infinity
        lastSpaceSwitchDirection = nil
        lastSameDirectionWheelTimestamp = -.infinity
    }

    /// 根据当前采样与配置快照输出本帧滚动决策
    public func process(_ sample: ScrollSample, config: RecognizerConfig) -> ScrollDecision {
        guard config.isEnabled else {
            interrupt()
            return .passThrough
        }
        let target = target(for: sample, config: config)
        let (dx, dy) = normalizedDeltas(for: sample)
        if sample.isContinuous {
            return processContinuousGesture(sample, target: target, dx: dx, dy: dy, config: config)
        }
        guard sample.isInMenuBar || sample.isAppSwitchSessionActive, target != .passThrough else {
            return .passThrough
        }
        return processDiscreteWheel(sample: sample, target: target, deltaX: dx, deltaY: dy, config: config)
    }

    // MARK: - 统一方向归一化与映射

    private func displace(_ source: ScrollSource, at time: TimeInterval) {
        if displaced.count == Constants.maxDisplacedSources { displaced.removeFirst() }
        displaced.append((source, time))
    }

    private func target(for sample: ScrollSample, config: RecognizerConfig) -> Target {
        if sample.bypassKeyHeld && !sample.isAppSwitchSessionActive { return .passThrough }
        if (sample.appSwitchTriggerHeld || sample.isAppSwitchSessionActive) && config.enableAppSwitching {
            return .app
        }
        return config.enableSpaceSwitching && sample.spaceTriggerMatched ? .space : .passThrough
    }

    /// 判断是否为真实硬件触控板/妙控鼠标手势（排除用户态软件合成的带相位平滑滚轮事件）
    private func isRealTrackpadSample(_ sample: ScrollSample) -> Bool {
        sample.isContinuous
            && !sample.isSyntheticEvent
            && (sample.phaseRaw != 0 || sample.momentumPhaseRaw != 0)
    }

    /// 统一归一化滚动增量
    private func normalizedDeltas(for sample: ScrollSample) -> (x: Double, y: Double) {
        let hasPrimaryDelta =
            abs(sample.scrollingDeltaX) > TopSwitchConstants.scrollDeltaEpsilon
            || abs(sample.scrollingDeltaY) > TopSwitchConstants.scrollDeltaEpsilon
        let rawX = hasPrimaryDelta ? sample.scrollingDeltaX : sample.fixedPtDeltaX
        let rawY = hasPrimaryDelta ? sample.scrollingDeltaY : sample.fixedPtDeltaY

        let sign: Double = (isRealTrackpadSample(sample) && sample.isDirectionInvertedFromDevice) ? -1.0 : 1.0
        return (rawX * sign, rawY * sign)
    }

    @inline(__always)
    private func isDirectionInverted(
        axis: ScrollAxis,
        trackpad: Bool,
        wheelV: Bool,
        wheelH: Bool,
        swipeV: Bool,
        swipeH: Bool
    ) -> Bool {
        switch (trackpad, axis) {
        case (false, .vertical): return wheelV
        case (false, .horizontal): return wheelH
        case (true, .vertical): return swipeV
        case (true, .horizontal): return swipeH
        }
    }

    private func resolveSpaceDirection(
        dominant: Double,
        axis: ScrollAxis,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> SpaceDirection {
        let inverted = isDirectionInverted(
            axis: axis,
            trackpad: isPhasedTrackpad,
            wheelV: config.invertWheelVertical,
            wheelH: config.invertWheelHorizontal,
            swipeV: config.invertSwipeVertical,
            swipeH: config.invertSwipeHorizontal
        )
        return (dominant > 0) != inverted ? .left : .right
    }

    private func resolveAppSwitchDirection(
        dominant: Double,
        axis: ScrollAxis,
        isPhasedTrackpad: Bool,
        config: RecognizerConfig
    ) -> AppSwitchDirection {
        let inverted = isDirectionInverted(
            axis: axis,
            trackpad: isPhasedTrackpad,
            wheelV: config.invertAppSwitchWheelVertical,
            wheelH: config.invertAppSwitchWheelHorizontal,
            swipeV: config.invertAppSwitchSwipeVertical,
            swipeH: config.invertAppSwitchSwipeHorizontal
        )
        return (dominant > 0) != inverted ? .previous : .next
    }

    // MARK: - 离散滚轮

    private func processDiscreteWheel(
        sample: ScrollSample,
        target: Target,
        deltaX: Double,
        deltaY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        let axis: ScrollAxis
        let dominant: Double
        if abs(deltaY) >= abs(deltaX) {
            axis = .vertical
            dominant = deltaY
        } else {
            guard abs(deltaX) >= Constants.discreteHorizontalMinDelta else {
                return .passThrough
            }
            axis = .horizontal
            dominant = deltaX
        }
        guard abs(dominant) >= Constants.discreteDominantMinDelta else {
            return .passThrough
        }

        // 刻度不继承连续位移或惯性，也不能解除窗口内已透传的滚动归属。
        if gesture?.target != .passThrough { gesture = nil }
        lastDiscreteWheelTimestamp = sample.timestamp

        if target == .app {
            guard sample.timestamp - lastAppStepTimestamp >= Constants.appWheelDebounceSeconds else {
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

        return processDiscreteSpaceWheel(sample: sample, dominant: dominant, axis: axis, config: config)
    }

    private func processDiscreteSpaceWheel(
        sample: ScrollSample,
        dominant: Double,
        axis: ScrollAxis,
        config: RecognizerConfig
    ) -> ScrollDecision {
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

        if let lastDir = lastSpaceSwitchDirection, direction != lastDir {
            let withinWeakGuard =
                elapsed < max(config.wheelCooldownSeconds, Constants.oppositeReboundGuardSeconds)
                && abs(dominant) < Constants.weakReboundMaxDelta
            let hadSameDirectionBurst = lastSameDirectionWheelTimestamp > lastSwitchTimestamp
            let withinBurstDetentGuard =
                hadSameDirectionBurst
                && (sample.timestamp - lastSameDirectionWheelTimestamp) < Constants.burstDetentGuardSeconds
                && abs(dominant) <= Constants.burstDetentMaxDelta
            if withinWeakGuard || withinBurstDetentGuard {
                return config.consumeScrollEvent ? .consumeOnly : .passThrough
            }
        }

        lastSwitchTimestamp = sample.timestamp
        lastSameDirectionWheelTimestamp = sample.timestamp
        lastSpaceSwitchDirection = direction
        return .switchSpace(direction, consume: config.consumeScrollEvent)
    }

    // MARK: - 连续手势和软件平滑滚动

    private func processContinuousGesture(
        _ sample: ScrollSample,
        target: Target,
        dx: Double,
        dy: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        let flags = ContinuousFrameFlags(sample: sample)

        if let displacedDecision = handleDisplacedSource(sample, flags: flags) {
            return displacedDecision
        }

        let isPhasedEcho =
            sample.isSyntheticEvent && !flags.phaseless && !flags.momentum
            && sample.timestamp - lastDiscreteWheelTimestamp < Constants.continuousMinimumCooldown
        if let echoDecision = handleCompetingPhasedEcho(
            sample, target: target, flags: flags, isPhasedEcho: isPhasedEcho, config: config
        ) {
            return echoDecision
        }

        activateGestureIfNeeded(sample, target: target, flags: flags, isPhasedEcho: isPhasedEcho, config: config)

        // 平滑工具与硬件可能交错。旧来源的位移、抬手和惯性都不能改变当前手势。
        guard var current = gesture, current.source == sample.source else {
            return sample.isAppSwitchSessionActive ? .consumeOnly : .passThrough
        }

        let decision = evaluateActiveGesture(
            &current, sample: sample, target: target, dx: dx, dy: dy, flags: flags, config: config
        )
        finalizeGesture(current, flags: flags)
        return decision
    }

    private func handleDisplacedSource(
        _ sample: ScrollSample,
        flags: ContinuousFrameFlags
    ) -> ScrollDecision? {
        guard let index = displaced.firstIndex(where: { $0.source == sample.source }) else { return nil }
        if !flags.momentum && (flags.began || flags.isIdle(at: sample.timestamp, since: displaced[index].lastTimestamp))
        {
            displaced.remove(at: index)
            return nil
        }
        if flags.finished || flags.momentumFinished {
            displaced.remove(at: index)
        } else {
            displaced[index].lastTimestamp = sample.timestamp
        }
        return sample.isAppSwitchSessionActive ? .consumeOnly : .passThrough
    }

    private func handleCompetingPhasedEcho(
        _ sample: ScrollSample,
        target: Target,
        flags: ContinuousFrameFlags,
        isPhasedEcho: Bool,
        config: RecognizerConfig
    ) -> ScrollDecision? {
        guard isPhasedEcho, let current = gesture, !current.ended, current.source != sample.source else {
            return nil
        }
        // 真实手势已经开始，迟到的合成起手也不能清掉它的位移。
        if !flags.finished { displace(sample.source, at: sample.timestamp) }
        if sample.isAppSwitchSessionActive { return .consumeOnly }
        guard sample.isInMenuBar, target != .passThrough else { return .passThrough }
        return target == .space && !config.consumeScrollEvent ? .passThrough : .consumeOnly
    }

    private func activateGestureIfNeeded(
        _ sample: ScrollSample,
        target: Target,
        flags: ContinuousFrameFlags,
        isPhasedEcho: Bool,
        config: RecognizerConfig
    ) {
        guard !flags.momentum && (flags.began || flags.phaseless || sample.phaseRaw & PhaseMask.changed != 0) else {
            return
        }
        let shouldStartNew =
            flags.began
            || gesture == nil
            || gesture?.ended == true
            || flags.isIdle(at: sample.timestamp, since: gesture?.lastTimestamp ?? -.infinity)
        if shouldStartNew {
            if let current = gesture, current.source != sample.source, !current.ended {
                displace(current.source, at: current.lastTimestamp)
            }
            let eligible = sample.isInMenuBar || sample.isAppSwitchSessionActive
            var initial = eligible ? target : .passThrough
            if isPhasedEcho && initial != .passThrough {
                initial = initial == .space && !config.consumeScrollEvent ? .passThrough : .suppressed
            }
            gesture = Gesture(target: initial, lastTimestamp: sample.timestamp, source: sample.source)
        } else if gesture?.source != sample.source {
            // 未见起始帧时也记住被拦下的另一条滚动流，当前手势结束不能使它突然生效。
            displace(sample.source, at: sample.timestamp)
        }
    }

    private func evaluateActiveGesture(
        _ current: inout Gesture,
        sample: ScrollSample,
        target: Target,
        dx: Double,
        dy: Double,
        flags: ContinuousFrameFlags,
        config: RecognizerConfig
    ) -> ScrollDecision {
        current.lastTimestamp = sample.timestamp
        // 中途松键、换键或按下跳过键都不能使原来的手势改做其他用途。
        let leftBeforeActivation = current.target == .app && !sample.isInMenuBar && !sample.isAppSwitchSessionActive
        if current.target != .suppressed && (current.target != target || leftBeforeActivation) {
            current.target = .passThrough
        }

        guard current.target != .passThrough else { return .passThrough }
        let consume = current.target != .space || config.consumeScrollEvent
        let skip: ScrollDecision = consume ? .consumeOnly : .passThrough

        if current.target == .suppressed || flags.finished || flags.momentumFinished { return skip }
        if flags.momentum && (!sample.isSyntheticEvent || current.switched) { return skip }
        if flags.phaseless
            && sample.timestamp - lastDiscreteWheelTimestamp < Constants.discreteToPhaselessEchoWindow
        {
            current.x = 0
            current.y = 0
            return skip
        }
        if current.target == .space && current.switched { return skip }
        if flags.stationary || (dx == 0 && dy == 0) { return skip }

        current.accumulate(dx, dy, discardReversal: flags.phaseless || flags.momentum || current.switched)
        let trackpad = isRealTrackpadSample(sample)
        let axis: ScrollAxis = abs(current.x) >= abs(current.y) ? .horizontal : .vertical
        let dominant = axis == .horizontal ? current.x : current.y

        if current.target == .app {
            return evaluateAppSwitchStep(
                &current, sample: sample, dominant: dominant, axis: axis,
                trackpad: trackpad, momentum: flags.momentum, config: config, skip: skip
            )
        }
        return evaluateSpaceSwitchStep(
            &current, sample: sample, dominant: dominant, axis: axis,
            trackpad: trackpad, config: config, consume: consume, skip: skip
        )
    }

    private func evaluateAppSwitchStep(
        _ current: inout Gesture,
        sample: ScrollSample,
        dominant: Double,
        axis: ScrollAxis,
        trackpad: Bool,
        momentum: Bool,
        config: RecognizerConfig,
        skip: ScrollDecision
    ) -> ScrollDecision {
        let step: Double
        if trackpad {
            step = config.swipeThresholdPt
        } else if sample.isSyntheticEvent {
            let floor = momentum ? Constants.syntheticAppMomentumMinStepPt : Constants.syntheticAppActiveMinStepPt
            step = min(max(floor, config.swipeThresholdPt), Constants.syntheticWheelMaxThresholdPt)
        } else {
            step = max(
                Constants.smoothWheelAppMinStepPt, config.swipeThresholdPt * Constants.smoothWheelAppThresholdMultiplier
            )
        }
        guard abs(dominant) >= step else { return skip }

        // 只保留不足一步的位移，避免大幅滑动后停手仍继续跳选。
        let remainder = trackpad ? dominant.truncatingRemainder(dividingBy: step) : 0
        current.x = axis == .horizontal ? remainder : 0
        current.y = axis == .vertical ? remainder : 0
        if !trackpad && sample.timestamp - lastAppStepTimestamp < Constants.nonTrackpadAppPacingSeconds {
            return skip
        }
        current.switched = true
        lastAppStepTimestamp = sample.timestamp
        let direction = resolveAppSwitchDirection(
            dominant: dominant, axis: axis, isPhasedTrackpad: trackpad, config: config
        )
        return .stepAppSwitcher(direction, consume: true)
    }

    private func evaluateSpaceSwitchStep(
        _ current: inout Gesture,
        sample: ScrollSample,
        dominant: Double,
        axis: ScrollAxis,
        trackpad: Bool,
        config: RecognizerConfig,
        consume: Bool,
        skip: ScrollDecision
    ) -> ScrollDecision {
        let threshold =
            sample.isSyntheticEvent
            ? min(config.swipeThresholdPt, Constants.syntheticWheelMaxThresholdPt)
            : config.swipeThresholdPt
        guard abs(dominant) >= threshold else { return skip }

        let cooldown =
            trackpad
            ? Constants.continuousMinimumCooldown
            : max(Constants.continuousMinimumCooldown, config.wheelCooldownSeconds)
        guard sample.timestamp - lastSwitchTimestamp >= cooldown else { return skip }

        let direction = resolveSpaceDirection(
            dominant: dominant, axis: axis, isPhasedTrackpad: trackpad, config: config
        )
        if !trackpad,
            let lastDir = lastSpaceSwitchDirection,
            direction != lastDir,
            sample.timestamp - lastSwitchTimestamp < Constants.oppositeReboundGuardSeconds
        {
            current.x = 0
            current.y = 0
            return skip
        }
        current.switched = true
        lastSwitchTimestamp = sample.timestamp
        lastSpaceSwitchDirection = direction
        return .switchSpace(direction, consume: consume)
    }

    private func finalizeGesture(_ current: Gesture, flags: ContinuousFrameFlags) {
        if flags.momentumFinished || flags.cancelled {
            gesture = nil
            return
        }
        var updated = current
        if flags.finished {
            updated.ended = true
            updated.x = 0
            updated.y = 0
        }
        gesture = updated
    }
}
