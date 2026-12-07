import SwiftUI
import TopSwitchCore

/// 极简菜单栏控制中心卡片（仅保留启停总控、轻量状态与设置/退出入口；所有参数调整收归独立设置窗口）
struct SettingsPopoverView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

    private var statusDescriptor: (text: String, color: Color) {
        if !appState.isAccessibilityTrusted {
            return (L10n.string("status.permission_needed"), .orange)
        }
        if !settings.isEnabled {
            return (L10n.string("status.paused"), .secondary)
        }
        if appState.isEventTapRunning {
            return (L10n.string("status.active"), .green)
        }
        return (L10n.string("status.stopped"), .orange)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            summaryPill

            Divider()
                .opacity(0.5)

            VStack(spacing: 2) {
                actionRow(
                    symbol: "gearshape",
                    title: L10n.string("menu.settings"),
                    shortcut: "⌘,"
                ) {
                    appState.openSettingsWindow()
                }

                actionRow(
                    symbol: "power",
                    title: L10n.string("action.quit_app"),
                    shortcut: "⌘Q",
                    isSecondary: true
                ) {
                    appState.quitApp()
                }
            }
        }
        .padding(12)
        .frame(width: 264)
        .id(settings.appLanguage)
    }

    private var headerRow: some View {
        HStack(spacing: 9) {
            AppBrandIconView(size: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text("TopSwitch")
                    .font(.system(size: 13, weight: .semibold))
                HStack(spacing: 4) {
                    Circle()
                        .fill(statusDescriptor.color)
                        .frame(width: 6, height: 6)
                    Text(statusDescriptor.text)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if !appState.isAccessibilityTrusted {
                Button(L10n.string("action.authorize")) {
                    appState.openPermissionOnboarding()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
                    .help(settings.isEnabled ? L10n.string("popover.toggle.pause_help") : L10n.string("popover.toggle.resume_help"))
            }
        }
        .padding(.horizontal, 2)
    }

    private var summaryPill: some View {
        let spaceTriggerTitle = settings.spaceSwitchModifier.isEmpty
            ? L10n.string("popover.trigger.direct")
            : L10n.format("popover.trigger.modifier", settings.spaceSwitchModifier.compactSymbols)
        let appTriggerTitle = settings.appSwitchModifier.isEmpty
            ? L10n.string("popover.trigger.direct")
            : L10n.format("popover.trigger.modifier", settings.appSwitchModifier.compactSymbols)

        let spaceActive = settings.isEnabled && settings.enableSpaceSwitching
        let appActive = settings.isEnabled && settings.optionScrollSwitchesApps

        return VStack(spacing: 6) {
            HStack {
                Label(spaceTriggerTitle, systemImage: "arrow.left.and.right")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(spaceActive ? L10n.string("popover.target.spaces") : (settings.isEnabled ? L10n.string("status.off") : L10n.string("status.paused")))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(spaceActive ? .primary : .tertiary)
            }

            HStack {
                Label(appTriggerTitle, systemImage: "rectangle.stack")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(appActive ? L10n.string("popover.target.apps") : (settings.isEnabled ? L10n.string("status.off") : L10n.string("status.paused")))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(appActive ? .primary : .tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
                )
        )
        .opacity(appState.isAccessibilityTrusted && settings.isEnabled ? 1.0 : 0.6)
    }

    private func actionRow(
        symbol: String,
        title: String,
        shortcut: String,
        isSecondary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(isSecondary ? .secondary : .primary)
                Spacer()
                Text(shortcut)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
