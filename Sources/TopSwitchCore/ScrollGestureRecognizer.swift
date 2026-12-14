import Foundation

/// 仅以事件携带的信息区分输入流，不枚举或保存设备。
enum ScrollSource: Equatable, Sendable {
    case touch, smoothWheel, software(Int64)

    init(pid: Int64, phased: Bool) {
        self = pid != 0 ? .software(pid) : (phased ? .touch : .smoothWheel)
    }
}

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
    let source: ScrollSource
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
        sourcePID: Int64 = 0,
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
        self.isSyntheticEvent = isSyntheticEvent || sourcePID != 0
        source = isSyntheticEvent ? .software(sourcePID)
            : ScrollSource(pid: sourcePID, phased: phaseRaw != 0 || momentumPhaseRaw != 0)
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

    private var gesture: Gesture?
    // 多个平滑进程可能交错转发。只保留被替代的来源和余帧边界，不恢复旧目标或位移。
    private var displaced: [(source: ScrollSource, lastTimestamp: TimeInterval)] = []

    private var lastSwitchTimestamp: TimeInterval = -.infinity
    private var lastSpaceSwitchDirection: SpaceDirection?
    private var lastDiscreteWheelTimestamp: TimeInterval = -.infinity
    private var lastSameDirectionWheelTimestamp: TimeInterval = -.infinity
    private var lastAppStepTimestamp: TimeInterval = -.infinity

    /// 无相位连续滚轮流的两次手势空闲重置间隔
    private let phaselessResetGap: TimeInterval = 0.30
    /// 有相位的手势允许中途停顿。仅在长时间没有任何帧、又只收到 changed 时推断新起手。
    private let phasedResetGap: TimeInterval = 0.80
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

    private func displace(_ source: ScrollSource, at time: TimeInterval) {
        if displaced.count == 8 { displaced.removeFirst() }
        displaced.append((source, time))
    }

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

    func hasRecentGesture(at now: TimeInterval) -> Bool {
        guard let gesture, !gesture.ended else { return false }
        return now - gesture.lastTimestamp <= phasedResetGap
    }

    /// 已透传的连续手势可跳过窗口内后续 .changed 帧的解析。
    public var isTrackingOutsideMenuBarGesture: Bool {
        guard let gesture else { return false }
        return gesture.target == .passThrough && !gesture.ended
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

    public func resetAppSwitchState() {
        // 保留本次手势的边界，直至抬手、新起手或滚动出现空闲间隔。
        if gesture?.target == .app { gesture?.target = .suppressed }
        lastAppStepTimestamp = -.infinity
    }

    /// 分项关闭时丢弃未结算的桌面位移，继续透传余帧；不打断另一项的选取或滚轮去重。
    func resetSpaceSwitchState() {
        if let current = gesture, current.target == .space {
            gesture = Gesture(target: .passThrough, lastTimestamp: current.lastTimestamp,
                              source: current.source, ended: current.ended)
        }
        lastSwitchTimestamp = -.infinity
        lastSpaceSwitchDirection = nil
        lastSameDirectionWheelTimestamp = -.infinity
    }

    private func target(for sample: ScrollSample, config: RecognizerConfig) -> Target {
        if sample.bypassKeyHeld && !sample.isAppSwitchSessionActive { return .passThrough }
        if sample.optionKeyHeld || sample.isAppSwitchSessionActive {
            if config.optionScrollSwitchesApps { return .app }
            if config.bypassWithOptionKey { return .passThrough }
        }
        return config.enableSpaceSwitching && sample.spaceTriggerMatched ? .space : .passThrough
    }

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

    // MARK: - 离散滚轮

    private func processDiscreteWheel(
        sample: ScrollSample,
        target: Target,
        deltaX: Double,
        deltaY: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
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

        // 刻度不继承连续位移或惯性，也不能解除窗口内已透传的滚动归属。
        if gesture?.target != .passThrough { gesture = nil }
        lastDiscreteWheelTimestamp = sample.timestamp
        if target == .app {
            guard sample.timestamp - lastAppStepTimestamp >= appWheelDebounceSeconds else {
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

    // MARK: - 连续手势和软件平滑滚动

    private func processContinuousGesture(
        _ sample: ScrollSample,
        target: Target,
        dx: Double,
        dy: Double,
        config: RecognizerConfig
    ) -> ScrollDecision {
        let momentum = sample.momentumPhaseRaw != 0
        let phaseless = !momentum && sample.phaseRaw == 0
        let began = sample.phaseRaw & (PhaseMask.began | PhaseMask.mayBegin) != 0
        let finished = sample.phaseRaw & (PhaseMask.ended | PhaseMask.cancelled) != 0
        let momentumFinished = sample.momentumPhaseRaw & (PhaseMask.ended | PhaseMask.cancelled) != 0
        let changed = sample.phaseRaw == PhaseMask.changed
        func idle(since lastTimestamp: TimeInterval) -> Bool {
            let gap = sample.timestamp - lastTimestamp
            return (phaseless && gap > phaselessResetGap) || (changed && gap > phasedResetGap)
        }

        // 另一个来源起手后，当前来源的旧窗口手势仍须透传，直到抬手、再次起手或空闲。
        if let i = displaced.firstIndex(where: { $0.source == sample.source }) {
            if !momentum && (began || idle(since: displaced[i].lastTimestamp)) {
                displaced.remove(at: i)
            } else {
                if finished || momentumFinished { displaced.remove(at: i) }
                else { displaced[i].lastTimestamp = sample.timestamp }
                return sample.isAppSwitchSessionActive ? .consumeOnly : .passThrough
            }
        }

        // 同一刻度也可能被工具重新包装成带 began / changed / 惯性的完整手势。
        // 只在紧随刻度的起点拦下整段回声，避免它在松开触发键后接管另一项切换。
        let phasedEcho = sample.isSyntheticEvent && !phaseless && !momentum
            && sample.timestamp - lastDiscreteWheelTimestamp < continuousMinimumCooldown
        if phasedEcho, let current = gesture, !current.ended, current.source != sample.source {
            // 真实手势已经开始，迟到的合成起手也不能清掉它的位移。
            if !finished { displace(sample.source, at: sample.timestamp) }
            if sample.isAppSwitchSessionActive { return .consumeOnly }
            guard sample.isInMenuBar, target != .passThrough else { return .passThrough }
            return target == .space && !config.consumeScrollEvent ? .passThrough : .consumeOnly
        }
        // 只允许有起点的合成平滑滚轮通过惯性补触发。丢失 began 的驱动仍可从 changed 起手。
        if !momentum && (began || phaseless || sample.phaseRaw & PhaseMask.changed != 0) {
            if began || gesture == nil || gesture?.ended == true || idle(since: gesture?.lastTimestamp ?? -.infinity) {
                if let current = gesture, current.source != sample.source, !current.ended {
                    displace(current.source, at: current.lastTimestamp)
                }
                let eligible = sample.isInMenuBar || sample.isAppSwitchSessionActive
                var initial = eligible ? target : .passThrough
                if phasedEcho && initial != .passThrough {
                    initial = initial == .space && !config.consumeScrollEvent ? .passThrough : .suppressed
                }
                gesture = Gesture(target: initial, lastTimestamp: sample.timestamp, source: sample.source)
            } else if gesture?.source != sample.source {
                // 未见起始帧时也记住被拦下的另一条滚动流，当前手势结束不能使它突然生效。
                displace(sample.source, at: sample.timestamp)
            }
        }
        // 平滑工具与硬件可能交错。旧来源的位移、抬手和惯性都不能改变当前手势。
        guard var current = gesture, current.source == sample.source else {
            return sample.isAppSwitchSessionActive ? .consumeOnly : .passThrough
        }

        current.lastTimestamp = sample.timestamp
        // 中途松键、换键或按下跳过键都不能使原来的手势改做其他用途。
        let leftBeforeActivation = current.target == .app && !sample.isInMenuBar && !sample.isAppSwitchSessionActive
        if current.target != .suppressed && (current.target != target || leftBeforeActivation) {
            current.target = .passThrough
        }

        defer {
            if momentumFinished || sample.phaseRaw & PhaseMask.cancelled != 0 {
                gesture = nil
            } else {
                if finished {
                    current.ended = true
                    current.x = 0
                    current.y = 0
                }
                gesture = current
            }
        }
        guard current.target != .passThrough else { return .passThrough }
        let consume = current.target != .space || config.consumeScrollEvent
        let skip: ScrollDecision = consume ? .consumeOnly : .passThrough
        if current.target == .suppressed || finished || momentumFinished { return skip }
        if momentum && (!sample.isSyntheticEvent || current.switched) { return skip }
        if phaseless && sample.timestamp - lastDiscreteWheelTimestamp < discreteToPhaselessEchoWindow {
            current.x = 0
            current.y = 0
            return skip
        }
        if current.target == .space && current.switched { return skip }
        if sample.phaseRaw & PhaseMask.stationary != 0 || (dx == 0 && dy == 0) { return skip }

        current.accumulate(dx, dy, discardReversal: phaseless || momentum || current.switched)
        let trackpad = isRealTrackpadSample(sample)
        let axis: ScrollAxis = abs(current.x) >= abs(current.y) ? .horizontal : .vertical
        let dominant = axis == .horizontal ? current.x : current.y

        if current.target == .app {
            let step: Double
            if trackpad {
                step = config.swipeThresholdPt
            } else if sample.isSyntheticEvent {
                step = min(max(momentum ? 12.0 : 14.0, config.swipeThresholdPt), syntheticWheelMaxThresholdPt)
            } else {
                step = max(34.0, config.swipeThresholdPt * 1.5)
            }
            guard abs(dominant) >= step else { return skip }
            // 只保留不足一步的位移，避免大幅滑动后停手仍继续跳选。
            let remainder = trackpad ? dominant.truncatingRemainder(dividingBy: step) : 0
            current.x = axis == .horizontal ? remainder : 0
            current.y = axis == .vertical ? remainder : 0
            if !trackpad && sample.timestamp - lastAppStepTimestamp < 0.09 { return skip }
            current.switched = true
            lastAppStepTimestamp = sample.timestamp
            let direction = resolveAppSwitchDirection(
                dominant: dominant, axis: axis, isPhasedTrackpad: trackpad, config: config
            )
            return .stepAppSwitcher(direction, consume: true)
        }

        let threshold = sample.isSyntheticEvent
            ? min(config.swipeThresholdPt, syntheticWheelMaxThresholdPt)
            : config.swipeThresholdPt
        guard abs(dominant) >= threshold else { return skip }
        let cooldown = trackpad ? continuousMinimumCooldown : max(continuousMinimumCooldown, config.wheelCooldownSeconds)
        guard sample.timestamp - lastSwitchTimestamp >= cooldown else { return skip }

        let direction = resolveSpaceDirection(
            dominant: dominant, axis: axis, isPhasedTrackpad: trackpad, config: config
        )
        if !trackpad, let lastDir = lastSpaceSwitchDirection,
           direction != lastDir,
           sample.timestamp - lastSwitchTimestamp < oppositeReboundGuardSeconds {
            current.x = 0
            current.y = 0
            return skip
        }
        current.switched = true
        lastSwitchTimestamp = sample.timestamp
        lastSpaceSwitchDirection = direction
        return .switchSpace(direction, consume: consume)
    }
}
