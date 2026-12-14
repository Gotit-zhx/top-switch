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

/// 快捷键录制与冲突校验状态控制器（零 @State 宏，供 SwiftUI 通过 @ObservedObject 绑定）
@MainActor
final class ShortcutRecorderController: ObservableObject {
    @Published var activeTarget: ShortcutRecordingTarget? = nil
    @Published var liveModifierPreview: ModifierKeyMask = []
    @Published var feedbackTarget: ShortcutRecordingTarget? = nil
    @Published var feedbackResult: ShortcutConflictResult = .ok

    private var eventMonitor: Any?
    private var peakModifiers: ModifierKeyMask = []
    private weak var settings: TopSwitchSettings?
    private var onSuspendGlobalHotKey: ((Bool) -> Void)?
    var tryRegisterSettingsHotKey: ((KeyCombo) -> Bool)?
    private var enabledSubscription: AnyCancellable?

    deinit {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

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

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseUp, .rightMouseDown]) { [weak self] event in
            guard let self = self else { return event }
            return self.handleLocalEvent(event)
        }
    }

    func stopRecording(resumeHotKey: Bool = true) {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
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

    /// 设置桌面切换触发修饰键（允许空掩码 = 无需快捷键，含冲突检测）
    func applySpaceSwitchModifier(_ candidate: ModifierKeyMask) {
        stopRecording()
        guard let settings = settings else { return }
        let check = ShortcutConflictDetector.validateSpaceSwitchModifier(
            candidate,
            appSwitchModifier: settings.appSwitchModifier,
            appSwitchEnabled: settings.optionScrollSwitchesApps,
            bypassModifier: settings.scrollBypassModifier
        )
        feedbackTarget = .spaceSwitchModifier
        feedbackResult = check
        if check.severity != .blocking {
            settings.spaceSwitchModifier = candidate
        }
    }

    /// 设置应用切换触发修饰键（允许空掩码 = 无需快捷键，含冲突检测）
    func applyAppSwitchModifier(_ candidate: ModifierKeyMask) {
        stopRecording()
        guard let settings = settings else { return }
        let check = ShortcutConflictDetector.validateAppSwitchModifier(
            candidate,
            spaceSwitchModifier: settings.spaceSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            bypassModifier: settings.scrollBypassModifier
        )
        feedbackTarget = .appSwitchModifier
        feedbackResult = check
        if check.severity != .blocking {
            settings.appSwitchModifier = candidate
        }
    }

    /// 一键互换桌面切换与应用切换的触发修饰键
    func swapSpaceAndAppModifiers() {
        stopRecording()
        guard let settings = settings else { return }
        // 已停用的触发键可能和跳过键冲突。交换前检查它是否会让另一项失效。
        let bypass = ShortcutConflictDetector.validateBypassModifier(
            settings.scrollBypassModifier,
            spaceSwitchModifier: settings.appSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            appSwitchModifier: settings.spaceSwitchModifier,
            appSwitchEnabled: settings.optionScrollSwitchesApps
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
        guard let settings = settings else { return }
        let check = ShortcutConflictDetector.validateBypassModifier(
            candidate,
            spaceSwitchModifier: settings.spaceSwitchModifier,
            spaceSwitchEnabled: settings.enableSpaceSwitching,
            appSwitchModifier: settings.appSwitchModifier,
            appSwitchEnabled: settings.optionScrollSwitchesApps
        )
        feedbackTarget = .scrollBypassModifier
        feedbackResult = check
        if check.severity != .blocking {
            settings.scrollBypassModifier = candidate
        }
    }

    /// 清空取消应用切换按键
    func clearCancelKey() {
        stopRecording()
        guard let settings = settings else { return }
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
        guard let settings = settings else { return }
        settings.settingsHotKey = nil
        if feedbackTarget == .globalSettingsHotKey {
            clearFeedback()
        }
    }

    private func handleLocalEvent(_ event: NSEvent) -> NSEvent? {
        guard let target = activeTarget, let settings = settings else {
            return event
        }

        if event.type == .leftMouseUp || event.type == .rightMouseDown {
            // 先让按钮处理点击，切换到其他录制项时保留新录制。
            DispatchQueue.main.async { [weak self] in
                if self?.activeTarget == target { self?.stopRecording() }
            }
            return event
        }
        if event.type == .keyDown {
            if event.isARepeat { return nil }
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }
        }
        let currentModifiers = modifierMask(from: event.modifierFlags)

        switch target {
        case .spaceSwitchModifier, .appSwitchModifier, .scrollBypassModifier:
            if event.type == .keyDown {
                stopRecording()
                feedbackTarget = target
                feedbackResult = ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.modifiers_only"))
                return nil
            }
            if event.type == .flagsChanged {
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
                    case .spaceSwitchModifier:
                        applySpaceSwitchModifier(chosen)
                    case .appSwitchModifier:
                        applyAppSwitchModifier(chosen)
                    case .scrollBypassModifier:
                        applyBypassModifier(chosen)
                    default:
                        break
                    }
                }
                return nil
            }
            return nil

        case .appSwitchCancelKey:
            if event.type == .flagsChanged {
                return nil
            }
            if event.type == .keyDown {
                let code = UInt32(event.keyCode)
                let check = currentModifiers.isEmpty
                    ? ShortcutConflictDetector.validateCancelKeyCode(code)
                    : ShortcutConflictResult(severity: .blocking, message: L10n.string("conflict.cancel_single"))
                stopRecording()
                feedbackTarget = .appSwitchCancelKey
                feedbackResult = check
                if check.severity != .blocking {
                    settings.appSwitchCancelKeyCode = code
                }
                return nil
            }
            return nil

        case .globalSettingsHotKey:
            if event.type == .flagsChanged {
                liveModifierPreview = currentModifiers
                return nil
            }
            if event.type == .keyDown {
                let code = UInt32(event.keyCode)
                if code == 48 && currentModifiers.subtracting(.shift).isEmpty { // Tab 保留焦点导航
                    stopRecording()
                    return event
                }
                if (code == 51 || code == 117) && currentModifiers.isEmpty {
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
            return nil
        }
    }

    private func modifierMask(from flags: NSEvent.ModifierFlags) -> ModifierKeyMask {
        var mask: ModifierKeyMask = []
        if flags.contains(.control) { mask.insert(.control) }
        if flags.contains(.option) { mask.insert(.option) }
        if flags.contains(.shift) { mask.insert(.shift) }
        if flags.contains(.command) { mask.insert(.command) }
        return mask
    }
}

/// 录制中点击自身或按 Esc 取消。平时显示系统菜单。
struct ShortcutRecorderButton: View {
    let recordingHint: String
    let onTap: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Text(recordingHint)
                Image(systemName: "escape").accessibilityHidden(true)
            }
            .frame(minWidth: 120)
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .tint(contrast != .increased ? Color.accentColor : nil)
    }
}

/// 全局快捷键录制按钮（与 DockFlip 保持一致：单击录制，Esc 取消，Delete 清除）。
struct GlobalShortcutRecorderButton: View {
    let keys: [String]
    let placeholder: String
    let isRecording: Bool
    let enabled: Bool
    let recordingHint: String
    let onTap: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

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
            HStack(spacing: 6) {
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
        .tint(isRecording && contrast != .increased ? Color.accentColor : nil)
        .help(hint)
        .accessibilityLabel(L10n.string("shortcuts.recording.label"))
        .accessibilityValue(spokenValue)
        .accessibilityHint(hint)
    }
}

struct ShortcutFeedbackBanner: View {
    let result: ShortcutConflictResult
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if let message = result.message, result.severity != .none {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: result.severity == .blocking ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(contrast == .increased ? Color.primary : (result.severity == .blocking ? .red : .orange))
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
