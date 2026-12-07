import Combine
import Foundation
import ServiceManagement
import TopSwitchCore

/// macOS 13+ 开机自启管理器（基于 SMAppService.mainApp）
@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published private(set) var isEnabled: Bool = false
    @Published var lastErrorMessage: String?

    init() {
        refreshStatus()
    }

    func refreshStatus() {
        let status = SMAppService.mainApp.status
        isEnabled = (status == .enabled)
    }

    func setEnabled(_ enable: Bool) {
        lastErrorMessage = nil
        do {
            if enable {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            refreshStatus()
        } catch {
            refreshStatus()
            lastErrorMessage = L10n.format("general.launch_at_login.error", error.localizedDescription)
        }
    }
}
