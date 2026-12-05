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
    let size = CGFloat(pixels)
    let padding = size * 0.09
    let cardRect = CGRect(x: padding, y: padding, width: size - padding * 2, height: size - padding * 2)
    let cornerRadius = cardRect.width * 0.225

    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // 纯净 Apple 系统蓝垂直渐变
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(red: 0.16, green: 0.59, blue: 1.00, alpha: 1.0),
        CGColor(red: 0.00, green: 0.34, blue: 0.84, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }

    // 顶部极简半透明磨砂胶囊（示意顶部菜单栏）
    let pillWidth = cardRect.width * 0.64
    let pillHeight = max(2.0, cardRect.height * 0.115)
    let pillRect = CGRect(
        x: cardRect.midX - pillWidth / 2.0,
        y: cardRect.maxY - cardRect.height * 0.16 - pillHeight,
        width: pillWidth,
        height: pillHeight
    )
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillHeight / 2.0, cornerHeight: pillHeight / 2.0, transform: nil)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.34))
    ctx.addPath(pillPath)
    ctx.fillPath()

    // 居中利落双向切屏箭头
    let midY = cardRect.minY + cardRect.height * 0.41
    let span = cardRect.width * 0.52
    let leftX = cardRect.midX - span / 2.0
    let rightX = cardRect.midX + span / 2.0
    let headSize = cardRect.width * 0.135
    let lineWidth = max(1.5, cardRect.width * 0.068)

    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96))
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    ctx.beginPath()
    ctx.move(to: CGPoint(x: leftX, y: midY))
    ctx.addLine(to: CGPoint(x: rightX, y: midY))
    ctx.move(to: CGPoint(x: leftX + headSize, y: midY + headSize))
    ctx.addLine(to: CGPoint(x: leftX, y: midY))
    ctx.addLine(to: CGPoint(x: leftX + headSize, y: midY - headSize))
    ctx.move(to: CGPoint(x: rightX - headSize, y: midY + headSize))
    ctx.addLine(to: CGPoint(x: rightX, y: midY))
    ctx.addLine(to: CGPoint(x: rightX - headSize, y: midY - headSize))
    ctx.strokePath()

    ctx.restoreGState()

    // 微妙外缘高光描边
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.24))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.addPath(bgPath)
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
