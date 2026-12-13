// 只构造菜单，不运行应用生命周期、显示菜单或启动系统监听。
extension AppDelegate {
    func verifyContextMenu(_ check: (String, Bool) -> Void) {
        let suite = "com.topswitch.qa.menu.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        settings = TopSwitchSettings(userDefaults: defaults)
        session = SwitchingSession(defaults: defaults)
        session.exclusions.updateFrontmost(bundleID: "org.test.editor", name: "Editor")

        func makeContextMenu(_ mode: StatusMenuMode = .context) -> NSMenu {
            let menu = NSMenu()
            populateStatusMenu(menu, mode: mode)
            return menu
        }
        func matches(_ item: NSMenuItem?, _ title: String, _ symbol: String, _ action: Selector?, _ key: String = "") -> Bool {
            guard let item, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.tiffRepresentation
            else { return false }
            return item.title == title && item.image?.tiffRepresentation == image
                && item.keyEquivalent == key && (key.isEmpty || item.keyEquivalentModifierMask == .command)
                && (action == nil ? item.submenu != nil : item.action == action && item.target === self)
        }
        setupMainMenu()
        let restricted = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).map(\.keyEquivalent)
        check("M01 未授权时只有关闭和退出，不提供右键菜单", restricted == ["w", "q"] && makeContextMenu().items.isEmpty)
        isAccessibilityTrusted = true
        check("M02 监听停止时首项为重试",
              matches(makeContextMenu().items.first, L10n.string("menu.retry"), "arrow.clockwise", #selector(menuRetry)))
        let retry = makeContextMenu(.standard)
        isEventTapRunning = true
        let compact = makeContextMenu(.standard)
        let entries = compact.items
        let native = entries.count == 4 && entries.allSatisfy { $0.view == nil && $0.submenu == nil }
            && matches(entries[0], L10n.string("menu.pause"), "pause.circle", #selector(menuToggleEnabled))
            && entries[1].isSeparatorItem
            && matches(entries[2], L10n.string("menu.settings"), "gearshape", #selector(menuOpenSettingsWindow), ",")
            && matches(entries[3], L10n.string("action.quit_app"), "power", #selector(menuQuit), "q")
        populateStatusMenu(compact, mode: .standard)
        let diagnostics = makeContextMenu(.diagnostics).items
        let repair = retry.items.first?.action == #selector(menuRetry) && retry.items.count == 5
        let variants = diagnostics.contains { $0.action == #selector(menuCopyDiagnostics) }
            && !entries.contains { $0.action == #selector(menuCopyDiagnostics) }
        func mode(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = []) -> StatusMenuMode {
            StatusMenuMode(event: NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        let routing = mode(.leftMouseDown) == .standard && mode(.rightMouseDown) == .context
            && mode(.leftMouseDown, .control) == .context && mode(.leftMouseDown, .option) == .diagnostics
            && StatusMenuMode(event: nil) == .standard
        check("M11 常规菜单只含三个标准命令，重复展开不叠加", native && compact.items.count == 4)
        check("M12 监听异常才出现恢复命令，诊断命令只在 Option 菜单中出现", repair && variants)
        check("M13 原生菜单识别键盘、左右键、Control 与 Option 操作", routing)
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
        check("M14 临时暂停期间直接恢复，不提供重复暂停", makeContextMenu(.standard).items.first?.action ==
              #selector(resumeTemporaryPause) && makeContextMenu(.standard).items.count == 4)
        resumeTemporaryPause()
        if let add = items.first(where: { $0.action == #selector(menuChangeException(_:)) }) { menuChangeException(add) }
        let excluded = makeContextMenu().items
        check("M15 当前应用被排除时可直接恢复", makeContextMenu(.standard).items.first?.action == #selector(menuChangeException(_:)))
        check("M06 添加前台应用后可移除例外且不显示重试", !excluded.contains { $0.action == #selector(menuRetry) }
              && excluded.contains { matches($0, L10n.format("exclusions.remove", "Editor"),
                                             "minus.circle", #selector(menuChangeException(_:))) })
        if let remove = excluded.first(where: { $0.action == #selector(menuChangeException(_:)) }) { menuChangeException(remove) }
        menuToggleEnabled()
        let off = makeContextMenu().items
        check("M07 主动暂停后只提供恢复，不显示计时子菜单或重试",
              session.excludedAppName == nil && matches(off.first, L10n.string("menu.resume"), "play.circle", #selector(menuToggleEnabled))
              && !off.contains { $0.submenu != nil || $0.action == #selector(menuRetry) })
        check("M16 关闭时普通菜单只提供恢复、设置和退出", makeContextMenu(.standard).items.count == 4
              && matches(makeContextMenu(.standard).items.first, L10n.string("menu.resume"), "play.circle", #selector(menuToggleEnabled)))
        setupMainMenu()
        let file = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == L10n.string("menu.file") }
        let windowActions = NSApp.windowsMenu?.items.compactMap(\.action) ?? []
        check("M17 文件菜单关闭当前窗口，窗口菜单支持最小化、缩放和前置",
              file?.items.first?.action == #selector(NSWindow.performClose(_:)) && file?.items.first?.keyEquivalent == "w"
              && windowActions.contains(#selector(NSWindow.performMiniaturize(_:)))
              && windowActions.contains(#selector(NSWindow.performZoom(_:)))
              && windowActions.contains(#selector(NSApplication.arrangeInFront(_:))))
        let about = NSApp.mainMenu?.items.first?.submenu?.items.first
        check("M08 应用菜单的关于项与右键菜单使用同一操作",
              about?.title == L10n.string("menu.about") && about?.action == #selector(menuOpenAbout) && about?.target === self)

        menuToggleEnabled()
        session.exclusions.isAllowlistMode = true
        func applyRule(title: String, symbol: String) -> Bool {
            guard let change = makeContextMenu().items.first(where: { $0.action == #selector(menuChangeException(_:)) }),
                  matches(change, L10n.format(title, "Editor"), symbol, #selector(menuChangeException(_:))) else {
                return false
            }
            menuChangeException(change)
            return true
        }
        check("M09 右键允许当前应用后白名单应包含它",
              applyRule(title: "exclusions.allow_named", symbol: "plus.circle") &&
              session.exclusions.applications.count == 1 && session.excludedAppName == nil)
        check("M10 右键停止当前应用后白名单应移除它",
              applyRule(title: "exclusions.disallow_named", symbol: "minus.circle") &&
              session.exclusions.applications.isEmpty && session.excludedAppName == "Editor")
    }
}
