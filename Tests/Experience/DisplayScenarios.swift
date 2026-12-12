import AppKit
import TopSwitchCore

@MainActor
func runDisplayScenarios(_ check: (String, Bool) -> Void) {
    func screen(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> ScreenDescriptor {
        let frame = CGRect(x: x, y: y, width: width, height: height)
        return ScreenDescriptor(cocoaFrame: frame, visibleFrame: frame)
    }
    func hit(_ screens: [ScreenDescriptor], _ x: CGFloat, _ y: CGFloat) -> Bool {
        MenuBarHitTester.isPointInMenuBar(CGPoint(x: x, y: y), regions: MenuBarHitTester.regions(from: screens))
    }

    let main = screen(0, 0, 1440, 900)
    check("D01 无屏幕时透传", !hit([], 0, 0))
    let left = [main, screen(-1920, 0, 1920, 1080)]
    check("D02 左侧高屏负坐标", hit(left, -1920, -180) && hit(left, -2, -157) && !hit(left, -960, -155))
    let stacked = [main, screen(0, -768, 1024, 768)]
    let topBottomRow = hit(stacked, 500, 899)
    check("D03 竖排上屏末行命中=\(topBottomRow)", !topBottomRow && hit(stacked, 500, 900))
    let offset = [main, screen(1440, 120, 1280, 800)]
    // x=1440 属于右屏，y=12 在右屏顶部以下 32 pt，左屏有无容差不应影响这里。
    let otherScreen = hit(offset, 1440, 12)
    check("D04 错位横排右屏正文命中=\(otherScreen)", !otherScreen && hit(offset, 1440, -19))
    let notch = ScreenDescriptor(cocoaFrame: main.cocoaFrame, visibleFrame: main.cocoaFrame, safeAreaTop: 37)
    check("D05 刘海与全屏", hit([notch], 200, 36) && !hit([notch], 200, 38)
          && hit([main], 200, 23) && !hit([main], 200, 25))
    let dock = ScreenDescriptor(cocoaFrame: main.cocoaFrame, visibleFrame: CGRect(x: 70, y: 85, width: 1370, height: 791))
    check("D06 Dock 不扩大顶部区域", hit([dock], 50, 12) && !hit([dock], 50, 54))

    var discrepancies = 0
    for count in 1...12 {
        let ids = (0..<count).map { Int64(500 - $0 * 13) }
        for (i, id) in ids.enumerated() {
            for direction in [SpaceDirection.left, .right] {
                let expected = (direction == .left ? i > 0 : i < count - 1)
                if SpaceBoundaryChecker.canMove(direction, currentSpaceID: id, spaceIDs: ids) != expected {
                    discrepancies += 1
                }
            }
        }
    }
    check("D07 桌面边界 156 组，偏差 \(discrepancies)", discrepancies == 0)
    check("D08 空列表和未知桌面", [SpaceDirection.left, .right].allSatisfy {
        !SpaceBoundaryChecker.canMove($0, currentSpaceID: 7, spaceIDs: [])
            && !SpaceBoundaryChecker.canMove($0, currentSpaceID: 7, spaceIDs: [1, 3, 5])
    })
    let regions = MenuBarHitTester.currentScreenRegions()
    let resolved = regions.filter { region in
        let r = region.menuBarQuartzRect
        let p = CGPoint(x: r.midX, y: r.minY)
        guard region.contains(quartzPoint: p),
              let spaces = SkyLightHotKeyBridge.shared.readDisplaySpaces(atQuartzPoint: p) else { return false }
        return spaces.spaceIDs.contains(spaces.currentSpaceID)
    }
    check("D09 本机只读查询 \(resolved.count)/\(regions.count) 块屏幕返回自洽列表",
          !regions.isEmpty && resolved.count == regions.count)
}
