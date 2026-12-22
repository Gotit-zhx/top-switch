import AppKit
import Combine
import SwiftUI
import TopSwitchCore

/// 当前正在录制的快捷键项
enum ShortcutRecordingTarget: Equatable {
    case spaceSwitchModifier
    case appSwitchModifier
    case scrollBypassModifier
    case appSwitchCancelKey
    case globalSettingsHotKey
}

/// 独立封装本地事件监听令牌，避免 `@MainActor` 控制器析构期触发 StrictConcurrency 告警。
private final class LocalEventMonitorBox: @unchecked Sendable {
    var monitor: Any?

    deinit {
        remove()
    }

    func replace(with next: Any?) {
        remove()
        monitor = next
    }

    func remove() {
        if let existing = monitor {
            NSEvent.removeMonitor(existing)
            monitor = nil
        }
    }
}

/// 快捷键录制与冲突校验状态控制器（零 @State 宏，供 SwiftUI 通过 @ObservedObject 绑定）
@MainActor
final class ShortcutRecorderController: ObservableObject {
    @Published var activeTarget: ShortcutRecordingTarget?
    @Published var liveModifierPreview: ModifierKeyMask = []
    @Published var feedbackTarget: ShortcutRecordingTarget?
    @Published var feedbackResult: ShortcutConflictResult = .ok

    private let monitorBox = LocalEventMonitorBox()
    private var peakModifiers: ModifierKeyMask = []
    private weak var settings: TopSwitchSettings?
    private var onSuspendGlobalHotKey: ((Bool) -> Void)?
    var tryRegisterSettingsHotKey: ((KeyCombo) -> Bool)?
    private var enabledSubscription: AnyCancellable?

    func attach(settings: TopSwitchSettings, onSuspendGlobalHotKey: ((Bool) -> Void)?) {
        self.settings = settings
        self.onSuspendGlobalHotKey = onSuspendGlobalHotKey
        enabledSubscription = settings.$enableSettingsHotKey.dropFirst().sink { [weak self] enabled in
            guard !enabled, let self else { return }
            if self.activeTarget == .globalSettingsHotKey { self.stopRecording(resumeHotKey: false) }
            if self.feedbackTarget == .globalSettingsHotKey { self.clearFeedback() }
        }
    }

    func toggleRecording(for target: ShortcutRecordingTarget) {
        if activeTarget == target {
            stopRecording()
        } else {
            startRecording(for: target)
        }
    }

    func startRecording(for target: ShortcutRecordingTarget) {
        stopRecording()
        activeTarget = target
        liveModifierPreview = []
        peakModifiers = []
        if feedbackTarget == target {
            feedbackResult = .ok
            feedbackTarget = nil
        }
        onSuspendGlobalHotKey?(true)

        let monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .flagsChanged, .leftMouseUp, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            return self.handleLocalEvent(event)
        }
        monitorBox.replace(with: monitor)
    }

    func stopRecording(resumeHotKey: Bool = true) {
        monitorBox.remove()
        if activeTarget != nil {
            activeTarget = nil
            liveModifierPreview = []
            peakModifiers = []
            if resumeHotKey { onSuspendGlobalHotKey?(false) }
        }
    }

    func clearFeedback() {
        guard feedbackTarget != nil || feedbackResult.severity != .none else { return }
        feedbackTarget = nil
        feedbackResult = .ok
    }

    private func applyValidation(
        _ result: ShortcutConflictResult,
        for target: ShortcutRecordingTarget,
        onAllowed: () -> Void
    ) {
        feedbackTarget = target
        feedbackResult = result
        if result.severity != .blocking {
            onAllowed()
        }
    }

    /// 设置桌面切换触发修饰键（允许空掩码 = 无需快捷键，含冲突检测）
    func applySpaceSwitchModifier(_ candidate: ModifierKeyMask) {
        stopRecording()
        guard let settings else { return }
        let check = ShortcutConflictDetector.validateSpaceSwitchModifier(
            candidate,
            appSwitchModifier: settings.appSwitchModifier,
            appSwitchEnabled: settings.enableAppSwitching,
            bypassModifier: settings.scrollBypassModifier
        )
        applyValidation(check, for: .spaceSwitchModifier) {
            settings.spaceSwitchModifier = candidate
        }
    }

    /// 设置应用切换触发修饰键（允许空掩码 = 无需快捷键，含冲突检测）
    func applyAppSwitchModifier(_ candidate: ModifierKeyMask) {
        stopRecording()
        guard let settings else { return }
        let check = ShortcutConflictDetector.validateAppSwitchModifier(
            candidate,
            spaceSwitchModifier: settings.spaceSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            bypassModifier: settings.scrollBypassModifier
        )
        applyValidation(check, for: .appSwitchModifier) {
            settings.appSwitchModifier = candidate
        }
    }

    /// 一键互换桌面切换与应用切换的触发修饰键
    func swapSpaceAndAppModifiers() {
        stopRecording()
        guard let settings else { return }
        // 已停用的触发键可能和跳过键冲突。交换前检查它是否会让另一项失效。
        let bypass = ShortcutConflictDetector.validateBypassModifier(
            settings.scrollBypassModifier,
            spaceSwitchModifier: settings.appSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            appSwitchModifier: settings.spaceSwitchModifier,
            appSwitchEnabled: settings.enableAppSwitching
        )
        if bypass.severity == .blocking {
            feedbackTarget = .scrollBypassModifier
            feedbackResult = bypass
            return
        }
        settings.swapSpaceAndAppModifiers()
        if settings.appSwitchModifier.isEmpty {
            feedbackTarget = .appSwitchModifier
            feedbackResult = ShortcutConflictDetector.validateAppSwitchModifier(
                settings.appSwitchModifier,
                spaceSwitchModifier: settings.spaceSwitchModifier,
                spaceSwitchEnabled: settings.enableSpaceSwitching,
                bypassModifier: settings.scrollBypassModifier
            )
        } else {
            clearFeedback()
        }
    }

    /// 设置临时跳过切屏修饰键（含冲突检测）
    func applyBypassModifier(_ candidate: ModifierKeyMask) {
        stopRecording()
        guard let settings else { return }
        let check = ShortcutConflictDetector.validateBypassModifier(
            candidate,
            spaceSwitchModifier: settings.spaceSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            appSwitchModifier: settings.appSwitchModifier,
            appSwitchEnabled: settings.enableAppSwitching
        )
        applyValidation(check, for: .scrollBypassModifier) {
            settings.scrollBypassModifier = candidate
        }
    }

    /// 清空取消应用切换按键
    func clearCancelKey() {
        stopRecording()
        guard let settings else { return }
        settings.appSwitchCancelKeyCode = nil
        if feedbackTarget == .appSwitchCancelKey {
            clearFeedback()
        }
    }

    func restoreCancelKey() {
        stopRecording()
        settings?.appSwitchCancelKeyCode = RecognizerConfig.defaultAppSwitchCancelKeyCode
        clearFeedback()
    }

    /// 清空全局打开设置窗口快捷键
    func clearGlobalSettingsHotKey() {
        stopRecording()
        guard let settings else { return }
        settings.settingsHotKey = nil
        if feedbackTarget == .globalSettingsHotKey {
            clearFeedback()
        }
    }

    func handleLocalEvent(_ event: NSEvent) -> NSEvent? {
        guard let target = activeTarget, let settings else {
            return event
        }

        if event.type == .leftMouseUp || event.type == .rightMouseDown {
            // 先让按钮处理点击，切换到其他录制项时保留新录制。
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    if self?.activeTarget == target { self?.stopRecording() }
                }
            }
            return event
        }

        let currentModifiers = ModifierKeyMask.from(
            cgEventFlags: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
        )

        if event.type == .keyDown {
            if event.isARepeat { return nil }
            let code = UInt32(event.keyCode)
            if code == VirtualKeyCode.escape {
                stopRecording()
                return nil
            }
            // Tab / Shift+Tab 在全部 5 个录制目标中均退出录制并交还键盘焦点，防止焦点陷阱。
            if code == VirtualKeyCode.tab && currentModifiers.subtracting(.shift).isEmpty {
                stopRecording()
                return event
            }
        }

        switch target {
        case .spaceSwitchModifier, .appSwitchModifier, .scrollBypassModifier:
            return handleModifierRecording(event, target: target, currentModifiers: currentModifiers)
        case .appSwitchCancelKey:
            return handleCancelKeyRecording(event, settings: settings, currentModifiers: currentModifiers)
        case .globalSettingsHotKey:
            return handleGlobalHotKeyRecording(event, settings: settings, currentModifiers: currentModifiers)
        }
    }

    private func handleModifierRecording(
        _ event: NSEvent,
        target: ShortcutRecordingTarget,
        currentModifiers: ModifierKeyMask
    ) -> NSEvent? {
        if event.type == .keyDown {
            stopRecording()
            feedbackTarget = target
            feedbackResult = ShortcutConflictResult(
                severity: .blocking,
                message: L10n.string("conflict.modifiers_only")
            )
            return nil
        }
        guard event.type == .flagsChanged else { return nil }
        if !currentModifiers.isEmpty {
            // 松开部分按键时保留原组合，若又按下新键，只记录真实同时按住的组合。
            if !peakModifiers.isSuperset(of: currentModifiers) {
                peakModifiers = currentModifiers
            }
            liveModifierPreview = peakModifiers
        } else if !peakModifiers.isEmpty {
            let chosen = peakModifiers
            stopRecording()
            switch target {
            case .spaceSwitchModifier: applySpaceSwitchModifier(chosen)
            case .appSwitchModifier: applyAppSwitchModifier(chosen)
            case .scrollBypassModifier: applyBypassModifier(chosen)
            default: break
            }
        }
        return nil
    }

    private func handleCancelKeyRecording(
        _ event: NSEvent,
        settings: TopSwitchSettings,
        currentModifiers: ModifierKeyMask
    ) -> NSEvent? {
        guard event.type == .keyDown else { return nil }
        let code = UInt32(event.keyCode)
        let check =
            currentModifiers.isEmpty
            ? ShortcutConflictDetector.validateCancelKeyCode(code)
            : ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_single"))
        stopRecording()
        applyValidation(check, for: .appSwitchCancelKey) {
            settings.appSwitchCancelKeyCode = code
        }
        return nil
    }

    private func handleGlobalHotKeyRecording(
        _ event: NSEvent,
        settings: TopSwitchSettings,
        currentModifiers: ModifierKeyMask
    ) -> NSEvent? {
        if event.type == .flagsChanged {
            liveModifierPreview = currentModifiers
            return nil
        }
        guard event.type == .keyDown else { return nil }
        let code = UInt32(event.keyCode)
        if (code == VirtualKeyCode.delete || code == VirtualKeyCode.forwardDelete) && currentModifiers.isEmpty {
            clearGlobalSettingsHotKey()
            return nil
        }
        if KeyCodeFormatter.isModifierKey(code) {
            return nil
        }
        let combo = KeyCombo(keyCode: code, modifiers: currentModifiers)
        let check = ShortcutConflictDetector.validateGlobalSettingsHotKey(combo)
        stopRecording()
        feedbackTarget = .globalSettingsHotKey
        feedbackResult = check
        guard check.severity != .blocking else { return nil }
        if tryRegisterSettingsHotKey?(combo) == false {
            feedbackResult = ShortcutConflictResult(
                severity: .blocking,
                message: L10n.format("conflict.global_unchanged", combo.displayString)
            )
            return nil
        }
        settings.settingsHotKey = combo
        if !settings.enableSettingsHotKey { settings.enableSettingsHotKey = true }
        return nil
    }
}

/// 录制中点击自身或按 Esc 取消。平时显示系统菜单。
struct ShortcutRecorderButton: View {
    let recordingHint: String
    let onTap: () -> Void
    @Environment(\.interfaceDisplay) private var display

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text(recordingHint)
                Image(systemName: "escape").accessibilityHidden(true)
            }
            .frame(minWidth: 120)
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .tint(display.highContrast ? nil : Color.accentColor)
        .accessibilityIdentifier("shortcut.recorder.active")
    }
}

/// 全局快捷键录制按钮（单击录制，Esc 取消，Delete 清除，Tab 移交焦点）。
struct GlobalShortcutRecorderButton: View {
    let keys: [String]
    let placeholder: String
    let isRecording: Bool
    let enabled: Bool
    let recordingHint: String
    let onTap: () -> Void
    @Environment(\.interfaceDisplay) private var display

    private var hint: String {
        if isRecording { return L10n.string("shortcuts.recording.cancel_global") }
        return L10n.string(enabled ? "shortcuts.recording.label" : "shortcuts.recording.enable")
    }

    private var spokenValue: Text {
        if isRecording { return Text(recordingHint).speechAlwaysIncludesPunctuation() }
        if keys.isEmpty { return Text(placeholder) }
        return Text(verbatim: keys.joined(separator: " ")).speechAlwaysIncludesPunctuation()
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                if isRecording {
                    Text(recordingHint)
                    Image(systemName: "escape")
                        .accessibilityHidden(true)
                } else if keys.isEmpty {
                    Text(placeholder)
                } else {
                    KeycapComboBadge(keys: keys)
                        .foregroundStyle(enabled ? .primary : .secondary)
                }
            }
            .frame(minWidth: 120)
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .tint(isRecording && !display.highContrast ? Color.accentColor : nil)
        .help(hint)
        .accessibilityLabel(L10n.string("shortcuts.recording.label"))
        .accessibilityValue(spokenValue)
        .accessibilityHint(hint)
        .accessibilityIdentifier("shortcut.recorder.global")
    }
}

struct ShortcutFeedbackBanner: View {
    let result: ShortcutConflictResult
    @Environment(\.interfaceDisplay) private var display

    var body: some View {
        if let message = result.message, result.severity != .none {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.sm) {
                Image(systemName: result.severity == .blocking ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(
                        display.highContrast
                            ? Color.primary
                            : (result.severity == .blocking ? .red : .orange)
                    )
                    .accessibilityHidden(true)
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}
