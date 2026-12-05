import SwiftUI
import TopSwitchCore

struct SettingsPopoverView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

    private var wheelMappingSummary: String {
        settings.invertWheelDirection ? "上 → 右 / 下 → 左" : "上 → 左 / 下 → 右"
    }

    private var swipeMappingSummary: String {
        settings.invertSwipeDirection ? "左滑 → 右 / 右滑 → 左" : "左滑 → 左 / 右滑 → 右"
    }

    private var statusBadge: (text: String, color: Color) {
        if !appState.isAccessibilityTrusted {
            return ("需辅助功能权限", .orange)
        }
        if !settings.isEnabled {
            return ("已暂停", .secondary)
        }
        if appState.isEventTapRunning {
            return ("运行中", .green)
        }
        return ("监听未启动", .orange)
    }

    private var cooldownMillisecondsBinding: Binding<Double> {
        Binding<Double>(
            get: { round(settings.wheelCooldownSeconds * 1000.0) },
            set: { settings.wheelCooldownSeconds = $0 / 1000.0 }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding<Bool>(
            get: { launchAtLogin.isEnabled },
            set: { launchAtLogin.setEnabled($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if !appState.isAccessibilityTrusted {
                permissionCard
            }

            directionSection
            behaviorSection
            footerSection
        }
        .padding(14)
        .frame(width: 344)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 34, height: 34)
                Image(systemName: "menubar.arrow.up.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("TopSwitch")
                    .font(.system(size: 14, weight: .semibold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(statusBadge.color)
                        .frame(width: 7, height: 7)
                    Text(statusBadge.text)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                appState.openSettingsWindow()
            } label: {
                Image(systemName: "macwindow")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("打开独立设置窗口")

            Toggle("", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .help(settings.isEnabled ? "暂停状态栏切屏" : "启用状态栏切屏")
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 14))
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("需要授予“辅助功能”权限")
                        .font(.system(size: 12, weight: .semibold))
                    Text("TopSwitch 需要辅助功能权限来监听顶部菜单栏滚轮/手势并切换桌面。勾选授权后会自动生效，无需重启。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                Button("打开辅助功能设置") {
                    appState.openAccessibilitySettings()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("在 Finder 中显示") {
                    appState.revealAppInFinder()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
                )
        )
    }

    private var directionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("方向映射")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("滚轮：\(wheelMappingSummary)", systemImage: "computermouse")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Label("手势：\(swipeMappingSummary)", systemImage: "hand.draw")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

                Toggle("反转鼠标滚轮方向", isOn: $settings.invertWheelDirection)
                    .font(.system(size: 12))
                Toggle("反转触控板 / 手势方向", isOn: $settings.invertSwipeDirection)
                    .font(.system(size: 12))
            }
            .padding(10)
            .background(cardBackground)
        }
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("灵敏度与行为")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("手势触发阈值")
                            .font(.system(size: 12))
                        Spacer()
                        Text("\(Int(round(settings.swipeThresholdPt))) pt")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: $settings.swipeThresholdPt,
                        in: RecognizerConfig.swipeThresholdRange,
                        step: 1
                    )
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("滚轮冷却间隔")
                            .font(.system(size: 12))
                        Spacer()
                        Text("\(Int(round(settings.wheelCooldownSeconds * 1000))) ms")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: cooldownMillisecondsBinding,
                        in: 100...600,
                        step: 10
                    )
                    .controlSize(.small)
                }

                Divider()

                Toggle("拦截菜单栏滚轮事件（防背景窗口滚动）", isOn: $settings.consumeScrollEvent)
                    .font(.system(size: 12))

                Toggle("按住 ⌥ Option 时临时跳过", isOn: $settings.bypassWithOptionKey)
                    .font(.system(size: 12))

                Toggle("开机自动启动", isOn: launchAtLoginBinding)
                    .font(.system(size: 12))

                if let errorMsg = launchAtLogin.lastErrorMessage {
                    Text(errorMsg)
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .background(cardBackground)
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()

            HStack {
                Button("恢复默认") {
                    settings.resetToDefaults()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

                Spacer()

                Button("独立设置窗口…") {
                    appState.openSettingsWindow()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.accentColor)

                Spacer()

                Button("退出 TopSwitch") {
                    appState.quitApp()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.red)
            }
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}
