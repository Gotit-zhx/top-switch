import AppKit
import Foundation
import TopSwitchCore

/// 辅助功能授权与监听异常退避重试调度器（每次最多保留一个兜底定时器）
@MainActor
final class AccessibilityRecoveryCoordinator {
    enum RetryReason: Equatable {
        case guide
        case permission
        case listener

        func delay(after attempts: Int) -> TimeInterval {
            switch self {
            case .guide:
                // 进入引导的前半分钟保持快速响应，长时间未操作时逐步放缓。
                if attempts < 60 { return 0.5 }
                if attempts < 120 { return 1 }
                if attempts < 144 { return 5 }
                return 30
            case .permission, .listener:
                let delays: [TimeInterval] =
                    self == .listener
                    ? [1, 3, 10, 30, 60, 120, 300]
                    : [5, 15, 30, 60, 120, 300]
                return delays[min(attempts, delays.count - 1)]
            }
        }
    }

    private(set) var recoveryTimer: Timer?
    private(set) var retryReason: RetryReason?
    private(set) var retryAttempt = 0
    private var timerGeneration: UInt64 = 0
    var authorizingInSettings = false

    func cancel() {
        recoveryTimer?.invalidate()
        recoveryTimer = nil
        retryReason = nil
        retryAttempt = 0
        timerGeneration &+= 1
    }

    func schedule(
        terminating: Bool,
        systemSuspended: Bool,
        isTrusted: Bool,
        isRunning: Bool,
        isShowingOnboardingUI: Bool,
        config: RecognizerConfig,
        shouldListenIfTrusted: Bool,
        checkTrusted: @escaping @Sendable () -> Bool,
        onStatusPollNeeded: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        guard !terminating, !systemSuspended else {
            cancel()
            return
        }

        let reason: RetryReason
        if !isTrusted && (isShowingOnboardingUI || (authorizingInSettings && config.isEnabled)) {
            reason = .guide
        } else if shouldListenIfTrusted && !isRunning {
            reason = isTrusted ? .listener : .permission
        } else {
            cancel()
            return
        }

        if retryReason != reason {
            cancel()
            retryReason = reason
        }
        guard recoveryTimer == nil else { return }

        let interval = reason.delay(after: retryAttempt)
        timerGeneration &+= 1
        let expectedGeneration = timerGeneration
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.timerGeneration == expectedGeneration else { return }
                self.recoveryTimer = nil
                self.retryAttempt += 1
                // 权限未变时不重复刷新界面或操作监听。
                let trusted = checkTrusted()
                if !trusted && !isTrusted {
                    self.schedule(
                        terminating: terminating,
                        systemSuspended: systemSuspended,
                        isTrusted: trusted,
                        isRunning: isRunning,
                        isShowingOnboardingUI: isShowingOnboardingUI,
                        config: config,
                        shouldListenIfTrusted: shouldListenIfTrusted,
                        checkTrusted: checkTrusted,
                        onStatusPollNeeded: onStatusPollNeeded
                    )
                } else {
                    onStatusPollNeeded(trusted)
                }
            }
        }
        timer.tolerance = interval / 10
        recoveryTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// 检测用户切入/离开「系统设置」的状态变更，返回是否应立即复查权限
    func noteActivatedApp(_ bundleIdentifier: String?, isTrusted: Bool) -> Bool {
        let leaving = authorizingInSettings
        authorizingInSettings = !isTrusted && bundleIdentifier == "com.apple.systempreferences"
        return leaving || authorizingInSettings
    }
}
