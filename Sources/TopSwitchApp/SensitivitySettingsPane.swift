import SwiftUI
import TopSwitchCore

/// 灵敏度与手势试用设置页
struct SensitivitySettingsPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var navigation: SettingsNavigationState

    private var thresholdBinding: Binding<Double> {
        Binding<Double>(
            get: { settings.swipeThresholdPt },
            set: { navigation.tune(settings, threshold: $0.rounded()) }
        )
    }

    private var cooldownMillisecondsBinding: Binding<Double> {
        Binding<Double>(
            get: { round(settings.wheelCooldownSeconds * 1000.0) },
            set: {
                let stepped = ($0 / 10.0).rounded() * 10.0
                navigation.tune(settings, cooldown: stepped / 1000.0)
            }
        )
    }

    var body: some View {
        GesturePreviewSection(settings: settings, preferApps: appState.displayIssue == .single)
        controlsSection
    }

    var controlsSection: some View {
        Section {
            sensitivityRow(
                "threshold",
                symbol: "arrow.left.and.right",
                value: thresholdBinding,
                range: RecognizerConfig.swipeThresholdRange,
                step: 1,
                unitKey: "unit.points"
            )
            sensitivityRow(
                "cooldown",
                symbol: "timer",
                value: cooldownMillisecondsBinding,
                range: 100...600,
                step: 10,
                unitKey: "unit.milliseconds"
            )
            SettingsToggleRow(
                symbol: "hand.raised",
                title: L10n.string("sensitivity.consume.title"),
                hint: L10n.string("sensitivity.consume.subtitle"),
                identifier: "sensitivity.consume.toggle",
                isOn: $settings.consumeScrollEvent
            )
        } footer: {
            if navigation.previousSensitivity != nil || settings.sensitivity != .defaults {
                sensitivityActions.padding(.top, DesignTokens.Spacing.xs)
            }
        }
    }

    private var sensitivityActions: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            if let previous = navigation.previousSensitivity {
                Text(L10n.format("sensitivity.before", previous.values))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button(L10n.string("sensitivity.undo")) { navigation.restore(previous, to: settings) }
                    .accessibilityHint(previous.values)
                    .accessibilityIdentifier("sensitivity.undo")
            }
            Spacer(minLength: DesignTokens.Spacing.xxs)
            Button(L10n.string("sensitivity.defaults")) { navigation.restore(.defaults, to: settings) }
                .disabled(settings.sensitivity == .defaults)
                .help(SettingsNavigationState.Sensitivity.defaults.values)
                .accessibilityIdentifier("sensitivity.defaults")
        }
        .font(.caption)
        .controlSize(.small)
    }

    /// 使用相同的真实绑定提供完整读数。合并节点会把新版滑杆变成只读指示器，
    /// 仅给隐藏标签的滑杆加读数又会让旧版系统只朗读百分比。
    private func sensitivitySlider(
        _ value: Binding<Double>,
        in range: ClosedRange<Double>,
        title: String,
        reading: String,
        identifier: String
    ) -> some View {
        Slider(value: value, in: range) { Text(title) }
            .labelsHidden()
            .controlSize(.small)
            .accessibilityRepresentation {
                Slider(value: value, in: range) { Text(title) }
                    .accessibilityValue(reading)
                    .accessibilityIdentifier(identifier)
            }
    }

    private func sensitivityRow(
        _ key: String,
        symbol: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unitKey: String
    ) -> some View {
        let prefix = "sensitivity." + key
        let title = L10n.string(prefix + ".title")
        let hint = L10n.string(prefix + ".subtitle")
        let reading = L10n.format(unitKey, Int(value.wrappedValue.rounded()))
        let fineLabel = L10n.format("sensitivity.fine_label", title, L10n.string("sensitivity.fine"))

        return HStack(spacing: DesignTokens.Row.iconSpacing) {
            SettingsRowIcon(symbol: symbol)
            Text(title)
                .frame(width: 138, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            sensitivitySlider(
                value,
                in: range,
                title: title,
                reading: reading,
                identifier: "sensitivity.\(key).slider"
            )
            .help(hint)
            .accessibilityHint(hint)
            .frame(minWidth: 72, maxWidth: .infinity)
            Text(reading)
                .monospacedDigit()
                .frame(width: 54, alignment: .trailing)
                .accessibilityHidden(true)
            Stepper(title, value: value, in: range, step: step)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .accessibilityRepresentation {
                    Stepper(fineLabel, value: value, in: range, step: step)
                        .accessibilityValue(reading)
                        .accessibilityIdentifier("sensitivity.\(key).stepper")
                }
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
    }
}
