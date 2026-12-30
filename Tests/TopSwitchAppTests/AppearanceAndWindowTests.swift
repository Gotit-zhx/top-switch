import AppKit
import Foundation
import SwiftUI
import Testing

@testable import TopSwitchApp
@testable import TopSwitchCore

private struct IconComparisonView: View {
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

extension TopSwitchAppSuite {
    @MainActor
    @Suite("Appearance and SettingsWindow", .serialized)
    struct AppearanceAndWindowTests {
        private func statusMask(_ icon: StatusItemIcon, scale: Int) -> [UInt8]? {
            let image = icon.image
            let bounds = CGRect(origin: .zero, size: image.size)
            let width = Int(bounds.width) * scale
            let height = Int(bounds.height) * scale
            guard
                let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                ), let context = NSGraphicsContext(bitmapImageRep: bitmap)
            else { return nil }
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = context
            context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            context.cgContext.clear(bounds)
            image.draw(in: bounds)
            var alpha: [UInt8] = []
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

        private func performKeys(_ view: some View, _ keys: [(String, UInt16, NSEvent.ModifierFlags)]) {
            let host = NSHostingController(rootView: view)
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: host.view.fittingSize),
                styleMask: [.titled, .closable], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentViewController = host
            defer { window.contentViewController = nil }
            host.view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            for (chars, code, flags) in keys {
                guard
                    let event = NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil, characters: chars, charactersIgnoringModifiers: chars,
                        isARepeat: false, keyCode: code
                    )
                else { continue }
                _ = window.performKeyEquivalent(with: event)
                RunLoop.main.run(until: Date().addingTimeInterval(0.15))
            }
        }

        @Test("Toolbar tabs, language refresh, icons, high contrast, and auto-resizing window (H01-H27)")
        func appearanceAndAutoResizingWindow() throws {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("appearance")
            let oldLanguage = L10n.preferredLanguageOverride
            defer {
                defaults.removePersistentDomain(forName: suite)
                L10n.preferredLanguageOverride = oldLanguage
            }

            let settings = TopSwitchSettings(userDefaults: defaults)
            settings.appLanguage = "zh-Hans"
            settings.applyLanguagePreference()
            let login = LaunchAtLoginManager(service: MockLoginService())
            let state = AppState(
                settings: settings,
                launchAtLogin: login,
                session: SwitchingSession(defaults: defaults),
                navigationDefaults: defaults
            )
            let controller = SettingsWindowController(appState: state)
            let window = controller.settingsWindow
            defer { controller.closeAndRelease() }

            let toolbar = try #require(window.toolbar)
            #expect(
                window.toolbarStyle == .preference && toolbar.displayMode == .iconAndLabel
                    && !toolbar.allowsUserCustomization)
            #expect(toolbar.items.map { $0.itemIdentifier.rawValue } == SettingsTab.toolbarTabs.map(\.rawValue))

            func selected(_ tab: SettingsTab) -> Bool {
                state.navigation.selectedTab == tab
                    && toolbar.selectedItemIdentifier?.rawValue == tab.toolbarRepresentative.rawValue
                    && window.title == tab.windowTitle
            }

            // H02-H04, H25-H27
            #expect(selected(.spaces))
            for (tab, item) in zip(SettingsTab.toolbarTabs, toolbar.items) {
                let action = try #require(item.action)
                #expect(item.isEnabled && item.image != nil)
                #expect(NSApp.sendAction(action, to: item.target, from: item))
                RunLoop.main.run(until: Date().addingTimeInterval(0.06))
                #expect(selected(tab))
            }
            #expect(selected(.about) && SettingsTab.about.symbol == "info.circle")
            #expect(SettingsNavigationState(defaults: defaults).selectedTab == .about)

            state.navigation.selectedTab = .sensitivity
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            #expect(selected(.sensitivity) && SettingsNavigationState(defaults: defaults).selectedTab == .sensitivity)

            state.navigation.selectedTab = .checks
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            #expect(selected(.checks) && state.navigation.checksOrigin == .sensitivity)
            #expect(SettingsNavigationState(defaults: defaults).selectedTab == .sensitivity)

            performKeys(SwitchingChecks(state: state).frame(width: 560, height: 320), [("[", 33, .command)])
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            #expect(selected(.sensitivity))

            state.navigation.selectedTab = .spaces
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            let panel = state.navigation.showingDirections(for: .spaces)
            panel.wrappedValue = true
            let presented = panel.wrappedValue
            state.navigation.selectedTab = .appSwitch
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            #expect(presented && !panel.wrappedValue && selected(.appSwitch))
            #expect(window.title == L10n.string("tab.switching"))
            #expect(SettingsNavigationState(defaults: defaults).selectedTab == .spaces)

            // H05: language update refreshes window title and toolbar labels
            state.navigation.selectedTab = .sensitivity
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            let oldTitle = window.title
            settings.appLanguage = "en"
            settings.applyLanguagePreference()
            controller.refreshForLanguageChange()
            RunLoop.main.run(until: Date().addingTimeInterval(0.06))
            #expect(selected(.sensitivity) && oldTitle != window.title)
            for (tab, item) in zip(SettingsTab.toolbarTabs, toolbar.items) {
                #expect(item.label == tab.toolbarTitle && item.toolTip == tab.windowTitle)
                #expect(item.image?.accessibilityDescription == tab.windowTitle)
            }

            // H06-H08: status bar template icons at 1x & 2x
            let icons = StatusItemIcon.allCases
            #expect(
                icons.count == 3
                    && icons.allSatisfy { $0.image.isTemplate && $0.image.size == CGSize(width: 22, height: 18) })
            for scale in [1, 2] {
                let masks = icons.compactMap { statusMask($0, scale: scale) }
                #expect(Set(masks).count == icons.count)
            }

            // H11-H17, H24: onboarding appearance, contrast, enter key, and localized dimensions
            state.isAccessibilityTrusted = true
            state.isEventTapRunning = true
            let previewWindow = NSWindow(
                contentRect: CGRect(origin: .zero, size: PermissionSheetView.size),
                styleMask: [.titled, .closable], backing: .buffered, defer: false
            )
            previewWindow.isReleasedWhenClosed = false
            let permission = PermissionOnboardingViewModel()
            let welcome = PermissionSheetView(viewModel: permission)
            let host = NSHostingController(rootView: welcome.background(Color(nsColor: .windowBackgroundColor)))
            previewWindow.contentViewController = host
            defer {
                previewWindow.contentViewController = nil
                previewWindow.close()
            }

            func paint(_ view: NSView) -> NSBitmapImageRep? {
                view.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.12))
                guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                return bitmap
            }
            func matchesAppearance(_ name: NSAppearance.Name, dark: Bool) -> Bool {
                previewWindow.appearance = NSAppearance(named: name)
                guard let bitmap = paint(host.view), selected(.sensitivity),
                    host.view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == name,
                    let color = bitmap.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB)
                else { return false }
                return color.alphaComponent > 0.95 && (dark ? color.greenComponent < 0.45 : color.greenComponent > 0.65)
            }
            #expect(matchesAppearance(.aqua, dark: false))
            #expect(matchesAppearance(.darkAqua, dark: true))
            #expect(matchesAppearance(.aqua, dark: false))

            func contrastDrawing(dark: Bool) -> Bool {
                func content(_ increased: Bool) -> some View {
                    let prefs = InterfaceDisplay(highContrast: increased, reduceTransparency: true, reduceMotion: true)
                    return welcome.environment(\.interfaceDisplay, prefs).background(Color(nsColor: .magenta))
                }
                previewWindow.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let preview = NSHostingController(rootView: content(false))
                previewWindow.contentViewController = preview
                guard let regular = paint(preview.view) else { return false }
                preview.rootView = content(true)
                guard let high = paint(preview.view),
                    let corner = high.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB),
                    abs(corner.redComponent - corner.greenComponent) < 0.05,
                    dark ? corner.greenComponent < 0.45 : corner.greenComponent > 0.65,
                    regular.pixelsWide == high.pixelsWide, regular.pixelsHigh == high.pixelsHigh
                else { return false }
                var stronger = 0
                for y in stride(from: 0, to: high.pixelsHigh, by: 2) {
                    for x in stride(from: 0, to: high.pixelsWide, by: 2) {
                        guard let a = regular.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                            let b = high.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                        else { continue }
                        if (b.greenComponent - a.greenComponent) * (dark ? 1 : -1) > 0.1 { stronger += 1 }
                        if stronger >= 20 { return true }
                    }
                }
                return false
            }
            #expect(contrastDrawing(dark: false))
            #expect(contrastDrawing(dark: true))

            var authorize = 0
            permission.onOpenSystemSettings = { authorize += 1 }
            performKeys(welcome, [("\r", 36, [])])
            #expect(authorize == 1)

            for lang in ["zh-Hans", "en"] {
                settings.appLanguage = lang
                settings.applyLanguagePreference()
                #expect(
                    NSHostingView(rootView: PermissionSheetView(viewModel: permission)).fittingSize
                        == PermissionSheetView.size)
            }

            // H18-H19: auto-sizing across tabs, dynamic exclusions growth/shrink, and manual width retention
            if let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
                window.setFrameTopLeftPoint(NSPoint(x: visible.minX + 80, y: visible.maxY - 40))
            }
            state.navigation.selectedTab = .about
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let compact = window.frame
            state.navigation.selectedTab = .general
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let expanded = window.frame
            #expect(abs(expanded.width - compact.width) < 1)
            #expect(expanded.height > compact.height + 40)
            #expect(abs(expanded.maxY - compact.maxY) < 1)

            state.navigation.selectedTab = .exclusions
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let emptyExclusions = window.frame.height
            for i in 1...4 {
                state.session.exclusions.updateFrontmost(bundleID: "org.test.app\(i)", name: "Test App \(i)")
                state.session.exclusions.applyCurrentAction()
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let filledExclusions = window.frame.height
            state.session.exclusions.reset()
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let clearedExclusions = window.frame.height
            #expect(filledExclusions > emptyExclusions + 60)
            #expect(clearedExclusions < filledExclusions - 40)

            window.setContentSize(CGSize(width: 720, height: window.contentRect(forFrameRect: window.frame).height))
            window.handleLiveResizeEnded()
            state.navigation.selectedTab = .about
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            #expect(abs(window.contentRect(forFrameRect: window.frame).width - 720) < 1)
            #expect(abs(window.frame.height - compact.height) < 10)

            // Manual height lock preserved while content >= manualHeight, auto-shrinks when content becomes shorter
            window.handleReportedHeight(410)
            window.fitContentNow()
            window.setContentSize(NSSize(width: 620, height: 300))
            window.handleLiveResizeEnded()
            window.handleReportedHeight(188, from: .general)
            window.handleReportedHeight(400)
            window.fitContentNow()
            #expect(abs(window.contentRect(forFrameRect: window.frame).height - 300) <= 1.0)
            window.handleReportedHeight(215)
            window.fitContentNow()
            #expect(abs(window.contentRect(forFrameRect: window.frame).height - 215) <= 1.0)

            // H20-H22: status bar icon mapping
            #expect(
                [SwitchingStatus.active, .spacesOnly, .appsOnly, .checking].allSatisfy { $0.menuBarIcon == .active })
            #expect(
                [SwitchingStatus.paused, .timedPause, .excluded, .noActions].allSatisfy { $0.menuBarIcon == .paused })
            #expect(SwitchingStatus.needsPermission.menuBarIcon == nil)
            #expect([SwitchingStatus.stopped, .conflict, .spaceIssue].allSatisfy { $0.menuBarIcon == .attention })
        }

        @Test("Offscreen interface layout check across tabs and optional screenshot export (V01-V11)")
        func interfaceLayoutAndOptionalScreenshots() throws {
            AppTestHarness.ensureApplication()
            let (suite, defaults) = AppTestHarness.makeSuite("views")
            let previousLanguage = L10n.preferredLanguageOverride
            defer {
                defaults.removePersistentDomain(forName: suite)
                L10n.preferredLanguageOverride = previousLanguage
            }

            let screenshotDir = ProcessInfo.processInfo.environment["TOPSWITCH_QA_SCREENSHOTS"]
                .map { URL(fileURLWithPath: $0, isDirectory: true) }
            if let screenshotDir {
                try FileManager.default.createDirectory(at: screenshotDir, withIntermediateDirectories: true)
            }

            let settings = TopSwitchSettings(userDefaults: defaults)
            settings.applyLanguagePreference()
            let login = LaunchAtLoginManager(service: MockLoginService())
            let now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) ?? Date()
            let session = SwitchingSession(defaults: defaults, clock: { now })
            let state = AppState(
                settings: settings, launchAtLogin: login, session: session, navigationDefaults: defaults)
            state.shortcutRecorder.attach(settings: settings, onSuspendGlobalHotKey: nil)
            state.isAccessibilityTrusted = true
            state.isEventTapRunning = true

            func saveIfRequested(_ host: NSView, _ name: String) throws {
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.06))
                host.layoutSubtreeIfNeeded()
                guard let screenshotDir else { return }
                guard !host.bounds.isEmpty, let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                host.cacheDisplay(in: host.bounds, to: bitmap)
                guard let data = bitmap.representation(using: .png, properties: [:]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: screenshotDir.appendingPathComponent(name + ".png"))
            }

            func formScroller(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                for child in view.subviews {
                    if let scroll = formScroller(child) { return scroll }
                }
                return nil
            }

            func captureSettings(_ tab: SettingsTab, _ name: String, dark: Bool = false) throws {
                state.navigation.selectedTab = tab
                let controller = SettingsWindowController(appState: state)
                let window = controller.settingsWindow
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                defer { controller.closeAndRelease() }
                var previous = window.frame
                var stable = 0
                for _ in 0..<10 {
                    window.layoutIfNeeded()
                    window.contentView?.layoutSubtreeIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.06))
                    window.fitContentNow()
                    let current = window.frame
                    if abs(current.width - previous.width) < 0.5 && abs(current.height - previous.height) < 0.5 {
                        stable += 1
                        if stable >= 2 { break }
                    } else {
                        stable = 0
                        previous = current
                    }
                }
                let host = try #require(window.contentView)
                try saveIfRequested(host.superview ?? host, name)
                if let scroll = formScroller(host), let document = scroll.documentView {
                    let overflow = document.frame.height - scroll.contentView.bounds.height
                    let contentH = window.contentRect(forFrameRect: window.frame).height
                    if contentH < SettingsWindow.maximumAutoHeight - 1 {
                        #expect(
                            overflow <= 2,
                            "\(name) overflow=\(overflow)pt (doc=\(document.frame.height), clip=\(scroll.contentView.bounds.height))"
                        )
                    }
                }
            }

            let visualTabs: [SettingsTab] = SettingsTab.toolbarTabs + [.checks]
            for language in ["en", "zh-Hans"] {
                settings.appLanguage = language
                settings.applyLanguagePreference()
                for tab in visualTabs {
                    try captureSettings(tab, "V01-\(language)-\(tab.rawValue)", dark: language == "en")
                }
            }
            if screenshotDir != nil {
                let iconHost = NSHostingController(rootView: IconComparisonView())
                let iconWin = NSWindow(
                    contentRect: CGRect(origin: .zero, size: iconHost.view.fittingSize),
                    styleMask: [.titled, .closable], backing: .buffered, defer: false
                )
                iconWin.isReleasedWhenClosed = false
                iconWin.contentViewController = iconHost
                defer {
                    iconWin.contentViewController = nil
                    iconWin.close()
                }
                try saveIfRequested(iconHost.view, "V11-icons")
            }
        }
    }
}
