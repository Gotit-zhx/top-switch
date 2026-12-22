import Combine
import Foundation
import ServiceManagement
import TopSwitchCore

/// 登录项系统服务抽象协议（支持单元测试注入，不改动宿主 macOS 登录项配置）
@MainActor
protocol LoginServiceProviding {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func openSystemSettingsLoginItems()
}

/// 生产环境 `SMAppService.mainApp` 适配器
@MainActor
struct LiveLoginService: LoginServiceProviding {
    var status: SMAppService.Status { SMAppService.mainApp.status }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    func openSystemSettingsLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// 登录项等待用户批准时提供系统入口，不重复发起注册。
@MainActor
final class LaunchAtLoginManager: ObservableObject {
    private let service: any LoginServiceProviding
    @Published private(set) var status: SMAppService.Status = .notRegistered
    @Published private var failure: String?

    var isRequested: Bool { status == .enabled || requiresApproval }
    var requiresApproval: Bool { status == .requiresApproval }
    var lastErrorMessage: String? {
        failure.map { L10n.format("general.launch_at_login.error", $0) }
    }

    init(service: any LoginServiceProviding = LiveLoginService()) {
        self.service = service
        refreshStatus()
    }

    func refreshStatus() {
        let current = service.status
        if status != current {
            status = current
            failure = nil
        }
    }

    func openLoginItems() {
        service.openSystemSettingsLoginItems()
    }

    func setEnabled(_ enable: Bool) {
        failure = nil
        refreshStatus()
        guard enable != isRequested else { return }
        do {
            if enable {
                try service.register()
            } else {
                try service.unregister()
            }
            refreshStatus()
        } catch {
            TopSwitchLog.lifecycle.error(
                "LaunchAtLogin setEnabled(\(enable, privacy: .public)) failed: \(error.localizedDescription, privacy: .public)"
            )
            refreshStatus()
            failure = error.localizedDescription
        }
    }
}
