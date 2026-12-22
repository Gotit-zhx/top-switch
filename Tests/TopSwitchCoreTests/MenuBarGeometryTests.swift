import CoreGraphics
import Testing

@testable import TopSwitchCore

@Suite("MenuBarGeometry")
struct MenuBarGeometryTests {
    private func screen(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> ScreenDescriptor {
        let frame = CGRect(x: x, y: y, width: width, height: height)
        return ScreenDescriptor(cocoaFrame: frame, visibleFrame: frame)
    }

    private func hit(_ screens: [ScreenDescriptor], _ x: CGFloat, _ y: CGFloat) -> Bool {
        MenuBarHitTester.isPointInMenuBar(CGPoint(x: x, y: y), regions: MenuBarHitTester.regions(from: screens))
    }

    @Test("Single standard screen and corners")
    func singleStandardScreenAndCorners() {
        let primary = ScreenDescriptor(
            cocoaFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
            safeAreaTop: 0,
            statusBarThickness: 24
        )
        let regions = MenuBarHitTester.regions(from: [primary])
        #expect(regions.count == 1)
        #expect(regions[0].menuBarQuartzRect == CGRect(x: 0, y: 0, width: 1440, height: 25))

        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 0, y: 0), regions: regions))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 720, y: 12), regions: regions))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 1440, y: 0), regions: regions))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 1440, y: 25), regions: regions))
        #expect(!MenuBarHitTester.isPointInMenuBar(CGPoint(x: 720, y: 26), regions: regions))
    }

    @Test("Notched MacBook screen and fullscreen space")
    func notchedMacBookAndFullscreen() {
        let notchedFullscreen = ScreenDescriptor(
            cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 37,
            statusBarThickness: 24
        )
        let regions = MenuBarHitTester.regions(from: [notchedFullscreen])
        #expect(regions[0].menuBarQuartzRect == CGRect(x: 0, y: 0, width: 1512, height: 37))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 800, y: 36), regions: regions))
        #expect(!MenuBarHitTester.isPointInMenuBar(CGPoint(x: 800, y: 39), regions: regions))

        let plainFullscreen = ScreenDescriptor(
            cocoaFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            safeAreaTop: 0,
            statusBarThickness: 24
        )
        let plainRegions = MenuBarHitTester.regions(from: [plainFullscreen])
        #expect(plainRegions[0].menuBarQuartzRect == CGRect(x: 0, y: 0, width: 1440, height: 24))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 200, y: 23), regions: plainRegions))
        #expect(!MenuBarHitTester.isPointInMenuBar(CGPoint(x: 200, y: 25), regions: plainRegions))
    }

    @Test("Multi-monitor horizontal, above, below, and offset seams (D01-D06, F10)")
    func multiMonitorLayoutsAndSeams() {
        let primary = screen(0, 0, 1440, 900)
        // D01: empty screens
        #expect(!hit([], 0, 0))

        // D02: taller monitor on the left with negative coordinates
        let leftTall = [primary, screen(-1920, 0, 1920, 1080)]
        #expect(hit(leftTall, -1920, -180))
        #expect(hit(leftTall, -2, -157))
        #expect(!hit(leftTall, -960, -155))

        // D03: vertically stacked screen below primary
        let stacked = [primary, screen(0, -768, 1024, 768)]
        #expect(!hit(stacked, 500, 899))
        #expect(hit(stacked, 500, 900))

        // D04: offset right screen body does not bleed into primary's menu bar
        let offsetRight = [primary, screen(1440, 120, 1280, 800)]
        #expect(!hit(offsetRight, 1440, 12))
        #expect(hit(offsetRight, 1440, -19))

        // D06: Dock insets do not expand top menu bar hit region
        let withDock = ScreenDescriptor(
            cocoaFrame: primary.cocoaFrame,
            visibleFrame: CGRect(x: 70, y: 85, width: 1370, height: 791)
        )
        #expect(hit([withDock], 50, 12))
        #expect(!hit([withDock], 50, 54))

        // F10: horizontal staggered seam half-point and far outer corner
        let staggered = [primary, screen(1440, -50, 1920, 900)]
        #expect(!hit(staggered, 1439.5, 60))
        #expect(hit(staggered, 1440, 60))
        #expect(hit(staggered, 3360, 50))
        #expect(hit(staggered, 1439.5, 0))

        // Screen placed above primary
        let above = ScreenDescriptor(
            cocoaFrame: CGRect(x: 0, y: 900, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 900, width: 1920, height: 1056),
            safeAreaTop: 0,
            statusBarThickness: 24
        )
        let aboveRegions = MenuBarHitTester.regions(from: [primary, above])
        #expect(aboveRegions[1].menuBarQuartzRect == CGRect(x: 0, y: -1080, width: 1920, height: 24))
        #expect(MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: -1070), regions: aboveRegions))
        #expect(!MenuBarHitTester.isPointInMenuBar(CGPoint(x: 500, y: -1040), regions: aboveRegions))
    }
}
