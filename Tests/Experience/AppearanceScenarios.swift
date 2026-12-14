import AppKit
import SwiftUI
import TopSwitchCore

/// 让 AppKit 在隔离的内存位图上绘制真实模板，保留 1x 与 2x 的抗锯齿差异。
@MainActor
private func statusMask(_ icon: StatusItemIcon, scale: Int) -> [UInt8]? {
    let image = icon.image
    let bounds = CGRect(origin: .zero, size: image.size)
    let width = Int(bounds.width) * scale
    let height = Int(bounds.height) * scale
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    context.cgContext.clear(bounds)
    image.draw(in: bounds)
    var alpha = [UInt8]()
    for y in 0..<height {
        for x in 0..<width {
            guard let pixel = bitmap.colorAt(x: x, y: y) else { return nil }
            let ink = pixel.alphaComponent
            if (y == 0 || y == height - 1 || x == 0 || x == width - 1) && ink > 0.55 { return nil }
            alpha.append(UInt8(ink * 255))
        }
    }
    return alpha.contains(where: { $0 > 200 }) ? alpha : nil
}

@MainActor
private func performKeys(_ view: some View, _ keys: [(String, UInt16, NSEvent.ModifierFlags)]) {
    let host = NSHostingController(rootView: view)
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.view.fittingSize),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.contentViewController = host
    defer { window.contentViewController = nil }
    host.view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.08))
    for (chars, code, flags) in keys {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil,
                                           characters: chars, charactersIgnoringModifiers: chars,
                                           isARepeat: false, keyCode: code) else { continue }
        _ = window.performKeyEquivalent(with: event)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    }
}

@MainActor
func runAppearanceScenarios(_ check: (String, Bool) -> Void) {
    let suite = "com.topswitch.qa.appearance.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    let oldLanguage = L10n.preferredLanguageOverride
    defer {
        defaults.removePersistentDomain(forName: suite)
        L10n.preferredLanguageOverride = oldLanguage
    }
    let settings = TopSwitchSettings(userDefaults: defaults, syncsGlobalLanguage: true)
    settings.appLanguage = "zh-Hans"
    let login = LaunchAtLoginManager()
    let state = AppState(settings: settings, launchAtLogin: login, session: SwitchingSession(defaults: defaults),
                         navigationDefaults: defaults)
    let settingsView = SettingsWindowView(appState: state, settings: settings, launchAtLogin: login,
                                          navigation: state.navigation, recorder: state.shortcutRecorder)
    let window = SettingsWindow(view: settingsView)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let toolbar = window.toolbar!
    check("H01 独立设置工具栏显示图文且布局固定", window.toolbarStyle == .preference &&
          toolbar.displayMode == .iconAndLabel && !toolbar.allowsUserCustomization &&
          toolbar.items.map { $0.itemIdentifier.rawValue } == SettingsTab.toolbarTabs.map(\.rawValue))
    func selected(_ tab: SettingsTab) -> Bool {
        let expectedTitle = tab.windowTitle
        return state.navigation.selectedTab == tab && toolbar.selectedItemIdentifier?.rawValue == tab.toolbarRepresentative.rawValue &&
        window.title == expectedTitle
    }
    check("H02 初次打开默认选中切换行为", selected(.spaces))
    let works = zip(SettingsTab.toolbarTabs, toolbar.items).allSatisfy { tab, item in
        guard let action = item.action, item.isEnabled, item.image != nil else { return false }
        let ok = NSApp.sendAction(action, to: item.target, from: item)
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        return ok && selected(tab)
    }
    check("H03 点击每个工具栏项同步页签和窗口标题，最后一项为关于",
          works && selected(.about) && SettingsTab.about.symbol == "info.circle" &&
          SettingsNavigationState(defaults: defaults).selectedTab == .about)
    state.navigation.selectedTab = .sensitivity
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    check("H04 从试用链接跳转和重新打开都保留灵敏度页",
          selected(.sensitivity) && SettingsNavigationState(defaults: defaults).selectedTab == .sensitivity)
    state.navigation.selectedTab = .checks
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    check("H25 诊断可返回来源，关窗后仍恢复原页",
          selected(.checks) && state.navigation.checksOrigin == .sensitivity &&
          SettingsNavigationState(defaults: defaults).selectedTab == .sensitivity)
    performKeys(SwitchingChecks(state: state, settings: settings).frame(width: 560, height: 320), [("[", 33, .command)])
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    check("H27 切换检查可用键盘返回来源页", selected(.sensitivity))
    state.navigation.selectedTab = .spaces
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    let panel = state.navigation.showingDirections(for: .spaces)
    panel.wrappedValue = true
    let presented = panel.wrappedValue
    state.navigation.selectedTab = .appSwitch
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    check("H26 切页收起方向面板，旧应用入口与合并页标题一致",
          presented && !panel.wrappedValue && selected(.appSwitch) &&
          window.title == L10n.string("tab.switching") &&
          SettingsNavigationState(defaults: defaults).selectedTab == .spaces)
    state.navigation.selectedTab = .sensitivity
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    let oldTitle = window.title
    settings.appLanguage = "en"
    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
    window.refreshLabels()
    check("H05 原窗口切换语言后保留选中项并更新标题、图标和说明", selected(.sensitivity) && oldTitle != window.title &&
          zip(SettingsTab.toolbarTabs, toolbar.items).allSatisfy { tab, item in
              item.label == tab.toolbarTitle && item.toolTip == tab.windowTitle && item.image?.accessibilityDescription == tab.windowTitle
          })
    let icons = StatusItemIcon.allCases
    check("H06 三种菜单栏状态使用相同尺寸的可着色模板", icons.count == 3 &&
          icons.allSatisfy { $0.image.isTemplate && $0.image.size == CGSize(width: 22, height: 18) })
    for scale in [1, 2] {
        let masks = icons.compactMap { statusMask($0, scale: scale) }
        check("H0\(scale + 6) 菜单栏图标 \(scale)x 可见、形状各异且边缘无实线裁切", Set(masks).count == icons.count)
    }
    func hasScales(_ image: NSImage) -> Bool {
        [16, 32, 128, 256, 512].allSatisfy { points in
            [1, 2].allSatisfy { scale in
                image.representations.contains { $0.size == CGSize(width: points, height: points) &&
                    $0.pixelsWide == points * scale && $0.pixelsHigh == points * scale }
            }
        }
    }
    let light = AppBrandIconView.image(for: .light)
    let dark = AppBrandIconView.image(for: .dark)
    check("H09 浅色和深色应用图标各有五组普通和 Retina 资源",
          hasScales(light) && hasScales(dark) && light.tiffRepresentation != dark.tiffRepresentation)
    let mono = Bundle.main.url(forResource: "AppIconMono", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    check("H10 单色模板包含全部倍率", mono.map(hasScales) == true)

    state.isAccessibilityTrusted = true
    state.isEventTapRunning = true
    let previewWindow = NSWindow(contentRect: CGRect(origin: .zero, size: PermissionSheetView.size),
                                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
    let permission = PermissionOnboardingViewModel()
    let welcome = PermissionSheetView(viewModel: permission)
    let host = NSHostingController(rootView: welcome.background(Color(nsColor: .windowBackgroundColor)))
    previewWindow.contentViewController = host
    defer { previewWindow.contentViewController = nil; previewWindow.close() }

    // macOS may normalize high-contrast NSAppearance names to Aqua outside a desktop session.
    // Exercise the actual window appearance and the SwiftUI display preferences independently.
    func paint(_ view: NSView) -> NSBitmapImageRep? {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }
    func matches(_ name: NSAppearance.Name, dark: Bool) -> Bool {
        previewWindow.appearance = NSAppearance(named: name)
        guard let bitmap = paint(host.view), selected(.sensitivity),
              host.view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == name,
              let color = bitmap.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB) else { return false }
        return color.alphaComponent > 0.95 && (dark ? color.greenComponent < 0.45 : color.greenComponent > 0.65)
    }
    check("H11 欢迎页浅色外观", matches(.aqua, dark: false))
    check("H12 同窗切入深色", matches(.darkAqua, dark: true))
    check("H13 同窗恢复浅色", matches(.aqua, dark: false))
    func contrastDrawing(dark: Bool) -> Bool {
        func content(_ increased: Bool) -> some View {
            let preferences = InterfaceDisplay(highContrast: increased, reduceTransparency: true, reduceMotion: true)
            return welcome.environment(\.interfaceDisplay, preferences).background(Color(nsColor: .magenta))
        }
        previewWindow.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        // A solid window background should mask the magenta backing even at an empty corner.
        let preview = NSHostingController(rootView: content(false))
        previewWindow.contentViewController = preview
        guard let regular = paint(preview.view) else { return false }
        preview.rootView = content(true)
        guard let high = paint(preview.view),
              let corner = high.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB),
              abs(corner.redComponent - corner.greenComponent) < 0.05,
              dark ? corner.greenComponent < 0.45 : corner.greenComponent > 0.65,
              regular.pixelsWide == high.pixelsWide, regular.pixelsHigh == high.pixelsHigh else { return false }
        // The secondary text should pick up primary ink when contrast increases.
        var stronger = 0
        for y in stride(from: 0, to: high.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: high.pixelsWide, by: 2) {
                guard let a = regular.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      let b = high.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if (b.greenComponent - a.greenComponent) * (dark ? 1 : -1) > 0.1 { stronger += 1 }
                if stronger >= 20 { return true }
            }
        }
        return false
    }
    check("H14 浅色引导增强对比度时字色加深并遮挡背板", contrastDrawing(dark: false))
    check("H15 深色引导增强对比度时字色提亮并遮挡背板", contrastDrawing(dark: true))
    var authorize = 0
    permission.onOpenSystemSettings = { authorize += 1 }
    performKeys(welcome, [("\r", 36, [])])
    check("H17 欢迎页回车只请求一次授权", authorize == 1)
    check("H24 中英文授权引导尺寸一致", ["zh-Hans", "en"].allSatisfy { language in
        settings.appLanguage = language
        return NSHostingView(rootView: PermissionSheetView(viewModel: permission)).fittingSize == PermissionSheetView.size
    })

    if let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
        window.setFrameTopLeftPoint(NSPoint(x: visible.minX + 80, y: visible.maxY - 40))
    }
    state.navigation.selectedTab = .about
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    let compact = window.frame
    state.navigation.selectedTab = .general
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    let expanded = window.frame
    check("H18 切换页签按真实内容高度自动上下放缩且保持顶边和宽度稳定",
          abs(expanded.width - compact.width) < 1 && expanded.height > compact.height + 40 &&
          abs(expanded.maxY - compact.maxY) < 1)
    state.navigation.selectedTab = .exclusions
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    let emptyExclusions = window.frame.height
    for i in 1...4 {
        state.session.exclusions.updateFrontmost(bundleID: "org.test.app\(i)", name: "Test App \(i)")
        state.session.exclusions.addCurrent()
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    let filledExclusions = window.frame.height
    state.session.exclusions.reset()
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    let clearedExclusions = window.frame.height
    let dynamicHeightOk = filledExclusions > emptyExclusions + 60 && clearedExclusions < filledExclusions - 40
    window.setContentSize(CGSize(width: 720, height: window.contentRect(forFrameRect: window.frame).height))
    window.handleLiveResizeEnded()
    state.navigation.selectedTab = .about
    RunLoop.main.run(until: Date().addingTimeInterval(0.16))
    check("H19 增删内容自动上下放缩，手调宽度跨页保留并重算真实高度",
          dynamicHeightOk && abs(window.contentRect(forFrameRect: window.frame).width - 720) < 1 &&
          abs(window.frame.height - compact.height) < 10)

    check("H20 运行、单功能和检查中的图标保持滚轮",
          [SwitchingStatus.active, .spacesOnly, .appsOnly, .checking].allSatisfy { $0.menuBarIcon == .active })
    check("H21 手动、计时、例外和两项全关均显示暂停符号",
          [SwitchingStatus.paused, .timedPause, .excluded, .noActions].allSatisfy { $0.menuBarIcon == .paused })
    check("H22 未授权不显示图标，监听失败、按键冲突和桌面异常显示提醒符号",
          SwitchingStatus.needsPermission.menuBarIcon == nil &&
          [SwitchingStatus.stopped, .conflict, .spaceIssue].allSatisfy { $0.menuBarIcon == .attention })
}
