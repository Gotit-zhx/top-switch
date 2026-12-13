import AppKit
import SwiftUI
import TopSwitchCore

/// Resolve system preferences at render time, including when a visible window changes appearance.
/// A preview can supply the same values locally without writing the user's accessibility settings.
struct InterfaceDisplay: Equatable {
    let highContrast: Bool
    let reduceTransparency: Bool
    let reduceMotion: Bool
}

private enum DisplayOverride: EnvironmentKey {
    static let defaultValue: InterfaceDisplay? = nil
}

extension EnvironmentValues {
    var interfaceDisplay: InterfaceDisplay {
        get {
            self[DisplayOverride.self] ?? InterfaceDisplay(highContrast: colorSchemeContrast == .increased,
                                                           reduceTransparency: accessibilityReduceTransparency,
                                                           reduceMotion: accessibilityReduceMotion)
        }
        set { self[DisplayOverride.self] = newValue }
    }
}

/// The app, onboarding and menu use the very same artwork at the appropriate backing scale.
struct AppBrandIconView: View {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static func image(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    }
    private static let standard = image("AppIcon")
        ?? NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "TopSwitch")
        ?? NSImage(named: NSImage.applicationIconName) ?? NSImage()
    private static let dark = image("AppIconDark") ?? standard

    static func image(for scheme: ColorScheme) -> NSImage {
        scheme == .dark ? dark : standard
    }

    var body: some View {
        Image(nsImage: Self.image(for: scheme))
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Form rows use the same weight and alignment as system labels.
struct SettingsRowIcon: View {
    let symbol: String
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 设置与菜单卡片使用同一套判据，区分用户开关、服务状态与实际可用功能。
enum SwitchingStatus {
    case needsPermission, paused, stopped, noActions, conflict, spacesOnly, appsOnly, active
    case timedPause, excluded, singleSpace, spaceIssue, checking

    /// 旧偏好可能含有重复触发键。按监听顺序，先匹配跳过键，相同触发键则优先切换应用。
    @MainActor
    static func blockedTriggers(in settings: TopSwitchSettings) -> (spaces: Bool, apps: Bool) {
        blockedTriggers(in: settings.configSnapshot())
    }

    private static func blockedTriggers(in config: RecognizerConfig) -> (spaces: Bool, apps: Bool) {
        let bypass = config.scrollBypassModifier
        let appWins = config.optionScrollSwitchesApps && config.spaceSwitchModifier == config.appSwitchModifier
        let spaces = config.enableSpaceSwitching &&
            (appWins || (!bypass.isEmpty && config.spaceSwitchModifier.isSuperset(of: bypass)))
        let apps = config.optionScrollSwitchesApps &&
            !bypass.isEmpty && config.appSwitchModifier.isSuperset(of: bypass)
        return (spaces, apps)
    }

    /// The status item is always present, even when no settings window or popover exists.
    @MainActor
    init(config: RecognizerConfig, trusted: Bool, running: Bool, session: SwitchingSession) {
        let blocked = Self.blockedTriggers(in: config)
        if !trusted { self = .needsPermission }
        else if !config.isEnabled { self = .paused }
        else if !config.enableSpaceSwitching && !config.optionScrollSwitchesApps { self = .noActions }
        else if session.pauseUntil != nil { self = .timedPause }
        else if session.excludedAppName != nil { self = .excluded }
        else if !running { self = .stopped }
        else if blocked.spaces || blocked.apps { self = .conflict }
        else if !config.optionScrollSwitchesApps { self = .spacesOnly }
        else if !config.enableSpaceSwitching { self = .appsOnly }
        else { self = .active }
    }

    @MainActor
    init(_ state: AppState) {
        self.init(config: state.settings.configSnapshot(), trusted: state.isAccessibilityTrusted,
                  running: state.isEventTapRunning, session: state.session)
        // Screen-specific diagnostics are only meaningful for the display the user is inspecting.
        guard self == .active || self == .spacesOnly else { return }
        if state.checkingDisplays { self = .checking }
        else if let issue = state.displayIssue { self = issue == .single ? .singleSpace : .spaceIssue }
    }

    var menuBarIcon: StatusItemIcon {
        switch self {
        case .needsPermission: return .permissionNeeded
        case .stopped, .conflict, .spaceIssue: return .attention
        case .paused, .noActions, .timedPause, .excluded: return .paused
        case .active, .appsOnly, .spacesOnly, .checking, .singleSpace: return .active
        }
    }

    var text: String {
        switch self {
        case .needsPermission: return L10n.string("status.permission_needed")
        case .paused: return L10n.string("status.paused")
        case .stopped: return L10n.string("status.stopped")
        case .conflict: return L10n.string("status.conflict")
        case .noActions: return L10n.string("status.no_actions")
        case .spacesOnly: return L10n.string("status.spaces_only")
        case .appsOnly: return L10n.string("status.apps_only")
        case .active: return L10n.string("status.active")
        case .timedPause: return L10n.string("pause.temporary")
        case .excluded: return L10n.string("pause.exception")
        case .singleSpace: return L10n.string("checks.only_one")
        case .spaceIssue: return L10n.string("checks.inspect")
        case .checking: return L10n.string("checks.loading")
        }
    }

    var symbol: String {
        switch self {
        case .needsPermission: return "lock.fill"
        case .paused: return "pause.circle.fill"
        case .timedPause: return "timer"
        case .excluded: return "pause.rectangle.fill"
        case .checking: return "magnifyingglass"
        case .noActions: return "minus.circle"
        case .stopped, .spaceIssue, .conflict: return "exclamationmark.triangle.fill"
        case .singleSpace: return "info.circle.fill"
        case .spacesOnly, .appsOnly, .active: return "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .needsPermission, .stopped, .conflict, .spaceIssue: return .orange
        case .singleSpace, .timedPause, .excluded: return .accentColor
        case .noActions, .paused, .checking: return .secondary
        default: return .green
        }
    }

    var nsColor: NSColor {
        switch self {
        case .needsPermission, .stopped, .conflict, .spaceIssue: return .systemOrange
        case .singleSpace, .timedPause, .excluded: return .controlAccentColor
        case .noActions, .paused, .checking: return .secondaryLabelColor
        default: return .systemGreen
        }
    }
}
