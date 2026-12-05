import Combine
import Foundation
import ServiceManagement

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
            lastErrorMessage = "设置开机自启失败（建议先将 TopSwitch.app 安装到“应用程序”目录）：\(error.localizedDescription)"
        }
    }
}
