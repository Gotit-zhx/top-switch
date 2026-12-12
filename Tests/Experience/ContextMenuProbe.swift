// 只构造菜单，不运行应用生命周期、显示菜单或启动系统监听。
extension AppDelegate {
    func verifyContextMenu(_ check: (String, Bool) -> Void) {
        let suite = "com.topswitch.qa.menu.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        settings = TopSwitchSettings(userDefaults: defaults)
        session = SwitchingSession(defaults: defaults)
        session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")

        func matches(_ item: NSMenuItem?, _ title: String, _ symbol: String, _ action: Selector?, _ key: String = "") -> Bool {
            guard let item, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.tiffRepresentation
            else { return false }
            return item.title == title && item.image?.tiffRepresentation == image
                && item.keyEquivalent == key && (key.isEmpty || item.keyEquivalentModifierMask == .command)
                && (action == nil ? item.submenu != nil : item.action == action && item.target === self)
        }
        let grant = makeContextMenu().items
        check("M01 未授权时首项为授权且不提供重试",
              matches(grant.first, L10n.string("menu.grant_accessibility"), "lock.open", #selector(menuOpenAccessibility))
              && !grant.contains { $0.action == #selector(menuRetry) })
        isAccessibilityTrusted = true
        check("M02 监听停止时首项为重试",
              matches(makeContextMenu().items.first, L10n.string("action.retry_service"), "arrow.clockwise", #selector(menuRetry)))
        isEventTapRunning = true
        let items = makeContextMenu().items
        check("M03 右键菜单分组顺序、图标、标题、操作与快捷键",
              items.count == 9 && matches(items[0], L10n.string("menu.pause"), "pause.circle", #selector(menuToggleEnabled))
              && items[1].isSeparatorItem && matches(items[2], L10n.string("pause.title"), "timer", nil)
              && matches(items[3], L10n.format("exclusions.add_named", "Editor"), "plus.circle", #selector(menuChangeException(_:)))
              && matches(items[4], L10n.string("exclusions.manage"), SettingsTab.exclusions.symbol, #selector(menuOpenExclusions))
              && items[5].isSeparatorItem
              && matches(items[6], L10n.string("menu.settings"), "gearshape", #selector(menuOpenSettingsWindow), ",")
              && matches(items[7], L10n.string("menu.about"), SettingsTab.about.symbol, #selector(menuOpenAbout))
              && matches(items[8], L10n.string("action.quit_app"), "power", #selector(menuQuit), "q"))
        let durations = items.compactMap(\.submenu).first?.items ?? []
        check("M04 临时暂停子菜单按时长排序并绑定正确操作", durations.map(\.tag) == [5, 15, 30, 60] &&
              durations.allSatisfy { $0.target === self && $0.action == #selector(menuPause(_:))
                  && $0.title == L10n.format("pause.minutes", String($0.tag)) })
        if let first = durations.first { menuPause(first) }
        isEventTapRunning = false
        let paused = makeContextMenu().items
        check("M05 计时中可提前恢复且不显示重试", !paused.contains { $0.action == #selector(menuRetry) }
              && paused.contains { matches($0, L10n.string("pause.resume"), "timer", #selector(resumeTemporaryPause)) })
        resumeTemporaryPause()
        if let add = items.first(where: { $0.action == #selector(menuChangeException(_:)) }) { menuChangeException(add) }
        let excluded = makeContextMenu().items
        check("M06 添加前台应用后可移除例外且不显示重试", !excluded.contains { $0.action == #selector(menuRetry) }
              && excluded.contains { matches($0, L10n.format("exclusions.remove", "Editor"),
                                             SettingsTab.exclusions.symbol, #selector(menuChangeException(_:))) })
        if let remove = excluded.first(where: { $0.action == #selector(menuChangeException(_:)) }) { menuChangeException(remove) }
        menuToggleEnabled()
        let off = makeContextMenu().items
        check("M07 主动暂停后只提供恢复，不显示计时子菜单或重试",
              session.excludedAppName == nil && matches(off.first, L10n.string("menu.resume"), "play.circle", #selector(menuToggleEnabled))
              && !off.contains { $0.submenu != nil || $0.action == #selector(menuRetry) })
        setupMainMenu()
        let about = NSApp.mainMenu?.items.first?.submenu?.items.first
        check("M08 应用菜单的关于项与右键菜单使用同一操作",
              about?.title == L10n.string("menu.about") && about?.action == #selector(menuOpenAbout) && about?.target === self)
    }
}
