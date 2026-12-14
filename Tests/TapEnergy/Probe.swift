
// Tests/TapEnergy/run.sh only. Local ports have no system event source.
private enum LocalTap {
    static let lock = NSLock()
    static var threadGate: DispatchSemaphore?
    static var createGate: DispatchSemaphore?
    static var publishedGate: DispatchSemaphore?
    static var trusted = true
    static var authorized: Bool { lock.withLock { trusted } }
    static var accepting = true
    static var modifierDown = true
    static var threads = 0
    static var created = 0
    static var writes = 0
    static var enabled = Set<mach_port_t>()
    static var rejectNextEnable = false
    static var rejectHIDInteraction = false
    static let taps = [EventTapDescriptor(tappingProcess: getpid(), tapPoint: .cghidEventTap,
        options: .defaultTap, eventsOfInterest: EventTapOrderInspector.scrollWheelMask, enabled: true)]

    static func enterThread() {
        let gate = lock.withLock {
            threads += 1
            defer { threadGate = nil }
            return threadGate
        }
        gate?.wait()
    }

    static func beforeRun() {
        let gate = lock.withLock {
            defer { publishedGate = nil }
            return publishedGate
        }
        gate?.wait()
    }

    static func exitThread() { lock.withLock { threads -= 1 } }
    static func held(_ trigger: ModifierKeyMask) -> Bool { lock.withLock { modifierDown } }
    static func tapCreate(tap: CGEventTapLocation, place: CGEventTapPlacement,
        options: CGEventTapOptions, eventsOfInterest: CGEventMask, callback: CGEventTapCallBack,
        userInfo: UnsafeMutableRawPointer?) -> CFMachPort? {
        if tap == .cghidEventTap && eventsOfInterest != EventTapOrderInspector.scrollWheelMask
            && lock.withLock({ rejectHIDInteraction }) { return nil }
        let gate = lock.withLock {
            created += 1
            defer { createGate = nil }
            return createGate
        }
        gate?.wait()
        return CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
    }

    static func tapEnable(tap: CFMachPort, enable: Bool) {
        lock.withLock {
            writes += 1
            let id = CFMachPortGetPort(tap)
            if enable && rejectNextEnable {
                rejectNextEnable = false
                enabled.remove(id)
                return
            }
            if enable && accepting { enabled.insert(id) } else { enabled.remove(id) }
        }
    }

    static func tapIsEnabled(tap: CFMachPort) -> Bool {
        lock.withLock { enabled.contains(CFMachPortGetPort(tap)) }
    }

    static var active: Int { lock.withLock { enabled.count } }
    static var live: Int { lock.withLock { threads } }
    static var attempts: Int { lock.withLock { writes } }
}

extension EventTapService {
    private func onTapThread(_ work: @escaping () -> Void) {
        let loop = currentTapRunLoop()!
        let done = DispatchSemaphore(value: 0)
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { work(); done.signal() }
        CFRunLoopWakeUp(loop)
        precondition(done.wait(timeout: .now() + 2) == .success)
    }

    public static func runEnergyScenarios() {
        func check(_ label: String, _ result: Bool) {
            guard result else { print("FAIL", label); exit(1) }
            print("PASS", label)
        }
        func waitFor(_ valid: () -> Bool) -> Bool {
            let end = Date().addingTimeInterval(1)
            while Date() < end {
                if valid() { return true }
                Thread.sleep(forTimeInterval: 0.005)
            }
            return valid()
        }
        func idle() -> Bool { waitFor { LocalTap.live == 0 && LocalTap.active == 0 } }
        do {
            let r = Replay()
            let gate = DispatchSemaphore(value: 0)
            LocalTap.lock.withLock { LocalTap.threadGate = gate }
            check("延迟启动超时，未发布线程", !r.tap.start() && r.tap.currentTapRunLoop() == nil)
            let started = r.tap.start()
            gate.signal()
            check("超时后的旧线程退出，重试只保留一组监听", started && waitFor { LocalTap.live == 1 && LocalTap.active == 2 })
            r.tap.stop()
            check("停止后无滞留线程", idle())
        }
        for pause in [true, false] {
            let r = Replay()
            let gate = DispatchSemaphore(value: 0)
            LocalTap.lock.withLock { LocalTap.threadGate = gate }
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.global().async { _ = r.tap.start(); done.signal() }
            check("已进入延迟启动", waitFor { LocalTap.live == 1 })
            if pause { r.tap.setPaused(true) } else { r.tap.stop() }
            gate.signal()
            check("暂停或停止取消尚未发布的线程", done.wait(timeout: .now() + 1) == .success && idle() && !r.tap.isRunning)
        }
        do {
            let r = Replay()
            let gate = DispatchSemaphore(value: 0)
            let count = LocalTap.lock.withLock {
                LocalTap.publishedGate = gate
                return LocalTap.created
            }
            DispatchQueue.global().async { _ = r.tap.start() }
            check("线程已发布、尚未开始安装", waitFor { LocalTap.lock.withLock { LocalTap.publishedGate == nil } })
            r.tap.setPaused(true)
            gate.signal()
            check("安装前暂停时退出空线程，未创建端口", idle() && r.tap.currentTapRunLoop() == nil &&
                  LocalTap.lock.withLock { LocalTap.created == count })
            r.tap.setPaused(false)
            check("再次恢复正常启动", r.tap.isRunning && LocalTap.active == 2)
            r.tap.stop()
            check("重新启动后停止无残留", idle())
        }
        do {
            let r = Replay()
            let gate = DispatchSemaphore(value: 0)
            LocalTap.lock.withLock { LocalTap.createGate = gate }
            DispatchQueue.global().async { _ = r.tap.start() }
            check("已进入监听安装", waitFor { LocalTap.lock.withLock { LocalTap.createGate == nil } })
            r.tap.setPaused(true)
            gate.signal()
            check("安装途中暂停，迟到任务不启动监听和健康检查", idle() && !r.tap.isRunning &&
                  r.tap.healthQueue.sync { r.tap.healthTimer == nil })
        }
        do {
            let r = Replay()
            LocalTap.lock.withLock { LocalTap.accepting = false }
            for _ in 0..<8 { precondition(!r.tap.start()) }
            LocalTap.lock.withLock { LocalTap.accepting = true }
            check("反复启动失败不残留工作线程", idle() && !r.tap.isRunning)
        }
        do {
            let r = Replay()
            LocalTap.lock.withLock { LocalTap.rejectNextEnable = true }
            check("HID 端口创建后启用失败，改用单层 Session 监听", r.tap.start() && LocalTap.active == 1)
            r.tap.onTapThread {
                check("Session 层能独立处理滚轮", !r.tap.primaryIsHidTap && !r.scroll())
            }
            check("单层滚动不会重复触发", r.trace == ["left@50,10"])
            r.tap.stop()
            check("单层监听退出后无残留", idle())
        }
        do {
            let r = Replay()
            LocalTap.lock.withLock { LocalTap.rejectHIDInteraction = true }
            check("HID 交互端口不可用时以 Session 交互端口补足", r.tap.start() && LocalTap.active == 2)
            LocalTap.lock.withLock { LocalTap.rejectHIDInteraction = false }
            r.tap.onTapThread {
                r.scroll(.maskAlternate)
                r.tap.reinstallTapsAsync(on: CFRunLoopGetCurrent(), verifyPriorityAfterward: true)
            }
            r.tap.onTapThread {}
            check("其他软件抢先监听时不打断选取", r.trace == ["prev"] && LocalTap.active == 3)
            r.tap.onTapThread {
                r.interact(.flagsChanged)
                LocalTap.tapEnable(tap: r.tap.eventTap!, enable: false)
                LocalTap.lock.withLock { LocalTap.rejectNextEnable = true }
                check("HID 无法恢复时保留 Session", r.tap.restoreScrollTaps(on: CFRunLoopGetCurrent()) && LocalTap.active == 1)
                check("下次检查恢复双层监听", r.tap.restoreScrollTaps(on: CFRunLoopGetCurrent()) && LocalTap.active == 2)
            }
            check("松键后只确认一次", r.trace == ["prev", "commit"])
            r.tap.onTapThread {
                LocalTap.lock.withLock { LocalTap.rejectNextEnable = true }
                r.scroll(.maskAlternate)
            }
            check("交互端口启用失败时清除模拟按键和会话", r.trace.last == "reset" &&
                  !r.tap.appSwitchSessionActive && LocalTap.active == 2)
            r.tap.stop()
            check("降级后停止无残留", idle())
        }
        let r = Replay()
        let tap = r.tap
        let before = LocalTap.lock.withLock { LocalTap.created }
        DispatchQueue.concurrentPerform(iterations: 16) { _ in precondition(tap.start()) }
        check("并发启动复用一组监听", LocalTap.live == 1 && LocalTap.active == 2 &&
              LocalTap.lock.withLock { LocalTap.created == before + 3 })
        for _ in 0..<100 { tap.setPaused(true); tap.setPaused(false) }
        tap.onTapThread {}
        check("快速暂停恢复后仅主、备用滚轮正常监听", LocalTap.live == 1 && LocalTap.active == 2 &&
              tap.healthQueue.sync { tap.healthTimer != nil })
        func notifications(_ count: Int) {
            let event = CGEvent(source: nil)!
            for i in 0..<count {
                let type: CGEventType = i.isMultiple(of: 2) ? .tapDisabledByTimeout : .tapDisabledByUserInput
                _ = tap.handlePrimaryScrollTapEvent(type: type, event: event)
                _ = tap.handleSessionFallbackScrollEvent(type: type, event: event)
            }
        }
        func select() {
            tap.onTapThread {
                r.scroll(.maskAlternate)
                tap.stateLock.withLock { tap.startWatchdogLocked() }
            }
            _ = r.trace
        }
        func watching() -> Bool { tap.stateLock.withLock { tap.appSwitchWatchdog != nil } }
        select()
        let original = r.trace
        let writes = LocalTap.attempts
        tap.onTapThread { notifications(10_000) }
        check("两万次过期停用通知不触发写入或重置", LocalTap.attempts == writes && r.trace == original && watching())
        tap.onTapThread {
            LocalTap.tapEnable(tap: tap.sessionScrollTap!, enable: false)
            notifications(100)
        }
        check("备用监听真实中断仅恢复一次，保留选择", LocalTap.attempts == writes + 2 && r.trace == original && watching())
        tap.onTapThread {
            LocalTap.tapEnable(tap: tap.eventTap!, enable: false)
            notifications(100)
        }
        check("主监听真实中断仅重置一次，停止松键检查", r.trace == original + ["reset"] && LocalTap.active == 2 && !watching())
        tap.onTapThread {
            LocalTap.lock.withLock { LocalTap.accepting = false }
            LocalTap.tapEnable(tap: tap.eventTap!, enable: false)
            LocalTap.tapEnable(tap: tap.sessionScrollTap!, enable: false)
            let attempts = LocalTap.attempts
            notifications(1_000)
            check("启用被拒绝时每路仅尝试一次", LocalTap.attempts == attempts + 2)
            LocalTap.lock.withLock { LocalTap.accepting = true }
            tap.restoreScrollTaps(on: CFRunLoopGetCurrent())
        }
        select()
        let active = r.trace
        LocalTap.lock.withLock { LocalTap.modifierDown = false }
        check("漏收松键时定时器自动确认并退出", waitFor { !watching() && LocalTap.active == 2 } && r.trace == active + ["commit"])
        LocalTap.lock.withLock { LocalTap.modifierDown = true }
        select()
        tap.onTapThread { _ = r.interact(.flagsChanged) }
        check("正常松键立即结束定时器", !watching() && r.trace.last == "commit")
        select()
        tap.setPaused(true)
        tap.onTapThread { notifications(1_000) }
        check("锁屏或暂停后监听、健康检查与松键定时器退出",
              LocalTap.active == 0 && !watching() && tap.healthQueue.sync { tap.healthTimer == nil })
        tap.setPaused(false)
        tap.onTapThread {}
        check("恢复后滚轮可用，无多余监听", LocalTap.active == 2)
        tap.setPaused(true)
        tap.onTapThread {}
        LocalTap.lock.withLock { LocalTap.accepting = false }
        tap.setPaused(false)
        check("恢复遭系统拒绝时释放监听并允许重新启动", idle() && !tap.isRunning)
        LocalTap.lock.withLock { LocalTap.accepting = true }
        check("拒绝解除后启动成功", tap.start() && LocalTap.active == 2)
        let announced = DispatchSemaphore(value: 0)
        tap.onAccessibilityRevoked = { [weak tap] in
            if tap?.isRunning == false && LocalTap.active == 0 { announced.signal() }
        }
        LocalTap.lock.withLock { LocalTap.trusted = false }
        tap.ensureHealthyAndPrioritized(forceReinstall: true)
        check("撤权后停止旧监听", idle() && !tap.isRunning)
        LocalTap.lock.withLock { LocalTap.trusted = true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        check("重新授权时 UI 在卸载后收到通知", announced.wait(timeout: .now()) == .success)
        check("授权后可恢复", tap.start() && LocalTap.active == 2)
        tap.stop()
        check("最终停止回收所有线程和端口", idle())
    }
}
