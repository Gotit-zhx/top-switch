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
    let padding = size * 0.08
    let cardRect = CGRect(x: padding, y: padding, width: size - padding * 2, height: size - padding * 2)
    let cornerRadius = cardRect.width * 0.22

    // Rounded squircle background with blue-indigo gradient
    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(red: 0.16, green: 0.45, blue: 0.98, alpha: 1.0),
        CGColor(red: 0.36, green: 0.24, blue: 0.90, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle top menu bar strip inside icon
    let barHeight = cardRect.height * 0.19
    let barRect = CGRect(
        x: cardRect.minX,
        y: cardRect.maxY - barHeight,
        width: cardRect.width,
        height: barHeight
    )
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.26))
    ctx.fill(barRect)

    // Status dots on the right side of the top menu bar strip
    let dotRadius = max(1.0, cardRect.width * 0.028)
    let dotY = barRect.midY
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.88))
    for i in 0..<3 {
        let dotX = cardRect.maxX - cardRect.width * (0.14 + CGFloat(i) * 0.085)
        ctx.fillEllipse(in: CGRect(x: dotX - dotRadius, y: dotY - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
    }

    // Desktop preview area
    let desktopRect = CGRect(
        x: cardRect.minX + cardRect.width * 0.16,
        y: cardRect.minY + cardRect.height * 0.16,
        width: cardRect.width * 0.68,
        height: cardRect.height * 0.50
    )
    let desktopPath = CGPath(
        roundedRect: desktopRect,
        cornerWidth: cardRect.width * 0.08,
        cornerHeight: cardRect.width * 0.08,
        transform: nil
    )
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.14))
    ctx.addPath(desktopPath)
    ctx.fillPath()

    // Left-Right switch arrow in center of desktop area
    let midY = desktopRect.midY
    let leftX = desktopRect.minX + desktopRect.width * 0.18
    let rightX = desktopRect.maxX - desktopRect.width * 0.18
    let headSize = desktopRect.height * 0.26
    let lineWidth = max(1.5, cardRect.width * 0.065)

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

    // Crisp outer border highlight
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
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
