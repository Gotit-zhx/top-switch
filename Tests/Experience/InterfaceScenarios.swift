import AppKit
import SwiftUI
import TopSwitchCore

private struct IconComparison: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                HStack(spacing: 26) {
                    AppBrandIconView(size: 72)
                    Divider().frame(height: 28)
                    ForEach(StatusItemIcon.allCases, id: \.self) { item in
                        Image(nsImage: item.image).renderingMode(.template)
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 30)
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, scheme)
            }
        }
    }
}

/// 仅生成本进程的离屏渲染供人工核对，不抓取用户桌面，不打开或激活窗口。
@MainActor
func renderInterfaceScenarios(at directory: URL) throws {
    let suite = "com.topswitch.qa.views.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    let previousLanguage = L10n.preferredLanguageOverride
    defer {
        defaults.removePersistentDomain(forName: suite)
        L10n.preferredLanguageOverride = previousLanguage
    }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let settings = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: true)
    let login = LaunchAtLoginManager()
    // Fixed local time keeps pause labels comparable across builds, even across a minute boundary.
    let now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date())!
    let session = SwitchingSession(defaults: defaults, clock: { now })
    let state = AppState(settings: settings, launchAtLogin: login, session: session)
    state.shortcutRecorder.attach(settings: settings, onSuspendGlobalHotKey: nil)

    func save(_ host: NSView, _ name: String) throws {
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        host.layoutSubtreeIfNeeded()
        guard !host.bounds.isEmpty, let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: directory.appendingPathComponent(name + ".png"))
    }
    func formScroller(_ view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for child in view.subviews {
            if let scroll = formScroller(child) { return scroll }
        }
        return nil
    }
    func captureStandalone<Content: View>(_ view: Content, _ name: String, dark: Bool = false) throws {
        let hosting = NSHostingController(rootView: view.transaction { $0.disablesAnimations = true })
        let frame = CGRect(origin: .zero, size: hosting.view.fittingSize)
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentViewController = hosting
        defer { window.contentViewController = nil; window.close() }
        try save(hosting.view, name)
    }

    func captureSettings(_ view: SettingsWindowView, _ name: String, size: CGSize? = nil, dark: Bool = false) throws {
        let window = SettingsWindow(view: view)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        defer { window.close() }
        if let size {
            window.setContentSize(size)
            window.handleLiveResizeEnded()
        } else {
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            window.fitContentNow()
        }
        guard let host = window.contentView else { throw CocoaError(.fileWriteUnknown) }
        let frameView = host.superview ?? host
        try save(frameView, name)
        if let size {
            let actual = window.contentRect(forFrameRect: window.frame).size
            if abs(actual.width - size.width) > 1 || abs(actual.height - size.height) > 1 {
                throw NSError(domain: "TopSwitch.Layout", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "\(name) 期望 \(size)，得到 \(actual)"])
            }
        } else if let scroll = formScroller(host), let document = scroll.documentView {
            let overflow = document.frame.height - scroll.contentView.bounds.height
            let contentH = window.contentRect(forFrameRect: window.frame).height
            if contentH < SettingsWindow.maximumAutoHeight - 1 && overflow > 1 {
                throw NSError(domain: "TopSwitch.Layout", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "\(name) 表单溢出 \(overflow) pt (doc=\(document.frame.height), clip=\(scroll.contentView.bounds.height))"])
            }
        }
        if name.hasPrefix("V01-"), name.hasSuffix("-spaces") {
            state.shortcutRecorder.swapSpaceAndAppModifiers()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            window.fitContentNow()
            try save(frameView, name + "-direct")
            state.shortcutRecorder.startRecording(for: .appSwitchModifier)
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            window.fitContentNow()
            try save(frameView, name + "-recording")
            state.shortcutRecorder.stopRecording()
            state.shortcutRecorder.swapSpaceAndAppModifiers()
        }
        if name.hasSuffix("-sensitivity") {
            func findPad(in view: NSView) -> GesturePreviewPad? {
                if let pad = view as? GesturePreviewPad { return pad }
                for child in view.subviews {
                    if let pad = findPad(in: child) { return pad }
                }
                return nil
            }
            func failure(_ reason: String) -> NSError {
                NSError(domain: "TopSwitch.Preview", code: 1, userInfo: [NSLocalizedDescriptionKey: name + " " + reason])
            }
            guard let pad = findPad(in: host), let height = NSScreen.screens.first?.frame.height else {
                throw failure("找不到试用区域或显示器")
            }
            let center = NSPoint(x: pad.bounds.midX, y: pad.bounds.midY)
            guard host.hitTest(pad.convert(center, to: host.superview)) === pad else {
                throw failure("设置表单遮挡了试用区域")
            }
            let point = pad.convert(center, to: nil)
            // 事件没有实际窗口，NSEvent 使用屏幕坐标。只交给命中的局部视图，不投递给系统。
            for (phase, suffix) in [(CGScrollPhase.began, "progress"), (.changed, "step")] {
                guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                                       wheel1: 14, wheel2: 0, wheel3: 0) else { throw failure("无法生成滚动事件") }
                cg.location = NSPoint(x: point.x, y: height - point.y)
                cg.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
                cg.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
                cg.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
                guard let event = NSEvent(cgEvent: cg), pad.bounds.contains(pad.convert(event.locationInWindow, from: nil)) else {
                    throw failure("回放位置不在试用区域内")
                }
                pad.scrollWheel(with: event)
                RunLoop.main.run(until: Date().addingTimeInterval(0.16))
                try save(frameView, name + "-" + suffix)
            }
            print("REVIEW 试用区域命中成功，核对 14 / 22 pt 及向左切换一次", name)
        }
    }
    func page(_ tab: SettingsTab, _ name: String, dark: Bool = false, size: CGSize? = nil) throws {
        state.navigation.selectedTab = tab
        try captureSettings(SettingsWindowView(appState: state, settings: settings, launchAtLogin: login,
                                               navigation: state.navigation, recorder: state.shortcutRecorder),
                            name, size: size, dark: dark)
    }
    state.isAccessibilityTrusted = true
    state.isEventTapRunning = true
    let local = DisplayCheck.inputs(preferred: nil).map {
        DisplayCheck(id: $0.id, name: $0.name, spaces: SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: $0.point))
    }
    state.displays = local
    let visualTabs: [SettingsTab] = SettingsTab.toolbarTabs + [.checks]
    for language in ["en", "zh-Hans"] {
        settings.appLanguage = language
        for tab in visualTabs {
            try page(tab, "V01-\(language)-\(tab.rawValue)", dark: language == "en")
        }
    }
    state.navigation.tune(settings, threshold: 31, cooldown: 0.48)
    try page(.sensitivity, "V10-adjusted")
    settings.appLanguage = "en"
    try page(.sensitivity, "V10-adjusted-en", dark: true)
    settings.appLanguage = "zh-Hans"
    state.navigation.restore(.defaults, to: settings)
    state.displays = []
    state.isEventTapRunning = false
    try page(.general, "V02-stopped")
    settings.isEnabled = false
    try page(.general, "V02-paused")
    settings.isEnabled = true
    state.isEventTapRunning = true
    let enhanced = InterfaceDisplay(highContrast: true, reduceTransparency: true, reduceMotion: true)
    try captureStandalone(IconComparison(), "V11-icons")
    let templates = HStack(spacing: 0) {
        ForEach(StatusItemIcon.allCases, id: \.self) { item in
            Image(nsImage: item.image).renderingMode(.template).frame(width: 40, height: 32)
        }
    }.background(Color(nsColor: .windowBackgroundColor))
    for dark in [false, true] {
        let appearance = dark ? "dark" : "light"
        try captureStandalone(templates, "V11-templates-\(appearance)", dark: dark)
        try page(.general, "V11-general-\(appearance)", dark: dark)
    }
    state.navigation.selectedTab = .spaces
    let settingsView = SettingsWindowView(appState: state, settings: settings, launchAtLogin: login,
                                          navigation: state.navigation, recorder: state.shortcutRecorder)
    try captureSettings(settingsView, "V11-settings-light")
    try captureSettings(settingsView, "V11-settings-dark", dark: true)
    settings.appLanguage = "en"
    try captureSettings(settingsView, "V11-settings-en-light")
    try captureSettings(settingsView, "V11-settings-en-dark", dark: true)
    settings.appLanguage = "zh-Hans"
    try captureSettings(settingsView, "V11-accent", dark: true)
    state.navigation.selectedTab = .sensitivity
    for dark in [false, true] {
        try captureStandalone(settingsView.environment(\.interfaceDisplay, enhanced).frame(width: SettingsWindow.defaultWidth, height: 420),
                              "V11-practice-" + (dark ? "dark" : "light"), dark: dark)
    }
    let onboarding = PermissionOnboardingViewModel()
    onboarding.settings = settings
    let guide = PermissionSheetView(viewModel: onboarding).background(Color(nsColor: .windowBackgroundColor))
    try captureStandalone(guide, "V03-permission")
    try captureStandalone(guide, "V03-permission-dark", dark: true)
    settings.appLanguage = "en"
    try captureStandalone(guide, "V03-permission-en")
    settings.appLanguage = "zh-Hans"
    try captureStandalone(PermissionSheetView(viewModel: onboarding).environment(\.interfaceDisplay, enhanced),
                          "V11-onboarding-dark", dark: true)
    onboarding.guide = .positioned(.below)
    try captureStandalone(PermissionGuide(model: onboarding).frame(width: 400, height: 138), "V03-card")
    onboarding.settingsBehind = true
    onboarding.guide = .positioned(.right)
    try captureStandalone(PermissionGuide(model: onboarding, compact: true).frame(width: 252, height: 182), "V03-compact", dark: true)
    onboarding.guide = .manual
    try captureStandalone(guide, "V03-manual")
    onboarding.guide = nil
    onboarding.result = .init(action: .finish, detail: L10n.string("onboarding.spaces"))
    try captureStandalone(guide, "V03-success")
    settings.enableSettingsHotKey = false
    settings.hideStatusBarIcon = true
    try page(.general, "V04-hotkey-disabled")
    settings.appLanguage = L10n.systemLanguageOption
    try page(.general, "V04-system-language")
    settings.appLanguage = "zh-Hans"
    settings.hideStatusBarIcon = false
    settings.enableSettingsHotKey = true
    state.hotKeyRegistrationError = L10n.format("conflict.global_occupied", KeyCombo.defaultSettingsHotKey.displayString)
    try page(.general, "V05-hotkey-occupied")
    settings.enableSpaceSwitching = false
    settings.optionScrollSwitchesApps = false
    try page(.spaces, "V06-off")
    state.hotKeyRegistrationError = nil
    state.isEventTapRunning = false
    try page(.general, "V08-disabled-general")
    state.isEventTapRunning = true
    settings.optionScrollSwitchesApps = true
    settings.spaceSwitchModifier = settings.appSwitchModifier
    try page(.spaces, "V08-reenable-spaces")
    settings.spaceSwitchModifier = []
    settings.enableSpaceSwitching = true
    settings.spaceSwitchModifier = settings.appSwitchModifier
    try page(.general, "V08-legacy-conflict")
    settings.spaceSwitchModifier = []
    settings.appLanguage = "en"
    state.isAccessibilityTrusted = false
    state.isEventTapRunning = false
    try captureStandalone(PermissionSheetView(viewModel: PermissionOnboardingViewModel())
        .background(Color(nsColor: .windowBackgroundColor)), "V08-onboarding-en", dark: true)
    state.isAccessibilityTrusted = true
    try page(.general, "V08-stopped-en")
    state.isEventTapRunning = true
    session.exclusions.updateFrontmost(bundleID: "com.apple.finder", name: "Finder")
    session.exclusions.addCurrent()
    session.exclusions.updateFrontmost(bundleID: "com.apple.Terminal", name: "Terminal")
    try page(.exclusions, "V09-exceptions-en", dark: true)
    settings.appLanguage = "zh-Hans"
    try page(.exclusions, "V09-exceptions")
    session.exclusions.addCurrent()
    state.isEventTapRunning = false
    try page(.general, "V09-excluded")
    session.pause(minutes: 15)
    try page(.general, "V10-both")
    settings.appLanguage = "en"
    try page(.general, "V10-both-en")
    session.exclusions.updateFrontmost(bundleID: "org.test.remote", name: "Remote Desktop Client for Production Studio — Shared Session 07")
    session.exclusions.addCurrent()
    session.resume()
    try page(.exclusions, "V10-long-en")
    session.pause(minutes: 15)
    try page(.spaces, "V10-small-switching", dark: true, size: CGSize(width: SettingsWindow.minimumWidth, height: 180))
    try page(.exclusions, "V10-wide", size: CGSize(width: 900, height: 720))
    settings.appLanguage = "zh-Hans"
    session.exclusions.updateFrontmost(bundleID: "com.apple.Safari", name: "Safari")
    try page(.general, "V09-temporary")
    session.resume()
    state.isEventTapRunning = true
    settings.appLanguage = "en"
    let disabled = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: [.maskControl], isEnabled: false)
    let enabled = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: [.maskControl], isEnabled: true)
    let spaces = SpaceDiagnostics(currentSpaceID: 5, spaceIDs: [2,5,8], left: disabled, right: enabled)
    state.displays = [DisplayCheck(id: 1, name: "Studio Display", spaces: spaces)]
    try page(.checks, "V09-disabled-en", dark: true)
    settings.appLanguage = "zh-Hans"
    try page(.checks, "V09-disabled")
    try page(.spaces, "V09-disabled-switching")
    print("REVIEW V01–V11 逐图检查 \(directory.path)")
}

@MainActor
func runStatusScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.status.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = TopSwitchSettings(userDefaults: defaults)
    let state = AppState(settings: settings, launchAtLogin: LaunchAtLoginManager(), session: SwitchingSession(defaults: defaults))
    state.isEventTapRunning = true
    check("S01 缺权限时忽略旧的运行标记", SwitchingStatus(state) == .needsPermission)
    state.isAccessibilityTrusted = true
    check("S02 两个功能可用", SwitchingStatus(state) == .active)
    settings.enableSpaceSwitching = false
    check("S03 仅应用切换开启", SwitchingStatus(state) == .appsOnly)
    settings.optionScrollSwitchesApps = false
    check("S04 双功能关闭时不显示运行中", SwitchingStatus(state) == .noActions && settings.isEnabled)
    settings.enableSpaceSwitching = true
    check("S05 仅桌面切换开启", SwitchingStatus(state) == .spacesOnly)
    state.isEventTapRunning = false
    check("S06 监听失败需要恢复", SwitchingStatus(state) == .stopped)
    settings.isEnabled = false
    check("S07 主动暂停和监听失败分开显示", SwitchingStatus(state) == .paused)
    var retries = 0
    state.onRetryService = { retries += 1 }
    settings.isEnabled = true
    state.retryService()
    check("S08 重试回调一次且未假定恢复成功", retries == 1 && SwitchingStatus(state) == .stopped)

    state.isEventTapRunning = true
    settings.optionScrollSwitchesApps = true
    settings.spaceSwitchModifier = .option
    let conflict = SwitchingStatus.blockedTriggers(in: settings)
    check("S09 旧版同键时标明桌面受阻，保留用户键位", SwitchingStatus(state) == .conflict &&
          conflict.spaces && !conflict.apps && settings.spaceSwitchModifier == .option)
    settings.spaceSwitchModifier = []
    settings.scrollBypassModifier = .option
    let bypass = SwitchingStatus.blockedTriggers(in: settings)
    check("S10 旧版跳过键冲突时仅应用不可用", SwitchingStatus(state) == .conflict && !bypass.spaces && bypass.apps)
    state.isEventTapRunning = false
    check("S11 监听失效时优先提供重试", SwitchingStatus(state) == .stopped)

    // S12: 旧文档迟到通知不得清除手动高度（隐藏、移除、共存、空窗期、父容器隐藏），而活动文档真实变矮应自动收缩
    func makeWindow() -> SettingsWindow {
        let view = SettingsWindowView(
            appState: state, settings: settings, launchAtLogin: state.launchAtLogin,
            navigation: state.navigation, recorder: state.shortcutRecorder
        )
        return SettingsWindow(view: view)
    }
    func runVisibilityCase(_ mode: String) -> Bool {
        let window = makeWindow()
        defer { window.close() }
        guard let host = window.contentView else { return false }
        let frame = NSRect(x: 0, y: 0, width: 400, height: 80)
        // 隔离表单自带滚动视图，确保 gap 与 ancestor 仅由测试视图决定可见候选。
        host.subviews.forEach { $0.isHidden = true }
        let wrapper = NSView(frame: frame)
        let old = NSScrollView(frame: frame)
        old.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 410))
        wrapper.addSubview(old)
        host.addSubview(wrapper)
        window.fitContentNow()
        window.setContentSize(NSSize(width: 620, height: 300))
        window.handleLiveResizeEnded()
        let next = NSScrollView(frame: frame)
        next.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
        switch mode {
        case "gap":
            old.isHidden = true
            old.documentView?.setFrameSize(NSSize(width: 400, height: 215))
            host.addSubview(next)
        case "ancestor":
            wrapper.isHidden = true
            host.addSubview(next, positioned: .below, relativeTo: wrapper)
            guard !old.isHidden && old.isHiddenOrHasHiddenAncestor && !next.isHiddenOrHasHiddenAncestor else { return false }
            old.documentView?.setFrameSize(NSSize(width: 400, height: 215))
        case "active":
            old.documentView?.setFrameSize(NSSize(width: 400, height: 215))
        default:
            if mode == "hidden" { old.isHidden = true }
            if mode == "detached" { old.removeFromSuperview() }
            host.addSubview(next)
            old.documentView?.setFrameSize(NSSize(width: 400, height: 215))
        }
        window.fitContentNow()
        let expected: CGFloat = mode == "active" ? 215 : 300
        return abs(window.contentRect(forFrameRect: window.frame).height - expected) <= 0.5
    }
    let staleModesFailed = ["hidden", "detached", "overlap"].filter { !runVisibilityCase($0) }
    let activeShrinkWorks = runVisibilityCase("active")
    let gapPreserved = runVisibilityCase("gap")
    let ancestorPreserved = runVisibilityCase("ancestor")
    check("S12 旧文档迟到通知保留手动高度，活动文档真实变矮自动收缩", staleModesFailed.isEmpty && activeShrinkWorks)
    check("S13 gap：隐藏旧文档先发通知再挂载新视图时保留手动高度", gapPreserved)
    check("S14 ancestor：隐藏旧视图父容器且新视图在其下方时保留手动高度", ancestorPreserved)

    // 直接检查通知，避免 fitContentNow() 重新绑定观察者而掩盖漏报。
    let controller = SettingsHostingController(rootView: EmptyView())
    let wrapper = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 80))
    let scroll = NSScrollView(frame: wrapper.bounds)
    let document = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 410))
    scroll.documentView = document
    wrapper.addSubview(scroll)
    controller.view.addSubview(wrapper)
    _ = controller.measuredContentHeight()
    var reports: [CGFloat] = []
    controller.onContentHeightChanged = { reports.append($0) }
    wrapper.isHidden = true
    document.setFrameSize(NSSize(width: 400, height: 390))
    wrapper.isHidden = false
    document.setFrameSize(NSSize(width: 400, height: 230))
    document.setFrameSize(NSSize(width: 400, height: 380))
    check("S15 隐藏期间不报告高度，重新显示后无需布局即可继续收缩和增高", reports == [230, 380])
}
