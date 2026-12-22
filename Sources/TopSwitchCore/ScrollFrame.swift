import AppKit
import CoreGraphics

/// 两个监听层和设置页共用同一套 Quartz 字段。全局回调不创建 NSEvent。
package struct ScrollFrame: Equatable {
    // Quartz 没有公开对应 NSEvent.isDirectionInvertedFromDevice 的命名字段。
    private static let invertedField = CGEventField(rawValue: 137)

    // 去重和窗口内透传通常只需要阶段信息，不读取位移或方向字段。
    struct Header: Equatable {
        let phase: NSEvent.Phase
        let momentum: NSEvent.Phase
        let continuous: Bool

        init(_ event: CGEvent) {
            phase = ScrollFrame.scrollPhase(event.getIntegerValueField(.scrollWheelEventScrollPhase))
            momentum = ScrollFrame.momentumPhase(event.getIntegerValueField(.scrollWheelEventMomentumPhase))
            // 某些驱动只写阶段。误当成逐格滚轮会丢失窗口起点，并在惯性时连切。
            continuous =
                !phase.isEmpty || !momentum.isEmpty
                || event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        }
    }

    let header: Header
    let sourcePID: Int64
    let inverted: Bool
    let delta: CGPoint

    package init(_ event: CGEvent) {
        self.init(event, header: Header(event))
    }

    init(_ event: CGEvent, header: Header) {
        self.header = header
        sourcePID = event.getIntegerValueField(.eventSourceUnixProcessID)
        inverted = Self.invertedField.map { event.getIntegerValueField($0) != 0 } ?? false
        delta = Self.readDelta(event, continuous: header.continuous)
    }

    private static func readDelta(_ event: CGEvent, continuous: Bool) -> CGPoint {
        // 每次取同一单位的一对轴，避免把另一单位的水平噪声加到垂直滚动上。
        func pair(_ x: CGEventField, _ y: CGEventField) -> CGPoint? {
            let dx = event.getDoubleValueField(x)
            let dy = event.getDoubleValueField(y)
            guard dx.isFinite, dy.isFinite, max(abs(dx), abs(dy)) > TopSwitchConstants.scrollDeltaEpsilon else {
                return nil
            }
            return CGPoint(x: dx, y: dy)
        }
        // 离散刻度优先读未加速的原始量。连续手势的阈值以点为单位，不可用原始刻度替换。
        if !continuous, let raw = pair(.scrollWheelEventRawDeltaAxis2, .scrollWheelEventRawDeltaAxis1) {
            return raw
        }
        if let points = pair(.scrollWheelEventPointDeltaAxis2, .scrollWheelEventPointDeltaAxis1) {
            return points
        }
        if continuous,
            let precise = pair(.scrollWheelEventAcceleratedDeltaAxis2, .scrollWheelEventAcceleratedDeltaAxis1)
        {
            return precise
        }
        return pair(.scrollWheelEventDeltaAxis2, .scrollWheelEventDeltaAxis1)
            ?? pair(.scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis1) ?? .zero
    }

    package func sample(
        at time: TimeInterval,
        spaceTriggerMatched: Bool,
        appSwitchTriggerHeld: Bool,
        bypassKeyHeld: Bool = false,
        isInMenuBar: Bool = true,
        isAppSwitchSessionActive: Bool = false
    ) -> ScrollSample {
        ScrollSample(
            timestamp: time,
            scrollingDeltaX: delta.x,
            scrollingDeltaY: delta.y,
            isContinuous: header.continuous,
            isDirectionInvertedFromDevice: inverted,
            phaseRaw: UInt64(header.phase.rawValue),
            momentumPhaseRaw: UInt64(header.momentum.rawValue),
            sourcePID: sourcePID,
            spaceTriggerMatched: spaceTriggerMatched,
            appSwitchTriggerHeld: appSwitchTriggerHeld,
            bypassKeyHeld: bypassKeyHeld,
            isInMenuBar: isInMenuBar,
            isAppSwitchSessionActive: isAppSwitchSessionActive
        )
    }

    // CGEvent 两个字段的原始值与 NSEvent.Phase 不同，例如 CG 的 changed=2 在 AppKit 中是 stationary。
    // 只换算字段，不在高频回调中创建 NSEvent。
    static func scrollPhase(_ raw: Int64) -> NSEvent.Phase {
        switch CGScrollPhase(rawValue: UInt32(truncatingIfNeeded: raw)) {
        case .began: return .began
        case .changed: return .changed
        case .ended: return .ended
        case .cancelled: return .cancelled
        case .mayBegin: return .mayBegin
        default: return []
        }
    }

    static func momentumPhase(_ raw: Int64) -> NSEvent.Phase {
        switch CGMomentumScrollPhase(rawValue: UInt32(truncatingIfNeeded: raw)) {
        case .begin: return .began
        case .continuous: return .changed
        case .end: return .ended
        default: return []
        }
    }
}

/// 每条 HID 记录最多抵消一个 Session 副本。只保留值，不持有事件或改写第三方标记。
struct ScrollDeliveryHistory {
    enum Key: Equatable {
        case timed(CGEventTimestamp, ScrollFrame.Header)
        case untimed(ScrollFrame, CGPoint, CGEventFlags)

        init(_ event: CGEvent, header: ScrollFrame.Header) {
            // 位移、方向和来源进程可能被重写。相同时间戳仍要区分起手、移动和惯性。
            let timestamp = event.timestamp
            if timestamp != 0 {
                self = .timed(timestamp, header)
            } else {
                self = .untimed(ScrollFrame(event, header: header), event.location, event.flags)
            }
        }
    }

    private var entries = [(key: Key, received: TimeInterval)?](repeating: nil, count: 64)
    private var next = 0

    mutating func record(_ key: Key, at now: TimeInterval) {
        entries[next] = (key, now)
        next = (next + 1) % entries.count
    }

    mutating func takeCopy(_ key: Key, at now: TimeInterval) -> Bool {
        // 无时戳时仅在两层紧邻且内容、位置和按键都一致时匹配。
        let maxAge: TimeInterval
        switch key {
        case .untimed: maxAge = 0.012
        case .timed: maxAge = 0.5
        }
        var index = next
        for _ in entries.indices {
            index = index == 0 ? entries.count - 1 : index - 1
            guard let entry = entries[index] else { continue }
            if now - entry.received > maxAge { break }
            guard entry.key == key else { continue }
            entries[index] = nil
            return true
        }
        return false
    }
}
