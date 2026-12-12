import AppKit
import SwiftUI
import TopSwitchCore

/// 弹出层的轮廓、材质与阴影由 NSPopover 提供。
struct SettingsPopoverView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager
    @Environment(\.interfaceDisplay) private var display

    private var status: SwitchingStatus { SwitchingStatus(appState) }
    private var detailColor: Color { display.highContrast ? .primary : .secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .padding(.leading, 6)
                .padding(.trailing, 10)
                .padding(.vertical, 8)
            Divider().padding(.horizontal, 10)
            VStack(alignment: .leading, spacing: 10) {
                if status == .noActions {
                    ForEach([SettingsTab.spaces, .appSwitch]) { tab in
                        Button { appState.openSettingsWindow(tab: tab) } label: {
                            HStack {
                                Label(tab.title, systemImage: tab.symbol)
                                Spacer()
                                Image(systemName: "chevron.forward").imageScale(.small).accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(tab.title)
                        .buttonStyle(.borderless)
                    }
                } else {
                    summary
                }
                contextualAction
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 11)
            Divider().padding(.horizontal, 10)

            PopoverCommand(symbol: "gearshape", title: L10n.string("menu.settings"), key: ",") {
                appState.openSettingsWindow()
            }
            .padding(.top, 5)
            PopoverCommand(symbol: "power", title: L10n.string("action.quit_app"), key: "q") {
                appState.quitApp()
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
        .frame(width: 320)
        .background {
            if display.reduceTransparency { Color(nsColor: .windowBackgroundColor) }
        }
        .id(settings.appLanguage)
    }

    @ViewBuilder private var contextualAction: some View {
        if let pause = appState.pauseLabels {
            HStack {
                Label(pause.deadline, systemImage: "timer").monospacedDigit()
                Spacer(minLength: 4)
                Button(pause.action) { appState.session.resume() }.controlSize(.small)
            }
            .font(.callout)
        }
        if let name = appState.session.excludedAppName, let action = appState.session.exclusions.menuAction,
           action.remove {
            let reason = Text(L10n.format("pause.excluded", name))
            let remove = Button(L10n.string("exclusions.remove_short")) { appState.session.exclusions.apply(action) }
                .controlSize(.small)
                .help(action.title)
                .accessibilityLabel(action.title)
            ViewThatFits(in: .horizontal) {
                HStack {
                    reason.fixedSize()
                    Spacer(minLength: 4)
                    remove.fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) {
                    reason.lineLimit(3).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(name)
                    remove
                }
            }
            .font(.callout)
        } else if appState.session.pauseUntil == nil && settings.isEnabled && appState.isAccessibilityTrusted &&
                    status != .stopped && status != .noActions {
            HStack {
                Menu {
                    ForEach(SwitchingSession.durations, id: \.self) { duration in
                        Button(L10n.format("pause.minutes", String(duration))) { appState.session.pause(minutes: duration) }
                    }
                    Divider()
                    if let action = appState.session.exclusions.menuAction, !action.remove {
                        Button(action.title) { appState.session.exclusions.apply(action) }
                    }
                    Button(L10n.string("tab.exclusions")) { appState.openSettingsWindow(tab: .exclusions) }
                } label: {
                    Label(L10n.string("pause.title"), systemImage: "pause.circle")
                }
                .menuStyle(.button)
                .fixedSize()
                Spacer(minLength: 4)
                if status == .conflict {
                    Button(L10n.string("action.edit_shortcuts")) { appState.openSettingsWindow(tab: .shortcuts) }
                } else {
                    Button(L10n.string(status == .singleSpace ? "checks.add_space" : "tab.checks")) {
                        appState.openSettingsWindow(tab: .checks)
                    }
                }
            }
            .controlSize(.small)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            AppBrandIconView(size: 40)

            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.string("app.name")).font(.headline)
                HStack(spacing: 4) {
                    Image(systemName: status.symbol)
                        .foregroundStyle(display.highContrast ? Color.primary : status.color)
                        .accessibilityHidden(true)
                    Text(status.text)
                        .foregroundStyle(detailColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !appState.isAccessibilityTrusted {
                Button(L10n.string("action.authorize")) {
                    appState.openPermissionOnboarding()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .controlSize(.small)
            } else {
                if status == .stopped {
                    Button(L10n.string("action.retry_service")) {
                        appState.retryService()
                    }
                    .controlSize(.small)
                }
                Toggle(L10n.string("switching.master"), isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel(L10n.string("switching.master"))
                    .help(settings.isEnabled ? L10n.string("popover.toggle.pause_help") : L10n.string("popover.toggle.resume_help"))
            }
        }
    }

    private func summaryRow(_ title: String, symbol: String, enabled: Bool, blocked: Bool, modifier: ModifierKeyMask,
                            availability: String? = nil) -> some View {
        let detail: String
        if !enabled {
            detail = L10n.string("status.off")
        } else if status == .paused || status == .timedPause || status == .excluded {
            detail = L10n.string("status.paused")
        } else if status == .stopped || status == .needsPermission || blocked {
            detail = L10n.string("status.unavailable")
        } else if let availability {
            detail = availability
        } else {
            detail = modifier.isEmpty
                ? L10n.string("popover.trigger.direct")
                : L10n.format("popover.trigger.modifier", modifier.compactSymbols)
        }

        return HStack(spacing: 8) {
            Image(systemName: symbol)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 6)
            Text(detail)
                .foregroundStyle(detailColor)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var spaceAvailability: String? {
        if status == .checking { return L10n.string("checks.loading") }
        if status == .singleSpace { return L10n.string("checks.edge") }
        guard status == .spaceIssue else { return nil }
        guard let display = appState.displays.first else { return L10n.string("status.unavailable") }
        if display.spaces.availability(.left) == .ready { return L10n.string("checks.left_only") }
        if display.spaces.availability(.right) == .ready { return L10n.string("checks.right_only") }
        return L10n.string("status.unavailable")
    }

    private var summary: some View {
        let blocked = SwitchingStatus.blockedTriggers(in: settings)
        return VStack(spacing: 8) {
            summaryRow(L10n.string("popover.target.spaces"), symbol: SettingsTab.spaces.symbol,
                       enabled: settings.enableSpaceSwitching, blocked: blocked.spaces, modifier: settings.spaceSwitchModifier,
                       availability: spaceAvailability)
            summaryRow(L10n.string("popover.target.apps"), symbol: SettingsTab.appSwitch.symbol,
                       enabled: settings.optionScrollSwitchesApps, blocked: blocked.apps, modifier: settings.appSwitchModifier)
        }
    }
}

/// 系统菜单的快捷键也绑定到浮层的按钮。悬停和按压沿用系统选择色与对应文字色。
private struct PopoverCommand: View {
    private final class Hover: ObservableObject {
        @Published var active = false
    }
    @StateObject private var hover = Hover()
    @Environment(\.interfaceDisplay) private var display
    let symbol: String
    let title: String
    let key: KeyEquivalent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .frame(width: 16)
                Text(title)
                Spacer()
                Text("⌘" + key.character.uppercased())
                    .foregroundStyle(hover.active || display.highContrast ? .primary : .secondary)
            }
            .font(.body)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .keyboardShortcut(key, modifiers: .command)
        .buttonStyle(CommandStyle(hovered: hover.active))
        .onHover { hover.active = $0 }
        .accessibilityLabel(title)
    }

    private struct CommandStyle: ButtonStyle {
        let hovered: Bool
        func makeBody(configuration: Configuration) -> some View {
            let selected = hovered || configuration.isPressed
            return configuration.label
                .foregroundStyle(selected ? Color(nsColor: .alternateSelectedControlTextColor) : Color.primary)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .selectedContentBackgroundColor))
                    }
                }
        }
    }
}
