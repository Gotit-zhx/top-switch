import AppKit
import Combine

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
    let token = reloaded.$excludedAppName.dropFirst().sink { transitions.append($0) }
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
}
