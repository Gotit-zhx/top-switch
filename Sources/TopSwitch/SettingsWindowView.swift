import SwiftUI
import TopSwitchCore

/// 独立设置窗口视图：纯净 macOS「系统设置」分组表单（无底部固定横条下巴）
struct SettingsWindowView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var settings: TopSwitchSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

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
        Form {
            overviewSection
            directionSection
            appSwitcherSection
            sensitivitySection
            generalSection
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            harmoniousBottomBar
        }
        .frame(width: 480, height: 640)
    }

    // MARK: - Section 1: 顶部应用概览

    private var overviewSection: some View {
        Section {
            HStack(spacing: 14) {
                AppBrandIconView(size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("TopSwitch")
                            .font(.system(size: 15, weight: .semibold))
                        if !appState.isAccessibilityTrusted {
                            Button {
                                appState.openPermissionOnboarding()
                            } label: {
                                StatusCapsuleBadge(
                                    isTrusted: appState.isAccessibilityTrusted,
                                    isEnabled: settings.isEnabled,
                                    isRunning: appState.isEventTapRunning
                                )
                            }
                            .buttonStyle(.plain)
                            .help("打开辅助功能授权向导")
                        } else {
                            StatusCapsuleBadge(
                                isTrusted: appState.isAccessibilityTrusted,
                                isEnabled: settings.isEnabled,
                                isRunning: appState.isEventTapRunning
                            )
                        }
                    }
                    Text("鼠标移至顶部菜单栏滚动滚轮或双指滑动即可切换桌面")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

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
                        .help(settings.isEnabled ? "暂停状态栏切屏" : "启用状态栏切屏")
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Section 2: 方向映射（桌面切换与应用切换共用，鼠标与触控板各自支持上下/左右独立反转）

    private var directionSection: some View {
        Section("方向映射") {
            DirectionMappingVisualizer(
                invertWheelVertical: settings.invertWheelVertical,
                invertWheelHorizontal: settings.invertWheelHorizontal,
                invertSwipeVertical: settings.invertSwipeVertical,
                invertSwipeHorizontal: settings.invertSwipeHorizontal,
                compact: false,
                primaryTarget: "左桌面 / 上一个",
                secondaryTarget: "右桌面 / 下一个"
            )
            .padding(.vertical, 2)

            settingsToggleRow(
                symbol: "computermouse.fill",
                tint: .blue,
                title: "鼠标上下滚动反转",
                subtitle: "调换鼠标滚轮向上与向下滚动的切换方向",
                isOn: $settings.invertWheelVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .blue,
                title: "鼠标左右滚动反转",
                subtitle: "调换鼠标横向滚轮或左右拨动时的切换方向",
                isOn: $settings.invertWheelHorizontal
            )

            settingsToggleRow(
                symbol: "hand.draw.fill",
                tint: .indigo,
                title: "触控板上下滑动反转",
                subtitle: "调换触控板双指向上与向下滑动的切换方向",
                isOn: $settings.invertSwipeVertical
            )

            settingsToggleRow(
                symbol: "arrow.left.arrow.right",
                tint: .indigo,
                title: "触控板左右滑动反转",
                subtitle: "调换触控板双指向左与向右滑动的切换方向",
                isOn: $settings.invertSwipeHorizontal
            )
        }
    }

    // MARK: - Section 3: Option + 滚动切换应用

    private var appSwitcherSection: some View {
        Section("应用切换（⌥ + 滚动）") {
            settingsToggleRow(
                symbol: "rectangle.stack.fill",
                tint: .orange,
                title: "按住 ⌥ Option 滚动切换应用",
                subtitle: "在顶部菜单栏按住 Option 滚动呼出系统原生 ⌘+Tab 切换器，松开确认切换",
                isOn: $settings.optionScrollSwitchesApps
            )
        }
    }

    // MARK: - Section 4: 灵敏度与交互

    private var sensitivitySection: some View {
        Section("灵敏度与交互") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    SettingsCategoryBadge(symbol: "arrow.left.and.right", tint: .teal)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("手势触发阈值")
                            .font(.system(size: 13))
                        Text("数值越小越灵敏，越大越不易误触")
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
                        Text("灵敏")
                        Spacer()
                        Text("防误触")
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
                        Text("滚轮冷却间隔")
                            .font(.system(size: 13))
                        Text("防止快速拨动鼠标滚轮时一次跳过多个桌面")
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
                        Text("快速")
                        Spacer()
                        Text("稳健")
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
                title: "拦截菜单栏滚轮事件",
                subtitle: "切屏时阻止下方背景窗口跟随滚动",
                isOn: $settings.consumeScrollEvent
            )
        }
    }

    // MARK: - Section 5: 通用与状态栏

    private var generalSection: some View {
        Section("通用与状态栏") {
            settingsToggleRow(
                symbol: "power",
                tint: .green,
                title: "登录时自动打开",
                subtitle: launchAtLogin.lastErrorMessage ?? "开机进入桌面后自动在后台运行",
                subtitleIsError: launchAtLogin.lastErrorMessage != nil,
                isOn: launchAtLoginBinding
            )

            settingsToggleRow(
                symbol: "eye.slash.fill",
                tint: .gray,
                title: "隐藏状态栏中的图标",
                subtitle: "隐藏后仍在后台运行，双击应用或按快捷键可重新呼出本窗口",
                isOn: $settings.hideStatusBarIcon
            )

            settingsToggleRow(
                symbol: "dock.rectangle",
                tint: .blue,
                title: "在程序坞中显示图标",
                subtitle: "开启后会在底部程序坞（Dock）显示 TopSwitch 图标",
                isOn: $settings.showInDock
            )

            HStack(spacing: 10) {
                SettingsCategoryBadge(symbol: "keyboard.fill", tint: .indigo)
                VStack(alignment: .leading, spacing: 1) {
                    Text("快捷键打开设置窗口")
                        .font(.system(size: 13))
                    Text("任意界面按下组合键即可唤起 TopSwitch 设置")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                KeycapComboBadge(keys: ["⌃", "⌥", "⌘", ","])
                Toggle("", isOn: $settings.enableSettingsHotKey)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .padding(.vertical, 2)

            HStack(spacing: 10) {
                SettingsCategoryBadge(symbol: "rectangle.portrait.and.arrow.right", tint: .red)
                VStack(alignment: .leading, spacing: 1) {
                    Text("退出 TopSwitch")
                        .font(.system(size: 13))
                    Text("关闭后台运行并停止状态栏切屏")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button("退出") {
                    appState.quitApp()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - 和谐半透明底部栏（与上方 20pt 分组卡片严格左右对齐，支持滚动内容柔和穿透）

    private var harmoniousBottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.primary.opacity(0.065))
                .frame(height: 0.5)

            HStack(spacing: 14) {
                Text(appVersionText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)

                Spacer()

                Button {
                    settings.resetToDefaults()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("恢复默认")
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
            .padding(.vertical, 11)
        }
        .background(
            VisualEffectSurfaceView(material: .headerView, blendingMode: .withinWindow)
        )
    }

    // MARK: - 通用分组行

    private func settingsToggleRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        subtitleIsError: Bool = false,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            SettingsCategoryBadge(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(subtitleIsError ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.vertical, 2)
    }
}
