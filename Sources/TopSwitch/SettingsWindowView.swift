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

    /// 保留旧页签标识，兼容偏好和菜单中的分项入口。
    static let toolbarTabs: [SettingsTab] = [.general, .spaces, .sensitivity, .shortcuts, .exclusions, .about]

    var toolbarRepresentative: SettingsTab {
        switch self {
        case .appSwitch: return .spaces
        case .checks: return .general
        default: return self
        }
    }

    var windowTitle: String {
        toolbarRepresentative == .spaces ? L10n.string("tab.switching") : title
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
        let saved = defaults?.string(forKey: Self.paneKey).flatMap(SettingsTab.init(rawValue:))
        selectedTab = saved?.toolbarRepresentative ?? .spaces
    }

    private(set) var checksOrigin: SettingsTab = .general
    @Published var selectedTab: SettingsTab {
        didSet {
            guard selectedTab != oldValue else { return }
            if directions != nil { directions = nil }
            if selectedTab == .checks {
                // 诊断是临时详情。关闭窗口后仍从原页恢复。
                checksOrigin = oldValue
            } else {
                defaults?.set(selectedTab.toolbarRepresentative.rawValue, forKey: Self.paneKey)
            }
        }
    }
    @Published var pendingReset: ResetScope?

    @Published private var directions: SettingsTab?

    func showingDirections(for tab: SettingsTab) -> Binding<Bool> {
        Binding(get: { self.directions == tab }, set: { show in
            if show { self.directions = tab }
            else if self.directions == tab { self.directions = nil }
        })
    }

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
        if let threshold, threshold != settings.swipeThresholdPt { settings.swipeThresholdPt = threshold }
        if let cooldown, cooldown != settings.wheelCooldownSeconds { settings.wheelCooldownSeconds = cooldown }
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
    static let minimumSize = CGSize(width: 580, height: 166)
    static func preferredSize(for tab: SettingsTab) -> CGSize {
        switch tab {
        case .general: return CGSize(width: defaultSize.width, height: 376)
        case .about: return CGSize(width: defaultSize.width, height: 204)
        case .spaces, .appSwitch: return CGSize(width: defaultSize.width, height: 178)
        case .sensitivity: return CGSize(width: defaultSize.width, height: 360)
        case .shortcuts: return CGSize(width: defaultSize.width, height: 390)
        case .exclusions: return CGSize(width: defaultSize.width, height: 330)
        case .checks: return CGSize(width: defaultSize.width, height: 346)
        }
    }

    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var recorder: ShortcutRecorderController
    @Environment(\.interfaceDisplay) private var display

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
                    GesturePreviewSection(settings: settings, preferApps: appState.displayIssue == .single)
                    sensitivitySection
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
            .transition(.opacity)
            .animation(display.reduceMotion ? nil : .easeOut(duration: 0.14), value: navigation.selectedTab)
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

    var unifiedSwitchingSections: some View {
        Section {
            switchingRow(apps: false)
            switchingRow(apps: true)
        } footer: {
            if recorder.feedbackTarget == .scrollBypassModifier, recorder.feedbackResult.severity == .blocking {
                // A swap can be blocked by the bypass key, edited on the Shortcuts pane.
                HStack {
                    ShortcutFeedbackBanner(result: recorder.feedbackResult)
                    Button(editShortcutsLink.title, action: editShortcutsLink.action).buttonStyle(.link)
                }
            }
        }
    }

    private func switchingRow(apps: Bool) -> some View {
        let tab: SettingsTab = apps ? .appSwitch : .spaces
        let target: ShortcutRecordingTarget = apps ? .appSwitchModifier : .spaceSwitchModifier
        let modifier = apps ? settings.appSwitchModifier : settings.spaceSwitchModifier
        let enabled = apps ? $settings.optionScrollSwitchesApps : $settings.enableSpaceSwitching
        let conflict = apps ? settings.appActivationConflict : settings.spaceActivationConflict
        let blocked = !enabled.wrappedValue && conflict != nil
        let shown = navigation.showingDirections(for: tab)
        let title = L10n.string(apps ? "shortcuts.app_trigger.title" : "shortcuts.space_trigger.title")
        let hint = settings.triggerSummary(apps: apps)
        let recording = recorder.activeTarget == target
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 14) {
                HStack(spacing: 10) {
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
                    .disabled(!enabled.wrappedValue)
                    .popover(isPresented: shown, arrowEdge: .bottom) { axesDetailPopover(apps: apps) }
                Toggle(L10n.string(apps ? "apps.enable.title" : "spaces.enable.title"), isOn: enabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.string(apps ? "apps.enable.title" : "spaces.enable.title"))
                    .accessibilityHint(conflict?.message ?? hint)
                    .disabled(blocked)
            }
            shortcutNotice(target)
            if !apps, enabled.wrappedValue, conflict == nil,
               let issue = appState.displayIssue, recorder.activeTarget != target {
                Button(L10n.string(issue == .single ? "checks.add_space" : "checks.inspect")) {
                    navigation.selectedTab = .checks
                }
                .buttonStyle(.link)
                .font(.callout)
                .padding(.leading, 32)
            }
        }
        .padding(.vertical, 5)
        .onChange(of: enabled.wrappedValue) { _ in recorder.clearFeedback() }
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.12), value: recording)
    }

    func axesDetailPopover(apps: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string(apps ? "apps.section.direction" : "spaces.section.direction"))
                .font(.headline)
            Label(L10n.string("direction.column.mouse"), systemImage: "computermouse")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            directionRow(apps: apps, wheel: true, vertical: true,
                         inverted: apps ? $settings.invertAppSwitchWheelVertical : $settings.invertWheelVertical)
            directionRow(apps: apps, wheel: true, vertical: false,
                         inverted: apps ? $settings.invertAppSwitchWheelHorizontal : $settings.invertWheelHorizontal)
            Divider()
            Label(L10n.string("direction.column.trackpad"), systemImage: "hand.draw")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            directionRow(apps: apps, wheel: false, vertical: true,
                         inverted: apps ? $settings.invertAppSwitchSwipeVertical : $settings.invertSwipeVertical)
            directionRow(apps: apps, wheel: false, vertical: false,
                         inverted: apps ? $settings.invertAppSwitchSwipeHorizontal : $settings.invertSwipeHorizontal)
        }
        .padding(18)
        .frame(width: 464)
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
        return Toggle(isOn: inverted) {
            HStack(spacing: 12) {
                Text(L10n.string("direction.reverse." + device + "." + axis))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    mapping(first, action: a, target: targetA)
                    mapping(second, action: b, target: targetB)
                }
                .animation(display.reduceMotion ? nil : .easeOut(duration: 0.12), value: inverted.wrappedValue)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toggleStyle(.switch)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint("\(a) → \(targetA), \(b) → \(targetB)")
        .padding(.vertical, 3)
    }

    private func mapping(_ arrow: String, action: String, target: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow." + arrow).frame(width: 14).foregroundStyle(.tint)
            Text(target).fixedSize(horizontal: false, vertical: true)
        }
        .help(action + " → " + target)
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
            sensitivityRow("threshold", symbol: "arrow.left.and.right", value: thresholdBinding,
                           range: RecognizerConfig.swipeThresholdRange, step: 1, unit: "pt")
            sensitivityRow("cooldown", symbol: "timer", value: cooldownMillisecondsBinding,
                           range: 100...600, step: 10, unit: "ms")
            settingsToggleRow(
                symbol: "hand.raised",
                title: L10n.string("sensitivity.consume.title"),
                hint: L10n.string("sensitivity.consume.subtitle"),
                isOn: $settings.consumeScrollEvent
            )
        } footer: {
            if navigation.previousSensitivity != nil || settings.sensitivity != .defaults {
                sensitivityActions.padding(.top, 5)
            }
        }
    }

    private func sensitivityRow(_ key: String, symbol: String, value: Binding<Double>,
                                range: ClosedRange<Double>, step: Double, unit: String) -> some View {
        let prefix = "sensitivity." + key
        let title = L10n.string(prefix + ".title")
        let hint = L10n.string(prefix + ".subtitle")
        let reading = "\(Int(value.wrappedValue.rounded())) \(unit)"
        return HStack(spacing: 10) {
            SettingsRowIcon(symbol: symbol)
            Text(title)
                .frame(width: 138, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            sensitivitySlider(value, in: range, title: title, unit: unit)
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
                    Stepper(title + " · " + L10n.string("sensitivity.fine"), value: value, in: range, step: step)
                        .accessibilityValue(reading)
                }
        }
        .padding(.vertical, 4)
    }

    // MARK: - 快捷键

    @ViewState private var systemShortcutConflict: ShortcutConflictResult?

    private func checkSystemShortcut() {
        guard settings.enableSettingsHotKey, let shortcut = settings.settingsHotKey else {
            systemShortcutConflict = nil
            return
        }
        // 系统键位查询涉及动态库。录制中的每次按键和普通布局刷新都无需重读。
        let result = ShortcutConflictDetector.validateGlobalSettingsHotKey(shortcut)
        systemShortcutConflict = result.severity == .blocking ? result : nil
    }

    @ViewBuilder private var shortcutsSection: some View {
        Section {
            shortcutRow(.spaceSwitchModifier, title: "shortcuts.space_trigger.title", symbol: SettingsTab.spaces.symbol,
                        modifier: settings.spaceSwitchModifier)
            shortcutRow(.appSwitchModifier, title: "shortcuts.app_trigger.title", symbol: SettingsTab.appSwitch.symbol,
                        modifier: settings.appSwitchModifier)
            shortcutRow(.scrollBypassModifier, title: "shortcuts.bypass.title", symbol: "hand.raised.slash",
                        modifier: settings.scrollBypassModifier)
            shortcutRow(.appSwitchCancelKey, title: "shortcuts.cancel.title", symbol: "escape")
        } header: {
            HStack {
                Text(L10n.string("shortcuts.section.menubar"))
                Spacer()
                Menu {
                    Button(L10n.string("shortcuts.swap_triggers")) { recorder.swapSpaceAndAppModifiers() }
                    Divider()
                    Button(L10n.string("action.reset_shortcuts") + "…") {
                        recorder.stopRecording()
                        navigation.pendingReset = .shortcuts
                    }
                } label: {
                    Label(L10n.string("shortcuts.options"), systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.string("shortcuts.options"))
            }
        }

        Section(L10n.string("shortcuts.section.global")) {
            shortcutRow(.globalSettingsHotKey, title: "shortcuts.global_settings.title", symbol: "keyboard")
                .onAppear { checkSystemShortcut() }
                .onChange(of: settings.settingsHotKey) { _ in checkSystemShortcut() }
                .onChange(of: settings.enableSettingsHotKey) { enabled in
                    checkSystemShortcut()
                    guard !enabled else { return }
                    if recorder.activeTarget == .globalSettingsHotKey { recorder.stopRecording() }
                    if recorder.feedbackTarget == .globalSettingsHotKey { recorder.clearFeedback() }
                }
        }
    }

    private func shortcutRow(_ target: ShortcutRecordingTarget, title key: String, symbol: String,
                             modifier: ModifierKeyMask? = nil) -> some View {
        let title = L10n.string(key)
        let global = target == .globalSettingsHotKey
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                SettingsRowIcon(symbol: symbol)
                Text(title)
                Spacer(minLength: 8)
                shortcutControl(target, title: title, modifier: modifier)
                    .disabled(global && !settings.enableSettingsHotKey)
                if global {
                    Toggle(title, isOn: $settings.enableSettingsHotKey)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            shortcutNotice(target)
        }
        .padding(.vertical, 3)
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.12), value: recorder.activeTarget == target)
    }

    @ViewBuilder private func shortcutControl(_ target: ShortcutRecordingTarget, title: String,
                                              modifier: ModifierKeyMask?, inline: Bool = false) -> some View {
        if recorder.activeTarget == target {
            ShortcutRecorderButton(recordingHint: recordingHint(for: target)) { recorder.stopRecording() }
                .accessibilityLabel(title)
                .accessibilityValue(recordingHint(for: target))
                .accessibilityHint(L10n.string("shortcuts.recording.cancel"))
        } else if target == .globalSettingsHotKey, settings.settingsHotKey == nil {
            Button(L10n.string("shortcuts.record")) { recorder.startRecording(for: target) }
                .accessibilityLabel(L10n.string("shortcuts.recording.label"))
        } else {
            shortcutMenu(target, title: title, modifier: modifier, inline: inline)
        }
    }

    @ViewBuilder private func shortcutNotice(_ target: ShortcutRecordingTarget) -> some View {
        if recorder.activeTarget == target {
            Text(L10n.string("shortcuts.recording.cancel"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 32)
        } else if let feedback = shortcutFeedback(for: target) {
            ShortcutFeedbackBanner(result: feedback).padding(.leading, 32)
        }
    }

    private func recordingHint(for target: ShortcutRecordingTarget) -> String {
        let preview = recorder.liveModifierPreview
        switch target {
        case .appSwitchCancelKey:
            return L10n.string("shortcuts.recording.key")
        case .globalSettingsHotKey:
            return preview.isEmpty ? L10n.string("shortcuts.recording.combo") : "\(preview.compactSymbols) + ?"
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
            return settings.spaceActivationConflict
        case .appSwitchModifier:
            // 重复的触发键只在被挡住的一行显示。应用切换优先于桌面切换。
            if settings.enableSpaceSwitching, settings.optionScrollSwitchesApps,
               settings.appSwitchModifier == settings.spaceSwitchModifier { return nil }
            return settings.appActivationConflict
        case .globalSettingsHotKey where settings.enableSettingsHotKey:
            return appState.hotKeyRegistrationError.map { ShortcutConflictResult(severity: .blocking, message: $0) }
                ?? systemShortcutConflict
        default:
            return nil
        }
    }

    private func shortcutMenu(_ target: ShortcutRecordingTarget, title: String,
                              modifier: ModifierKeyMask?, inline: Bool) -> some View {
        let global = target == .globalSettingsHotKey
        let bypass = target == .scrollBypassModifier
        let empty = L10n.string(inline ? "switching.direct"
            : (modifier != nil && !bypass ? "shortcuts.placeholder.none" : "shortcuts.placeholder.not_set"))
        let value: String
        if let modifier { value = modifier.isEmpty ? empty : modifier.displayName }
        else if global { value = settings.settingsHotKey?.displayString ?? empty }
        else { value = settings.appSwitchCancelKeyCode.map(KeyCodeFormatter.displaySymbol(for:)) ?? empty }
        let label: String
        if inline, let modifier {
            label = modifier.isEmpty ? empty : L10n.format("switching.modified", modifier.compactSymbols)
        } else {
            label = modifier.map { $0.keycapSymbols.count > 1 ? $0.compactSymbols : value } ?? value
        }
        let hint = inline ? settings.triggerSummary(apps: target == .appSwitchModifier)
            : (bypass ? L10n.string("shortcuts.bypass.subtitle") : title)
        return Menu {
            if let modifier {
                let presets: [ModifierKeyMask] = [[], .option, .control, .shift, .command]
                Picker(title, selection: Binding(get: { modifier }, set: { selected in
                    switch target {
                    case .spaceSwitchModifier: recorder.applySpaceSwitchModifier(selected)
                    case .appSwitchModifier: recorder.applyAppSwitchModifier(selected)
                    default: recorder.applyBypassModifier(selected)
                    }
                })) {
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
            if global, settings.settingsHotKey != nil {
                Button(L10n.string("shortcuts.clear")) { recorder.clearGlobalSettingsHotKey() }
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
        .help(hint)
        // 在菜单本身提供名称和完整读数，避免系统把可见的简写当成触发键名称。
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(inline ? Text(verbatim: value) : Text(verbatim: value).speechAlwaysIncludesPunctuation())
        .accessibilityHint(inline || bypass ? hint : "")
    }

    // MARK: - 通用与状态栏

    private var menuBarHint: String {
        if settings.enableSettingsHotKey, let key = settings.settingsHotKey {
            if appState.hotKeyRegistrationError != nil {
                return L10n.string("general.hide_menubar.subtitle.occupied")
            }
            return L10n.format("general.hide_menubar.subtitle.hotkey", key.displayString)
        }
        return L10n.string("general.hide_menubar.subtitle.no_hotkey")
    }

    @ViewBuilder var generalSection: some View {
        let shortcutUnavailable = settings.enableSettingsHotKey && appState.hotKeyRegistrationError != nil
        Section {
            settingsToggleRow(
                symbol: "power",
                title: L10n.string("switching.master"),
                subtitle: serviceDetail,
                subtitleIsError: status == .stopped || status == .conflict,
                link: serviceAction,
                isOn: $settings.isEnabled
            )

            settingsToggleRow(
                symbol: "person.crop.circle",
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
                subtitle: shortcutUnavailable ? menuBarHint : nil,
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
            languageSelectorRow

            Button {
                appState.refreshDisplays()
                navigation.selectedTab = .checks
            } label: {
                HStack(spacing: 10) {
                    SettingsRowIcon(symbol: SettingsTab.checks.symbol)
                    Text(L10n.string("tab.checks"))
                    Spacer(minLength: 10)
                    Image(systemName: "chevron.forward")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
            .help(L10n.string("general.diagnostics.title"))
        } footer: {
            generalActions
                .padding(.top, 8)
        }
    }

    private var generalActions: some View {
        HStack {
            if settings.hideStatusBarIcon {
                Button(L10n.string("action.quit_app")) { appState.quitApp() }
                    .help(L10n.string("general.quit.subtitle"))
            }
            Spacer()
            Button(L10n.string("action.reset_all_defaults") + "…") {
                recorder.stopRecording()
                navigation.pendingReset = .all
            }
        }
        .controlSize(.small)
    }

    // macOS 26 起，菜单箭头的可见边缘比同一表单内的开关内缩 3.5 pt。
    private var languageMenuTrailingInset: CGFloat {
        if #available(macOS 26, *) { return -3.5 }
        return 0
    }

    private var languageSelectorRow: some View {
        HStack(spacing: 10) {
            SettingsRowIcon(symbol: "globe")
            Text(L10n.string("general.language.title")).accessibilityHidden(true)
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
            .fixedSize()
            .padding(.trailing, languageMenuTrailingInset)
            .help(settings.appLanguage == L10n.systemLanguageOption
                ? L10n.format("general.language.subtitle.system", L10n.nativeDisplayName(forLocalization: L10n.systemResolvedLanguageCode))
                : L10n.string("general.language.subtitle.manual"))
        }
        .padding(.vertical, 2)
    }

    // Only interruptions need additional detail next to the master switch.
    private var serviceDetail: String? {
        switch status {
        case .timedPause: return appState.pauseLabels?.deadline
        case .excluded, .stopped, .conflict, .noActions: return status.text
        default: return nil
        }
    }

    private var serviceAction: RowLink? {
        switch status {
        case .stopped: return (L10n.string("action.retry_service"), { appState.retryService() })
        case .timedPause:
            if let pause = appState.pauseLabels { return (pause.action, { appState.session.resume() }) }
        case .excluded: return (L10n.string("pause.manage"), { navigation.selectedTab = .exclusions })
        case .conflict: return editShortcutsLink
        case .noActions: return (L10n.string("tab.switching"), { navigation.selectedTab = .spaces })
        default: break
        }
        return nil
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

    @ViewBuilder private func settingsToggleRow(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        subtitleIsError: Bool = false,
        hint: String? = nil,
        link: RowLink? = nil,
        isOn: Binding<Bool>
    ) -> some View {
        let row = VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: isOn) {
                HStack(spacing: 10) {
                    SettingsRowIcon(symbol: symbol)
                    Text(title)
                    Spacer(minLength: 0)
                }
            }
            .toggleStyle(.switch)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(title)
            .accessibilityHint(hint ?? "")

            if subtitle != nil || link != nil {
                HStack(spacing: 8) {
                    if let subtitle {
                        if subtitleIsError {
                            Label(subtitle, systemImage: "exclamationmark.triangle.fill")
                                .labelStyle(StatusLabelStyle(color: .orange))
                        } else {
                            Text(subtitle).foregroundStyle(.secondary)
                        }
                    }
                    if let link {
                        Button(link.title, action: link.action)
                            .buttonStyle(.link)
                            .fixedSize()
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 32)
            }
        }
        .padding(.vertical, 2)
        if let hint { row.help(hint) } else { row }
    }
}
