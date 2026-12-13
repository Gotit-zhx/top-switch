import AppKit
import Combine
import TopSwitchCore

/// 只向临时偏好域写入模拟应用，不激活其他应用或调用系统选择面板。
@MainActor
func runExclusionScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.exceptions.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = AppExclusions(defaults: defaults)
    let remoteID = "org.test.Remote"
    model.updateFrontmost(bundleID: remoteID, name: "Remote")
    check("X01 默认不跳过任何应用，不记录前台历史", model.excludedAppName == nil &&
          (defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)

    model.updateFrontmost(bundleID: "com.topswitch.app", name: "TopSwitch")
    model.addCurrent()
    check("X02 从设置添加刚使用的应用，立即生效", model.excludedAppName == "Remote" &&
          model.applications.count == 1 && model.currentAppName == "Remote")
    model.updateFrontmost(bundleID: "com.topswitch.app", name: "TopSwitch")
    check("X03 打开自己的菜单不会打断例外", model.excludedAppName == "Remote")

    let reloaded = AppExclusions(defaults: defaults)
    reloaded.updateFrontmost(bundleID: remoteID.lowercased(), name: "远程桌面")
    check("X04 重读后按应用标识匹配，不依赖大小写与显示名称", reloaded.excludedAppName == "远程桌面")
    reloaded.addCurrent()
    check("X05 同一应用不会添加两次", reloaded.applications.count == 1 &&
          reloaded.feedbackKey == "exclusions.duplicate")
    reloaded.updateFrontmost(bundleID: "org.test.other", name: "Remote")
    check("X06 切到同名但不同标识的应用会恢复", reloaded.excludedAppName == nil)
    reloaded.addCurrent()
    reloaded.removeCurrent()
    check("X07 移除当前应用只解除当前规则", reloaded.excludedAppName == nil &&
          reloaded.applications.map(\.bundleID) == [remoteID])
    reloaded.updateFrontmost(bundleID: remoteID, name: "  ")
    check("X08 缺少名称时仍能识别例外", reloaded.excludedAppName != nil)
    reloaded.updateFrontmost(nil)
    check("X09 没有前台应用时不残留例外", reloaded.currentAppName == nil && reloaded.excludedAppName == nil)

    var transitions: [String?] = []
    let token = reloaded.$exclusion.dropFirst().sink { transitions.append($0?.name) }
    for index in 0..<100 {
        reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
        reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
        reloaded.updateFrontmost(bundleID: "org.test.\(index)", name: "Other")
    }
    token.cancel()
    check("X10 100 轮快速切换不重复发布，未选应用不持久化", transitions == Array(
        repeating: ["Remote", nil] as [String?], count: 100
    ).flatMap { $0 } && AppExclusions(defaults: defaults).applications == reloaded.applications)

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    func stub(_ name: String, _ id: String?) throws -> URL {
        let url = folder.appendingPathComponent(name + ".app", isDirectory: true)
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info = ["CFBundlePackageType": "APPL", "CFBundleName": name]
        info["CFBundleIdentifier"] = id
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return url
    }

    do {
        let slides = try stub("Slides", "org.test.slides")
        let game = try stub("Game", "org.test.game")
        let invalid = try stub("Invalid", nil)
        let own = try stub("TopSwitch", "com.topswitch.app")
        reloaded.addApplications(at: [slides, game, slides, invalid])
        check("X11 多选跳过重复和无标识项，保留有效应用并给出提示",
              reloaded.applications.map(\.name) == ["Game", "Remote", "Slides"] &&
              reloaded.feedbackKey == "exclusions.invalid")
        reloaded.addApplications(at: [own])
        check("X12 选择 TopSwitch 自身时有提示，不改变规则", reloaded.applications.count == 3 &&
              reloaded.feedbackKey == "exclusions.self")
    } catch {
        check("X11 创建临时应用包失败", false)
        check("X12 无法运行自身排除测试", false)
    }

    reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
    reloaded.reset()
    check("X13 全部重置立刻恢复当前应用，重读后例外为空", reloaded.excludedAppName == nil &&
          reloaded.feedbackKey == nil && AppExclusions(defaults: defaults).applications.isEmpty)

    let item = NSMenuItem()
    item.representedObject = reloaded.menuAction
    reloaded.updateFrontmost(bundleID: "org.test.game", name: "Game")
    if let add = item.representedObject as? AppExclusions.MenuAction {
        reloaded.apply(add)
        reloaded.apply(add)
    }
    check("X14 菜单打开后前台改变，只添加菜单上显示的应用且不重复", reloaded.excludedAppName == nil &&
          reloaded.applications.map(\.name) == ["Remote"] && reloaded.feedbackKey == nil)
    reloaded.addCurrent()
    let remove = reloaded.menuAction
    reloaded.updateFrontmost(bundleID: remoteID, name: "Remote")
    if let remove { reloaded.apply(remove) }
    check("X15 移除菜单指定的例外，前台应用原有规则继续生效", remove?.remove == true &&
          reloaded.applications.map(\.name) == ["Remote"] && reloaded.excludedAppName == "Remote")
    reloaded.updateFrontmost(nil)
    check("X16 没有可识别的前台应用时不提供快捷操作", reloaded.menuAction == nil)

    let session = SwitchingSession(defaults: defaults)
    let settings = TopSwitchSettings(userDefaults: defaults)
    let state = AppState(settings: settings, launchAtLogin: LaunchAtLoginManager(), session: session,
                         navigationDefaults: defaults)
    state.isAccessibilityTrusted = true
    let rules = session.exclusions
    func listening() -> Bool { session.shouldListen(trusted: true, config: settings.configSnapshot()) }

    // 成员关系决定添加或移除，名单模式决定切换是否可用。
    let cases = [
        (false, false, "exclusions.add_named", "X17 排除名单外的应用加入列表后暂停"),
        (false, true, "exclusions.remove", "X18 排除名单内的应用移出列表后恢复"),
        (true, false, "exclusions.allow_named", "X19 白名单外的应用加入列表后恢复"),
        (true, true, "exclusions.disallow_named", "X20 白名单内的应用移出列表后暂停")
    ]
    for (allow, listed, key, name) in cases {
        rules.reset()
        rules.updateFrontmost(bundleID: remoteID, name: "Remote")
        rules.isAllowlistMode = allow
        if listed { rules.addCurrent() }
        let enabled = allow == listed
        state.isEventTapRunning = enabled
        let action = rules.menuAction
        let before = listening() == enabled && SwitchingStatus(state) == (enabled ? .active : .excluded)
        let labelled = action?.title == L10n.format(key, "Remote") && action?.remove == listed &&
            action?.currentlyPaused == !enabled
        if let action { rules.apply(action) }
        state.isEventTapRunning = !enabled
        let reopened = AppExclusions(defaults: defaults)
        reopened.updateFrontmost(bundleID: remoteID.lowercased(), name: "Remote")
        check(name, before && labelled && listening() != enabled &&
              SwitchingStatus(state) == (enabled ? .excluded : .active) &&
              reopened.isAllowlistMode == allow && reopened.menuAction?.remove == !listed &&
              reopened.excludedAppName == rules.excludedAppName)
    }
    rules.updateFrontmost(nil)
    check("X21 白名单模式不放行未识别的前台应用，并隐藏快捷操作",
          !listening() && rules.menuAction == nil && !SwitchingSession(defaults: defaults)
              .shouldListen(trusted: true, config: settings.configSnapshot()))
    rules.updateFrontmost(bundleID: remoteID, name: "Remote")
    let savedAction = rules.menuAction
    rules.isAllowlistMode = false
    if let savedAction { rules.apply(savedAction) }
    check("X22 切换模式后丢弃菜单里的旧动作", savedAction != nil && rules.applications.isEmpty && listening())
    rules.isAllowlistMode = true
    rules.addCurrent()
    var resetChanges = 0
    session.onChange = { resetChanges += 1 }
    rules.reset()
    check("X23 从允许当前应用的白名单恢复默认时，不会短暂停止监听", listening() && resetChanges == 0)

    // 恢复操作锁定调用时显示的应用，不应改动新前台应用。
    rules.addCurrent()
    state.isEventTapRunning = false
    let recovery = rules.menuAction
    rules.updateFrontmost(bundleID: "org.test.editor", name: "Editor")
    rules.addCurrent()
    if let recovery { rules.apply(recovery) }
    check("X24 恢复操作不会误改新前台应用", recovery?.currentlyPaused == true &&
          rules.applications.map(\.name) == ["Editor"] && !listening())
    rules.removeCurrent()
    state.isEventTapRunning = true
    let recovered = listening() && SwitchingStatus(state) == .active
    settings.isEnabled = false
    check("X25 例外解除后可恢复，之后主动暂停仍优先于旧的运行信号",
          recovered && !listening() && SwitchingStatus(state) == .paused)
}
