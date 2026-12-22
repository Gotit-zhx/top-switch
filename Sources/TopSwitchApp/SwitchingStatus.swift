import Foundation
import TopSwitchCore

/// 设置与菜单使用同一套状态判据，区分用户开关、服务状态与实际可用功能。
enum SwitchingStatus: Equatable {
    case needsPermission
    case paused
    case stopped
    case noActions
    case conflict
    case spacesOnly
    case appsOnly
    case active
    case timedPause
    case excluded
    case singleSpace
    case spaceIssue
    case checking

    /// 旧偏好可能含有重复触发键。按监听顺序，先匹配跳过键，相同触发键则优先切换应用。
    @MainActor
    static func blockedTriggers(in settings: TopSwitchSettings) -> (spaces: Bool, apps: Bool) {
        blockedTriggers(in: settings.configSnapshot())
    }

    private static func blockedTriggers(in config: RecognizerConfig) -> (spaces: Bool, apps: Bool) {
        let status = ShortcutConflictDetector.runtimeBlockedTriggers(in: config)
        return (status.spaceBlocked != nil, status.appBlocked != nil)
    }

    /// Derive menu state without allocating a settings window or its view model.
    @MainActor
    init(config: RecognizerConfig, trusted: Bool, running: Bool, session: SwitchingSession) {
        let blocked = Self.blockedTriggers(in: config)
        if !trusted {
            self = .needsPermission
        } else if !config.isEnabled {
            self = .paused
        } else if !config.enableSpaceSwitching && !config.enableAppSwitching {
            self = .noActions
        } else if session.pauseUntil != nil {
            self = .timedPause
        } else if session.excludedAppName != nil {
            self = .excluded
        } else if !running {
            self = .stopped
        } else if blocked.spaces || blocked.apps {
            self = .conflict
        } else if !config.enableAppSwitching {
            self = .spacesOnly
        } else if !config.enableSpaceSwitching {
            self = .appsOnly
        } else {
            self = .active
        }
    }

    @MainActor
    init(_ state: AppState) {
        self.init(
            config: state.settings.configSnapshot(),
            trusted: state.isAccessibilityTrusted,
            running: state.isEventTapRunning,
            session: state.session
        )
        // Screen-specific diagnostics are only meaningful for the display the user is inspecting.
        guard self == .active || self == .spacesOnly else { return }
        if state.checkingDisplays {
            self = .checking
        } else if let issue = state.displayIssue {
            self = issue == .single ? .singleSpace : .spaceIssue
        }
    }

    var menuBarIcon: StatusItemIcon? {
        switch self {
        case .needsPermission:
            return nil
        case .stopped, .conflict, .spaceIssue:
            return .attention
        case .paused, .noActions, .timedPause, .excluded:
            return .paused
        case .active, .appsOnly, .spacesOnly, .checking, .singleSpace:
            return .active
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
}
