
// 仅拼入临时包的 EventTapService.swift，允许直接调用同一文件的私有回调。
// 不调用 start()，不创建全局 Tap。以下两个协议只记录动作，不给系统发送按键。
import Combine

private final class RecordingSwitcher: AppSwitching, SpaceSwitching, @unchecked Sendable {
    private let lock = NSLock()
    private var steps = [String]()
    private var rejectNext = false
    private var beforeStep: (() -> Void)?
    func beforeNextStep(_ block: @escaping () -> Void) { lock.withLock { beforeStep = block } }
    func failNextStep() { lock.withLock { rejectNext = true } }
    func requestStep(_ direction: AppSwitchDirection) -> Bool {
        let block = lock.withLock { () -> (() -> Void)? in
            defer { beforeStep = nil }
            return beforeStep
        }
        block?()
        let failed = lock.withLock { () -> Bool in
            defer { rejectNext = false }
            return rejectNext
        }
        if failed { record("failed") } else { step(direction) }
        return !failed
    }
    private func record(_ action: String) { lock.withLock { steps.append(action) } }
    var actions: [String] { lock.withLock { steps } }
    func step(_ direction: AppSwitchDirection) { record(direction == .previous ? "prev" : "next") }
    func commit() { record("commit") }
    func cancel() { record("cancel") }
    func resetIfNeeded() { record("reset") }
    func switchSpace(_ direction: SpaceDirection, atPoint point: CGPoint?) {
        record("\(direction.rawValue)@\(Int(point?.x ?? -1)),\(Int(point?.y ?? -1))")
    }
}

extension EventTapService {
    private final class Replay {
        let suite = "com.topswitch.qa.events.\(UUID())"
        private let recorder = RecordingSwitcher()
        let settings: TopSwitchSettings
        let tap: EventTapService
        func failNextStep() { recorder.failNextStep() }
        func beforeNextStep(_ block: @escaping () -> Void) { recorder.beforeNextStep(block) }
        var trace: [String] {
            tap.appSwitchQueue.sync {}
            tap.switchQueue.sync {}
            return recorder.actions
        }

        init(direct: Bool = false) {
            settings = TopSwitchSettings(userDefaults: UserDefaults(suiteName: suite)!)
            if direct { settings.swapSpaceAndAppModifiers() }
            tap = EventTapService(settings: settings, spaceSwitcher: recorder, appSwitcher: recorder)
            tap.updateMenuBarRegions([
                ScreenMenuBarRegion(menuBarQuartzRect: CGRect(x: -1000, y: 0, width: 1000, height: 24)),
                ScreenMenuBarRegion(menuBarQuartzRect: CGRect(x: 0, y: 0, width: 1440, height: 24))
            ])
            tap.primaryIsHidTap = true
        }

        deinit {
            tap.stop()
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }

        // true 表示事件已透传。传入相位即可构造触控板帧。
        @discardableResult
        func scroll(_ flags: CGEventFlags = [], x: Int = 50, y: Int = 10, delta: Int64 = 30,
                    phase: CGScrollPhase? = nil, momentum: Int64 = 0, session: Bool = false,
                    timestamp: UInt64? = nil, synthetic: Bool = false,
                    edit: ((CGEvent) -> Void)? = nil) -> Bool {
            let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                wheel1: Int32(delta), wheel2: 0, wheel3: 0)!
            event.flags = flags
            event.location = CGPoint(x: x, y: y)
            if let timestamp { event.timestamp = timestamp }
            event.setIntegerValueField(.eventSourceUnixProcessID, value: synthetic ? 123 : 0)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: delta)
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: phase == nil && momentum == 0 ? 0 : 1)
            event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
            event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            edit?(event)
            let result = session
                ? tap.handleSessionFallbackScrollEvent(type: .scrollWheel, event: event)
                : tap.handlePrimaryScrollTapEvent(type: .scrollWheel, event: event)
            // 只用显式模拟的松键信号，避免物理键盘状态干扰回放。保留实际的停滚定时器。
            tap.stateLock.lock()
            tap.stopWatchdogLocked()
            tap.stateLock.unlock()
            return result != nil
        }

        @discardableResult
        func interact(_ type: CGEventType, code: Int64 = 0, flags: CGEventFlags = [], own: Bool = false) -> CGEventFlags? {
            let event = CGEvent(source: nil)!
            event.type = type
            event.flags = flags
            event.setIntegerValueField(.keyboardEventKeycode, value: code)
            if own { event.setIntegerValueField(.eventSourceUserData, value: NativeAppSwitcher.syntheticEventUserData) }
            return tap.handleAppSwitchInteractionEvent(type: type, event: event) == nil ? nil : event.flags
        }
    }

    public static func runEventScenarios(_ check: (String, Bool) -> Void) {
        let option = CGEventFlags.maskAlternate
        let masks = (0..<16).map { ModifierKeyMask(rawValue: UInt32($0)).cgEventFlags }
        func expect(_ name: String, _ r: Replay, _ expected: [String], also valid: Bool = true) {
            let actual = r.trace
            check("\(name) \(actual)", actual == expected && valid)
        }
        do {
            let r = Replay()
            let passed = masks.map { r.scroll($0, y: 150) }
            expect("E01 栏外 16 种组合", r, [], also: !passed.contains(false))
        }
        let faults = masks.filter { flags in
            let r = Replay()
            let forwarded = r.scroll(flags)
            if flags.isEmpty { return forwarded || r.trace != ["left@50,10"] }
            if flags == option { return forwarded || r.trace != ["prev"] }
            return !forwarded || !r.trace.isEmpty
        }
        check("E02 栏内 16 种组合，偏差 \(faults.count)", faults.isEmpty)
        do {
            let r = Replay()
            r.settings.consumeScrollEvent = false
            expect("E03 副屏保留原事件", r, ["left@-50,10"], also: r.scroll(x: -50))
        }
        do {
            let r = Replay()
            r.settings.isEnabled = false
            let plain = r.scroll()
            let modified = r.scroll(option)
            expect("E04 关闭总开关", r, [], also: plain && modified)
        }
        do {
            let r = Replay()
            r.scroll(delta: 1, phase: .began, timestamp: 10)
            r.scroll(delta: 11, phase: .changed, timestamp: 11)
            let forwarded = r.scroll(delta: 11, phase: .changed, session: true, timestamp: 11)
            let noEarlySwitch = r.trace.isEmpty
            r.scroll(delta: 10, phase: .changed, session: true, timestamp: 12)
            expect("E05 两路去重", r, ["left@50,10"], also: forwarded && noEarlySwitch)
        }
        do {
            let r = Replay()
            expect("E06 仅 Session 收到滚动", r, ["left@50,10"], also: !r.scroll(session: true))
        }
        do {
            let r = Replay()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.interact(.flagsChanged)
            expect("E07 松键只确认一次", r, ["prev", "commit"])
        }
        do {
            let r = Replay()
            r.scroll(option)
            let esc = r.interact(.keyDown, code: 53, flags: option)
            r.interact(.flagsChanged)
            expect("E08 Esc 后松键", r, ["prev", "cancel"], also: esc == nil)
        }
        do {
            let r = Replay()
            r.settings.appSwitchModifier = [.control, .option]
            r.scroll([.maskControl, option])
            _ = r.trace
            let flags = r.interact(.flagsChanged, flags: [.maskControl, option, .maskShift])
            let held = r.trace == ["prev"] && flags == [.maskCommand, .maskShift]
            r.interact(.flagsChanged, flags: option)
            expect("E09 组合键逐次释放", r, ["prev", "commit"], also: held)
        }
        do {
            let r = Replay()
            r.scroll(option)
            _ = r.trace
            let flags = [12, 4, 48].flatMap { code in
                [CGEventType.keyDown, .keyUp].map { r.interact($0, code: Int64(code), flags: option) }
            }
            expect("E10 原生 Q、H、Tab 转交", r, ["prev"], also: flags.allSatisfy { $0 == .maskCommand })
        }
        do {
            let r = Replay()
            r.scroll(option)
            let esc = r.interact(.keyDown, code: 53, flags: .maskCommand, own: true)
            expect("E11 自身合成事件", r, ["prev"], also: esc == .maskCommand)
        }
        let enterOK = [36, 76].map { code in
            let r = Replay(direct: true)
            r.scroll()
            let result = r.interact(.keyDown, code: Int64(code))
            r.interact(.keyDown, code: Int64(code))
            return result == nil && r.trace == ["prev", "commit"] && r.tap.appSwitchIdleCommitWorkItem == nil
        }
        check("E12 Return 与 Enter 立即确认", enterOK == [true, true])

        // 分开测试不同会话，但共用一次实际等待，避免依赖精确到毫秒的调度。
        do {
            let idle = Replay(direct: true), more = Replay(direct: true), escape = Replay(direct: true)
            let small = Replay(direct: true), pause = Replay(direct: true), teardown = Replay(direct: true)
            for r in [idle, more, escape, pause, teardown] { r.scroll() }
            small.scroll(phase: .began)
            escape.interact(.keyDown, code: 53)
            _ = pause.trace
            pause.settings.isEnabled = false
            pause.tap.setPaused(true)
            _ = teardown.trace
            teardown.tap.teardownTaps(on: CFRunLoopGetCurrent())
            for _ in 0..<5 {
                Thread.sleep(forTimeInterval: 0.10)
                small.scroll(delta: 1, phase: .changed)
            }
            let notEarly = idle.trace == ["prev"]
            more.scroll()
            for _ in 0..<5 {
                Thread.sleep(forTimeInterval: 0.10)
                small.scroll(delta: 1, phase: .changed)
            }
            let rescheduled = more.trace == ["prev", "prev"]
            expect("E13 停滚确认", idle, ["prev", "commit"], also: notEarly)
            expect("E15 取消后不自动确认", escape, ["prev", "cancel"])
            expect("E16 仍在小幅滑动时", small, ["prev"])
            expect("E18 暂停清理", pause, ["prev", "reset"], also: !pause.tap.appSwitchSessionActive)
            let clean = !teardown.tap.appSwitchSessionActive && teardown.tap.appSwitchIdleCommitWorkItem == nil
            let actions = teardown.trace
            check("E19 拆卸监听 \(actions)", clean && (actions == ["prev", "cancel"] || actions == ["prev", "reset"]))
            Thread.sleep(forTimeInterval: 0.55)
            expect("E14 最后一步重新计时", more, ["prev", "prev", "commit"], also: rescheduled)
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            _ = r.trace
            r.interact(.leftMouseDown)
            r.interact(.leftMouseUp)
            r.scroll()
            Thread.sleep(forTimeInterval: 0.08)
            let actions = r.trace
            check("E17 快速开始下一次选择 \(actions)", actions == ["prev", "commit", "prev"] && r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay()
            let trigger: ModifierKeyMask = [.control, .option]
            let validation = ShortcutConflictDetector.validateAppSwitchModifier(
                trigger, spaceSwitchModifier: [], spaceSwitchEnabled: true, bypassModifier: .option)
            r.settings.scrollBypassModifier = .option
            r.settings.appSwitchModifier = trigger
            r.scroll(trigger.cgEventFlags)
            let reached = r.trace == ["prev"]
            check("E20 跳过键与组合键重叠，实际触发=\(reached)", validation.severity == .blocking || reached)
        }
        do {
            let r = Replay(direct: true)
            let blocked = ShortcutConflictDetector.validateCancelKeyCode(36).severity == .blocking
            r.settings.appSwitchCancelKeyCode = 36
            r.scroll()
            r.interact(.keyDown, code: 36)
            let actions = r.trace
            check("E21 Return 同时作为取消键 \(actions)", blocked || actions == ["prev", "commit"])
        }
        do {
            let r = Replay(direct: true)
            r.tap.appSwitchQueue.suspend()
            r.scroll()
            r.settings.isEnabled = false
            r.tap.setPaused(true)
            r.tap.appSwitchQueue.resume()
            expect("E22 首步排队期间暂停", r, ["reset"])
        }
        do {
            let r = Replay()
            r.settings.appSwitchCancelKeyCode = 51
            r.scroll(option)
            r.interact(.keyDown, code: 51, flags: option)
            r.interact(.flagsChanged)
            expect("E23 自定义取消键", r, ["prev", "cancel"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            _ = r.trace
            let down = r.interact(.leftMouseDown)
            let up = r.interact(.leftMouseUp)
            Thread.sleep(forTimeInterval: 0.08)
            expect("E24 普通单击", r, ["prev", "commit"], also: down == .maskCommand && up == .maskCommand)
        }
        do {
            let r = Replay()
            r.settings.isEnabled = false
            let settings = TopSwitchSettings(userDefaults: UserDefaults(suiteName: r.suite)!)
            var published: Bool?, snapshot: Bool?
            let token = settings.$isEnabled.dropFirst().sink { enabled in
                published = enabled
                snapshot = settings.configSnapshot().isEnabled
            }
            settings.isEnabled = true
            token.cancel()
            check("E25 恢复时同步读快照=\(snapshot.map(String.init) ?? "未发布")，写入后=\(settings.configSnapshot().isEnabled)",
                  published == true && snapshot == true && settings.configSnapshot().isEnabled)
        }
        do {
            let r = Replay()
            let began = r.scroll(option, y: 120, delta: 2, phase: .began)
            let changed = r.scroll(option, phase: .changed)
            expect("E26 窗口内按 Option 起滑再进菜单栏", r, [], also: began && changed)
        }
        do {
            let r = Replay()
            r.scroll(option, phase: .began)
            r.interact(.flagsChanged)
            _ = r.trace
            r.scroll(phase: .changed)
            expect("E27 松开后同一手势余滑", r, ["prev", "commit"])
        }
        do {
            let r = Replay()
            r.scroll(option, phase: .began)
            r.interact(.keyDown, code: 53, flags: option)
            r.scroll(option, phase: .changed)
            expect("E28 Esc 后同一手势余滑", r, ["prev", "cancel"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            _ = r.trace
            r.tap.watchdogQueue.suspend()
            r.interact(.leftMouseUp)
            r.tap.setPaused(true)
            r.tap.watchdogQueue.resume()
            Thread.sleep(forTimeInterval: 0.08)
            expect("E29 点击延迟确认期间暂停", r, ["prev", "reset"], also: r.tap.pendingClickCommit == nil)
        }
        do {
            let r = Replay()
            r.tap.switchQueue.suspend()
            r.scroll()
            r.tap.setPaused(true)
            r.tap.switchQueue.resume()
            expect("E30 桌面切换排队期间暂停", r, ["reset"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            let oldTimer = r.tap.stateLock.withLock { r.tap.timerRevision }
            r.interact(.keyDown, code: 53)
            r.scroll()
            r.tap.commitIfCurrent(oldTimer)
            expect("E31 过期的停滚回调不能提交新会话", r, ["prev", "cancel", "prev"],
                   also: r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay(direct: true)
            r.scroll(phase: .began)
            let initial = r.tap.stateLock.withLock { r.tap.idleCommitDeadline }
            r.scroll(delta: 0, phase: .changed)
            r.scroll(phase: .ended)
            let unchanged = r.tap.stateLock.withLock { r.tap.idleCommitDeadline == initial }
            expect("E32 静止与结束帧不延后确认", r, ["prev"], also: unchanged)
        }
        do {
            let r = Replay()
            r.tap.appSwitchQueue.suspend()
            r.scroll(option)
            r.settings.optionScrollSwitchesApps = false
            r.tap.cancelAppSwitching()
            r.tap.appSwitchQueue.resume()
            expect("E33 分项关闭作废排队中的应用步进", r, ["reset"], also: !r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay()
            r.scroll(delta: 5, phase: .began)
            r.settings.optionScrollSwitchesApps = false
            r.tap.cancelAppSwitching()
            _ = r.trace
            r.scroll(delta: 19, phase: .changed)
            expect("E34 关闭应用切换保留已积累的桌面手势", r, ["reset", "left@50,10"])
        }
        do {
            let r = Replay()
            r.tap.switchQueue.suspend()
            r.scroll()
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.settings.enableSpaceSwitching = true
            r.tap.switchQueue.resume()
            expect("E35 分项关闭作废排队中的桌面切换", r, [])
        }
        do {
            // 与系统的 NSEvent 桥接结果比对，使前端与识别器的两套相位定义不会混用。
            func matchesSystem(_ field: CGEventField, _ raw: Int64) -> Bool {
                let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                    wheel1: 1, wheel2: 0, wheel3: 0)!
                event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
                event.setIntegerValueField(field, value: raw)
                guard let ns = NSEvent(cgEvent: event) else { return false }
                return field == .scrollWheelEventScrollPhase
                    ? ns.phase == ScrollFrame.scrollPhase(raw) : ns.momentumPhase == ScrollFrame.momentumPhase(raw)
            }
            check("E36 原始滚动、惯性字段与 AppKit 桥接结果一致",
                  [0, 1, 2, 4, 8, 128].allSatisfy { matchesSystem(.scrollWheelEventScrollPhase, $0) }
                  && [0, 1, 2, 3].allSatisfy { matchesSystem(.scrollWheelEventMomentumPhase, $0) })
        }
        do {
            let r = Replay()
            r.scroll(option, delta: 1, phase: .began)
            r.scroll(option, delta: 21, phase: .changed)
            r.scroll(option, delta: 0, phase: .ended)
            r.interact(.flagsChanged)
            for phase: Int64 in [1, 2, 3] { r.scroll(momentum: phase) }
            expect("E37 抬手后的惯性不切桌面，结束时释放追踪", r, ["prev", "commit"],
                   also: !r.tap.recognizer.hasActiveMenuBarTracking)
        }
        do {
            let r = Replay()
            r.tap.stop()
            let pass = r.scroll(option)
            expect("E38 停止后迟到的回调不能再开启会话", r, ["reset"], also: pass && !r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay()
            r.scroll(option, phase: .began)
            _ = r.trace
            r.tap.teardownTaps(on: CFRunLoopGetCurrent())
            _ = r.trace
            r.scroll(phase: .changed)
            r.scroll(phase: .ended)
            r.scroll(phase: .began)
            expect("E39 重装后放行旧手势，下一次起手可切桌面", r, ["prev", "reset", "left@50,10"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll(phase: .began)
            let (first, deadline) = r.tap.stateLock.withLock { (r.tap.appSwitchIdleCommitWorkItem, r.tap.idleCommitDeadline) }
            for _ in 0..<10 { r.scroll(delta: 1, phase: .changed) }
            let extended = r.tap.stateLock.withLock {
                first != nil && first === r.tap.appSwitchIdleCommitWorkItem && r.tap.idleCommitDeadline > deadline
            }
            r.interact(.keyDown, code: 53)
            expect("E40 高频滑动只延长同一计时，取消后清除", r, ["prev", "cancel"],
                   also: extended && r.tap.appSwitchIdleCommitWorkItem == nil)
        }
        do {
            let r = Replay(direct: true)
            r.failNextStep()
            r.scroll(phase: .began)
            _ = r.trace
            let keyboard = r.interact(.keyDown, code: 0)
            r.scroll(phase: .changed)
            expect("E41 首次步进失败后放行普通键且余滑不重试", r, ["failed"],
                   also: keyboard == [] && !r.tap.appSwitchSessionActive && r.tap.appSwitchIdleCommitWorkItem == nil)
        }
        do {
            let r = Replay(direct: true)
            r.failNextStep()
            r.tap.appSwitchQueue.suspend()
            r.scroll(phase: .began)
            r.scroll(phase: .changed)
            r.interact(.keyDown, code: 36)
            r.scroll(phase: .began)
            r.tap.appSwitchQueue.resume()
            _ = r.trace
            r.interact(.keyDown, code: 36)
            expect("E42 旧选择失败只作废本轮，下一轮仍可确认", r, ["failed", "prev", "commit"])
        }
        do {
            let r = Replay()
            r.scroll(option, phase: .began)
            _ = r.trace
            r.tap.setPaused(true)
            r.tap.setPaused(true)
            let pass = r.scroll(option, phase: .changed)
            expect("E43 重复暂停幂等，例外期间滚动透传", r, ["prev", "reset"], also: pass)
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            _ = r.trace
            r.interact(.tapDisabledByTimeout)
            let input = r.interact(.keyDown, code: 13)
            expect("E44 交互监听超时，撤销选择并放行后续输入", r, ["prev", "reset"],
                   also: input == [] && !r.tap.appSwitchSessionActive && r.tap.appSwitchIdleCommitWorkItem == nil)
        }
        do {
            let r = Replay()
            r.scroll(option)
            _ = r.trace
            _ = r.tap.handlePrimaryScrollTapEvent(type: .tapDisabledByUserInput, event: CGEvent(source: nil)!)
            r.interact(.flagsChanged)
            expect("E45 已卸载监听的旧通知不打断下一次选择", r, ["prev", "commit"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll()
            _ = r.trace
            let down = r.interact(.keyDown, code: 13)
            let up = r.interact(.keyUp, code: 13)
            expect("E46 选应用时输入 W 不合成关闭窗口命令", r, ["prev", "cancel"],
                   also: down == [] && up == [] && !r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay()
            r.scroll(option)
            _ = r.trace
            let down = r.interact(.keyDown, code: 1, flags: [option, .maskShift])
            expect("E47 普通键保留用户原有的 Option 和 Shift", r, ["prev", "cancel"],
                   also: down == [option, .maskShift])
        }
        do {
            let r = Replay()
            let event = CGEvent(source: nil)!
            for i in 0..<10_000 {
                _ = r.tap.handleAppSwitchInteractionEvent(
                    type: i.isMultiple(of: 2) ? .tapDisabledByUserInput : .tapDisabledByTimeout,
                    event: event)
            }
            check("E48 空闲停用通知不重置输入或派发任务", r.trace.isEmpty && r.tap.actionRevision == 0)
        }
        do {
            let r = Replay()
            r.scroll(option)
            _ = r.trace
            r.interact(.tapDisabledByUserInput)
            r.interact(.tapDisabledByTimeout)
            r.interact(.flagsChanged)
            r.scroll(option)
            r.interact(.flagsChanged)
            expect("E49 中断只收尾一次，下一次滚动可重新切换", r, ["prev", "reset", "prev", "commit"])
        }
        do {
            let r = Replay()
            r.tap.appSwitchQueue.suspend()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.interact(.tapDisabledByUserInput)
            r.tap.appSwitchQueue.resume()
            expect("E50 关闭监听的通知不会撤销松键确认", r, ["prev", "commit"])
        }
        do {
            let r = Replay()
            r.scroll(option)
            _ = r.trace
            r.interact(.leftMouseUp)
            r.interact(.tapDisabledByUserInput)
            r.tap.stateLock.withLock { r.tap.flushClickLocked() }
            expect("E51 点击后的延迟确认不被停用回调撤销", r, ["prev", "commit"])
        }
        do {
            let r = Replay()
            for ts in 1...65 { r.scroll(y: 150, timestamp: UInt64(ts)) }
            let recent = r.scroll(session: true, timestamp: 65)
            let older = r.scroll(session: true, timestamp: 2)
            let expired = r.scroll(session: true, timestamp: 1)
            expect("E52 栏外帧去重保留最近 64 帧，乱序有效，过期不误吞", r, ["left@50,10"],
                   also: recent && older && !expired)
        }
        do {
            let r = Replay()
            // 让起手时间早于空闲阈值，后续窗口内的 changed 会进入快速透传路径。
            let start = ScrollSample(timestamp: 0, scrollingDeltaY: 5, isContinuous: true,
                                     phaseRaw: 1, isInMenuBar: false)
            _ = r.tap.recognizer.process(start, config: r.settings.configSnapshot())
            let outside = r.scroll(y: 120, phase: .changed)
            let entering = r.scroll(phase: .changed)
            expect("E53 长时间窗口滚动进入菜单栏，快速透传也保留手势归属", r, [], also: outside && entering)
        }
        do {
            let r = Replay()
            r.scroll(delta: 18, phase: .began)
            let stray = r.scroll(delta: -40, phase: .changed, session: true, synthetic: true)
            let notYet = r.trace.isEmpty
            r.scroll(delta: 4, phase: .changed)
            expect("E54 平滑软件迟到的反向位移不能加入触控板手势", r, ["left@50,10"], also: stray && notYet)
        }
        do {
            let r = Replay()
            r.scroll(option, delta: 12, phase: .began, session: true, synthetic: true)
            let stray = r.scroll(option, delta: 0, phase: .ended)
            r.scroll(option, delta: 8, phase: .changed, session: true, synthetic: true)
            expect("E55 触控板抬手不打断平滑滚轮正在累积的 20 pt", r, ["prev"], also: stray)
        }
        do {
            let r = Replay()
            r.scroll(delta: 20, phase: .began)
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.settings.enableSpaceSwitching = true
            let tail = r.scroll(delta: 2, phase: .changed)
            let notYet = r.trace.isEmpty
            r.scroll(delta: -22, phase: .began)
            expect("E56 关闭再开启桌面切换，旧手势余帧透传，新起手可立即切换", r, ["right@50,10"],
                   also: tail && notYet)
        }
        do {
            let r = Replay()
            r.scroll(option, delta: 20, phase: .began)
            r.settings.enableSpaceSwitching = false
            r.tap.cancelSpaceSwitching()
            r.scroll(option, delta: 2, phase: .changed)
            expect("E57 关闭桌面切换保留进行中的应用手势", r, ["prev"])
        }
        do {
            let r = Replay(direct: true)
            r.scroll(delta: 22, phase: .began)
            let deadline = r.tap.stateLock.withLock { r.tap.idleCommitDeadline }
            let stray = r.scroll(delta: -30, phase: .changed, session: true, synthetic: true)
            let unchanged = r.tap.stateLock.withLock { r.tap.idleCommitDeadline == deadline }
            r.scroll(delta: 1, phase: .changed)
            let extended = r.tap.stateLock.withLock { r.tap.idleCommitDeadline > deadline }
            expect("E58 免按键选取只让同源 1 pt 主动移动续期，拦下异源余帧不延后确认", r, ["prev"],
                   also: !stray && unchanged && extended)
        }
        do {
            let r = Replay()
            let first = r.scroll(y: 300, delta: 5, phase: .began, session: true, synthetic: true)
            let second = r.scroll(y: 300, delta: 1, phase: .began)
            let outside = r.scroll(y: 300, delta: 5, phase: .changed, session: true, synthetic: true)
            r.scroll(y: 300, delta: 0, phase: .ended)
            let entering = r.scroll(delta: 30, phase: .changed, session: true, synthetic: true)
            let fresh = r.scroll(delta: -30, phase: .began, session: true, synthetic: true)
            expect("E59 两路窗口滚动交错时，快速路径保留各自归属，进入菜单栏后新起手才接管", r,
                   ["right@50,10"], also: first && second && outside && entering && !fresh)
        }
        do {
            let r = Replay(direct: true)
            r.failNextStep()
            r.tap.appSwitchQueue.suspend()
            r.scroll()
            let q = r.interact(.keyDown, code: 12)
            r.tap.appSwitchQueue.resume()
            expect("E60 首步排队时 Q 原样传递，不合成退出命令，撤销尚未开始的选择", r, [],
                   also: q == [] && !r.tap.appSwitchSessionActive)
        }
        do {
            let valid = [4, 12, 48, 49, 123, 124, 125, 126].allSatisfy { key in
                let r = Replay()
                r.tap.appSwitchQueue.suspend()
                r.scroll(option)
                let held = r.interact(.flagsChanged, flags: [option, .maskShift])
                let down = r.interact(.keyDown, code: Int64(key), flags: option)
                let up = r.interact(.keyUp, code: Int64(key), flags: option)
                r.tap.appSwitchQueue.resume()
                return held == [option, .maskShift] && down == option && up == option && r.trace.isEmpty
            }
            check("E61 首步排队时保留按键和修饰键原有状态", valid)
        }
        do {
            let r = Replay(direct: true)
            r.tap.appSwitchQueue.suspend()
            r.scroll()
            let down = r.interact(.leftMouseDown)
            let up = r.interact(.leftMouseUp)
            r.tap.appSwitchQueue.resume()
            expect("E62 首步前点击不添加 Command，不留下延迟确认", r, [],
                   also: down == [] && up == [] && r.tap.pendingClickCommit == nil && !r.tap.appSwitchSessionActive)
        }
        do {
            let r = Replay(direct: true)
            let entered = DispatchSemaphore(value: 0), allow = DispatchSemaphore(value: 0)
            r.beforeNextStep { entered.signal(); _ = allow.wait(timeout: .now() + 2) }
            r.scroll(phase: .began)
            let started = entered.wait(timeout: .now() + 1) == .success
            let q = r.interact(.keyDown, code: 12)
            r.scroll(phase: .began)
            allow.signal()
            _ = r.trace
            let transferred = r.interact(.keyDown, code: 4)
            r.interact(.keyDown, code: 36)
            expect("E63 首步发送中输入 Q 时原样放行，旧选择只撤销一次，不影响新选择", r,
                   ["prev", "cancel", "prev", "commit"], also: started && q == [] && transferred == .maskCommand)
        }
        do {
            let r = Replay(direct: true)
            r.tap.appSwitchQueue.suspend()
            r.scroll()
            let first = r.interact(.keyDown, code: 36)
            r.scroll()
            let second = r.interact(.keyDown, code: 4)
            r.tap.appSwitchQueue.resume()
            expect("E64 取消另一轮未发出的选择不影响上一轮已排队的确认", r, ["prev", "commit"],
                   also: first == nil && second == [])
        }
        do {
            let r = Replay()
            r.scroll(delta: 1, phase: .began, timestamp: 0)
            r.scroll(delta: 11, phase: .changed, timestamp: 0)
            let copy = r.scroll(delta: 11, phase: .changed, session: true, timestamp: 0)
            let waiting = r.trace.isEmpty
            r.scroll(delta: 11, phase: .changed, session: true, timestamp: 0)
            expect("E65 零时间戳只抵消一次相同的跨层副本", r, ["left@50,10"], also: copy && waiting)
        }
        do {
            let r = Replay()
            r.scroll(delta: 2, phase: .began, timestamp: 99)
            r.scroll(delta: 20, phase: .changed, session: true, timestamp: 99)
            expect("E66 时间戳相同的不同手势帧仍可累积", r, ["left@50,10"])
        }
        do {
            let r = Replay()
            r.scroll(delta: -40) { $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: 0.25) }
            expect("E67 离散滚轮按原始亚格增量判向", r, ["left@50,10"])
        }
        do {
            let r = Replay()
            r.scroll(option, delta: 30, session: true) {
                $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis2, value: -1)
            }
            expect("E68 会话层横轮按原始轴选应用", r, ["next"])
        }
        do {
            let r = Replay()
            let omitPrecision = { (e: CGEvent) in e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0) }
            r.scroll(y: 300, delta: 1, phase: .began, edit: omitPrecision)
            let moved = r.scroll(phase: .changed, edit: omitPrecision)
            let tail = r.scroll(momentum: 1, edit: omitPrecision)
            expect("E69 驱动漏报连续标志时仍保留窗口起点与惯性", r, [], also: moved && tail)
        }
        do {
            let r = Replay()
            r.scroll(delta: 20, phase: .began) {
                $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: -1)
            }
            let waiting = r.trace.isEmpty
            r.scroll(delta: 2, phase: .changed)
            expect("E70 触控板仍按点数判断触发距离", r, ["left@50,10"], also: waiting)
        }
        do {
            let r = Replay()
            r.scroll(option)
            r.interact(.flagsChanged)
            r.scroll(delta: -30, phase: .began, session: true, synthetic: true)
            r.scroll(delta: -90, momentum: 1, session: true, synthetic: true)
            expect("E71 一格选应用后带相位的平滑回声不能切桌面", r, ["prev", "commit"])
        }
        do {
            let r = Replay()
            r.scroll(delta: 15, phase: .began, session: true, synthetic: true)
            r.scroll(delta: 5, phase: .changed, session: true, synthetic: true) {
                $0.setIntegerValueField(.eventSourceUnixProcessID, value: 321)
            }
            let waiting = r.trace.isEmpty
            r.scroll(delta: 5, phase: .changed, session: true, synthetic: true)
            expect("E72 两个平滑工具的位移不互相累加", r, ["left@50,10"], also: waiting)
        }
        do {
            let r = Replay()
            r.scroll(delta: 2, phase: .began, timestamp: 77)
            r.scroll(delta: 10, phase: .changed, timestamp: 78)
            let rewritten = r.scroll(delta: -50, phase: .changed, session: true, timestamp: 78)
            let waiting = r.trace.isEmpty
            r.scroll(delta: 10, phase: .changed, timestamp: 79)
            expect("E73 保留时戳和相位但改写方向的下游副本不能反向切换", r,
                   ["left@50,10"], also: rewritten && waiting)
        }
        do {
            let r = Replay()
            r.scroll(delta: 11, phase: .began)
            r.scroll(delta: 11, phase: .changed) {
                $0.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
                $0.setDoubleValueField(.scrollWheelEventAcceleratedDeltaAxis1, value: 11.25)
            }
            expect("E74 精确滚动缺点值时按浮点位移继续累计", r, ["left@50,10"])
        }
        do {
            let r = Replay()
            r.scroll(delta: -30) {
                $0.setDoubleValueField(.scrollWheelEventRawDeltaAxis1, value: .nan)
            }
            expect("E75 异常原始值仍可退回点数", r, ["right@50,10"])
        }
        do {
            let r = Replay()
            r.scroll()
            _ = r.trace
            r.scroll(option, delta: 12, phase: .began)
            r.scroll(delta: 50, phase: .began, session: true, synthetic: true)
            r.scroll(option, delta: 10, phase: .changed)
            expect("E76 滚轮延迟回声不能打断紧接着的真实触控板选取", r, ["left@50,10", "prev"])
        }
    }
}
