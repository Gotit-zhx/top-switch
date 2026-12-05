import SwiftUI
import TopSwitchCore

/// 极简菜单栏控制中心卡片（仅保留启停总控、轻量状态与设置/退出入口；所有参数调整收归独立设置窗口）
struct SettingsPopoverView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

    private var statusDescriptor: (text: String, color: Color) {
        if !appState.isAccessibilityTrusted {
            return ("需辅助功能权限", .orange)
        }
        if !settings.isEnabled {
            return ("已暂停", .secondary)
        }
        if appState.isEventTapRunning {
            return ("运行中", .green)
        }
        return ("未启动", .orange)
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
                    title: "偏好设置…",
                    shortcut: "⌘,"
                ) {
                    appState.openSettingsWindow()
                }

                actionRow(
                    symbol: "power",
                    title: "退出 TopSwitch",
                    shortcut: "⌘Q",
                    isSecondary: true
                ) {
                    appState.quitApp()
                }
            }
        }
        .padding(12)
        .frame(width: 252)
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
                Button("去授权") {
                    appState.openPermissionOnboarding()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
                    .help(settings.isEnabled ? "暂停状态栏切屏" : "启用状态栏切屏")
            }
        }
        .padding(.horizontal, 2)
    }

    private var summaryPill: some View {
        VStack(spacing: 6) {
            HStack {
                Label("菜单栏滚动", systemImage: "arrow.left.and.right")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(settings.isEnabled ? "切换桌面" : "已暂停")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(settings.isEnabled ? .primary : .tertiary)
            }

            HStack {
                Label("按住 ⌥ 滚动", systemImage: "rectangle.stack")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(settings.isEnabled && settings.optionScrollSwitchesApps ? "切换应用" : "未开启")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(settings.isEnabled && settings.optionScrollSwitchesApps ? .primary : .tertiary)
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
