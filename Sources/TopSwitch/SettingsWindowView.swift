import SwiftUI
import TopSwitchCore

/// 独立设置窗口视图：支持调节所有切屏参数与隐藏顶部状态栏图标
struct SettingsWindowView: View {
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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerCard

                if !appState.isAccessibilityTrusted {
                    permissionCard
                }

                statusBarSection
                directionSection
                behaviorSection
                footerBar
            }
            .padding(18)
        }
        .frame(width: 440)
        .frame(minHeight: 540, maxHeight: 680)
    }

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 42, height: 42)
                Image(systemName: "menubar.arrow.up.rectangle")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("TopSwitch")
                    .font(.system(size: 16, weight: .semibold))
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusBadge.color)
                        .frame(width: 8, height: 8)
                    Text(statusBadge.text)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Toggle("启用状态栏切屏", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
        }
        .padding(12)
        .background(cardBackground)
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 15))
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("需要授予“辅助功能”权限")
                        .font(.system(size: 13, weight: .semibold))
                    Text("TopSwitch 需要辅助功能权限来监听顶部菜单栏滚轮/手势并切换桌面。在系统设置中勾选授权后会自动生效，无需重启。")
                        .font(.system(size: 11.5))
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
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
                )
        )
    }

    private var statusBarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("状态栏与窗口")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                Toggle("隐藏状态栏中的图标", isOn: $settings.hideStatusBarIcon)
                    .font(.system(size: 13))

                Toggle("启用全局快捷键 ⌃⌥⌘, 打开设置窗口", isOn: $settings.enableSettingsHotKey)
                    .font(.system(size: 13))

                Text("隐藏状态栏图标后，TopSwitch 仍会在后台正常响应顶部菜单栏滚轮与手势。随时可按 ⌃⌥⌘, 或重新双击打开 TopSwitch 应用（或在 Spotlight 中搜索 TopSwitch）来呼出本设置窗口。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
        }
    }

    private var directionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("方向映射")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("滚轮：\(wheelMappingSummary)", systemImage: "computermouse")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Label("手势：\(swipeMappingSummary)", systemImage: "hand.draw")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

                Toggle("反转鼠标滚轮方向", isOn: $settings.invertWheelDirection)
                    .font(.system(size: 13))

                Toggle("反转触控板 / 手势方向", isOn: $settings.invertSwipeDirection)
                    .font(.system(size: 13))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
        }
    }

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("灵敏度与行为")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("手势触发阈值")
                            .font(.system(size: 13))
                        Spacer()
                        Text("\(Int(round(settings.swipeThresholdPt))) pt")
                            .font(.system(size: 12, design: .monospaced))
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
                            .font(.system(size: 13))
                        Spacer()
                        Text("\(Int(round(settings.wheelCooldownSeconds * 1000))) ms")
                            .font(.system(size: 12, design: .monospaced))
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
                    .font(.system(size: 13))

                Toggle("按住 ⌥ Option 时临时跳过", isOn: $settings.bypassWithOptionKey)
                    .font(.system(size: 13))

                Toggle("开机自动启动", isOn: launchAtLoginBinding)
                    .font(.system(size: 13))

                if let errorMsg = launchAtLogin.lastErrorMessage {
                    Text(errorMsg)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
        }
    }

    private var footerBar: some View {
        HStack {
            Button("恢复默认设置") {
                settings.resetToDefaults()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("退出 TopSwitch") {
                appState.quitApp()
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.small)
        }
        .padding(.top, 2)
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
