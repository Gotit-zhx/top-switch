import AppKit
import CoreGraphics
import Foundation
import ImageIO

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output_icns_path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let parentDir = outputURL.deletingLastPathComponent()
try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

let sizes = [16, 32, 128, 256, 512, 1024]

/// 构造接近 Apple macOS 标准连续曲率（Squircle）的圆角矩形路径
func makeContinuousSquirclePath(in rect: CGRect, cornerRadius r: CGFloat) -> CGPath {
    // 使用 Apple 标准连续圆角近似（NSBezierPath/CGPath 圆角矩形在 22.5% 半径下平滑绘制）
    CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

/// 仅底角圆润的顶部菜单栏标签路径
func makeBottomRoundedRectPath(in rect: CGRect, bottomRadius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let clampedR = min(r, min(rect.width / 2.0, rect.height))
    path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + clampedR))
    path.addArc(
        tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
        tangent2End: CGPoint(x: rect.maxX - clampedR, y: rect.minY),
        radius: clampedR
    )
    path.addLine(to: CGPoint(x: rect.minX + clampedR, y: rect.minY))
    path.addArc(
        tangent1End: CGPoint(x: rect.minX, y: rect.minY),
        tangent2End: CGPoint(x: rect.minX, y: rect.minY + clampedR),
        radius: clampedR
    )
    path.closeSubpath()
    return path
}

func renderIconImage(pixels: Int) -> CGImage? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        return nil
    }

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        return nil
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let canvas = CGFloat(pixels)

    // 遵循 Apple macOS HIG 应用图标网格规范：1024 画布内主体占 824×824（每边约 9.77% 留白以容纳原生投影）
    let margin = canvas * (100.0 / 1024.0)
    let cardSize = canvas - margin * 2.0
    let cardRect = CGRect(x: margin, y: margin, width: cardSize, height: cardSize)
    let cornerRadius = cardSize * 0.225
    let squirclePath = makeContinuousSquirclePath(in: cardRect, cornerRadius: cornerRadius)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // 1. 图标主体底部柔和标准 macOS 投影
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -canvas * 0.012),
        blur: canvas * 0.028,
        color: CGColor(red: 0.0, green: 0.08, blue: 0.24, alpha: 0.24)
    )
    ctx.setFillColor(CGColor(red: 0.14, green: 0.45, blue: 1.0, alpha: 1.0))
    ctx.addPath(squirclePath)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. 裁切至 Squircle 内部并绘制天蓝 -> 蔚蓝 -> 钴蓝三段垂直渐变
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.41, green: 0.85, blue: 1.00, alpha: 1.0), // 顶部通透天蓝 #69D9FF
        CGColor(red: 0.19, green: 0.62, blue: 1.00, alpha: 1.0), // 中段蔚蓝 #309EFF
        CGColor(red: 0.10, green: 0.36, blue: 1.00, alpha: 1.0)  // 底部钴蓝 #1A5CFF
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }

    // 3. 顶部半透明浅冰蓝菜单栏标签（紧贴顶边、仅底角圆润、带柔和投影与高光边）
    let topBarWidth = cardSize * 0.675
    let topBarHeight = cardSize * 0.145
    let topBarRect = CGRect(
        x: cardRect.midX - topBarWidth / 2.0,
        y: cardRect.maxY - topBarHeight,
        width: topBarWidth,
        height: topBarHeight
    )
    let topBarPath = makeBottomRoundedRectPath(in: topBarRect, bottomRadius: cardSize * 0.036)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -cardSize * 0.005),
        blur: cardSize * 0.014,
        color: CGColor(red: 0.0, green: 0.18, blue: 0.48, alpha: 0.16)
    )
    ctx.setFillColor(CGColor(red: 0.80, green: 0.94, blue: 1.00, alpha: 0.78))
    ctx.addPath(topBarPath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(topBarPath)
    ctx.clip()
    let barColors = [
        CGColor(red: 0.88, green: 0.96, blue: 1.00, alpha: 0.72),
        CGColor(red: 0.76, green: 0.92, blue: 1.00, alpha: 0.58)
    ] as CFArray
    if let barGradient = CGGradient(colorsSpace: colorSpace, colors: barColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            barGradient,
            start: CGPoint(x: topBarRect.midX, y: topBarRect.maxY),
            end: CGPoint(x: topBarRect.midX, y: topBarRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.48))
    ctx.setLineWidth(max(0.75, cardSize * 0.003))
    ctx.addPath(topBarPath)
    ctx.strokePath()

    // 4. 中央立体瓷白银灰滚轮胶囊
    let wheelWidth = cardSize * 0.265
    let wheelHeight = cardSize * 0.605
    let wheelCenterY = cardRect.midY - cardSize * 0.045
    let wheelRect = CGRect(
        x: cardRect.midX - wheelWidth / 2.0,
        y: wheelCenterY - wheelHeight / 2.0,
        width: wheelWidth,
        height: wheelHeight
    )
    let wheelRadius = wheelWidth / 2.0
    let wheelPath = CGPath(roundedRect: wheelRect, cornerWidth: wheelRadius, cornerHeight: wheelRadius, transform: nil)

    // 滚轮底部立体投影
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -cardSize * 0.020),
        blur: cardSize * 0.036,
        color: CGColor(red: 0.02, green: 0.10, blue: 0.34, alpha: 0.28)
    )
    ctx.setFillColor(CGColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 1.0))
    ctx.addPath(wheelPath)
    ctx.fillPath()
    ctx.restoreGState()

    // 滚轮表面柔和瓷白到冷银渐变
    ctx.saveGState()
    ctx.addPath(wheelPath)
    ctx.clip()
    let wheelColors = [
        CGColor(red: 0.98, green: 0.99, blue: 1.00, alpha: 1.0), // 顶部瓷白
        CGColor(red: 0.93, green: 0.95, blue: 0.97, alpha: 1.0), // 中段珍珠灰白
        CGColor(red: 0.81, green: 0.85, blue: 0.90, alpha: 1.0)  // 底部柔和银灰
    ] as CFArray
    if let wheelGradient = CGGradient(colorsSpace: colorSpace, colors: wheelColors, locations: [0.0, 0.60, 1.0]) {
        ctx.drawLinearGradient(
            wheelGradient,
            start: CGPoint(x: wheelRect.midX, y: wheelRect.maxY),
            end: CGPoint(x: wheelRect.midX, y: wheelRect.minY),
            options: []
        )
    }

    // 5. 滚轮内部水平防滑凹槽（大尺寸 7 条，极小尺寸自适应以保持清晰）
    let ridgeCount = pixels <= 32 ? 4 : 7
    let ridgeWidth = wheelWidth * 0.59
    let ridgeHeight = max(1.0, wheelHeight * (pixels <= 32 ? 0.055 : 0.038))
    let ridgeSpan = wheelHeight * 0.72
    let startY = wheelRect.midY + ridgeSpan / 2.0
    let stepY = ridgeCount > 1 ? ridgeSpan / CGFloat(ridgeCount - 1) : 0

    for i in 0..<ridgeCount {
        let cy = startY - CGFloat(i) * stepY
        let ridgeRect = CGRect(
            x: wheelRect.midX - ridgeWidth / 2.0,
            y: cy - ridgeHeight / 2.0,
            width: ridgeWidth,
            height: ridgeHeight
        )
        let ridgePath = CGPath(roundedRect: ridgeRect, cornerWidth: ridgeHeight / 2.0, cornerHeight: ridgeHeight / 2.0, transform: nil)
        // 微微随滚轮曲面深浅变化，增强立体真实感
        let normalizedPos = ridgeCount > 1 ? CGFloat(i) / CGFloat(ridgeCount - 1) : 0.5
        let shade = 0.77 - 0.04 * normalizedPos
        ctx.setFillColor(CGColor(red: shade - 0.03, green: shade, blue: shade + 0.05, alpha: 0.92))
        ctx.addPath(ridgePath)
        ctx.fillPath()
    }
    ctx.restoreGState()

    // 滚轮顶部微弱高光内描边
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.65))
    ctx.setLineWidth(max(0.5, cardSize * 0.0025))
    ctx.addPath(wheelPath)
    ctx.strokePath()

    // 6. 左右对称纯白圆头切换尖角 <  >
    let chevronOffset = cardSize * 0.345
    let chevronHalfHeight = cardSize * 0.068
    let chevronDepth = cardSize * 0.062
    let chevronLineWidth = max(1.2, cardSize * 0.034)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -cardSize * 0.005),
        blur: cardSize * 0.012,
        color: CGColor(red: 0.0, green: 0.14, blue: 0.45, alpha: 0.18)
    )
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98))
    ctx.setLineWidth(chevronLineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // 左尖角 <
    let leftTipX = cardRect.midX - chevronOffset - chevronDepth / 2.0
    ctx.beginPath()
    ctx.move(to: CGPoint(x: leftTipX + chevronDepth, y: wheelCenterY + chevronHalfHeight))
    ctx.addLine(to: CGPoint(x: leftTipX, y: wheelCenterY))
    ctx.addLine(to: CGPoint(x: leftTipX + chevronDepth, y: wheelCenterY - chevronHalfHeight))
    ctx.strokePath()

    // 右尖角 >
    let rightTipX = cardRect.midX + chevronOffset + chevronDepth / 2.0
    ctx.beginPath()
    ctx.move(to: CGPoint(x: rightTipX - chevronDepth, y: wheelCenterY + chevronHalfHeight))
    ctx.addLine(to: CGPoint(x: rightTipX, y: wheelCenterY))
    ctx.addLine(to: CGPoint(x: rightTipX - chevronDepth, y: wheelCenterY - chevronHalfHeight))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState() // 结束 Squircle 裁切

    // 7. 图标外缘精致顶部高光描边（还原 Apple 原生应用图标质感）
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.28))
    ctx.setLineWidth(max(0.75, cardSize * 0.003))
    ctx.addPath(squirclePath)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.cgImage
}

guard let dest = CGImageDestinationCreateWithURL(
    outputURL as CFURL,
    "com.apple.icns" as CFString,
    sizes.count,
    nil
) else {
    fputs("Failed to create ICNS destination at \(outputURL.path)\n", stderr)
    exit(1)
}

for px in sizes {
    guard let image = renderIconImage(pixels: px) else {
        fputs("Failed to render \(px)x\(px) icon\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, image, nil)
}

guard CGImageDestinationFinalize(dest) else {
    fputs("Failed to finalize ICNS file at \(outputURL.path)\n", stderr)
    exit(1)
}
