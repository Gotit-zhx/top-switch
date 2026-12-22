import SwiftUI
import TopSwitchCore

/// 通用设置页（总开关、登录启动、状态栏与程序坞图标、语言、全局快捷键与诊断入口）
struct GeneralSettingsPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var recorder: ShortcutRecorderController
    @ViewState private var systemShortcutConflict: ShortcutConflictResult?

    private var status: SwitchingStatus { SwitchingStatus(appState) }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding<Bool>(
            get: { launchAtLogin.isRequested },
            set: { launchAtLogin.setEnabled($0) }
        )
    }

    private var languageMenuTrailingInset: CGFloat {
        if #available(macOS 26, *) { return -3.5 }
        return 0
    }

    private var menuBarHint: String {
        if settings.enableSettingsHotKey, appState.hotKeyRegistrationError == nil, let key = settings.settingsHotKey {
            return L10n.format("general.hide_menubar.subtitle.hotkey", key.displayString)
        }
        return L10n.string(
            settings.showInDock
                ? "general.hide_menubar.subtitle.dock"
                : "general.hide_menubar.subtitle.no_hotkey"
        )
    }

    private var loginItemsLink: SettingsRowLink? {
        guard launchAtLogin.requiresApproval || launchAtLogin.lastErrorMessage != nil else { return nil }
        return SettingsRowLink(
            title: L10n.string("general.launch_at_login.open"),
            identifier: "general.login_items.open",
            action: { launchAtLogin.openLoginItems() }
        )
    }

    private var serviceDetail: String? {
        switch status {
        case .timedPause: return appState.pauseLabels?.deadline
        case .excluded, .stopped, .conflict, .noActions: return status.text
        default: return nil
        }
    }

    private var serviceAction: SettingsRowLink? {
        switch status {
        case .stopped:
            return SettingsRowLink(
                title: L10n.string("action.retry_service"),
                identifier: "general.service.retry",
                action: { appState.retryService() }
            )
        case .timedPause:
            if let pause = appState.pauseLabels {
                return SettingsRowLink(
                    title: pause.action,
                    identifier: "general.service.end_pause",
                    action: { appState.session.resume() }
                )
            }
        case .excluded:
            return SettingsRowLink(
                title: L10n.string("pause.manage"),
                identifier: "general.service.manage_exclusions",
                action: { navigation.selectedTab = .exclusions }
            )
        case .conflict:
            return SettingsRowLink(
                title: L10n.string("action.edit_shortcuts"),
                identifier: "general.service.edit_shortcuts",
                action: { navigation.selectedTab = .shortcuts }
            )
        case .noActions:
            return SettingsRowLink(
                title: L10n.string("tab.switching"),
                identifier: "general.service.choose_switching",
                action: { navigation.selectedTab = .spaces }
            )
        default:
            break
        }
        return nil
    }

    var body: some View {
        Section {
            SettingsToggleRow(
                symbol: "power",
                title: L10n.string("switching.master"),
                subtitle: serviceDetail,
                subtitleIsError: status == .stopped || status == .conflict,
                link: serviceAction,
                identifier: "general.master.toggle",
                isOn: $settings.isEnabled
            )

            SettingsToggleRow(
                symbol: "person.crop.circle",
                title: L10n.string("general.launch_at_login.title"),
                subtitle: launchAtLogin.lastErrorMessage
                    ?? (launchAtLogin.requiresApproval ? L10n.string("general.launch_at_login.pending") : nil),
                subtitleIsError: launchAtLogin.lastErrorMessage != nil,
                link: loginItemsLink,
                identifier: "general.launch_at_login.toggle",
                isOn: launchAtLoginBinding
            )

            SettingsToggleRow(
                symbol: "menubar.rectangle",
                title: L10n.string("settings.show_menubar"),
                hint: menuBarHint,
                identifier: "general.show_menubar.toggle",
                isOn: Binding(get: { !settings.hideStatusBarIcon }, set: { settings.hideStatusBarIcon = !$0 })
            )

            SettingsToggleRow(
                symbol: "dock.rectangle",
                title: L10n.string("general.show_dock.title"),
                hint: L10n.string("general.show_dock.subtitle"),
                identifier: "general.show_dock.toggle",
                isOn: $settings.showInDock
            )
        }

        Section {
            languageSelectorRow
            globalShortcutRow

            Button {
                appState.refreshDisplays()
                navigation.selectedTab = .checks
            } label: {
                HStack(spacing: DesignTokens.Row.iconSpacing) {
                    SettingsRowIcon(symbol: SettingsTab.checks.symbol)
                    Text(L10n.string("tab.checks"))
                    Spacer(minLength: DesignTokens.Spacing.standard)
                    Image(systemName: "chevron.forward")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .padding(.vertical, DesignTokens.Row.verticalPadding)
            }
            .buttonStyle(.plain)
            .help(L10n.string("general.diagnostics.title"))
            .accessibilityIdentifier("general.diagnostics.open")
        } footer: {
            generalActions
                .padding(.top, DesignTokens.Spacing.md)
        }
    }

    private var generalActions: some View {
        HStack {
            if settings.hideStatusBarIcon {
                Button(L10n.string("action.quit_app")) { appState.quitApp() }
                    .help(L10n.string("general.quit.subtitle"))
                    .accessibilityIdentifier("general.quit")
            }
            Spacer()
            Button(L10n.string("action.reset_all_defaults_ellipsis")) {
                recorder.stopRecording()
                navigation.showingReset = true
            }
            .accessibilityIdentifier("general.reset_defaults")
        }
        .controlSize(.small)
    }

    private var languageSelectorRow: some View {
        HStack(spacing: DesignTokens.Row.iconSpacing) {
            SettingsRowIcon(symbol: "globe")
            Text(L10n.string("general.language.title")).accessibilityHidden(true)
            Spacer(minLength: DesignTokens.Spacing.standard)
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
            .accessibilityIdentifier("general.language.picker")
            .help(
                settings.appLanguage == L10n.systemLanguageOption
                    ? L10n.format(
                        "general.language.subtitle.system",
                        L10n.nativeDisplayName(forLocalization: L10n.systemResolvedLanguageCode)
                    )
                    : L10n.string("general.language.subtitle.manual")
            )
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
    }

    private var globalShortcutRow: some View {
        let title = L10n.string("shortcuts.global_settings.title")
        let recording = recorder.activeTarget == .globalSettingsHotKey
        let preview = recorder.liveModifierPreview
        let hint =
            preview.isEmpty
            ? L10n.string("shortcuts.recording.combo")
            : L10n.format("shortcuts.recording.combo_preview", preview.compactSymbols)

        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                SettingsRowIcon(symbol: "keyboard")
                Text(title).accessibilityHidden(settings.settingsHotKey != nil)
                Spacer(minLength: DesignTokens.Spacing.md)
                GlobalShortcutRecorderButton(
                    keys: settings.settingsHotKey?.keycapSymbols ?? [],
                    placeholder: L10n.string("shortcuts.placeholder.record"),
                    isRecording: recording,
                    enabled: settings.enableSettingsHotKey,
                    recordingHint: hint
                ) { recorder.toggleRecording(for: .globalSettingsHotKey) }
                if settings.settingsHotKey != nil {
                    Toggle(title, isOn: $settings.enableSettingsHotKey)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(title)
                        .accessibilityIdentifier("general.global_hotkey.toggle")
                        .disabled(recording && !settings.enableSettingsHotKey)
                }
            }
            if recording {
                HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.md) {
                    Text(L10n.string("shortcuts.recording.cancel_global"))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if settings.settingsHotKey != nil {
                        Button(L10n.string("shortcuts.clear")) { recorder.clearGlobalSettingsHotKey() }
                            .buttonStyle(.link)
                            .fixedSize()
                            .accessibilityIdentifier("general.global_hotkey.clear")
                    }
                }
                .font(.callout)
                .padding(.leading, DesignTokens.Row.indent)
            } else if let feedback = globalShortcutFeedback {
                ShortcutFeedbackBanner(result: feedback)
                    .padding(.leading, DesignTokens.Row.indent)
            }
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)
        .onAppear { checkSystemShortcut() }
        .onChange(of: settings.settingsHotKey) { _ in checkSystemShortcut() }
        .onChange(of: settings.enableSettingsHotKey) { _ in checkSystemShortcut() }
    }

    private var globalShortcutFeedback: ShortcutConflictResult? {
        if recorder.feedbackTarget == .globalSettingsHotKey, recorder.feedbackResult.severity != .none {
            return recorder.feedbackResult
        }
        guard settings.enableSettingsHotKey else { return nil }
        return appState.hotKeyRegistrationError.map { ShortcutConflictResult(severity: .blocking, message: $0) }
            ?? systemShortcutConflict
    }

    private func checkSystemShortcut() {
        guard settings.enableSettingsHotKey, let shortcut = settings.settingsHotKey else {
            systemShortcutConflict = nil
            return
        }
        let result = ShortcutConflictDetector.validateGlobalSettingsHotKey(shortcut)
        systemShortcutConflict = result.severity == .blocking ? result : nil
    }
}
