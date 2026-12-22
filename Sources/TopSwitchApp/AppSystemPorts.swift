import AppKit
import CoreGraphics
import Foundation
import TopSwitchCore

/// 应用层操作系统边界注入端口（供生产代码与单元测试无缝切换，杜绝源码 `sed` 改写）
@MainActor
struct AppSystemPorts {
    var makeEventTap: @MainActor (TopSwitchSettings) -> any EventTapControlling
    var isAccessibilityTrusted: @Sendable () -> Bool
    var makeHotKeyMonitor: @MainActor (@escaping @MainActor () -> Void) -> any HotKeyRegistering
    var makeLoginService: @MainActor () -> any LoginServiceProviding
    var terminateApp: @MainActor () -> Void
    var activateApp: @MainActor () -> Void
    var presentWindow: @MainActor (NSWindow, Bool) -> Void
    var sessionInfo: @MainActor () -> [String: Any]?
    var frontmostApplication: @MainActor () -> NSRunningApplication?
    var screenRegions: @MainActor () -> [ScreenMenuBarRegion]
    var screensHaveSeparateSpaces: @MainActor () -> Bool

    static var live: AppSystemPorts {
        AppSystemPorts(
            makeEventTap: { EventTapService(settings: $0) },
            isAccessibilityTrusted: { EventTapService.isAccessibilityTrusted() },
            makeHotKeyMonitor: { GlobalHotKeyMonitor(onTrigger: $0) },
            makeLoginService: { LiveLoginService() },
            terminateApp: { NSApp.terminate(nil) },
            activateApp: { NSApp.activate(ignoringOtherApps: true) },
            presentWindow: { window, activate in
                if activate {
                    NSApp.activate(ignoringOtherApps: true)
                    window.makeKeyAndOrderFront(nil)
                } else {
                    window.orderFront(nil)
                }
            },
            sessionInfo: { CGSessionCopyCurrentDictionary() as? [String: Any] },
            frontmostApplication: { NSWorkspace.shared.frontmostApplication },
            screenRegions: { MenuBarHitTester.currentScreenRegions() },
            screensHaveSeparateSpaces: { NSScreen.screensHaveSeparateSpaces }
        )
    }
}
