import AppKit
import SwiftUI
import TopSwitchCore

private struct AccessibleItem {
    let role: NSAccessibility.Role?
    let name: String
    let value: String
}

/// 仅在本进程的测试宿主启用 SwiftUI 可访问性树。窗口不显示，不查询系统辅助权限。
@MainActor
private func visitAccessibleItems(_ view: some View, inspect: (AccessibleItem, AnyObject) -> Void) {
    let host = NSHostingController(rootView: view.environment(\.accessibilityEnabled, true))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.view.fittingSize),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.contentViewController = host
    defer { window.contentViewController = nil }
    host.view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.08))
    host.view.layoutSubtreeIfNeeded()

    var visited = Set<ObjectIdentifier>()
    // SwiftUI 虚拟节点只实现部分 AppKit 公开访问器，直接转为 NSAccessibilityProtocol 会漏读。
    func visit(_ node: AnyObject) {
        guard visited.insert(ObjectIdentifier(node)).inserted else { return }
        // 新 SDK 的虚拟节点有时返回 NSAttributedString。先取对象再解读，避免被强制桥接成 NSString。
        func text(_ selector: Selector) -> String? {
            guard let object = node as? NSObject, object.responds(to: selector),
                  let value = object.perform(selector)?.takeUnretainedValue() else { return nil }
            if let rich = value as? NSAttributedString { return rich.string }
            return (value as? String) ?? (value as? NSNumber)?.stringValue
        }
        let label = text(#selector(NSAccessibilityProtocol.accessibilityLabel)) ?? ""
        let description = text(#selector(NSAccessibilityProtocol.accessibilityValueDescription)) ?? ""
        let item = AccessibleItem(
            role: node.accessibilityRole?(),
            name: label.isEmpty ? text(#selector(NSAccessibilityProtocol.accessibilityTitle)) ?? "" : label,
            value: description.isEmpty ? text(#selector(NSAccessibilityProtocol.accessibilityValue)) ?? "" : description
        )
        inspect(item, node)
        for child in node.accessibilityChildren?() ?? [] { visit(child as AnyObject) }
    }
    visit(host.view)
}

@MainActor
private func accessibleItems(_ view: some View) -> [AccessibleItem] {
    var items = [AccessibleItem]()
    visitAccessibleItems(view) { item, _ in items.append(item) }
    return items
}

@MainActor
func pressAccessibleButton(_ title: String, in view: some View) -> Bool {
    var pressed = false
    visitAccessibleItems(view) { item, node in
        guard !pressed, item.role == .button || item.role == .link, item.name == title else { return }
        // AppKit 的 NSButtonCell 会在已分发操作后返回 false。只发送一次实际选择器，
        // 不因返回值回退重试，保留下方对回调次数和结果的验证。
        if let cell = node as? NSButtonCell, let button = cell.controlView as? NSButton,
           button.isEnabled, let action = button.action {
            pressed = button.sendAction(action, to: button.target)
        } else {
            pressed = node.accessibilityPerformPress?() == true
        }
    }
    return pressed
}

@MainActor
private func verifyAbout(_ language: String, expect: (String, Bool) -> Void) {
    let profile = "/Gotit-zhx", project = profile + "/top-switch"
    let expected: [(AboutLink, String, String, String?)] = [
        (.developer, "@Gotit-zhx", profile, nil),
        (.project, L10n.string("about.project"), project, nil),
        (.question, L10n.string("about.question"), project + "/issues/new", "question.md"),
        (.feature, L10n.string("about.feature"), project + "/issues/new", "feature_request.md"),
        (.bug, L10n.string("about.bug"), project + "/issues/new", "bug_report.md")
    ]
    let keys = ["menu.about", "tab.about", "about.summary", "about.developer", "about.project",
                "about.feedback", "about.question", "about.feature", "about.bug", "about.public"]
    let strings = L10n.stringsDictionary(forLocalization: language)
    expect("关于页和菜单标题均使用当前语言",
           SettingsTab.about.title == (language == "en" ? "About" : "关于") &&
           keys.allSatisfy { strings?[$0] == L10n.string($0) && !L10n.string($0).isEmpty })

    // 单独挂载 Form 内的原生链接。拦截 openURL，逐个执行辅助功能操作，不打开浏览器。
    var opened = [URL]()
    let version = L10n.format("general.version", "1.2.3")
    let about = AboutView(version: version)
    // 系统菜单只在展开时暴露后代。同一组反馈链接在测试宿主里单独挂载。
    let view = VStack { about; about.feedbackLinks }.frame(width: 630)
        .environment(\.openURL, OpenURLAction { opened.append($0); return .handled })
    var labels = Set<String>()
    var pressed = [String: URL]()
    var valid = true
    visitAccessibleItems(view) { item, node in
        labels.insert(item.name)
        labels.insert(item.value)
        guard item.role == .link else { return }
        guard opened.isEmpty, node.accessibilityPerformPress?() == true, opened.count == 1 else {
            valid = false
            return
        }
        pressed[item.name] = opened.removeFirst()
    }
    expect("关于页包含版本和反馈公开提示",
           labels.contains(version) && labels.contains(L10n.string("about.public")) && labels.contains(L10n.string("about.feedback")))
    expect("开发者、项目和三类反馈分别打开正确的 GitHub 页面",
           valid && opened.isEmpty && pressed.count == expected.count && AboutLink.allCases.count == expected.count &&
           expected.allSatisfy { link, name, path, template in
               guard pressed[name] == link.url,
                     let url = URLComponents(url: link.url, resolvingAgainstBaseURL: false) else { return false }
               return url.scheme == "https" && url.host == "github.com" && url.path == path &&
                   url.queryItems?.first(where: { $0.name == "template" })?.value == template
           })
}

@MainActor
func runAccessibilityScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.accessibility.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    let oldLanguage = L10n.preferredLanguageOverride
    defer {
        defaults.removePersistentDomain(forName: suite)
        L10n.preferredLanguageOverride = oldLanguage
    }
    let settings = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: true)
    let login = LaunchAtLoginManager()
    let state = AppState(settings: settings, launchAtLogin: login, session: SwitchingSession(defaults: defaults))
    let settingsView = SettingsWindowView(
        appState: state, settings: settings, launchAtLogin: login,
        navigation: state.navigation, recorder: state.shortcutRecorder
    )
    func general() -> [AccessibleItem] {
        accessibleItems(settingsView.generalSection.frame(width: 580, height: 380))
    }
    func action(_ items: [AccessibleItem], _ key: String) -> Bool {
        let title = L10n.string(key)
        return items.contains { $0.role != .staticText && $0.name.contains(title) }
    }
    var index = 0
    func expect(_ name: String, _ result: Bool) {
        index += 1
        check(String(format: "A%02d", index) + " " + settings.appLanguage + " " + name, result)
    }
    let languages = ["zh-Hans", "en"]
    for language in languages {
        settings.appLanguage = language
        settings.isEnabled = true
        state.isAccessibilityTrusted = false
        state.isEventTapRunning = false
        let onboarding = accessibleItems(PermissionSheetView(viewModel: PermissionOnboardingViewModel()))
        let buttons = onboarding.filter { $0.role == .button || $0.role == .link }
        expect("授权页只提供一个具名授权操作", buttons.count == 1 && action(onboarding, "onboarding.open_settings"))
        state.isAccessibilityTrusted = true
        expect("监听失败时，通用页提供重试操作", action(general(), "action.retry_service"))

        state.isEventTapRunning = true
        let active = general()
        expect("恢复运行后不显示重试或多余的状态文字", !action(active, "action.retry_service") &&
               !active.contains { $0.value == L10n.string("status.active") })
        state.session.pause(minutes: 5)
        expect("限时暂停时有立即恢复入口", action(general(), "pause.resume"))
        state.session.resume()
        settings.isEnabled = false
        let pane = general()
        let master = L10n.string("switching.master")
        let on = active.first { $0.name == master && !$0.value.isEmpty }
        let off = pane.first { $0.name == master && !$0.value.isEmpty }
        expect("总开关有可读名称及随开关变化的值", on != nil && off != nil && on?.value != off?.value)
        state.isEventTapRunning = false
        settings.isEnabled = true
        var toggled = false
        visitAccessibleItems(settingsView.generalSection.frame(width: 580, height: 380)) { item, node in
            if item.name == master && !item.value.isEmpty {
                toggled = node.accessibilityPerformPress?() == true
            }
        }
        expect("总开关可单独操作，故障状态下重试按钮保留独立焦点",
               toggled && !settings.isEnabled && !action(general(), "action.retry_service"))
        state.isEventTapRunning = true

        let switching = accessibleItems(settingsView.unifiedSwitchingSections.frame(width: 580, height: 220))
        expect("总开关只在通用页出现，整行切换检查有名称",
               pane.filter { $0.name == master }.count == 1 &&
               action(pane, "tab.checks") && !action(switching, "switching.master"))
        let missing = ["spaces.enable.title", "apps.enable.title", "spaces.section.direction", "apps.section.direction"]
            .filter { !action(switching, $0) }
        let triggers = [("shortcuts.space_trigger.title", L10n.string("switching.direct")),
                        ("shortcuts.app_trigger.title", settings.appSwitchModifier.displayName)]
        let unreadable = triggers.filter { key, value in
            !switching.contains { $0.role != .staticText && $0.name == L10n.string(key) && $0.value == value }
        }
        let valid = missing.isEmpty && unreadable.isEmpty
        let detail = valid ? "" : " missing=\(missing) expected=\(unreadable) AX=" + switching.map {
            "\($0.role?.rawValue ?? "?") [\($0.name)] [\($0.value)]"
        }.joined(separator: ", ")
        expect("切换行为页就地修改两个触发键，分别控制方向与开关" + detail, valid)
        for apps in [false, true] {
            let prefix = apps ? "apps" : "spaces"
            let controls = ["wheel.vertical", "wheel.horizontal", "swipe.vertical", "swipe.horizontal"]
                .map { L10n.string(prefix + ".invert." + $0 + ".title") }
            func directions() -> [Bool] {
                apps
                    ? [settings.invertAppSwitchWheelVertical, settings.invertAppSwitchWheelHorizontal,
                       settings.invertAppSwitchSwipeVertical, settings.invertAppSwitchSwipeHorizontal]
                    : [settings.invertWheelVertical, settings.invertWheelHorizontal,
                       settings.invertSwipeVertical, settings.invertSwipeHorizontal]
            }
            var pressed = Set<Int>()
            visitAccessibleItems(settingsView.axesDetailPopover(apps: apps)) { item, node in
                guard let index = controls.firstIndex(of: item.name), !item.value.isEmpty,
                      node.accessibilityHelp?()?.contains("→") == true else { return }
                let initial = directions()
                var changed = initial
                changed[index].toggle()
                if node.accessibilityPerformPress?() == true, directions() == changed,
                   node.accessibilityPerformPress?() == true, directions() == initial {
                    pressed.insert(index)
                }
            }
            expect("\(prefix) 四个方向开关各有映射说明，仅改变所选的设备和轴", pressed.count == controls.count)
        }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: SettingsWindowView.minimumSize),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        let toolbar = SettingsToolbar(window: window, navigation: state.navigation, recorder: state.shortcutRecorder)
        settings.swipeThresholdPt = language == "zh-Hans" ? 22 : 31
        settings.wheelCooldownSeconds = language == "zh-Hans" ? 0.25 : 0.48
        let section = settingsView.qaSensitivitySection.frame(width: 420, height: 370)
        let controls = accessibleItems(section)
        func adjust(_ key: String, _ displayed: String, step: Double? = nil, value: () -> Double) -> Bool {
            let role: NSAccessibility.Role = step == nil ? .slider : .incrementor
            let label = L10n.string(key) + (step == nil ? "" : " · " + L10n.string("sensitivity.fine"))
            let initial = value()
            var adjustable = false
            visitAccessibleItems(section) { item, node in
                guard item.role == role, item.name == label, item.value == displayed else { return }
                let increased = node.accessibilityPerformIncrement?() == true && value() > initial
                let exact = step.map { abs(value() - initial - $0) < 0.00001 } ?? true
                let decreased = node.accessibilityPerformDecrement?() == true && value() == initial
                adjustable = increased && exact && decreased
            }
            return adjustable
        }
        let pt = "\(Int(settings.swipeThresholdPt)) pt"
        let ms = "\(Int((settings.wheelCooldownSeconds * 1000).rounded())) ms"
        expect("两个滑杆正确朗读名称、当前数字和单位，增减后恢复原值",
               adjust("sensitivity.threshold.title", pt, value: { settings.swipeThresholdPt }) &&
               adjust("sensitivity.cooldown.title", ms, value: { settings.wheelCooldownSeconds }))
        expect("无需展开弹窗即可按 1 pt 和 10 ms 微调，回调后清空撤回点",
               adjust("sensitivity.threshold.title", pt, step: 1, value: { settings.swipeThresholdPt }) &&
               adjust("sensitivity.cooldown.title", ms, step: 0.01, value: { settings.wheelCooldownSeconds }) &&
               state.navigation.previousSensitivity == nil)
        expect("拦截滚动开关的名称与状态可读", controls.contains {
            $0.name == L10n.string("sensitivity.consume.title") && !$0.value.isEmpty
        })
        let labelled = withExtendedLifetime(toolbar) {
            SettingsTab.toolbarTabs.allSatisfy { tab in
                window.toolbar?.items.contains {
                    $0.itemIdentifier.rawValue == tab.rawValue && $0.label == tab.toolbarTitle &&
                    $0.image?.accessibilityDescription == tab.windowTitle && $0.toolTip == tab.windowTitle
                } == true
            }
        }
        expect("各设置页和通用页恢复默认入口均有名称", labelled && action(pane, "action.reset_all_defaults"))
        settings.hideStatusBarIcon = true
        let hiddenActions = general()
        expect("仅状态栏隐藏时在通用页提供退出入口", !action(pane, "action.quit_app") && action(hiddenActions, "action.quit_app"))
        settings.hideStatusBarIcon = false

        // 离屏 Form 内的虚拟后代在部分系统上不可见，独立装载相同组件核对其语义。
        let preview = accessibleItems(GesturePreviewSection(settings: settings).frame(width: 420, height: 188))
        expect("试用区有操作提示与当前手势值", preview.contains {
            $0.name.contains(L10n.string("preview.prompt")) && $0.value.contains(L10n.string("preview.direct"))
        })
    }
    let longName = "Remote Desktop Client for Production Studio — Shared Session 07"
    settings.isEnabled = true
    state.session.exclusions.updateFrontmost(bundleID: "org.test.remote", name: longName)
    state.session.exclusions.addCurrent()
    state.session.pause(minutes: 5)
    for language in languages {
        settings.appLanguage = language
        let items = general()
        expect("暂停重叠时只提示结束计时，避免误报立即恢复",
               action(items, "pause.end_timer") && !action(items, "pause.resume"))
        state.session.resume()
        let rows = accessibleItems(AppExclusionsSection(model: state.session.exclusions).frame(width: 580, height: 380))
        let remove = L10n.format("exclusions.remove", longName)
        expect("结束计时后可管理例外，应用列表读出完整应用名",
               action(general(), "pause.manage") && rows.contains { $0.role == .button && $0.name == remove })
        state.session.pause(minutes: 5)
    }
    state.session.resume()

    let exclusions = state.session.exclusions
    let size = SettingsWindowView.defaultSize
    func exclusionItems() -> [AccessibleItem] {
        accessibleItems(AppExclusionsSection(model: exclusions).frame(width: size.width, height: size.height))
    }
    for language in languages {
        settings.appLanguage = language
        exclusions.reset()
        let checks = accessibleItems(SwitchingChecks(state: state, settings: settings)
            .frame(width: size.width, height: size.height))
        expect("检查页刷新和手势试用入口有名称", action(checks, "checks.refresh") && action(checks, "checks.practice"))

        let appName = "Test App"
        let identifiers = ["org.test.first", "org.test.second"]
        exclusions.updateFrontmost(bundleID: identifiers[0], name: appName)
        let empty = exclusionItems()
        expect("例外页可区分添加当前应用和选择其他应用", action(empty, "exclusions.choose") && empty.contains {
            $0.role == .button && $0.name == L10n.format("exclusions.add_named", appName)
        })
        exclusions.addCurrent()
        exclusions.updateFrontmost(bundleID: identifiers[1], name: appName)
        exclusions.addCurrent()
        let duplicates = exclusionItems()
        expect("例外页能按标识区分同名应用的移除按钮", identifiers.allSatisfy { id in
            duplicates.contains { $0.role == .button && $0.name.contains(appName) && $0.name.contains(id) }
        })
        exclusions.reset()
        exclusions.isAllowlistMode = true
        let restricted = exclusionItems()
        expect("空白名单提示全部暂停，当前应用可加入列表",
               restricted.contains { $0.name == L10n.string("exclusions.empty_allow") || $0.value == L10n.string("exclusions.empty_allow") } &&
               restricted.contains { $0.role == .button && $0.name == L10n.format("exclusions.allow_named", appName) })
        exclusions.addCurrent()
        let permitted = exclusionItems()
        expect("白名单内只提供移除当前应用的操作，不会重复提示加入",
               permitted.contains { $0.role == .button && $0.name == L10n.format("exclusions.disallow_named", appName) } &&
               !permitted.contains { $0.role == .button && $0.name == L10n.format("exclusions.allow_named", appName) })


        let preview = accessibleItems(GesturePreviewSection(settings: settings).frame(width: 420, height: 188))
        expect("手势试用区的重置按钮有名称", action(preview, "preview.reset"))
    }

    exclusions.reset()
    for language in languages {
        settings.appLanguage = language
        settings.enableSpaceSwitching = false
        settings.optionScrollSwitchesApps = false
        let none = general()
        expect("未开启任何功能时提供合并后的切换行为入口", action(none, "tab.switching"))
        settings.spaceSwitchModifier = []
        settings.enableSpaceSwitching = true
        settings.optionScrollSwitchesApps = true
        settings.spaceSwitchModifier = settings.appSwitchModifier
        let conflict = general()
        expect("旧键位冲突时通用页提供修改快捷键的入口", action(conflict, "action.edit_shortcuts"))
    }
    for language in languages {
        settings.appLanguage = language
        verifyAbout(language, expect: expect)
    }
}
