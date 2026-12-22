import AppKit
import CoreGraphics
import Foundation

/// 系统休眠、锁屏、息屏、快速切用户与系统通知协调器（统一 MainActor 隔离）
@MainActor
final class SystemSuspensionCoordinator {
    struct ActivatedApplication: Sendable {
        let bundleIdentifier: String?
        let localizedName: String?
        let processIdentifier: pid_t
    }

    struct Handlers: Sendable {
        var onSystemClockChanged: @MainActor @Sendable () -> Void
        var onDisplayGeometryChanged: @MainActor @Sendable () -> Void
        var onApplicationActivated: @MainActor @Sendable (ActivatedApplication?) -> Void
        var onReopenExistingInstance: @MainActor @Sendable () -> Void
        var onAccessibilityChanged: @MainActor @Sendable () -> Void
        var onEnteringSuspension: @MainActor @Sendable () -> Void
        var onBeforeExitFinalSuspension: @MainActor @Sendable () -> Void
        var onExitedAllSuspensions: @MainActor @Sendable () -> Void
        var onWakeRecoveryFired: @MainActor @Sendable () -> Void
    }

    static let reopenExistingInstanceNotification = Notification.Name("com.topswitch.app.reopenExistingInstance")

    private let session: SwitchingSession
    private let ports: AppSystemPorts
    private var defaultObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private(set) var wakeRecoveryWorkItem: DispatchWorkItem?
    private var isTerminating = false

    init(session: SwitchingSession, ports: AppSystemPorts) {
        self.session = session
        self.ports = ports
    }

    func startObserving(handlers: Handlers) {
        let defaultCenter = NotificationCenter.default
        defaultObservers.append(
            defaultCenter.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { handlers.onSystemClockChanged() }
            }
        )
        defaultObservers.append(
            defaultCenter.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { handlers.onDisplayGeometryChanged() }
            }
        )

        let wsCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) {
                _ in
                MainActor.assumeIsolated { handlers.onDisplayGeometryChanged() }
            }
        )
        workspaceObservers.append(
            wsCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { notification in
                let activated = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
                    .map {
                        ActivatedApplication(
                            bundleIdentifier: $0.bundleIdentifier,
                            localizedName: $0.localizedName,
                            processIdentifier: $0.processIdentifier
                        )
                    }
                MainActor.assumeIsolated {
                    handlers.onApplicationActivated(activated)
                }
            }
        )

        let dnc = DistributedNotificationCenter.default()
        distributedObservers.append(
            dnc.addObserver(forName: Self.reopenExistingInstanceNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { handlers.onReopenExistingInstance() }
            }
        )
        distributedObservers.append(
            dnc.addObserver(forName: .init("com.apple.accessibility.api"), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { handlers.onAccessibilityChanged() }
            }
        )

        // 锁屏、显示器休眠、系统睡眠和快速切换用户可重叠，只有最后一个状态解除才恢复。
        for (name, entering) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            distributedObservers.append(
                dnc.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.handleSuspension(.locked, entering: entering, handlers: handlers)
                    }
                }
            )
        }

        let transitions: [(Notification.Name, SwitchingSession.Suspension, Bool)] = [
            (NSWorkspace.willSleepNotification, .sleep, true),
            (NSWorkspace.didWakeNotification, .sleep, false),
            (NSWorkspace.screensDidSleepNotification, .display, true),
            (NSWorkspace.screensDidWakeNotification, .display, false),
            (NSWorkspace.sessionDidResignActiveNotification, .inactiveUser, true),
            (NSWorkspace.sessionDidBecomeActiveNotification, .inactiveUser, false)
        ]
        for (name, reason, entering) in transitions {
            workspaceObservers.append(
                wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.handleSuspension(reason, entering: entering, handlers: handlers)
                    }
                }
            )
        }
    }

    func detectSuspensionAtLaunch(_ info: [String: Any]?, handlers: Handlers) {
        if info?["CGSSessionScreenIsLocked"] as? Bool == true {
            handleSuspension(.locked, entering: true, handlers: handlers)
        }
        if info?[kCGSessionOnConsoleKey as String] as? Bool == false {
            handleSuspension(.inactiveUser, entering: true, handlers: handlers)
        }
    }

    /// 休眠时分布式通知可能丢失。用户实际回到应用时，核实登录会话后再解除挂起。
    func reconcileActiveSession(handlers: Handlers) {
        guard session.systemSuspended,
            let info = ports.sessionInfo(),
            info[kCGSessionOnConsoleKey as String] as? Bool == true,
            info["CGSSessionScreenIsLocked"] as? Bool != true
        else {
            return
        }
        handleSuspension(.locked, entering: false, handlers: handlers)
        handleSuspension(.inactiveUser, entering: false, handlers: handlers)
        handleSuspension(.display, entering: false, handlers: handlers)
        handleSuspension(.sleep, entering: false, handlers: handlers)
    }

    func handleSuspension(
        _ reason: SwitchingSession.Suspension,
        entering: Bool,
        handlers: Handlers
    ) {
        guard !isTerminating else { return }
        let wasSuspended = session.systemSuspended
        if entering {
            if !wasSuspended {
                wakeRecoveryWorkItem?.cancel()
                wakeRecoveryWorkItem = nil
                handlers.onEnteringSuspension()
            }
        } else if session.isLastSuspension(reason) {
            // 在恢复监听前更新前台例外和限时暂停，避免短暂启用不该运行的手势。
            handlers.onBeforeExitFinalSuspension()
        }

        session.setSuspended(reason, entering)
        guard wasSuspended, !session.systemSuspended else { return }
        handlers.onExitedAllSuspensions()

        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.wakeRecoveryWorkItem = nil
                guard !self.isTerminating, !self.session.systemSuspended else { return }
                handlers.onWakeRecoveryFired()
            }
        }
        wakeRecoveryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: item)
    }

    func stopAll() {
        isTerminating = true
        wakeRecoveryWorkItem?.cancel()
        wakeRecoveryWorkItem = nil

        for observer in defaultObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        defaultObservers.removeAll()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        distributedObservers.removeAll()
    }
}
