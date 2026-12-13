import SwiftUI
import TopSwitchCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, spaces, appSwitch, sensitivity, shortcuts, exclusions, checks, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return L10n.string("tab.general")
        case .spaces: return L10n.string("tab.spaces")
        case .appSwitch: return L10n.string("tab.app_switcher")
        case .sensitivity: return L10n.string("tab.sensitivity")
        case .shortcuts: return L10n.string("tab.shortcuts")
        case .exclusions: return L10n.string("tab.exclusions")
        case .checks: return L10n.string("tab.checks")
        case .about: return L10n.string("tab.about")
        }
    }

    /// 精简后的 6 个顶部主工具栏 Tab（桌面切换与应用切换合并于切换行为，切换检查收纳进诊断入口与 Option 菜单）
    static let toolbarTabs: [SettingsTab] = [.general, .spaces, .sensitivity, .shortcuts, .exclusions, .about]

    var toolbarRepresentative: SettingsTab {
        switch self {
        case .appSwitch: return .spaces
        case .checks: return .general
        default: return self
        }
    }

    var toolbarTitle: String {
        switch self {
        case .spaces: return L10n.string("tab.switching")
        case .general, .sensitivity, .exclusions: return L10n.string("toolbar." + rawValue)
        default: return title
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .about: return "info.circle"
        case .spaces: return "rectangle.split.3x1"
        case .appSwitch: return "square.stack.3d.up"
        case .sensitivity: return "slider.horizontal.3"
        case .shortcuts: return "keyboard"
        case .exclusions: return "minus.circle"
        case .checks: return "waveform.path.ecg"
        }
    }
}

@MainActor
final class SettingsNavigationState: ObservableObject {
    enum ResetScope: Identifiable {
        case all, shortcuts
        var id: Self { self }
    }

    private let defaults: UserDefaults?
    private static let paneKey = "topswitch.selectedSettingsPane"

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        selectedTab = defaults?.string(forKey: Self.paneKey).flatMap(SettingsTab.init(rawValue:)) ?? .spaces
    }

    @Published var selectedTab: SettingsTab {
        didSet {
            if selectedTab != oldValue { defaults?.set(selectedTab.rawValue, forKey: Self.paneKey) }
        }
    }
    @Published var pendingReset: ResetScope?
    @Published var showingSpacesAxesPopover = false
    @Published var showingAppsAxesPopover = false

    struct Sensitivity: Equatable {
        let threshold: Double
        let cooldown: TimeInterval
        static let defaults = Self(threshold: RecognizerConfig.defaultSwipeThresholdPt,
                                   cooldown: RecognizerConfig.defaultWheelCooldownSeconds)
        var values: String { "\(Int(threshold.rounded())) pt · \(Int((cooldown * 1000).rounded())) ms" }
    }
    @Published private(set) var previousSensitivity: Sensitivity?

    /// 只记住本次调整前的手感，两根滑杆共用一个还原点。关闭设置后不保存历史。
    func tune(_ settings: TopSwitchSettings, threshold: Double? = nil, cooldown: TimeInterval? = nil) {
        let original = previousSensitivity ?? settings.sensitivity
        if let threshold { settings.swipeThresholdPt = threshold }
        if let cooldown { settings.wheelCooldownSeconds = cooldown }
        let restore = original == settings.sensitivity ? nil : original
        if previousSensitivity != restore { previousSensitivity = restore }
    }

    func restore(_ values: Sensitivity, to settings: TopSwitchSettings) {
        tune(settings, threshold: values.threshold, cooldown: values.cooldown)
    }

    func forgetSensitivity() { previousSensitivity = nil }
}

extension TopSwitchSettings {
    var sensitivity: SettingsNavigationState.Sensitivity {
        .init(threshold: swipeThresholdPt, cooldown: wheelCooldownSeconds)
    }
}

/// AppKit hosts the pane selector and title. Forms inherit the window’s appearance.
struct SettingsWindowView: View {
    static let defaultSize = CGSize(width: 600, height: 470)
    static let minimumSize = CGSize(width: 580, height: 392)
    static func preferredSize(for tab: SettingsTab) -> CGSize {
        switch tab {
        case .general, .about: return CGSize(width: defaultSize.width, height: 420)
        case .spaces, .appSwitch: return CGSize(width: defaultSize.width, height: 492)
        case .sensitivity: return CGSize(width: defaultSize.width, height: 500)
        case .shortcuts: return CGSize(width: defaultSize.width, height: 560)
        default: return defaultSize
        }
    }

    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var recorder: ShortcutRecorderController

    private var status: SwitchingStatus { SwitchingStatus(appState) }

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

    private var launchAtLoginBinding: Binding<Bool> {
        Binding<Bool>(
            get: { launchAtLogin.isRequested },
            set: { launchAtLogin.setEnabled($0) }
        )
    }

    private var appVersionText: String? {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return L10n.format("general.version", version)
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                switch navigation.selectedTab {
                case .spaces, .appSwitch:
                    unifiedSwitchingSections
                case .sensitivity:
                    sensitivitySection
                    GesturePreviewSection(settings: settings)
                    if navigation.previousSensitivity != nil || settings.sensitivity != .defaults {
                        sensitivityActions
                    }
                case .exclusions:
                    AppExclusionsSection(model: appState.session.exclusions)
                case .checks:
                    SwitchingChecks(state: appState, settings: settings)
                case .shortcuts:
                    shortcutsSection
                case .general:
                    generalSection
                case .about:
                    AboutView(version: appVersionText)
                }
            }
            .formStyle(.grouped)
            .id(navigation.selectedTab)
            Divider()
            settingsFooter
        }
        .id(settings.appLanguage)
        .frame(minWidth: Self.minimumSize.width, idealWidth: Self.defaultSize.width, maxWidth: .infinity,
               minHeight: Self.minimumSize.height, idealHeight: Self.defaultSize.height, maxHeight: .infinity)
        .onDisappear {
            recorder.stopRecording()
            navigation.forgetSensitivity()
        }
        .alert(item: $navigation.pendingReset) { scope in
            let all = scope == .all
            return Alert(
                title: Text(L10n.string(all ? "reset.all.title" : "reset.shortcuts.title")),
                message: Text(L10n.string(all ? "reset.all.message" : "reset.shortcuts.message")),
                primaryButton: .destructive(Text(L10n.string(all ? "action.reset_all_defaults" : "action.reset_shortcuts"))) {
                    recorder.clearFeedback()
                    if all {
                        navigation.forgetSensitivity()
                        navigation.selectedTab = .spaces
                        settings.resetToDefaults()
                        appState.session.resume()
                        appState.session.exclusions.reset()
                    } else {
                        settings.resetShortcutsToDefaults()
                    }
                },
                secondaryButton: .cancel(Text(L10n.string("action.cancel")))
            )
        }
    }

    // MARK: - Switching preferences

    private typealias RowLink = (title: String, action: () -> Void)

    private var editShortcutsLink: RowLink {
        (L10n.string("action.edit_shortcuts"), { navigation.selectedTab = .shortcuts })
    }

    private var loginItemsLink: RowLink? {
        guard launchAtLogin.requiresApproval else { return nil }
        return (L10n.string("general.launch_at_login.open"), { launchAtLogin.openLoginItems() })
    }

    private func triggerSummary(apps: Bool) -> String {
        let modifier = apps ? settings.appSwitchModifier : settings.spaceSwitchModifier
        let key = apps ? "shortcuts.app_trigger.subtitle" : "shortcuts.space_trigger.subtitle"
        return modifier.isEmpty ? L10n.string(key + ".direct") : L10n.format(key + ".modifier", modifier.displayName)
    }

    /// 合并后的「切换行为」视图：主页面保留桌面/应用开关与高频垂直反转，低频水平/触控板细分轴向收进二级详情 Popover（参考 Mos）
    @ViewBuilder
    private var unifiedSwitchingSections: some View {
        compactSwitchingCard(apps: false, showAxesPopover: $navigation.showingSpacesAxesPopover)
        compactSwitchingCard(apps: true, showAxesPopover: $navigation.showingAppsAxesPopover)
    }

    @ViewBuilder
    private func compactSwitchingCard(apps: Bool, showAxesPopover: Binding<Bool>) -> some View {
        let enabled = apps ? $settings.optionScrollSwitchesApps : $settings.enableSpaceSwitching
        let conflict = apps ? settings.appActivationConflict : settings.spaceActivationConflict
        let prefix = apps ? "apps" : "spaces"
        Section {
            settingsToggleRow(
                symbol: apps ? SettingsTab.appSwitch.symbol : SettingsTab.spaces.symbol,
                title: L10n.string(prefix + ".enable.title"),
                subtitle: conflict?.message ?? triggerSummary(apps: apps),
                subtitleIsError: conflict != nil,
                link: conflict == nil ? nil : editShortcutsLink,
                disableToggle: !enabled.wrappedValue && conflict != nil,
                isOn: enabled
            )

            Group {
                directionRow(apps: apps, wheel: true, vertical: true,
                             inverted: apps ? $settings.invertAppSwitchWheelVertical : $settings.invertWheelVertical)

                HStack(spacing: 10) {
                    SettingsRowIcon(symbol: "slider.horizontal.below.rectangle")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.string("direction.more_axes"))
                        Text(L10n.string("direction.more_axes.help"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.string("direction.more_axes.button")) {
                        showAxesPopover.wrappedValue.toggle()
                    }
                    .controlSize(.small)
                    .popover(isPresented: showAxesPopover, arrowEdge: .trailing) {
                        axesDetailPopover(apps: apps)
                    }
                }
                .padding(.vertical, 2)
            }
            .disabled(!enabled.wrappedValue)
        } footer: {
            if apps && conflict == nil {
                Button(editShortcutsLink.title, action: editShortcutsLink.action)
                    .buttonStyle(.link)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private func axesDetailPopover(apps: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L10n.string("direction.column.mouse"), systemImage: "computermouse")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            directionRow(apps: apps, wheel: true, vertical: false,
                         inverted: apps ? $settings.invertAppSwitchWheelHorizontal : $settings.invertWheelHorizontal)

            Divider()

            Label(L10n.string("direction.column.trackpad"), systemImage: "hand.draw")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            directionRow(apps: apps, wheel: false, vertical: true,
                         inverted: apps ? $settings.invertAppSwitchSwipeVertical : $settings.invertSwipeVertical)
            directionRow(apps: apps, wheel: false, vertical: false,
                         inverted: apps ? $settings.invertAppSwitchSwipeHorizontal : $settings.invertSwipeHorizontal)
        }
        .padding(16)
        .frame(width: 460)
    }

    @ViewBuilder
    private func switchingSections(apps: Bool) -> some View {
        let enabled = apps ? $settings.optionScrollSwitchesApps : $settings.enableSpaceSwitching
        let conflict = apps ? settings.appActivationConflict : settings.spaceActivationConflict
        let prefix = apps ? "apps" : "spaces"
        Section {
            settingsToggleRow(
                symbol: apps ? SettingsTab.appSwitch.symbol : SettingsTab.spaces.symbol,
                title: L10n.string(prefix + ".enable.title"),
                subtitle: conflict?.message ?? triggerSummary(apps: apps),
                subtitleIsError: conflict != nil,
                link: conflict == nil ? nil : editShortcutsLink,
                disableToggle: !enabled.wrappedValue && conflict != nil,
                isOn: enabled
            )
        }

        Section {
            directionRow(apps: apps, wheel: true, vertical: true,
                         inverted: apps ? $settings.invertAppSwitchWheelVertical : $settings.invertWheelVertical)
            directionRow(apps: apps, wheel: true, vertical: false,
                         inverted: apps ? $settings.invertAppSwitchWheelHorizontal : $settings.invertWheelHorizontal)
        } header: {
            Label(L10n.string("direction.column.mouse"), systemImage: "computermouse")
        }
        .disabled(!enabled.wrappedValue)

        Section {
            Group {
                directionRow(apps: apps, wheel: false, vertical: true,
                             inverted: apps ? $settings.invertAppSwitchSwipeVertical : $settings.invertSwipeVertical)
                directionRow(apps: apps, wheel: false, vertical: false,
                             inverted: apps ? $settings.invertAppSwitchSwipeHorizontal : $settings.invertSwipeHorizontal)
            }
            .disabled(!enabled.wrappedValue)
        } header: {
            Label(L10n.string("direction.column.trackpad"), systemImage: "hand.draw")
        } footer: {
            if conflict == nil {
                Button(editShortcutsLink.title, action: editShortcutsLink.action)
                    .buttonStyle(.link)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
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
        let a = L10n.string(input + first)
        let b = L10n.string(input + second)
        let targetA = inverted.wrappedValue ? next : previous
        let targetB = inverted.wrappedValue ? previous : next
        return HStack(spacing: 12) {
            Text(L10n.string("direction.reverse." + device + "." + axis))
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                mapping(first, action: a, target: targetA)
                mapping(second, action: b, target: targetB)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
            Toggle(title, isOn: inverted)
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityHint("\(a) → \(targetA), \(b) → \(targetB)")
        }
        .padding(.vertical, 3)
    }

    private func mapping(_ arrow: String, action: String, target: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow." + arrow).frame(width: 14).foregroundStyle(.tint)
            Text(action).foregroundStyle(.secondary)
            Image(systemName: "chevron.forward").imageScale(.small).foregroundStyle(.secondary)
            Text(target)
        }
        .font(.callout)
    }

    // MARK: - 灵敏度与交互

    private var sensitivityActions: some View {
        HStack(spacing: 8) {
            if let previous = navigation.previousSensitivity {
                Text(L10n.format("sensitivity.before", previous.values))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button(L10n.string("sensitivity.undo")) { navigation.restore(previous, to: settings) }
                    .accessibilityHint(previous.values)
            }
            Spacer(minLength: 2)
            Button(L10n.string("sensitivity.defaults")) { navigation.restore(.defaults, to: settings) }
                .disabled(settings.sensitivity == .defaults)
                .help(SettingsNavigationState.Sensitivity.defaults.values)
        }
        .font(.caption)
        .controlSize(.small)
    }

    /// 使用相同的真实绑定提供完整读数。合并节点会把新版滑杆变成只读指示器，
    /// 仅给隐藏标签的滑杆加读数又会让旧版系统只朗读百分比。
    private func sensitivitySlider(_ value: Binding<Double>, in range: ClosedRange<Double>,
                                   title: String, unit: String) -> some View {
        Slider(value: value, in: range) { Text(title) }
            .labelsHidden()
            .controlSize(.small)
            .accessibilityRepresentation {
                Slider(value: value, in: range) { Text(title) }
                    .accessibilityValue("\(Int(value.wrappedValue.rounded())) \(unit)")
            }
    }

    private var sensitivitySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    SettingsRowIcon(symbol: "arrow.left.and.right")
                    Text(L10n.string("sensitivity.threshold.title"))
                    Spacer()
                    Text("\(Int(round(settings.swipeThresholdPt))) pt")
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(minWidth: 44, alignment: .trailing)
                    Stepper("", value: thresholdBinding, in: RecognizerConfig.swipeThresholdRange, step: 1)
                        .labelsHidden()
                        .controlSize(.small)
                }

                VStack(spacing: 2) {
                    sensitivitySlider(thresholdBinding, in: RecognizerConfig.swipeThresholdRange,
                                      title: L10n.string("sensitivity.threshold.title"), unit: "pt")
                        .help(L10n.string("sensitivity.threshold.subtitle"))
                        .accessibilityHint(L10n.string("sensitivity.threshold.subtitle"))

                    HStack {
                        Text(L10n.string("sensitivity.threshold.min"))
                        Spacer()
                        Text(L10n.string("sensitivity.threshold.max"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.leading, 32)
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    SettingsRowIcon(symbol: "timer")
                    Text(L10n.string("sensitivity.cooldown.title"))
                    Spacer()
                    Text("\(Int(round(settings.wheelCooldownSeconds * 1000))) ms")
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(minWidth: 52, alignment: .trailing)
                    Stepper("", value: cooldownMillisecondsBinding, in: 100...600, step: 10)
                        .labelsHidden()
                        .controlSize(.small)
                }

                VStack(spacing: 2) {
                    sensitivitySlider(cooldownMillisecondsBinding, in: 100...600,
                                      title: L10n.string("sensitivity.cooldown.title"), unit: "ms")
                        .help(L10n.string("sensitivity.cooldown.subtitle"))
                        .accessibilityHint(L10n.string("sensitivity.cooldown.subtitle"))

                    HStack {
                        Text(L10n.string("sensitivity.cooldown.min"))
                        Spacer()
                        Text(L10n.string("sensitivity.cooldown.max"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.leading, 32)
            }
            .padding(.vertical, 2)

            settingsToggleRow(
                symbol: "hand.raised",
                title: L10n.string("sensitivity.consume.title"),
                subtitle: L10n.string("sensitivity.consume.subtitle"),
                isOn: $settings.consumeScrollEvent
            )
        }
    }

    // MARK: - 快捷键

    private func shortcutButton(
        _ target: ShortcutRecordingTarget,
        title: String,
        keys: [String],
        spokenValue: String? = nil
    ) -> some View {
        let placeholder = L10n.string(target == .spaceSwitchModifier || target == .appSwitchModifier
            ? "shortcuts.placeholder.none" : "shortcuts.placeholder.not_set")
        let recording = recorder.activeTarget == target
        let preview = recorder.liveModifierPreview
        let hint: String
        switch target {
        case .appSwitchCancelKey:
            hint = L10n.string("shortcuts.recording.key")
        case .globalSettingsHotKey:
            hint = preview.isEmpty ? L10n.string("shortcuts.recording.combo") : "\(preview.compactSymbols) + ?"
        default:
            hint = preview.isEmpty ? L10n.string("shortcuts.recording.modifier") : preview.compactSymbols
        }

        let current = keys.isEmpty ? placeholder : (spokenValue ?? keys.joined(separator: " "))
        let live = preview.isEmpty ? hint : preview.displayName
        return ShortcutRecorderButton(keys: keys, placeholder: placeholder, isRecording: recording, recordingHint: hint) {
            recorder.toggleRecording(for: target)
        }
        .help(recording ? L10n.string("shortcuts.recording.cancel") : title)
        .accessibilityLabel(title)
        .accessibilityValue(Text(verbatim: recording ? live : current).speechAlwaysIncludesPunctuation())
        .accessibilityHint(recording ? L10n.string("shortcuts.recording.cancel") : "")
    }

    private func shortcutLabel(_ target: ShortcutRecordingTarget, title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(L10n.string(title))
            Group {
                if recorder.activeTarget == target {
                    Text(L10n.string("shortcuts.recording.cancel"))
                } else if recorder.feedbackTarget == target, recorder.feedbackResult.severity == .warning,
                          let message = recorder.feedbackResult.message {
                    Text(message)
                } else if let detail {
                    Text(detail)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private var shortcutsSection: some View {
        let summary = shortcutSummary
        return Group {
            if summary.severity != .none && summary.message != settingsHotKeyFeedback?.message {
                Section { ShortcutFeedbackBanner(result: summary) }
            }

            Section {
                // 1. 桌面切换触发方式
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsRowIcon(symbol: SettingsTab.spaces.symbol)
                        shortcutLabel(.spaceSwitchModifier, title: "shortcuts.space_trigger.title", detail: nil)
                        Spacer(minLength: 8)
                        shortcutButton(
                            .spaceSwitchModifier,
                            title: L10n.string("shortcuts.space_trigger.title"),
                            keys: settings.spaceSwitchModifier.keycapSymbols,
                            spokenValue: settings.spaceSwitchModifier.displayName
                        )
                        if !settings.spaceSwitchModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier_to_direct")) {
                                recorder.applySpaceSwitchModifier([])
                            }
                        }
                    }

                    modifierPresets(title: L10n.string("shortcuts.space_trigger.title"),
                                    current: settings.spaceSwitchModifier,
                                    apply: recorder.applySpaceSwitchModifier)

                    if recorder.feedbackTarget == .spaceSwitchModifier, recorder.feedbackResult.severity == .blocking {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 32)
                    }
                }
                .padding(.vertical, 2)

                // 2. 应用切换触发方式
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsRowIcon(symbol: SettingsTab.appSwitch.symbol)
                        shortcutLabel(.appSwitchModifier, title: "shortcuts.app_trigger.title",
                                      detail: L10n.string(settings.appSwitchModifier.isEmpty
                                          ? "conflict.app_direct_info" : "shortcuts.app_trigger.release"))
                        Spacer(minLength: 8)
                        shortcutButton(
                            .appSwitchModifier,
                            title: L10n.string("shortcuts.app_trigger.title"),
                            keys: settings.appSwitchModifier.keycapSymbols,
                            spokenValue: settings.appSwitchModifier.displayName
                        )
                        if !settings.appSwitchModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier_to_direct")) {
                                recorder.applyAppSwitchModifier([])
                            }
                        }
                    }

                    modifierPresets(title: L10n.string("shortcuts.app_trigger.title"),
                                    current: settings.appSwitchModifier,
                                    apply: recorder.applyAppSwitchModifier)

                    if recorder.feedbackTarget == .appSwitchModifier, recorder.feedbackResult.severity == .blocking {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 32)
                    }
                }
                .padding(.vertical, 2)

                // 3. 临时跳过菜单栏切屏修饰键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsRowIcon(symbol: "hand.raised.slash")
                        shortcutLabel(.scrollBypassModifier, title: "shortcuts.bypass.title", detail: L10n.string("shortcuts.bypass.subtitle"))
                        Spacer(minLength: 8)
                        shortcutButton(
                            .scrollBypassModifier,
                            title: L10n.string("shortcuts.bypass.title"),
                            keys: settings.scrollBypassModifier.keycapSymbols,
                            spokenValue: settings.scrollBypassModifier.displayName
                        )
                        if !settings.scrollBypassModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier")) {
                                recorder.applyBypassModifier([])
                            }
                        }
                    }

                    if recorder.feedbackTarget == .scrollBypassModifier {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 32)
                    }
                }
                .padding(.vertical, 2)

                // 4. 取消应用切换按键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsRowIcon(symbol: "escape")
                        shortcutLabel(.appSwitchCancelKey, title: "shortcuts.cancel.title", detail: nil)
                        Spacer(minLength: 8)
                        shortcutButton(
                            .appSwitchCancelKey,
                            title: L10n.string("shortcuts.cancel.title"),
                            keys: settings.appSwitchCancelKeyCode.map { [KeyCodeFormatter.displaySymbol(for: $0)] } ?? []
                        )
                        if settings.appSwitchCancelKeyCode != nil {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.cancel_key")) {
                                recorder.clearCancelKey()
                            }
                        }
                    }

                    if settings.appSwitchCancelKeyCode != RecognizerConfig.defaultAppSwitchCancelKeyCode {
                        Button(L10n.string("shortcuts.restore_esc")) {
                            recorder.restoreCancelKey()
                        }
                        .buttonStyle(.link)
                        .font(.callout)
                        .padding(.leading, 32)
                    }
                    if recorder.feedbackTarget == .appSwitchCancelKey {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 32)
                    }
                }
                .padding(.vertical, 2)
            } header: {
                HStack {
                    Text(L10n.string("shortcuts.section.menubar"))
                    Spacer()
                    Button {
                        recorder.swapSpaceAndAppModifiers()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(L10n.string("shortcuts.swap_triggers"))
                                .font(.callout)
                        }
                    }
                    .buttonStyle(.link)
                }
            }

            Section {
                // 5. 全局打开设置窗口快捷键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsRowIcon(symbol: "keyboard")
                        Text(L10n.string("shortcuts.global_settings.title"))
                        Spacer(minLength: 8)
                        shortcutButton(
                            .globalSettingsHotKey,
                            title: L10n.string("shortcuts.recording.label"),
                            keys: settings.settingsHotKey?.keycapSymbols ?? []
                        )
                        .disabled(!settings.enableSettingsHotKey)

                        if settings.settingsHotKey != nil {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.global_hotkey")) {
                                recorder.clearGlobalSettingsHotKey()
                            }
                            .disabled(!settings.enableSettingsHotKey)
                        }

                        Toggle(L10n.string("shortcuts.global_settings.title"), isOn: $settings.enableSettingsHotKey)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }

                    if let feedback = settingsHotKeyFeedback {
                        ShortcutFeedbackBanner(result: feedback)
                            .padding(.leading, 32)
                    }
                }
                .padding(.vertical, 2)
                .onChange(of: settings.enableSettingsHotKey) { enabled in
                    guard !enabled else { return }
                    if recorder.activeTarget == .globalSettingsHotKey { recorder.stopRecording() }
                    if recorder.feedbackTarget == .globalSettingsHotKey { recorder.clearFeedback() }
                }
            } header: {
                HStack {
                    Text(L10n.string("shortcuts.section.global"))
                    Spacer()
                    Button(L10n.string("action.reset_shortcuts")) {
                        recorder.stopRecording()
                        navigation.pendingReset = .shortcuts
                    }
                    .buttonStyle(.link)
                    .font(.callout)
                }
            } footer: {
                if recorder.activeTarget == .globalSettingsHotKey {
                    Text(L10n.string("shortcuts.recording.cancel"))
                } else if settings.enableSettingsHotKey && settings.settingsHotKey == nil {
                    Text(L10n.string("shortcuts.global_settings.unset"))
                }
            }
        }
    }

    private var settingsHotKeyFeedback: ShortcutConflictResult? {
        guard settings.enableSettingsHotKey else { return nil }
        // 行内优先解释新组合为何未被接受。页首仍反映已保存组合的注册状态。
        if recorder.feedbackTarget == .globalSettingsHotKey, recorder.feedbackResult.severity != .none {
            return recorder.feedbackResult
        }
        return appState.hotKeyRegistrationError.map { ShortcutConflictResult(severity: .blocking, message: $0) }
    }

    private var shortcutSummary: ShortcutConflictResult {
        let active = recorder.overallConflictSummary(
            settings: settings,
            hotKeyRegistrationError: appState.hotKeyRegistrationError
        )
        // 触发方式的使用提示留在对应行。页首只提示当前冲突或阻止重新启用的冲突。
        if active.severity == .blocking { return active }
        if !settings.enableSpaceSwitching, let message = settings.spaceActivationConflict?.message {
            return ShortcutConflictResult(severity: .warning, message: L10n.string("shortcuts.space_trigger.title") + " · " + message)
        }
        if !settings.optionScrollSwitchesApps, let message = settings.appActivationConflict?.message {
            return ShortcutConflictResult(severity: .warning, message: L10n.string("shortcuts.app_trigger.title") + " · " + message)
        }
        return .ok
    }

    private func modifierPresets(title: String, current: ModifierKeyMask,
                                 apply: @escaping (ModifierKeyMask) -> Void) -> some View {
        let standard: [ModifierKeyMask] = [[], .option, .control, .shift, .command]
        return Picker(title, selection: Binding(get: { current }, set: apply)) {
            Text(L10n.string("shortcuts.modifier.none_compact")).tag(ModifierKeyMask())
            ForEach(Array(standard.dropFirst()), id: \.self) { key in
                Text(key.displayName).tag(key)
            }
            if !standard.contains(current) {
                Text(current.compactSymbols).tag(current)
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .controlSize(.small)
        .padding(.leading, 32)
    }

    // MARK: - 通用与状态栏

    private var menuBarHint: String {
        if settings.enableSettingsHotKey, let key = settings.settingsHotKey {
            if appState.hotKeyRegistrationError != nil {
                return L10n.string("general.hide_menubar.subtitle.occupied")
            }
            return L10n.format("general.hide_menubar.subtitle.hotkey", key.displayString)
        }
        return L10n.string(settings.showInDock
            ? "general.hide_menubar.subtitle.dock"
            : "general.hide_menubar.subtitle.no_hotkey")
    }

    @ViewBuilder private var generalSection: some View {
        let shortcutUnavailable = settings.enableSettingsHotKey && appState.hotKeyRegistrationError != nil
        Section {
            HStack(spacing: 10) {
                AppBrandIconView(size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.string("app.name")).font(.headline)
                    if let appVersionText { Text(appVersionText).font(.callout).foregroundStyle(.secondary) }
                }
                Spacer()
                Button(L10n.string("action.quit_app")) { appState.quitApp() }
                    .help(L10n.string("general.quit.subtitle"))
            }
        }
        Section {
            languageSelectorRow

            settingsToggleRow(
                symbol: "power",
                title: L10n.string("general.launch_at_login.title"),
                subtitle: launchAtLogin.lastErrorMessage ?? (launchAtLogin.requiresApproval
                    ? L10n.string("general.launch_at_login.pending") : nil),
                subtitleIsError: launchAtLogin.lastErrorMessage != nil,
                link: loginItemsLink,
                isOn: launchAtLoginBinding
            )

            settingsToggleRow(
                symbol: "menubar.rectangle",
                title: L10n.string("settings.show_menubar"),
                subtitle: settings.hideStatusBarIcon || shortcutUnavailable ? menuBarHint : nil,
                subtitleIsError: shortcutUnavailable,
                hint: menuBarHint,
                link: shortcutUnavailable ? editShortcutsLink : nil,
                isOn: Binding(get: { !settings.hideStatusBarIcon }, set: { settings.hideStatusBarIcon = !$0 })
            )

            settingsToggleRow(
                symbol: "dock.rectangle",
                title: L10n.string("general.show_dock.title"),
                hint: L10n.string("general.show_dock.subtitle"),
                isOn: $settings.showInDock
            )
        }
        Section {
            HStack(spacing: 10) {
                SettingsRowIcon(symbol: SettingsTab.checks.symbol)
                Text(L10n.string("general.diagnostics.title"))
                Spacer(minLength: 10)
                Button(L10n.string("general.diagnostics.action")) {
                    appState.refreshDisplays()
                    navigation.selectedTab = .checks
                }
                .controlSize(.small)
            }
            .padding(.vertical, 2)
        }
    }

    private var languageSelectorRow: some View {
        HStack(spacing: 10) {
            SettingsRowIcon(symbol: "globe")
            Text(L10n.string("general.language.title"))
            Spacer(minLength: 10)
            Picker(L10n.string("general.language.title"), selection: $settings.appLanguage) {
                Text(L10n.string("general.language.system"))
                    .tag(L10n.systemLanguageOption)
                Divider()
                ForEach(L10n.bundledLanguageOptions) { option in
                    Text(option.displayName)
                        .tag(option.code)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 142)
            .help(settings.appLanguage == L10n.systemLanguageOption
                ? L10n.format("general.language.subtitle.system", L10n.nativeDisplayName(forLocalization: L10n.systemResolvedLanguageCode))
                : L10n.string("general.language.subtitle.manual"))
        }
        .padding(.vertical, 2)
    }

    // MARK: - Persistent service controls

    private var statusAction: RowLink? {
        switch status {
        case .needsPermission:
            return (L10n.string("action.authorize"), { appState.openPermissionOnboarding() })
        case .stopped:
            return (L10n.string("action.retry_service"), { appState.retryService() })
        case .timedPause:
            if let pause = appState.pauseLabels { return (pause.action, { appState.session.resume() }) }
        case .excluded where navigation.selectedTab != .exclusions:
            return (L10n.string("pause.manage"), { navigation.selectedTab = .exclusions })
        case .conflict where navigation.selectedTab != .shortcuts:
            return editShortcutsLink
        case .singleSpace, .spaceIssue:
            guard navigation.selectedTab != .checks else { return nil }
            return (L10n.string("tab.checks"), { navigation.selectedTab = .checks })
        default: break
        }
        return nil
    }

    private var settingsFooter: some View {
        HStack(spacing: 10) {
            if appState.isAccessibilityTrusted {
                Toggle(L10n.string("switching.master"), isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .accessibilityLabel(L10n.string("switching.master"))
                    .help(settings.isEnabled ? L10n.string("popover.toggle.pause_help") : L10n.string("popover.toggle.resume_help"))
                Divider().frame(height: 14)
            }
            Label(status == .timedPause ? appState.pauseLabels?.deadline ?? status.text : status.text,
                  systemImage: status.symbol)
                .labelStyle(StatusLabelStyle(color: status.color))
            if let link = statusAction {
                Button(link.title, action: link.action)
            }
            Spacer(minLength: 4)
            Button(L10n.string("action.reset_all_defaults") + "…") {
                recorder.stopRecording()
                navigation.pendingReset = .all
            }
            .fixedSize()
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private struct StatusLabelStyle: LabelStyle {
        let color: Color
        @Environment(\.interfaceDisplay) private var display

        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon.foregroundStyle(display.highContrast ? Color.primary : color)
                configuration.title
            }
        }
    }

    // MARK: - 通用分组行

    private func clearShortcutButton(help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help)
    }

    @ViewBuilder private func settingsToggleRow(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        subtitleIsError: Bool = false,
        hint: String? = nil,
        link: RowLink? = nil,
        disableToggle: Bool = false,
        isOn: Binding<Bool>
    ) -> some View {
        let row = HStack(spacing: 10) {
            SettingsRowIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body)
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Group {
                        if subtitleIsError {
                            Label(subtitle, systemImage: "exclamationmark.triangle.fill")
                                .labelStyle(StatusLabelStyle(color: .orange))
                        } else {
                            Text(subtitle).foregroundStyle(.secondary)
                        }
                    }
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let link {
                    Button(link.title, action: link.action)
                        .buttonStyle(.link)
                        .font(.callout)
                        .padding(.top, 3)
                }
            }
            Spacer(minLength: 10)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityHint(subtitle ?? hint ?? "")
                .disabled(disableToggle)
        }
        .padding(.vertical, 2)

        if let hint { row.help(hint) } else { row }
    }
}
