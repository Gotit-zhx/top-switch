import AppKit
import SwiftUI
import TopSwitchCore

extension TopSwitchSettings {
    func triggerSummary(apps: Bool) -> String {
        let modifier = apps ? appSwitchModifier : spaceSwitchModifier
        let key = apps ? "shortcuts.app_trigger.subtitle" : "shortcuts.space_trigger.subtitle"
        guard !modifier.isEmpty else { return L10n.string(key + ".direct") }
        let name = modifier.keycapSymbols.count > 1 ? modifier.compactSymbols : modifier.displayName
        return L10n.format(key + ".modifier", name)
    }
}

/// 只保留练习状态，不连接系统切换器或全局事件监听。
@MainActor
final class GesturePreviewSession: ObservableObject {
    enum Mode {
        case spaces
        case apps
    }

    enum Feedback: Equatable {
        case idle
        case filtered
        case smooth
        case progress(Int)
        case space(SpaceDirection)
        case app(AppSwitchDirection)

        var offset: Int {
            switch self {
            case .space(let direction): return direction == .left ? -1 : 1
            case .app(let direction): return direction.stepOffset
            default: return 0
            }
        }
    }

    @Published var mode: Mode {
        didSet { if mode != oldValue { reset() } }
    }
    @Published private(set) var feedback: Feedback = .idle
    @Published private(set) var steps = 0
    @Published var isPointerInside = false
    private let recognizer = ScrollGestureRecognizer()
    private var switchedDuringSwipe = false

    init(mode: Mode = .spaces) {
        self.mode = mode
    }

    func reset() {
        recognizer.reset()
        switchedDuringSwipe = false
        if feedback != .idle { feedback = .idle }
        if steps != 0 { steps = 0 }
    }

    func receive(_ event: NSEvent, config: RecognizerConfig, at now: TimeInterval = MonotonicClock.uptimeSeconds()) {
        guard event.type == .scrollWheel else { return }
        let sample: ScrollSample
        if let cg = event.cgEvent {
            sample = ScrollFrame(cg).sample(
                at: now,
                spaceTriggerMatched: mode == .spaces,
                appSwitchTriggerHeld: mode == .apps
            )
        } else {
            sample = ScrollSample(
                timestamp: now,
                scrollingDeltaX: event.scrollingDeltaX,
                scrollingDeltaY: event.scrollingDeltaY,
                isContinuous: event.hasPreciseScrollingDeltas,
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                phaseRaw: UInt64(event.phase.rawValue),
                momentumPhaseRaw: UInt64(event.momentumPhase.rawValue),
                spaceTriggerMatched: mode == .spaces,
                appSwitchTriggerHeld: mode == .apps,
                isInMenuBar: true
            )
        }
        var simulated = config
        simulated.isEnabled = true
        simulated.enableSpaceSwitching = mode == .spaces
        simulated.enableAppSwitching = mode == .apps
        let decision = recognizer.process(sample, config: simulated)
        if !sample.isContinuous || event.phase == .began || event.phase == .mayBegin {
            switchedDuringSwipe = false
        }
        switch decision {
        case .switchSpace(let direction, _):
            switchedDuringSwipe = true
            steps += 1
            feedback = .space(direction)
        case .stepAppSwitcher(let direction, _):
            switchedDuringSwipe = true
            steps += 1
            feedback = .app(direction)
        case .consumeOnly, .passThrough:
            // 保留最近一次有效操作的结果，抬手及随后的惯性不覆盖它。
            guard !switchedDuringSwipe,
                event.momentumPhase.isEmpty,
                event.phase.isDisjoint(with: [.ended, .cancelled, .stationary, .mayBegin])
            else {
                return
            }
            guard
                sample.scrollingDeltaX != 0 || sample.scrollingDeltaY != 0
                    || sample.fixedPtDeltaX != 0 || sample.fixedPtDeltaY != 0
            else {
                return
            }
            let next: Feedback
            if !sample.isContinuous {
                next = .filtered
            } else if sample.isSyntheticEvent || event.phase.isEmpty {
                next = .smooth
            } else if recognizer.pendingSwipeDistance >= simulated.swipeThresholdPt {
                next = .filtered
            } else {
                next = .progress(Int(recognizer.pendingSwipeDistance))
            }
            if feedback != next { feedback = next }
        }
    }
}

/// 使用局部视图的响应链。滚动从外部开始或指针离开时由外层表单继续处理。
final class GesturePreviewPad: NSView {
    private enum Capture {
        case idle
        case swipe
        case momentum
    }

    var receive: ((NSEvent) -> Void)?
    private var capture: Capture = .idle

    override func scrollWheel(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else {
            capture = .idle
            super.scrollWheel(with: event)
            return
        }
        if event.phase == .began || event.phase == .mayBegin {
            capture = .swipe
        }
        let wheel = event.phase.isEmpty && event.momentumPhase.isEmpty
        let tail = capture == .momentum && !event.momentumPhase.isEmpty
        guard wheel || capture == .swipe || tail else {
            capture = .idle
            super.scrollWheel(with: event)
            return
        }
        receive?(event)
        if wheel || event.phase == .cancelled || event.momentumPhase == .ended {
            capture = .idle
        } else if event.phase == .ended {
            capture = .momentum
        }
    }
}

private struct PreviewInput: NSViewRepresentable {
    let receive: (NSEvent) -> Void

    func makeNSView(context: Context) -> GesturePreviewPad {
        GesturePreviewPad()
    }

    func updateNSView(_ view: GesturePreviewPad, context: Context) {
        view.receive = receive
    }
}

struct GesturePreviewSection: View {
    @ObservedObject var settings: TopSwitchSettings
    let preferApps: Bool
    @StateObject private var session: GesturePreviewSession
    @Environment(\.interfaceDisplay) private var display

    init(settings: TopSwitchSettings, preferApps: Bool = false) {
        self.settings = settings
        self.preferApps = preferApps
        let apps = settings.enableAppSwitching && (preferApps || !settings.enableSpaceSwitching)
        _session = StateObject(wrappedValue: GesturePreviewSession(mode: apps ? .apps : .spaces))
    }

    private var spaces: Bool { session.mode == .spaces }

    private var outline: Color {
        if display.highContrast { return .primary }
        if session.isPointerInside { return .accentColor }
        return Color(nsColor: .tertiaryLabelColor)
    }

    private var result: String {
        switch session.feedback {
        case .idle: return L10n.string("preview.prompt")
        case .space(let direction): return direction.displayName
        case .app(let direction):
            return L10n.string(direction == .previous ? "direction.app.previous" : "direction.app.next")
        case .filtered: return L10n.string(spaces ? "preview.wait" : "preview.wait_app")
        case .smooth: return L10n.string("preview.smooth")
        case .progress: return L10n.string("preview.short")
        }
    }

    private var detail: String {
        switch session.feedback {
        case .idle:
            let modifier = spaces ? settings.spaceSwitchModifier : settings.appSwitchModifier
            return modifier.isEmpty
                ? L10n.string("preview.direct")
                : L10n.format("preview.trigger", modifier.compactSymbols)
        case .progress(let distance):
            return L10n.format("preview.progress", distance, Int(settings.swipeThresholdPt))
        case .filtered where spaces:
            return L10n.format(
                "preview.cooldown_detail",
                L10n.string("sensitivity.cooldown.title"),
                Int((settings.wheelCooldownSeconds * 1000).rounded())
            )
        case .space, .app:
            let active = spaces ? settings.enableSpaceSwitching : settings.enableAppSwitching
            guard active else { return L10n.string("preview.disabled") }
            let blocked = SwitchingStatus.blockedTriggers(in: settings)
            if spaces ? blocked.spaces : blocked.apps { return L10n.string("status.conflict") }
            return settings.triggerSummary(apps: !spaces)
        case .smooth, .filtered:
            return L10n.format("preview.count", session.steps)
        }
    }

    var body: some View {
        Section { content }
            .onChange(of: settings.swipeThresholdPt) { _ in session.reset() }
            .onChange(of: settings.wheelCooldownSeconds) { _ in session.reset() }
            .onChange(of: preferApps) { apps in
                // 诊断可能晚于首帧完成，用户开始试滑后不再替换练习目标。
                if apps, settings.enableAppSwitching, session.feedback == .idle { session.mode = .apps }
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                SettingsRowIcon(symbol: "hand.draw")
                Text(L10n.string("preview.title"))
                Spacer(minLength: 0)
                Picker(L10n.string("preview.title"), selection: $session.mode) {
                    Text(L10n.string("tab.spaces")).tag(GesturePreviewSession.Mode.spaces)
                    Text(L10n.string("tab.app_switcher")).tag(GesturePreviewSession.Mode.apps)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel(L10n.string("preview.title"))
                .accessibilityIdentifier("preview.mode.picker")
                .frame(maxWidth: 176)

                Button(action: session.reset) {
                    Label(L10n.string("preview.reset"), systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly)
                        .frame(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help(L10n.string("preview.reset"))
                .accessibilityIdentifier("preview.reset")
                .disabled(session.feedback == .idle)
            }
            pad
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
    }

    private var spokenResult: String {
        if session.feedback == .idle { return detail }
        if session.feedback.offset == 0 {
            return L10n.format("preview.spoken_status", result, detail)
        }
        return L10n.format("preview.spoken_step", result, L10n.format("preview.count", session.steps), detail)
    }

    private var pad: some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
        return HStack(spacing: DesignTokens.Spacing.xxl) {
            VStack(spacing: DesignTokens.Spacing.xs) {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    ForEach(-1...1, id: \.self) { index in
                        let selected = index == session.feedback.offset
                        let symbol =
                            spaces
                            ? (selected ? "rectangle.topthird.inset.filled" : "rectangle")
                            : (selected ? "app.fill" : "app")
                        Image(systemName: symbol)
                            .font(selected ? .title.weight(.medium) : .title3)
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            .frame(width: 28, height: 30)
                    }
                }
                if case .progress(let distance) = session.feedback {
                    ProgressView(value: Double(distance), total: settings.swipeThresholdPt)
                        .progressViewStyle(.linear)
                        .frame(width: 88)
                }
            }
            .animation(
                display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.quick),
                value: session.feedback.offset
            )

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    Text(result)
                        .font(.body.weight(.medium))
                    if session.feedback.offset != 0 {
                        Text(L10n.format("preview.step_multiplier", session.steps))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Text(session.feedback == .idle ? L10n.string("preview.help") : detail)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.Spacing.xxl)
        .padding(.vertical, DesignTokens.Spacing.md)
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(
            Color(nsColor: display.reduceTransparency ? .textBackgroundColor : .controlBackgroundColor),
            in: shape
        )
        .overlay(
            shape.strokeBorder(outline, style: StrokeStyle(lineWidth: display.highContrast ? 2 : 1, dash: [5, 3]))
        )
        .overlay {
            PreviewInput { event in session.receive(event, config: settings.configSnapshot()) }
        }
        .onHover { inside in
            if session.isPointerInside != inside { session.isPointerInside = inside }
        }
        .help(detail)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("preview.prompt"))
        .accessibilityValue(spokenResult)
        .accessibilityHint(L10n.string("preview.help"))
        .accessibilityIdentifier("preview.pad")
    }
}
