import CoreGraphics
import Foundation

/// TopSwitch 统一设计系统常量（与姐妹应用保持一致的间距、圆角、动效与窗口规范）
enum DesignTokens {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let standard: CGFloat = 10
        static let lg: CGFloat = 12
        static let xl: CGFloat = 14
        static let xxl: CGFloat = 16
        static let section: CGFloat = 20
    }

    enum Row {
        static let iconSize: CGFloat = 22
        static let iconSpacing: CGFloat = 10
        static let indent: CGFloat = 32
        static let verticalPadding: CGFloat = 2
        static let minHeight: CGFloat = 34
    }

    enum Radius {
        static let control: CGFloat = 8
        static let card: CGFloat = 10
        static let sheet: CGFloat = 12
        static let panel: CGFloat = 16
    }

    enum Animation {
        static let fast: Double = 0.12
        static let quick: Double = 0.14
        static let standard: Double = 0.16
        static let smooth: Double = 0.18
    }

    enum Opacity {
        static let subtleBorder: Double = 0.12
        static let highContrastBorder: Double = 0.5
        static let dragDim: Double = 0.38
        static let highlight: Double = 0.13
    }

    enum Window {
        static let settingsDefaultWidth: CGFloat = 620
        static let settingsMinWidth: CGFloat = 580
        static let settingsMinHeight: CGFloat = 160
        static let settingsMaxAutoHeight: CGFloat = 580
        static let onboardingWidth: CGFloat = 424
        static let onboardingHeight: CGFloat = 386
    }

    /// 品牌图标调色板（与 `scripts/generate_icon.swift` 保持单一数据源同步）
    enum BrandPalette {
        static func srgb(_ hex: Int, alpha: CGFloat = 1.0) -> CGColor {
            CGColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha
            )
        }

        static func tileColors(isDark: Bool) -> [CGColor] {
            isDark
                ? [srgb(0x222936), srgb(0x111623), srgb(0x090E18)]
                : [srgb(0x25C1FF), srgb(0x087BFF), srgb(0x174AEF)]
        }

        static func topGlowColors(isDark: Bool) -> [CGColor] {
            let tint = isDark ? 0x4874AC : 0xADFFFF
            let alpha: CGFloat = isDark ? 0.23 : 0.40
            return [srgb(tint, alpha: alpha), srgb(tint, alpha: 0.0)]
        }

        static let rimColors: [CGColor] = [
            srgb(0xFFFFFF, alpha: 0.34),
            srgb(0xFFFFFF, alpha: 0.04),
            srgb(0x9CD6FF, alpha: 0.17)
        ]

        static func foregroundColors(isDark: Bool) -> [CGColor] {
            isDark
                ? [srgb(0x6CEEFF), srgb(0x33B9FF), srgb(0x4186FF)]
                : [srgb(0xFFFFFF), srgb(0xFAFCFF), srgb(0xDDEDFF)]
        }

        static func grooveColors(isDark: Bool) -> [CGColor] {
            isDark
                ? [srgb(0x0C3867), srgb(0x0D2243)]
                : [srgb(0x348CF5), srgb(0x296AEA)]
        }

        static func dropShadowColor(isDark: Bool) -> CGColor {
            srgb(isDark ? 0x006CFF : 0x052570, alpha: isDark ? 0.22 : 0.33)
        }
    }
}
