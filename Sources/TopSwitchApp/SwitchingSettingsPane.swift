import SwiftUI
import TopSwitchCore

/// 切换行为设置页（桌面切换、应用切换、触发修饰键、方向明细与跳过/取消键）
struct SwitchingSettingsPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var recorder: ShortcutRecorderController
    @Environment(\.interfaceDisplay) private var display

    // macOS 26 起，菜单箭头的可见边缘比同一表单内的开关内缩 3.5 pt。
    private var trailingMenuInset: CGFloat {
        if #available(macOS 26, *) { return -3.5 }
        return 0
    }

    var body: some View {
        Section {
            switchingRow(apps: false)
            switchingRow(apps: true)
        }
        Section {
            shortcutRow(
                .scrollBypassModifier,
                title: "shortcuts.bypass.title",
                symbol: "hand.raised.slash",
                modifier: settings.scrollBypassModifier
            )
            shortcutRow(
                .appSwitchCancelKey,
                title: "shortcuts.cancel.title",
                symbol: "escape"
            )
        }
    }

    func axesDetailPopover(apps: Bool) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.standard) {
            Text(L10n.string(apps ? "apps.section.direction" : "spaces.section.direction"))
                .font(.headline)
            Label(L10n.string("direction.column.mouse"), systemImage: "computermouse")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            directionRow(
                apps: apps,
                wheel: true,
                vertical: true,
                inverted: apps ? $settings.invertAppSwitchWheelVertical : $settings.invertWheelVertical
            )
            directionRow(
                apps: apps,
                wheel: true,
                vertical: false,
                inverted: apps ? $settings.invertAppSwitchWheelHorizontal : $settings.invertWheelHorizontal
            )
            Divider()
            Label(L10n.string("direction.column.trackpad"), systemImage: "hand.draw")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            directionRow(
                apps: apps,
                wheel: false,
                vertical: true,
                inverted: apps ? $settings.invertAppSwitchSwipeVertical : $settings.invertSwipeVertical
            )
            directionRow(
                apps: apps,
                wheel: false,
                vertical: false,
                inverted: apps ? $settings.invertAppSwitchSwipeHorizontal : $settings.invertSwipeHorizontal
            )
        }
        .padding(18)
        .frame(width: 464)
    }

    private func triggerConflict(apps: Bool) -> ShortcutConflictResult? {
        let enabled = apps ? settings.enableAppSwitching : settings.enableSpaceSwitching
        if enabled {
            return ShortcutConflictDetector.runtimeTriggerConflict(forApps: apps, in: settings.configSnapshot())
        }
        return apps ? settings.appActivationConflict : settings.spaceActivationConflict
    }

    private func switchingRow(apps: Bool) -> some View {
        let tab: SettingsTab = apps ? .appSwitch : .spaces
        let target: ShortcutRecordingTarget = apps ? .appSwitchModifier : .spaceSwitchModifier
        let modifier = apps ? settings.appSwitchModifier : settings.spaceSwitchModifier
        let enabled = apps ? $settings.enableAppSwitching : $settings.enableSpaceSwitching
        let conflict = triggerConflict(apps: apps)
        let blocked = !enabled.wrappedValue && conflict != nil
        let shown = navigation.showingDirections(for: tab)
        let title = L10n.string(apps ? "shortcuts.app_trigger.title" : "shortcuts.space_trigger.title")
        let hint = settings.triggerSummary(apps: apps)
        let recording = recorder.activeTarget == target
        let modeID = apps ? "apps" : "spaces"

        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Spacing.xl) {
                HStack(spacing: DesignTokens.Row.iconSpacing) {
                    SettingsRowIcon(symbol: tab.symbol)
                    Text(title)
                    Spacer(minLength: 0)
                }
                .accessibilityHidden(true)
                .help(hint)

                shortcutControl(target, title: title, modifier: modifier, inline: true)

                Button(L10n.string("direction.more_axes.button")) { shown.wrappedValue = true }
                    .controlSize(.small)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.string(apps ? "apps.section.direction" : "spaces.section.direction"))
                    .accessibilityIdentifier("switching.\(modeID).directions")
                    .disabled(!enabled.wrappedValue)
                    .popover(isPresented: shown, arrowEdge: .bottom) { axesDetailPopover(apps: apps) }

                Toggle(L10n.string(apps ? "apps.enable.title" : "spaces.enable.title"), isOn: enabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.string(apps ? "apps.enable.title" : "spaces.enable.title"))
                    .accessibilityHint(conflict?.message ?? hint)
                    .accessibilityIdentifier("switching.\(modeID).toggle")
                    .disabled(blocked)
            }
            shortcutNotice(target)
            if !apps, enabled.wrappedValue, conflict == nil,
                let issue = appState.displayIssue, recorder.activeTarget != target
            {
                Button(L10n.string(issue == .single ? "checks.add_space" : "checks.inspect")) {
                    navigation.selectedTab = .checks
                }
                .buttonStyle(.link)
                .font(.callout)
                .padding(.leading, DesignTokens.Row.indent)
                .accessibilityIdentifier("switching.spaces.check_issue")
            }
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
        .onChange(of: enabled.wrappedValue) { _ in recorder.clearFeedback() }
        .animation(display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.fast), value: recording)
    }

    private func directionRow(apps: Bool, wheel: Bool, vertical: Bool, inverted: Binding<Bool>) -> some View {
        let mode = apps ? "apps" : "spaces"
        let device = wheel ? "wheel" : "swipe"
        let axis = vertical ? "vertical" : "horizontal"
        let title = L10n.string(mode + ".invert." + device + "." + axis + ".title")
        let input = wheel ? "direction.mouse." : "direction.trackpad."
        let first = vertical ? "up" : "left"
        let second = vertical ? "down" : "right"
        let previous = L10n.string(apps ? "direction.app.previous" : "direction.space.left")
        let next = L10n.string(apps ? "direction.app.next" : "direction.space.right")
        let actionA = L10n.string(input + first)
        let actionB = L10n.string(input + second)
        let targetA = inverted.wrappedValue ? next : previous
        let targetB = inverted.wrappedValue ? previous : next

        return Toggle(isOn: inverted) {
            HStack(spacing: DesignTokens.Spacing.lg) {
                Text(L10n.string("direction.reverse." + device + "." + axis))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    mapping(first, action: actionA, target: targetA)
                    mapping(second, action: actionB, target: targetB)
                }
                .animation(
                    display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.fast),
                    value: inverted.wrappedValue
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toggleStyle(.switch)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(L10n.format("direction.mapping_pair", actionA, targetA, actionB, targetB))
        .accessibilityIdentifier("direction.\(mode).\(device).\(axis)")
        .padding(.vertical, DesignTokens.Row.verticalPadding)
    }

    private func mapping(_ arrow: String, action: String, target: String) -> some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Image(systemName: "arrow." + arrow)
                .frame(width: DesignTokens.Spacing.xl)
                .foregroundStyle(.tint)
            Text(target).fixedSize(horizontal: false, vertical: true)
        }
        .help(L10n.format("direction.mapping", action, target))
        .font(.callout)
    }

    private func shortcutRow(
        _ target: ShortcutRecordingTarget,
        title key: String,
        symbol: String,
        modifier: ModifierKeyMask? = nil
    ) -> some View {
        let title = L10n.string(key)
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                SettingsRowIcon(symbol: symbol)
                Text(title)
                Spacer(minLength: DesignTokens.Spacing.md)
                shortcutControl(target, title: title, modifier: modifier)
            }
            shortcutNotice(target)
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
        .animation(
            display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.fast),
            value: recorder.activeTarget == target
        )
    }

    @ViewBuilder
    private func shortcutControl(
        _ target: ShortcutRecordingTarget,
        title: String,
        modifier: ModifierKeyMask?,
        inline: Bool = false
    ) -> some View {
        if recorder.activeTarget == target {
            ShortcutRecorderButton(recordingHint: recordingHint(for: target)) { recorder.stopRecording() }
                .accessibilityLabel(title)
                .accessibilityValue(recordingHint(for: target))
                .accessibilityHint(L10n.string("shortcuts.recording.cancel"))
        } else {
            shortcutMenu(target, title: title, modifier: modifier, inline: inline)
        }
    }

    @ViewBuilder
    private func shortcutNotice(_ target: ShortcutRecordingTarget) -> some View {
        if recorder.activeTarget == target {
            Text(L10n.string("shortcuts.recording.cancel"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, DesignTokens.Row.indent)
        } else if let feedback = shortcutFeedback(for: target) {
            ShortcutFeedbackBanner(result: feedback)
                .padding(.leading, DesignTokens.Row.indent)
        }
    }

    private func recordingHint(for target: ShortcutRecordingTarget) -> String {
        let preview = recorder.liveModifierPreview
        switch target {
        case .appSwitchCancelKey:
            return L10n.string("shortcuts.recording.key")
        default:
            return preview.isEmpty ? L10n.string("shortcuts.recording.modifier") : preview.compactSymbols
        }
    }

    private func shortcutFeedback(for target: ShortcutRecordingTarget) -> ShortcutConflictResult? {
        if recorder.feedbackTarget == target, recorder.feedbackResult.severity != .none {
            return recorder.feedbackResult
        }
        switch target {
        case .spaceSwitchModifier:
            return triggerConflict(apps: false)
        case .appSwitchModifier:
            return triggerConflict(apps: true)
        default:
            return nil
        }
    }

    private func shortcutMenu(
        _ target: ShortcutRecordingTarget,
        title: String,
        modifier: ModifierKeyMask?,
        inline: Bool
    ) -> some View {
        let bypass = target == .scrollBypassModifier
        let empty = L10n.string(
            inline
                ? "switching.direct"
                : (modifier != nil && !bypass ? "shortcuts.placeholder.none" : "shortcuts.placeholder.not_set")
        )
        let value: String
        if let modifier {
            value = modifier.isEmpty ? empty : modifier.displayName
        } else {
            value = settings.appSwitchCancelKeyCode.map(KeyCodeFormatter.displaySymbol(for:)) ?? empty
        }
        let label: String
        if inline, let modifier {
            label = modifier.isEmpty ? empty : L10n.format("switching.modified", modifier.compactSymbols)
        } else {
            label = modifier.map { $0.keycapSymbols.count > 1 ? $0.compactSymbols : value } ?? value
        }
        let hint =
            inline
            ? settings.triggerSummary(apps: target == .appSwitchModifier)
            : (bypass ? L10n.string("shortcuts.bypass.subtitle") : title)

        return Menu {
            if let modifier {
                let presets: [ModifierKeyMask] = [[], .option, .control, .shift, .command]
                Picker(
                    title,
                    selection: Binding(
                        get: { modifier },
                        set: { selected in
                            switch target {
                            case .spaceSwitchModifier: recorder.applySpaceSwitchModifier(selected)
                            case .appSwitchModifier: recorder.applyAppSwitchModifier(selected)
                            default: recorder.applyBypassModifier(selected)
                            }
                        })
                ) {
                    Text(empty).tag(ModifierKeyMask())
                    ForEach(presets.dropFirst(), id: \.self) { key in Text(key.displayName).tag(key) }
                    if !presets.contains(modifier) { Text(modifier.displayName).tag(modifier) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Divider()
            }
            Button(L10n.string("shortcuts.record")) { recorder.startRecording(for: target) }
            if inline, settings.appSwitchModifier != settings.spaceSwitchModifier {
                Button(L10n.string("shortcuts.swap_triggers")) { recorder.swapSpaceAndAppModifiers() }
            }
            if target == .appSwitchCancelKey {
                if settings.appSwitchCancelKeyCode != nil {
                    Button(L10n.string("shortcuts.clear")) { recorder.clearCancelKey() }
                }
                if settings.appSwitchCancelKeyCode != RecognizerConfig.defaultAppSwitchCancelKeyCode {
                    Button(L10n.string("shortcuts.restore_esc")) { recorder.restoreCancelKey() }
                }
            }
        } label: {
            Text(verbatim: label).monospacedDigit()
        }
        .fixedSize()
        .padding(.trailing, inline ? 0 : trailingMenuInset)
        .help(hint)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(
            inline ? Text(verbatim: value) : Text(verbatim: value).speechAlwaysIncludesPunctuation()
        )
        .accessibilityHint(inline || bypass ? hint : "")
        .accessibilityIdentifier(menuIdentifier(for: target))
    }

    private func menuIdentifier(for target: ShortcutRecordingTarget) -> String {
        switch target {
        case .spaceSwitchModifier: return "switching.spaces.trigger_menu"
        case .appSwitchModifier: return "switching.apps.trigger_menu"
        case .scrollBypassModifier: return "switching.bypass.menu"
        case .appSwitchCancelKey: return "switching.cancel_key.menu"
        case .globalSettingsHotKey: return "general.global_hotkey"
        }
    }
}
