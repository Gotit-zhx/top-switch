import SwiftUI
import TopSwitchCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case spaces
    case appSwitch
    case sensitivity
    case shortcuts
    case exclusions
    case checks
    case about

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

    /// 保留旧页签标识，兼容偏好和菜单中的分项入口。快捷键已分别并入切换行为与通用页。
    static let toolbarTabs: [SettingsTab] = [.general, .spaces, .sensitivity, .exclusions, .about]

    var toolbarRepresentative: SettingsTab {
        switch self {
        case .appSwitch, .shortcuts: return .spaces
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
    struct Sensitivity: Equatable {
        let threshold: Double
        let cooldown: TimeInterval

        static let defaults = Self(
            threshold: RecognizerConfig.defaultSwipeThresholdPt,
            cooldown: RecognizerConfig.defaultWheelCooldownSeconds
        )

        var values: String {
            L10n.format("sensitivity.values_format", Int(threshold.rounded()), Int((cooldown * 1000).rounded()))
        }
    }

    private let defaults: UserDefaults?
    private static let paneKey = "topswitch.selectedSettingsPane"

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

    @Published var showingReset = false
    @Published private var directions: SettingsTab?
    @Published private(set) var previousSensitivity: Sensitivity?

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        let saved = defaults?.string(forKey: Self.paneKey).flatMap(SettingsTab.init(rawValue:))
        selectedTab = saved?.toolbarRepresentative ?? .spaces
    }

    func showingDirections(for tab: SettingsTab) -> Binding<Bool> {
        Binding(
            get: { self.directions == tab },
            set: { show in
                if show {
                    self.directions = tab
                } else if self.directions == tab {
                    self.directions = nil
                }
            }
        )
    }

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

    func forgetSensitivity() {
        previousSensitivity = nil
    }
}

extension TopSwitchSettings {
    var sensitivity: SettingsNavigationState.Sensitivity {
        .init(threshold: swipeThresholdPt, cooldown: wheelCooldownSeconds)
    }
}

/// 纯 SwiftUI 表单内容高度汇报键（取代遍历私有 AppKit NSScrollView 视图树）
struct SettingsContentBounds: Equatable {
    var minY: CGFloat
    var maxY: CGFloat

    var span: CGFloat { max(0, maxY - minY) }
}

struct SettingsContentBoundsPreferenceKey: PreferenceKey {
    static let defaultValue: SettingsContentBounds? = nil

    static func reduce(value: inout SettingsContentBounds?, nextValue: () -> SettingsContentBounds?) {
        guard let next = nextValue() else { return }
        if let current = value {
            value = SettingsContentBounds(minY: min(current.minY, next.minY), maxY: max(current.maxY, next.maxY))
        } else {
            value = next
        }
    }
}

private struct FormContentMeasureModifier: ViewModifier {
    let coordinateSpaceName: String

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                let frame = proxy.frame(in: .named(coordinateSpaceName))
                Color.clear.preference(
                    key: SettingsContentBoundsPreferenceKey.self,
                    value: SettingsContentBounds(minY: frame.minY, maxY: frame.maxY)
                )
            }
        )
    }
}

/// 引用桥接器，避免 `NSHostingController.rootView` 重置或 SwiftUI 闭包 diff 吞掉高度汇报回调。
@MainActor
final class SettingsHeightObserver {
    var onContentHeightChanged: ((CGFloat, SettingsTab) -> Void)?
}

/// AppKit hosts the pane selector and title. Forms inherit the window's appearance.
struct SettingsWindowView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var navigation: SettingsNavigationState
    @ObservedObject var settings: TopSwitchSettings
    private let heightObserver: SettingsHeightObserver?

    private static let formSpace = "TopSwitch.SettingsFormSpace"
    // macOS 分组表单首尾留白：表单外边距 20pt × 2 + 区块卡片内边距 10pt × 2（无 footer 时恰好贴合文档高度，有 footer 时额外留白 10pt 不溢出）
    private static let groupedFormVerticalChrome: CGFloat = 60

    init(appState: AppState, heightObserver: SettingsHeightObserver? = nil) {
        self.appState = appState
        self.navigation = appState.navigation
        self.settings = appState.settings
        self.heightObserver = heightObserver
    }

    private var appVersionText: String? {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return L10n.format("general.version", version)
        }
        return nil
    }

    var body: some View {
        let activeTab = navigation.selectedTab
        Form {
            activePane
                .modifier(FormContentMeasureModifier(coordinateSpaceName: Self.formSpace))
        }
        .formStyle(.grouped)
        .coordinateSpace(name: Self.formSpace)
        .onPreferenceChange(SettingsContentBoundsPreferenceKey.self) { bounds in
            guard let bounds, bounds.span > 1 else { return }
            let measured = ceil(bounds.span + Self.groupedFormVerticalChrome)
            if measured.isFinite && measured > 1 {
                heightObserver?.onContentHeightChanged?(measured, activeTab)
            }
        }
        .id(activeTab)
        .id(settings.appLanguage)
        .onDisappear {
            appState.shortcutRecorder.stopRecording()
            navigation.forgetSensitivity()
        }
        .alert(L10n.string("reset.all.title"), isPresented: $navigation.showingReset) {
            Button(L10n.string("action.cancel"), role: .cancel) {}.keyboardShortcut(.defaultAction)
            Button(L10n.string("action.reset_all_defaults"), role: .destructive) {
                appState.shortcutRecorder.clearFeedback()
                navigation.forgetSensitivity()
                navigation.selectedTab = .spaces
                settings.resetToDefaults()
                appState.session.resume()
                appState.session.exclusions.reset()
            }
        } message: {
            Text(L10n.string("reset.all.message"))
        }
    }

    @ViewBuilder
    private var activePane: some View {
        switch navigation.selectedTab {
        case .spaces, .appSwitch, .shortcuts:
            switchingPane
        case .sensitivity:
            sensitivityPane
        case .exclusions:
            AppExclusionsSection(model: appState.session.exclusions)
        case .checks:
            SwitchingChecks(state: appState)
        case .general:
            generalPane
        case .about:
            AboutView(version: appVersionText)
        }
    }

    var switchingPane: SwitchingSettingsPane {
        SwitchingSettingsPane(
            appState: appState,
            settings: settings,
            navigation: navigation,
            recorder: appState.shortcutRecorder
        )
    }

    var sensitivityPane: SensitivitySettingsPane {
        SensitivitySettingsPane(
            appState: appState,
            settings: settings,
            navigation: navigation
        )
    }

    var generalPane: GeneralSettingsPane {
        GeneralSettingsPane(
            appState: appState,
            settings: settings,
            launchAtLogin: appState.launchAtLogin,
            navigation: navigation,
            recorder: appState.shortcutRecorder
        )
    }
}
