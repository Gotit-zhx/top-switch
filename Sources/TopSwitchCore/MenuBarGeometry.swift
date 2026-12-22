import AppKit
import CoreGraphics
import Foundation

/// 单块显示器的 Cocoa 几何描述符（纯值类型，便于单元测试）
public struct ScreenDescriptor: Equatable, Sendable {
    /// 显示器完整 Cocoa 矩形
    public let cocoaFrame: CGRect
    /// 显示器可见工作区矩形
    public let visibleFrame: CGRect
    /// 刘海屏顶部安全区域高度
    public let safeAreaTop: CGFloat
    /// 系统状态栏厚度
    public let statusBarThickness: CGFloat

    /// 初始化显示器几何描述符
    public init(
        cocoaFrame: CGRect,
        visibleFrame: CGRect,
        safeAreaTop: CGFloat = 0,
        statusBarThickness: CGFloat = MenuBarHitTester.minimumMenuBarHeight
    ) {
        self.cocoaFrame = cocoaFrame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.statusBarThickness = statusBarThickness
    }
}

/// 单块显示器顶部菜单栏在 Quartz 全局坐标系（主屏左上角为原点，+Y 向下）中的矩形区域
public struct ScreenMenuBarRegion: Equatable, Sendable {
    /// 菜单栏在 Quartz 坐标系下的矩形区域
    public let menuBarQuartzRect: CGRect
    fileprivate let screenQuartzRect: CGRect?

    /// 初始化菜单栏区域描述符
    public init(menuBarQuartzRect: CGRect, screenQuartzRect: CGRect? = nil) {
        self.menuBarQuartzRect = menuBarQuartzRect
        self.screenQuartzRect = screenQuartzRect
    }

    /// 含边角像素容差的命中判断，确保主/副屏最左上角与最右上角边缘均可触发
    public func contains(quartzPoint point: CGPoint) -> Bool {
        point.x >= menuBarQuartzRect.minX - 0.5
            && point.x <= menuBarQuartzRect.maxX + 0.5
            && point.y >= menuBarQuartzRect.minY - 1.0
            && point.y <= menuBarQuartzRect.maxY
    }
}

/// 多显示器菜单栏区域计算与命中检测器
public enum MenuBarHitTester {
    /// 最小兜底菜单栏高度（pt），确保全屏空间或自动隐藏菜单栏呼出时顶部区域仍可触发
    public static let minimumMenuBarHeight: CGFloat = 24.0

    /// 将 Cocoa 屏幕列表（index 0 为主屏）转换为 Quartz 坐标系下的顶部菜单栏矩形集合
    public static func regions(from screens: [ScreenDescriptor]) -> [ScreenMenuBarRegion] {
        guard let primary = screens.first else {
            return []
        }

        let primaryHeight = primary.cocoaFrame.height

        return screens.map { screen in
            let visibleTopInset = max(0, screen.cocoaFrame.maxY - screen.visibleFrame.maxY)
            let menuBarHeight = max(
                visibleTopInset,
                max(screen.safeAreaTop, max(screen.statusBarThickness, minimumMenuBarHeight))
            )
            let quartzMinX = screen.cocoaFrame.minX
            let quartzMinY = primaryHeight - screen.cocoaFrame.maxY

            let rect = CGRect(
                x: quartzMinX,
                y: quartzMinY,
                width: screen.cocoaFrame.width,
                height: menuBarHeight
            )
            let bounds = CGRect(origin: rect.origin, size: screen.cocoaFrame.size)
            return ScreenMenuBarRegion(menuBarQuartzRect: rect, screenQuartzRect: bounds)
        }
    }

    /// 判断 Quartz 全局坐标点是否位于任意显示器的顶部菜单栏内（纯索引循环，零闭包/零堆分配）
    @inline(__always)
    public static func isPointInMenuBar(_ point: CGPoint, regions: [ScreenMenuBarRegion]) -> Bool {
        let count = regions.count
        // 相邻屏以半开区间确定光标归属，不能让另一块屏的边角容差覆盖当前屏正文。
        if count > 1 {
            var index = 0
            while index < count {
                let region = regions[index]
                if let bounds = region.screenQuartzRect, bounds.contains(point) {
                    return region.contains(quartzPoint: point)
                }
                index &+= 1
            }
        }
        var index = 0
        while index < count {
            if regions[index].contains(quartzPoint: point) {
                return true
            }
            index &+= 1
        }
        return false
    }

    /// 在主线程读取当前系统所有显示器的菜单栏区域，并同步多屏独立空间策略
    @MainActor
    public static func currentScreenRegions() -> [ScreenMenuBarRegion] {
        SkyLightHotKeyBridge.updateScreensHaveSeparateSpaces(NSScreen.screensHaveSeparateSpaces)
        let thickness = NSStatusBar.system.thickness
        let descriptors = NSScreen.screens.map { screen in
            ScreenDescriptor(
                cocoaFrame: screen.frame,
                visibleFrame: screen.visibleFrame,
                safeAreaTop: screen.safeAreaInsets.top,
                statusBarThickness: thickness
            )
        }
        return regions(from: descriptors)
    }
}
