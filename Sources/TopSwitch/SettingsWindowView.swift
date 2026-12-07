import SwiftUI
import TopSwitchCore

/// 设置窗口侧边栏功能页
enum SettingsTab: String, CaseIterable, Identifiable {
    case spaces
    case appSwitch
    case sensitivity
    case shortcuts
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spaces:
            return L10n.string("tab.spaces")
        case .appSwitch:
            return L10n.string("tab.app_switcher")
        case .sensitivity:
            return L10n.string("tab.sensitivity")
        case .shortcuts:
            return L10n.string("tab.shortcuts")
        case .general:
            return L10n.string("tab.general")
        }
    }

    var symbol: String {
        switch self {
        case .spaces:
            return "arrow.left.and.right.square.fill"
        case .appSwitch:
            return "rectangle.stack.fill"
        case .sensitivity:
            return "slider.horizontal.3"
        case .shortcuts:
            return "keyboard.fill"
        case .general:
            return "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .spaces:
            return .blue
        case .appSwitch:
            return .orange
        case .sensitivity:
            return .teal
        case .shortcuts:
            return .indigo
        case .general:
            return .gray
        }
    }
}

/// 侧边栏导航状态容器（避免使用 @State 宏，兼容仅安装 Command Line Tools 环境）
@MainActor
final class SettingsNavigationState: ObservableObject {
    @Published var selectedTab: SettingsTab = .spaces
}

/// 独立设置窗口视图：原生 macOS 侧边栏分页布局（零 @State 宏，基于标准 .lproj/Localizable.strings 多语言）
struct SettingsWindowView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var recorder: ShortcutRecorderController

    private var thresholdBinding: Binding<Double> {
        Binding<Double>(
            get: { settings.swipeThresholdPt },
            set: { settings.swipeThresholdPt = $0.rounded() }
        )
    }

    private var cooldownMillisecondsBinding: Binding<Double> {
        Binding<Double>(
            get: { round(settings.wheelCooldownSeconds * 1000.0) },
            set: {
                let stepped = ($0 / 10.0).rounded() * 10.0
                settings.wheelCooldownSeconds = stepped / 1000.0
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding<Bool>(
            get: { launchAtLogin.isEnabled },
            set: { launchAtLogin.setEnabled($0) }
        )
    }

    private var appVersionText: String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "TopSwitch v\(version)"
        }
        return "TopSwitch"
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebarPane
                .frame(width: 196)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 0.5)

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .id(settings.appLanguage)
        .frame(width: 680, height: 620)
        .onDisappear {
            recorder.stopRecording()
        }
    }

    // MARK: - 左侧原生毛玻璃侧边栏

    private var sidebarPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    AppBrandIconView(size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.string("app.name"))
                            .font(.system(size: 13.5, weight: .semibold))
                        StatusCapsuleBadge(
                            isTrusted: appState.isAccessibilityTrusted,
                            isEnabled: settings.isEnabled,
                            isRunning: appState.isEventTapRunning
                        )
                    }
                    Spacer(minLength: 0)
                }

                if !appState.isAccessibilityTrusted {
                    Button(L10n.string("action.grant_permission")) {
                        appState.openPermissionOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
                } else {
                    HStack {
                        Text(settings.isEnabled ? L10n.string("status.enabled_short") : L10n.string("status.paused_short"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Toggle("", isOn: $settings.isEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Rectangle()
                .fill(Color.primary.opacity(0.065))
                .frame(height: 0.5)
                .padding(.horizontal, 12)

            VStack(spacing: 3) {
                ForEach(SettingsTab.allCases) { tab in
                    sidebarRow(for: tab)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            Spacer(minLength: 8)

            HStack {
                Text(appVersionText)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .background(
            VisualEffectSurfaceView(material: .sidebar, blendingMode: .behindWindow)
        )
    }

    private func sidebarRow(for tab: SettingsTab) -> some View {
        let isSelected = navigation.selectedTab == tab
        let hasShortcutAlert: Bool = {
            guard tab == .shortcuts else { return false }
            let summary = recorder.overallConflictSummary(
                settings: settings,
                hotKeyRegistrationError: appState.hotKeyRegistrationError
            )
            return summary.severity == .blocking
        }()

        return Button {
            if navigation.selectedTab != tab {
                recorder.stopRecording()
                navigation.selectedTab = tab
            }
        } label: {
            HStack(spacing: 9) {
                SettingsCategoryBadge(symbol: tab.symbol, tint: tab.tint, size: 22)
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Spacer(minLength: 4)
                if hasShortcutAlert {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 6.5, height: 6.5)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 右侧功能页详情区域

    private var detailPane: some View {
        Form {
            switch navigation.selectedTab {
            case .spaces:
                spaceEnableSection
                spaceDirectionSection
            case .appSwitch:
                appSwitchEnableSection
                appSwitchDirectionSection
            case .sensitivity:
                sensitivitySection
            case .shortcuts:
                shortcutsSection
            case .general:
                generalSection
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            harmoniousBottomBar
        }
    }

    // MARK: - Page 1: 桌面切换

    private var spaceEnableSection: some View {
        Section(L10n.string("spaces.section.enable")) {
            settingsToggleRow(
                symbol: "arrow.left.and.right.square.fill",
                tint: .blue,
                title: L10n.string("spaces.enable.title"),
                subtitle: nil,
                isOn: $settings.enableSpaceSwitching
            )
        }
    }

    private var spaceDirectionSection: some View {
        Section {
            DirectionMappingVisualizer(
                invertWheelVertical: settings.invertWheelVertical,
                invertWheelHorizontal: settings.invertWheelHorizontal,
                invertSwipeVertical: settings.invertSwipeVertical,
                invertSwipeHorizontal: settings.invertSwipeHorizontal,
                compact: false,
                primaryTarget: L10n.string("direction.space.left"),
                secondaryTarget: L10n.string("direction.space.right")
            )
            .padding(.vertical, 2)

            settingsToggleRow(
                symbol: "computermouse.fill",
                tint: .blue,
                title: L10n.string("spaces.invert.wheel.vertical.title"),
                subtitle: L10n.string("spaces.invert.wheel.vertical.subtitle"),
                isOn: $settings.invertWheelVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .blue,
                title: L10n.string("spaces.invert.wheel.horizontal.title"),
                subtitle: L10n.string("spaces.invert.wheel.horizontal.subtitle"),
                isOn: $settings.invertWheelHorizontal
            )

            settingsToggleRow(
                symbol: "hand.draw.fill",
                tint: .indigo,
                title: L10n.string("spaces.invert.swipe.vertical.title"),
                subtitle: L10n.string("spaces.invert.swipe.vertical.subtitle"),
                isOn: $settings.invertSwipeVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .indigo,
                title: L10n.string("spaces.invert.swipe.horizontal.title"),
                subtitle: L10n.string("spaces.invert.swipe.horizontal.subtitle"),
                isOn: $settings.invertSwipeHorizontal
            )
        } header: {
            Text(L10n.string("spaces.section.direction"))
        } footer: {
            Text(L10n.string("spaces.direction.footer"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .disabled(!settings.enableSpaceSwitching)
        .opacity(settings.enableSpaceSwitching ? 1.0 : 0.55)
    }

    // MARK: - Page 2: 应用切换

    private var appSwitchEnableSection: some View {
        Section(L10n.string("apps.section.enable")) {
            settingsToggleRow(
                symbol: "rectangle.stack.fill",
                tint: .orange,
                title: L10n.string("apps.enable.title"),
                subtitle: nil,
                isOn: $settings.optionScrollSwitchesApps
            )
        }
    }

    private var appSwitchDirectionSection: some View {
        Section {
            DirectionMappingVisualizer(
                invertWheelVertical: settings.invertAppSwitchWheelVertical,
                invertWheelHorizontal: settings.invertAppSwitchWheelHorizontal,
                invertSwipeVertical: settings.invertAppSwitchSwipeVertical,
                invertSwipeHorizontal: settings.invertAppSwitchSwipeHorizontal,
                compact: false,
                primaryTarget: L10n.string("direction.app.previous"),
                secondaryTarget: L10n.string("direction.app.next")
            )
            .padding(.vertical, 2)

            settingsToggleRow(
                symbol: "computermouse.fill",
                tint: .orange,
                title: L10n.string("apps.invert.wheel.vertical.title"),
                subtitle: L10n.string("apps.invert.wheel.vertical.subtitle"),
                isOn: $settings.invertAppSwitchWheelVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .orange,
                title: L10n.string("apps.invert.wheel.horizontal.title"),
                subtitle: L10n.string("apps.invert.wheel.horizontal.subtitle"),
                isOn: $settings.invertAppSwitchWheelHorizontal
            )

            settingsToggleRow(
                symbol: "hand.draw.fill",
                tint: .pink,
                title: L10n.string("apps.invert.swipe.vertical.title"),
                subtitle: L10n.string("apps.invert.swipe.vertical.subtitle"),
                isOn: $settings.invertAppSwitchSwipeVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .pink,
                title: L10n.string("apps.invert.swipe.horizontal.title"),
                subtitle: L10n.string("apps.invert.swipe.horizontal.subtitle"),
                isOn: $settings.invertAppSwitchSwipeHorizontal
            )
        } header: {
            Text(L10n.string("apps.section.direction"))
        } footer: {
            Text(L10n.string("apps.direction.footer"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .disabled(!settings.optionScrollSwitchesApps)
        .opacity(settings.optionScrollSwitchesApps ? 1.0 : 0.55)
    }

    // MARK: - Page 3: 灵敏度与交互

    private var sensitivitySection: some View {
        Section(L10n.string("sensitivity.section")) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    SettingsCategoryBadge(symbol: "arrow.left.and.right", tint: .teal)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.string("sensitivity.threshold.title"))
                            .font(.system(size: 13))
                        Text(L10n.string("sensitivity.threshold.subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ValuePillBadge(text: "\(Int(round(settings.swipeThresholdPt))) pt")
                }

                VStack(spacing: 2) {
                    Slider(
                        value: thresholdBinding,
                        in: RecognizerConfig.swipeThresholdRange
                    )
                    .controlSize(.small)

                    HStack {
                        Text(L10n.string("sensitivity.threshold.min"))
                        Spacer()
                        Text(L10n.string("sensitivity.threshold.max"))
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                }
                .padding(.leading, 34)
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    SettingsCategoryBadge(symbol: "timer", tint: .purple)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.string("sensitivity.cooldown.title"))
                            .font(.system(size: 13))
                        Text(L10n.string("sensitivity.cooldown.subtitle"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ValuePillBadge(text: "\(Int(round(settings.wheelCooldownSeconds * 1000))) ms")
                }

                VStack(spacing: 2) {
                    Slider(
                        value: cooldownMillisecondsBinding,
                        in: 100...600
                    )
                    .controlSize(.small)

                    HStack {
                        Text(L10n.string("sensitivity.cooldown.min"))
                        Spacer()
                        Text(L10n.string("sensitivity.cooldown.max"))
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                }
                .padding(.leading, 34)
            }
            .padding(.vertical, 2)

            settingsToggleRow(
                symbol: "hand.raised.fill",
                tint: .cyan,
                title: L10n.string("sensitivity.consume.title"),
                subtitle: L10n.string("sensitivity.consume.subtitle"),
                isOn: $settings.consumeScrollEvent
            )
        }
    }

    // MARK: - Page 4: 快捷键

    private var shortcutsSection: some View {
        Group {
            Section {
                shortcutStatusOverviewRow
            }

            Section {
                // 1. 桌面切换触发方式
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsCategoryBadge(symbol: "arrow.left.and.right.square.fill", tint: .blue)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.string("shortcuts.space_trigger.title"))
                                .font(.system(size: 13))
                            Text(settings.spaceSwitchModifier.isEmpty
                                 ? L10n.string("shortcuts.space_trigger.subtitle.direct")
                                 : L10n.format("shortcuts.space_trigger.subtitle.modifier", settings.spaceSwitchModifier.displayName))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        ShortcutRecorderButton(
                            keys: settings.spaceSwitchModifier.keycapSymbols,
                            placeholder: L10n.string("shortcuts.placeholder.none"),
                            isRecording: recorder.activeTarget == .spaceSwitchModifier,
                            recordingHint: recorder.liveModifierPreview.isEmpty
                                ? L10n.string("shortcuts.recording.modifier")
                                : recorder.liveModifierPreview.compactSymbols
                        ) {
                            recorder.toggleRecording(for: .spaceSwitchModifier)
                        }
                        if !settings.spaceSwitchModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier_to_direct")) {
                                recorder.applySpaceSwitchModifier([])
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        modifierPresetButton(L10n.string("shortcuts.placeholder.none"), mask: [], current: settings.spaceSwitchModifier) {
                            recorder.applySpaceSwitchModifier([])
                        }
                        modifierPresetButton("⌥ Option", mask: .option, current: settings.spaceSwitchModifier) {
                            recorder.applySpaceSwitchModifier(.option)
                        }
                        modifierPresetButton("⌃ Control", mask: .control, current: settings.spaceSwitchModifier) {
                            recorder.applySpaceSwitchModifier(.control)
                        }
                        modifierPresetButton("⇧ Shift", mask: .shift, current: settings.spaceSwitchModifier) {
                            recorder.applySpaceSwitchModifier(.shift)
                        }
                        modifierPresetButton("⌘ Command", mask: .command, current: settings.spaceSwitchModifier) {
                            recorder.applySpaceSwitchModifier(.command)
                        }
                        Spacer()
                    }
                    .padding(.leading, 34)

                    if recorder.feedbackTarget == .spaceSwitchModifier {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 34)
                    }
                }
                .padding(.vertical, 2)

                // 2. 应用切换触发方式
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsCategoryBadge(symbol: "rectangle.stack.fill", tint: .orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.string("shortcuts.app_trigger.title"))
                                .font(.system(size: 13))
                            Text(settings.appSwitchModifier.isEmpty
                                 ? L10n.string("shortcuts.app_trigger.subtitle.direct")
                                 : L10n.format("shortcuts.app_trigger.subtitle.modifier", settings.appSwitchModifier.displayName))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        ShortcutRecorderButton(
                            keys: settings.appSwitchModifier.keycapSymbols,
                            placeholder: L10n.string("shortcuts.placeholder.none"),
                            isRecording: recorder.activeTarget == .appSwitchModifier,
                            recordingHint: recorder.liveModifierPreview.isEmpty
                                ? L10n.string("shortcuts.recording.modifier")
                                : recorder.liveModifierPreview.compactSymbols
                        ) {
                            recorder.toggleRecording(for: .appSwitchModifier)
                        }
                        if !settings.appSwitchModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier_to_direct")) {
                                recorder.applyAppSwitchModifier([])
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        modifierPresetButton(L10n.string("shortcuts.placeholder.none"), mask: [], current: settings.appSwitchModifier) {
                            recorder.applyAppSwitchModifier([])
                        }
                        modifierPresetButton("⌥ Option", mask: .option, current: settings.appSwitchModifier) {
                            recorder.applyAppSwitchModifier(.option)
                        }
                        modifierPresetButton("⌃ Control", mask: .control, current: settings.appSwitchModifier) {
                            recorder.applyAppSwitchModifier(.control)
                        }
                        modifierPresetButton("⇧ Shift", mask: .shift, current: settings.appSwitchModifier) {
                            recorder.applyAppSwitchModifier(.shift)
                        }
                        modifierPresetButton("⌘ Command", mask: .command, current: settings.appSwitchModifier) {
                            recorder.applyAppSwitchModifier(.command)
                        }
                        Spacer()
                    }
                    .padding(.leading, 34)

                    if recorder.feedbackTarget == .appSwitchModifier {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 34)
                    }
                }
                .padding(.vertical, 2)

                // 3. 临时跳过菜单栏切屏修饰键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsCategoryBadge(symbol: "hand.raised.slash.fill", tint: .teal)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.string("shortcuts.bypass.title"))
                                .font(.system(size: 13))
                            Text(L10n.string("shortcuts.bypass.subtitle"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        ShortcutRecorderButton(
                            keys: settings.scrollBypassModifier.keycapSymbols,
                            placeholder: L10n.string("shortcuts.placeholder.not_set"),
                            isRecording: recorder.activeTarget == .scrollBypassModifier,
                            recordingHint: recorder.liveModifierPreview.isEmpty
                                ? L10n.string("shortcuts.recording.modifier")
                                : recorder.liveModifierPreview.compactSymbols
                        ) {
                            recorder.toggleRecording(for: .scrollBypassModifier)
                        }
                        if !settings.scrollBypassModifier.isEmpty {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.modifier")) {
                                recorder.applyBypassModifier([])
                            }
                        }
                    }

                    if recorder.feedbackTarget == .scrollBypassModifier {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 34)
                    }
                }
                .padding(.vertical, 2)

                // 4. 取消应用切换按键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsCategoryBadge(symbol: "escape", tint: .pink)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.string("shortcuts.cancel.title"))
                                .font(.system(size: 13))
                            Text(L10n.string("shortcuts.cancel.subtitle"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        ShortcutRecorderButton(
                            keys: settings.appSwitchCancelKeyCode.map { [KeyCodeFormatter.displaySymbol(for: $0)] } ?? [],
                            placeholder: L10n.string("shortcuts.placeholder.not_set"),
                            isRecording: recorder.activeTarget == .appSwitchCancelKey,
                            recordingHint: L10n.string("shortcuts.recording.key")
                        ) {
                            recorder.toggleRecording(for: .appSwitchCancelKey)
                        }
                        if settings.appSwitchCancelKeyCode != nil {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.cancel_key")) {
                                recorder.clearCancelKey()
                            }
                        }
                    }

                    if recorder.feedbackTarget == .appSwitchCancelKey {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 34)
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
                                .font(.system(size: 11))
                        }
                    }
                    .buttonStyle(.link)
                }
            }

            Section {
                // 5. 全局打开设置窗口快捷键
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SettingsCategoryBadge(symbol: "keyboard.fill", tint: .indigo)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.string("shortcuts.global_settings.title"))
                                .font(.system(size: 13))
                            Text(L10n.string("shortcuts.global_settings.subtitle"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        ShortcutRecorderButton(
                            keys: settings.settingsHotKey?.keycapSymbols ?? [],
                            placeholder: L10n.string("shortcuts.placeholder.not_set"),
                            isRecording: recorder.activeTarget == .globalSettingsHotKey,
                            recordingHint: recorder.liveModifierPreview.isEmpty
                                ? L10n.string("shortcuts.recording.combo")
                                : "\(recorder.liveModifierPreview.compactSymbols) + ?"
                        ) {
                            recorder.toggleRecording(for: .globalSettingsHotKey)
                        }
                        .disabled(!settings.enableSettingsHotKey)
                        .opacity(settings.enableSettingsHotKey ? 1.0 : 0.5)

                        if settings.settingsHotKey != nil {
                            clearShortcutButton(help: L10n.string("shortcuts.clear.global_hotkey")) {
                                recorder.clearGlobalSettingsHotKey()
                            }
                            .disabled(!settings.enableSettingsHotKey)
                            .opacity(settings.enableSettingsHotKey ? 1.0 : 0.5)
                        }

                        Toggle("", isOn: $settings.enableSettingsHotKey)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }

                    if recorder.feedbackTarget == .globalSettingsHotKey {
                        ShortcutFeedbackBanner(result: recorder.feedbackResult)
                            .padding(.leading, 34)
                    } else if settings.enableSettingsHotKey, settings.settingsHotKey != nil, let regErr = appState.hotKeyRegistrationError {
                        ShortcutFeedbackBanner(result: ShortcutConflictResult(severity: .blocking, message: regErr))
                            .padding(.leading, 34)
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text(L10n.string("shortcuts.section.global"))
            } footer: {
                HStack {
                    Text(L10n.string("shortcuts.footer"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button(L10n.string("action.reset_shortcuts")) {
                        recorder.stopRecording()
                        recorder.clearFeedback()
                        settings.resetShortcutsToDefaults()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 11))
                }
            }
        }
    }

    private var shortcutStatusOverviewRow: some View {
        let summary = recorder.overallConflictSummary(
            settings: settings,
            hotKeyRegistrationError: appState.hotKeyRegistrationError
        )
        let isClean = summary.severity == .none
        let tint: Color = isClean ? .green : (summary.severity == .blocking ? .red : .orange)
        let symbol = isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
        let title = isClean
            ? L10n.string("shortcuts.status.ok.title")
            : (summary.severity == .blocking ? L10n.string("shortcuts.status.blocking.title") : L10n.string("shortcuts.status.warning.title"))
        let subtitle = summary.message ?? L10n.string("shortcuts.status.ok.subtitle")

        return HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private func modifierPresetButton(
        _ title: String,
        mask: ModifierKeyMask,
        current: ModifierKeyMask,
        action: @escaping () -> Void
    ) -> some View {
        let selected = current == mask
        return Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Page 5: 通用与状态栏

    private var generalSection: some View {
        Section(L10n.string("general.section")) {
            languageSelectorRow

            settingsToggleRow(
                symbol: "power",
                tint: .green,
                title: L10n.string("general.launch_at_login.title"),
                subtitle: launchAtLogin.lastErrorMessage ?? L10n.string("general.launch_at_login.subtitle"),
                subtitleIsError: launchAtLogin.lastErrorMessage != nil,
                isOn: launchAtLoginBinding
            )

            settingsToggleRow(
                symbol: "eye.slash.fill",
                tint: .gray,
                title: L10n.string("general.hide_menubar.title"),
                subtitle: settings.settingsHotKey.map {
                    L10n.format("general.hide_menubar.subtitle.hotkey", $0.displayString)
                } ?? L10n.string("general.hide_menubar.subtitle.no_hotkey"),
                isOn: $settings.hideStatusBarIcon
            )

            settingsToggleRow(
                symbol: "dock.rectangle",
                tint: .blue,
                title: L10n.string("general.show_dock.title"),
                subtitle: L10n.string("general.show_dock.subtitle"),
                isOn: $settings.showInDock
            )

            HStack(spacing: 10) {
                SettingsCategoryBadge(symbol: "rectangle.portrait.and.arrow.right", tint: .red)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.string("general.quit.title"))
                        .font(.system(size: 13))
                    Text(L10n.string("general.quit.subtitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button(L10n.string("action.quit")) {
                    appState.quitApp()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(.vertical, 2)
        }
    }

    private var languageSelectorRow: some View {
        let isSystem = settings.appLanguage == L10n.systemLanguageOption
        let currentSystemName = L10n.nativeDisplayName(forLocalization: L10n.systemResolvedLanguageCode)
        let subtitle = isSystem
            ? L10n.format("general.language.subtitle.system", currentSystemName)
            : L10n.string("general.language.subtitle.manual")

        return HStack(spacing: 10) {
            SettingsCategoryBadge(symbol: "globe", tint: .purple)
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.string("general.language.title"))
                    .font(.system(size: 13))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            Picker("", selection: $settings.appLanguage) {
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
        }
        .padding(.vertical, 2)
    }

    // MARK: - 底部栏

    private var harmoniousBottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.primary.opacity(0.065))
                .frame(height: 0.5)

            HStack(spacing: 14) {
                Text(navigation.selectedTab.title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)

                Spacer()

                Button {
                    recorder.stopRecording()
                    recorder.clearFeedback()
                    settings.resetToDefaults()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .medium))
                        Text(L10n.string("action.reset_all_defaults"))
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .background(
            VisualEffectSurfaceView(material: .headerView, blendingMode: .withinWindow)
        )
    }

    // MARK: - 通用分组行

    private func clearShortcutButton(help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13.5))
                .foregroundStyle(.tertiary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func settingsToggleRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String?,
        subtitleIsError: Bool = false,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            SettingsCategoryBadge(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(subtitleIsError ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.vertical, 2)
    }
}
