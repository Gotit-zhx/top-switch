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
    func capture<Content: View>(_ view: Content, _ name: String, size: CGSize? = nil, dark: Bool = false) throws {
        // Capture the settled state. Offscreen SwiftUI animations can stop between two frames.
        let hosting = NSHostingController(rootView: view.transaction { $0.disablesAnimations = true })
        let frame = CGRect(origin: .zero, size: size ?? hosting.view.fittingSize)
        let mask: NSWindow.StyleMask = size == nil ? [.titled, .closable] : [.titled, .closable, .resizable]
        let window = NSWindow(contentRect: frame, styleMask: mask, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentViewController = hosting
        var toolbar: SettingsToolbar?
        defer { withExtendedLifetime(toolbar) {} }
        if let size {
            toolbar = SettingsToolbar(window: window, navigation: state.navigation, recorder: state.shortcutRecorder)
            // 和生产窗口一样，挂载 NSHostingController 后设置内容尺寸。挂载时 AppKit 会先采用最小尺寸。
            window.contentMinSize = SettingsWindowView.minimumSize
            window.setContentSize(size)
        }
        let host = hosting.view
        let frameView = size == nil ? host : (host.superview ?? host)
        try save(frameView, name)
        if let size, host.bounds.size != size {
            throw NSError(domain: "TopSwitch.Layout", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "\(name) 期望 \(size)，得到 \(host.bounds.size)"])
        }
        if name.hasPrefix("V01-"), name.hasSuffix("-shortcuts") {
            state.shortcutRecorder.swapSpaceAndAppModifiers()
            try save(frameView, name + "-direct")
            state.shortcutRecorder.startRecording(for: .appSwitchModifier)
            try save(frameView, name + "-recording")
            state.shortcutRecorder.stopRecording()
            state.shortcutRecorder.swapSpaceAndAppModifiers()
        }
        if name.hasSuffix("-shortcuts"), let scroll = formScroller(host), let document = scroll.documentView {
            let inset = scroll.contentInsets
            let bottom = max(0, document.bounds.height - scroll.contentSize.height + inset.bottom)
            document.scroll(NSPoint(x: 0, y: document.isFlipped ? bottom : -inset.bottom))
            try save(frameView, name + "-bottom")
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
        try capture(SettingsWindowView(appState: state, settings: settings, launchAtLogin: login,
                                       navigation: state.navigation, recorder: state.shortcutRecorder),
                    name, size: size ?? SettingsWindowView.preferredSize(for: tab), dark: dark)
    }
    func card(_ name: String) throws {
        try capture(SettingsPopoverView(appState: state, settings: settings, launchAtLogin: login).background(Color(nsColor: .windowBackgroundColor)), name)
    }
    state.isAccessibilityTrusted = true
    state.isEventTapRunning = true
    let local = DisplayCheck.inputs(preferred: nil).map {
        DisplayCheck(id: $0.id, name: $0.name, spaces: SkyLightHotKeyBridge.shared.diagnostics(atQuartzPoint: $0.point))
    }
    state.displays = local
    for language in ["en", "zh-Hans"] {
        settings.appLanguage = language
        for tab in SettingsTab.allCases {
            try page(tab, "V01-\(language)-\(tab.rawValue)", dark: language == "en")
        }
    }
    try card("V09-local")
    state.navigation.tune(settings, threshold: 31, cooldown: 0.48)
    try page(.sensitivity, "V10-adjusted")
    settings.appLanguage = "en"
    try page(.sensitivity, "V10-adjusted-en", dark: true)
    settings.appLanguage = "zh-Hans"
    state.navigation.restore(.defaults, to: settings)
    state.displays = []
    state.isAccessibilityTrusted = false
    state.isEventTapRunning = false
    try card("V02-unauthorized")
    state.isAccessibilityTrusted = true
    try card("V02-stopped")
    settings.isEnabled = false
    try card("V02-paused")
    settings.isEnabled = true
    state.isEventTapRunning = true
    try card("V02-running")
    let enhanced = InterfaceDisplay(highContrast: true, reduceTransparency: true, reduceMotion: true)
    let running = SettingsPopoverView(appState: state, settings: settings, launchAtLogin: login)
    try capture(IconComparison(), "V11-icons")
    let templates = HStack(spacing: 0) {
        ForEach(StatusItemIcon.allCases, id: \.self) { item in
            Image(nsImage: item.image).renderingMode(.template).frame(width: 40, height: 32)
        }
    }.background(Color(nsColor: .windowBackgroundColor))
    for dark in [false, true] {
        let appearance = dark ? "dark" : "light"
        try capture(templates, "V11-templates-\(appearance)", dark: dark)
        try page(.general, "V11-general-\(appearance)", dark: dark)
    }
    try capture(running.background(Color(nsColor: .windowBackgroundColor)), "V11-menu-light")
    try capture(running.background(Color(nsColor: .windowBackgroundColor)), "V11-menu-dark", dark: true)
    settings.appLanguage = "en"
    try capture(running.background(Color(nsColor: .windowBackgroundColor)), "V11-menu-en-light")
    try capture(running.background(Color(nsColor: .windowBackgroundColor)), "V11-menu-en-dark", dark: true)
    settings.appLanguage = "zh-Hans"
    try capture(running.environment(\.interfaceDisplay, enhanced), "V11-contrast-light")
    try capture(running.environment(\.interfaceDisplay, enhanced), "V11-contrast-dark", dark: true)
    state.navigation.selectedTab = .spaces
    let settingsView = SettingsWindowView(appState: state, settings: settings, launchAtLogin: login,
                                          navigation: state.navigation, recorder: state.shortcutRecorder)
    let compact = SettingsWindowView.preferredSize(for: .spaces)
    try capture(settingsView, "V11-settings-light", size: compact)
    try capture(settingsView, "V11-settings-dark", size: compact, dark: true)
    settings.appLanguage = "en"
    try capture(settingsView, "V11-settings-en-light", size: compact)
    try capture(settingsView, "V11-settings-en-dark", size: compact, dark: true)
    settings.appLanguage = "zh-Hans"
    try capture(settingsView.tint(.purple), "V11-accent", size: compact, dark: true)
    state.navigation.selectedTab = .sensitivity
    try capture(settingsView.environment(\.interfaceDisplay, enhanced), "V11-practice",
                size: SettingsWindowView.defaultSize, dark: true)
    let onboarding = PermissionOnboardingViewModel()
    let guide = PermissionSheetView(viewModel: onboarding).background(Color(nsColor: .windowBackgroundColor))
    try capture(guide, "V03-permission")
    try capture(guide, "V03-permission-dark", dark: true)
    settings.appLanguage = "en"
    try capture(guide, "V03-permission-en")
    settings.appLanguage = "zh-Hans"
    try capture(PermissionSheetView(viewModel: onboarding).environment(\.interfaceDisplay, enhanced),
                "V11-onboarding-dark", dark: true)
    onboarding.isAuthorized = true
    try capture(guide, "V03-success")
    settings.enableSettingsHotKey = false
    settings.hideStatusBarIcon = true
    try page(.general, "V04-hotkey-disabled")
    try page(.shortcuts, "V04-disabled")
    settings.hideStatusBarIcon = false
    settings.enableSettingsHotKey = true
    state.hotKeyRegistrationError = L10n.format("conflict.global_occupied", KeyCombo.defaultSettingsHotKey.displayString)
    try page(.general, "V05-hotkey-occupied")
    try page(.shortcuts, "V05-shortcuts")
    settings.enableSpaceSwitching = false
    settings.optionScrollSwitchesApps = false
    try card("V06-off")
    state.hotKeyRegistrationError = nil
    state.isEventTapRunning = false
    try page(.general, "V08-disabled-general")
    state.isEventTapRunning = true
    settings.optionScrollSwitchesApps = true
    settings.spaceSwitchModifier = settings.appSwitchModifier
    try page(.spaces, "V08-reenable-spaces")
    try page(.shortcuts, "V08-conflict-shortcuts")
    try card("V08-apps-only")
    settings.spaceSwitchModifier = []
    settings.enableSpaceSwitching = true
    settings.spaceSwitchModifier = settings.appSwitchModifier
    try card("V08-legacy-conflict")
    settings.spaceSwitchModifier = []
    settings.appLanguage = "en"
    state.isAccessibilityTrusted = false
    state.isEventTapRunning = false
    try card("V08-permission-en")
    try capture(PermissionSheetView(viewModel: PermissionOnboardingViewModel())
        .background(Color(nsColor: .windowBackgroundColor)), "V08-onboarding-en", dark: true)
    state.isAccessibilityTrusted = true
    try card("V08-stopped-en")
    state.isEventTapRunning = true
    session.exclusions.updateFrontmost(bundleID: "com.apple.finder", name: "Finder")
    session.exclusions.addCurrent()
    session.exclusions.updateFrontmost(bundleID: "com.apple.Terminal", name: "Terminal")
    try page(.exclusions, "V09-exceptions-en", dark: true)
    settings.appLanguage = "zh-Hans"
    try page(.exclusions, "V09-exceptions")
    session.exclusions.addCurrent()
    state.isEventTapRunning = false
    try card("V09-excluded")
    session.pause(minutes: 15)
    try card("V10-both")
    settings.appLanguage = "en"
    try card("V10-both-en")
    session.exclusions.updateFrontmost(bundleID: "org.test.remote", name: "Remote Desktop Client for Production Studio — Shared Session 07")
    session.exclusions.addCurrent()
    try card("V10-long-en")
    try page(.shortcuts, "V10-small-shortcuts", dark: true, size: SettingsWindowView.minimumSize)
    try page(.exclusions, "V10-wide", size: CGSize(width: 900, height: 720))
    settings.appLanguage = "zh-Hans"
    session.exclusions.updateFrontmost(bundleID: "com.apple.Safari", name: "Safari")
    try card("V09-temporary")
    session.resume()
    state.isEventTapRunning = true
    settings.appLanguage = "en"
    try card("V09-resume-en")
    let disabled = SpaceHotKeyBinding(hotKeyID: 79, keyCode: 123, flags: [.maskControl], isEnabled: false)
    let enabled = SpaceHotKeyBinding(hotKeyID: 81, keyCode: 124, flags: [.maskControl], isEnabled: true)
    let spaces = SpaceDiagnostics(currentSpaceID: 5, spaceIDs: [2,5,8], left: disabled, right: enabled)
    state.displays = [DisplayCheck(id: 1, name: "Studio Display", spaces: spaces)]
    try page(.checks, "V09-disabled-en", dark: true)
    settings.appLanguage = "zh-Hans"
    try page(.checks, "V09-disabled")
    try card("V09-disabled-card")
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
}
