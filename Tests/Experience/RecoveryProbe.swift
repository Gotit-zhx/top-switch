
// 与真实 AppDelegate 同文件编译，监听只记录状态，不接触系统权限或全局输入。
@MainActor
final class RecoveryTap {
    static var didQuit = false
    static var trusted = false
    static var checks = 0
    static func isAccessibilityTrusted() -> Bool { checks += 1; return trusted }
    var onAccessibilityRevoked: (() -> Void)?
    var onServiceInterrupted: (() -> Void)?
    var isRunning = false
    var mayStart = true
    var starts = 0
    var pauses = 0
    var healthyChecks = 0
    init(settings: TopSwitchSettings) {}
    func stop() { isRunning = false }
    func setPaused(_ paused: Bool) {
        if paused { pauses += 1; isRunning = false }
        else if !isRunning { starts += 1; isRunning = mayStart }
    }
    func cancelSpaceSwitching() {}
    func cancelAppSwitching() {}
    func ensureHealthyAndPrioritized() { healthyChecks += 1 }
    func updateMenuBarRegions(_ regions: [ScreenMenuBarRegion]) {}
}

extension AppDelegate {
    func verifyRecovery(_ check: (String, Bool) -> Void) {
        let suite = "com.topswitch.qa.power.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            cancelRecovery()
            wakeRecoveryWorkItem?.cancel()
            session.onChange = nil
            defaults.removePersistentDomain(forName: suite)
        }
        settings = TopSwitchSettings(userDefaults: defaults)
        session = SwitchingSession(defaults: defaults)
        configureCallbacks()
        RecoveryTap.trusted = false
        pollAccessibilityStatus()
        let initial = recoveryTimer
        let pauses = eventTapService.pauses
        scheduleRecovery()
        check("Z01 未授权时只有一个兜底计时器", initial != nil && recoveryTimer === initial && retryReason == .permission)
        for _ in 0..<8 { recoveryTimer?.fire() }
        check("Z02 重复未授权只检查权限，后台间隔逐步增至五分钟",
              eventTapService.pauses == pauses && (recoveryTimer?.fireDate.timeIntervalSinceNow ?? 0) > 299)
        check("Z03 引导初始快速检查，长时间无人操作后降低频率",
              RetryReason.guide.delay(after: 0) == 0.5 && RetryReason.guide.delay(after: 150) == 30)
        settings.isEnabled = false
        check("Z04 功能关闭且无引导时停止等待授权", recoveryTimer == nil)
        settings.isEnabled = true
        let pending = recoveryTimer
        detectSuspensionAtLaunch(["CGSSessionScreenIsLocked": true, kCGSessionOnConsoleKey as String: false])
        check("Z13 锁屏启动时保留用户切换与锁屏两个独立条件", session.systemSuspended && !session.isLastSuspension(.locked))
        let checks = RecoveryTap.checks
        handleSuspension(.sleep, entering: true)
        handleSuspension(.inactiveUser, entering: true)
        handleSuspension(.display, entering: true)
        handleSuspension(.sleep, entering: false)
        handleSuspension(.inactiveUser, entering: false)
        handleSuspension(.display, entering: false)
        pollAccessibilityStatus()
        check("Z05 锁屏期间不读取权限或残留任务", pending?.isValid == false && session.systemSuspended
              && RecoveryTap.checks == checks && recoveryTimer == nil && wakeRecoveryWorkItem == nil)
        RecoveryTap.trusted = true
        eventTapService.mayStart = false
        handleSuspension(.locked, entering: false)
        let work = wakeRecoveryWorkItem
        handleSuspension(.locked, entering: false)
        check("Z06 最后一个挂起状态退出后仅尝试启动一次", work != nil && wakeRecoveryWorkItem === work
              && eventTapService.starts == 1 && retryReason == .listener)
        for _ in 0..<8 { recoveryTimer?.fire() }
        check("Z17 监听失败时显示重试", permissionResult(displayIssue: nil).action == .retry)
        check("Z07 启动反复失败时退避", (recoveryTimer?.fireDate.timeIntervalSinceNow ?? 0) > 299)
        eventTapService.mayStart = true
        recoveryTimer?.fire()
        check("Z08 启动成功停止重试", recoveryTimer == nil && isEventTapRunning)
        handleSuspension(.locked, entering: true)
        check("Z09 再次锁屏取消旧任务", work?.isCancelled == true && !isEventTapRunning)
        session.pause(minutes: 5)
        handleSuspension(.locked, entering: false)
        check("Z10 解锁不覆盖用户暂停", session.pauseUntil != nil && !isEventTapRunning && recoveryTimer == nil)
        session.resume()
        RecoveryTap.trusted = false
        pollAccessibilityStatus()
        check("Z11 撤权停止监听", !isEventTapRunning && retryReason == .permission)
        RecoveryTap.trusted = true
        checkPermissionOnActivation()
        check("Z12 再次激活后立即恢复", isEventTapRunning && recoveryTimer == nil)

        RecoveryTap.trusted = false
        showSettingsWindow(tab: .sensitivity)
        let welcome = permissionOnboarding?.qaWindow
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
        menuOpenAbout()
        menuOpenSettingsWindow()
        menuOpenExclusions()
        menuOpenDiagnostics()
        check("Z18 未授权的重开、设置、关于、例外和检查请求都停留在同一欢迎窗",
              welcome != nil && permissionOnboarding?.qaWindow === welcome && settingsWindow == nil
              && appState == nil && !isEventTapRunning && !isAccessibilityTrusted)
        if let welcome, let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: welcome.windowNumber, context: nil,
                characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53) {
            _ = welcome.performKeyEquivalent(with: escape)
        }
        check("Z19 未授权时 Esc 关闭欢迎窗并请求退出，不留计时器",
              RecoveryTap.didQuit && permissionOnboarding == nil && recoveryTimer == nil && settingsWindow == nil)
    }
}
