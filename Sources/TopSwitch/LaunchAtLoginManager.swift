import Combine
import Foundation
import ServiceManagement
import TopSwitchCore

/// 登录项等待用户批准时提供系统入口，不重复发起注册。
@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private var failure: String?

    var isRequested: Bool { status == .enabled || requiresApproval }
    var requiresApproval: Bool { status == .requiresApproval }
    var lastErrorMessage: String? {
        failure.map { L10n.format("general.launch_at_login.error", $0) }
    }

    init() {
        refreshStatus()
    }

    func refreshStatus() {
        let current = SMAppService.mainApp.status
        if status != current {
            status = current
            failure = nil
        }
    }

    func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func setEnabled(_ enable: Bool) {
        failure = nil
        refreshStatus()
        guard enable != isRequested else { return }
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshStatus()
        } catch {
            refreshStatus()
            failure = error.localizedDescription
        }
    }
}
