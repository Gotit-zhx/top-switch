import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

// 各外观共用 1024 画布。ICNS 保留 macOS 桌面图标的透明留白，
// 外部投影由系统处理。深色和单色模板供应用内使用。
// 调色板与 Sources/TopSwitchApp/DesignTokens.swift (`DesignTokens.BrandPalette`) 保持单一数据源同步。
enum Appearance: String, CaseIterable {
    case standard = ""
    case dark = "Dark"
    case template = "Mono"
}

enum IconGenerationError: LocalizedError {
    case invalidColorSpace
    case invalidGraphicsContext
    case imageEncodeFailed
    case iconutilFailed(status: Int32, stderr: String)
    case corruptOutput(String)
    case missingRepresentation(points: Int, scale: Int, file: String)

    var errorDescription: String? {
        switch self {
        case .invalidColorSpace:
            return "Unable to create sRGB CGColorSpace"
        case .invalidGraphicsContext:
            return "Unable to create bitmap CGContext or image destination"
        case .imageEncodeFailed:
            return "Unable to encode PNG image"
        case .iconutilFailed(let status, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty
                ? "iconutil exited with status \(status)"
                : "iconutil exited with status \(status): \(detail)"
        case .corruptOutput(let file):
            return "Failed to read generated icon file \(file)"
        case .missingRepresentation(let points, let scale, let file):
            return "Missing \(points) pt @\(scale)x representation in \(file)"
        }
    }
}

func color(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255,
        green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: alpha
    )
}

func capsule(width: CGFloat, height: CGFloat, y: CGFloat = 512) -> CGPath {
    let rect = CGRect(x: 512 - width / 2, y: y - height / 2, width: width, height: height)
    let radius = min(width, height) / 2
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

struct Icon {
    let ctx: CGContext
    let colorSpace: CGColorSpace
    let appearance: Appearance
    let pixels: Int
    var pixel: CGFloat { 1024 / CGFloat(pixels) }
    var dark: Bool { appearance == .dark }

    func clipped(_ path: CGPath, _ draw: () -> Void) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        draw()
        ctx.restoreGState()
    }

    func gradient(_ stops: [CGColor], top: CGFloat, bottom: CGFloat) {
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: stops as CFArray, locations: nil) else {
            return
        }
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 512, y: top),
            end: CGPoint(x: 512, y: bottom),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    func drawBase() {
        let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let tile = RoundedRectangle(cornerRadius: 185, style: .continuous).path(in: rect).cgPath
        clipped(tile) {
            gradient(
                dark
                    ? [color(0x222936), color(0x111623), color(0x090e18)]
                    : [color(0x25c1ff), color(0x087bff), color(0x174aef)],
                top: rect.maxY,
                bottom: rect.minY
            )
            let tint = dark ? 0x4874ac : 0xadffff
            let spot = CGPoint(x: 246, y: 948)
            if let glow = CGGradient(
                colorsSpace: colorSpace,
                colors: [color(tint, alpha: dark ? 0.23 : 0.40), color(tint, alpha: 0)] as CFArray,
                locations: nil
            ) {
                ctx.drawRadialGradient(
                    glow,
                    startCenter: spot,
                    startRadius: 0,
                    endCenter: spot,
                    endRadius: 634,
                    options: []
                )
            }
            if pixels > 32 {
                let rim = tile.copy(strokingWithWidth: 9, lineCap: .round, lineJoin: .round, miterLimit: 0)
                clipped(rim) {
                    gradient(
                        [color(0xffffff, alpha: 0.34), color(0xffffff, alpha: 0.04), color(0x9cd6ff, alpha: 0.17)],
                        top: 924,
                        bottom: 100
                    )
                }
            }
        }
    }

    func arrows() -> CGPath {
        let sides = CGMutablePath()
        for sign: CGFloat in [-1, 1] {
            let near = 512 + sign * (pixels == 16 ? 224 : 214)
            let far = 512 + sign * (pixels == 16 ? 322 : 295)
            let extent: CGFloat = pixels == 16 ? 110 : 92
            sides.move(to: CGPoint(x: near, y: 512 + extent))
            sides.addLine(to: CGPoint(x: far, y: 512))
            sides.addLine(to: CGPoint(x: near, y: 512 - extent))
        }
        return sides.copy(
            strokingWithWidth: max(52, pixel * 1.08),
            lineCap: .round,
            lineJoin: .round,
            miterLimit: 0
        )
    }

    func foreground(_ path: CGPath, highlight: Bool = false) {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -10 / pixel),
            blur: 21 / pixel,
            color: color(dark ? 0x006cff : 0x052570, alpha: dark ? 0.22 : 0.33)
        )
        ctx.setFillColor(color(dark ? 0x3267ef : 0xcbe0ff))
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        clipped(path) {
            gradient(
                dark
                    ? [color(0x6ceeff), color(0x33b9ff), color(0x4186ff)]
                    : [color(0xffffff), color(0xfafcff), color(0xddedff)],
                top: 756,
                bottom: 268
            )
            if pixels > 32 && highlight {
                let rim = path.copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 0)
                clipped(rim) {
                    gradient(
                        [color(0xffffff, alpha: 0.8), color(0xffffff, alpha: 0.24)],
                        top: 756,
                        bottom: 268
                    )
                }
            }
        }
    }

    func draw() {
        ctx.scaleBy(x: 1 / pixel, y: 1 / pixel)
        // 16 px 时保留两道完整凹槽。32 px 中间的槽恰落在像素边界，略加粗以平衡视觉重量。
        let wheel = capsule(width: pixels == 16 ? 256 : 232, height: pixels <= 32 ? 512 : 478)
        let slots = CGMutablePath()
        let grooves = pixels == 16 ? [-96, 96] : [-82, 0, 82]
        for dy in grooves {
            let height = pixels == 32 && dy == 0 ? 46 : max(pixel, 33)
            slots.addPath(capsule(width: 128, height: height, y: 512 + CGFloat(dy)))
        }
        if appearance == .template {
            ctx.setFillColor(color(0))
            ctx.addPath(arrows())
            ctx.fillPath()
            ctx.addPath(wheel)
            ctx.addPath(slots)
            ctx.fillPath(using: .evenOdd)
        } else {
            drawBase()
            foreground(arrows())
            foreground(wheel, highlight: true)
            clipped(slots) {
                gradient(
                    dark
                        ? [color(0x0c3867), color(0x0d2243)]
                        : [color(0x348cf5), color(0x296aea)],
                    top: 615,
                    bottom: 409
                )
            }
        }
    }
}

func makePNG(at url: URL, points: Int, scale: Int, appearance: Appearance, colorSpace: CGColorSpace) throws {
    let px = points * scale
    guard
        let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
    else {
        throw IconGenerationError.invalidGraphicsContext
    }
    Icon(ctx: ctx, colorSpace: colorSpace, appearance: appearance, pixels: px).draw()
    guard let image = ctx.makeImage() else {
        throw IconGenerationError.imageEncodeFailed
    }
    let properties: [CFString: Any] = [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
        throw IconGenerationError.imageEncodeFailed
    }
}

func writeIcon(to base: URL, appearance: Appearance, colorSpace: CGColorSpace) throws {
    let name = base.deletingPathExtension().lastPathComponent + appearance.rawValue
    let url = base.deletingLastPathComponent().appendingPathComponent(name + ".icns")
    let fm = FileManager.default
    let set = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
    try fm.createDirectory(at: set, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: set) }

    // 同像素但不同倍率的表示分别写入，给 AppKit 保留完整的 1x 与 2x 选择。
    let sizes = [16, 32, 128, 256, 512]
    for points in sizes {
        for scale in [1, 2] {
            let suffix = scale == 1 ? "" : "@2x"
            let file = set.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
            try makePNG(at: file, points: points, scale: scale, appearance: appearance, colorSpace: colorSpace)
        }
    }

    let stderrPipe = Pipe()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = ["--convert", "icns", "--output", url.path, set.path]
    process.standardError = stderrPipe
    try process.run()
    let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        let stderrText = String(data: stderrData, encoding: .utf8) ?? ""
        throw IconGenerationError.iconutilFailed(status: process.terminationStatus, stderr: stderrText)
    }

    // 只看文件是否存在无法发现 Retina 表示丢失。用 AppKit 检查每个逻辑尺寸及其倍率。
    guard let image = NSImage(contentsOf: url) else {
        throw IconGenerationError.corruptOutput(url.lastPathComponent)
    }
    for points in sizes {
        for scale in [1, 2] {
            guard
                image.representations.contains(where: {
                    $0.size == CGSize(width: points, height: points)
                        && $0.pixelsWide == points * scale
                        && $0.pixelsHigh == points * scale
                })
            else {
                throw IconGenerationError.missingRepresentation(
                    points: points,
                    scale: scale,
                    file: url.lastPathComponent
                )
            }
        }
    }
}

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output.icns> [--variants]\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
do {
    guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else {
        throw IconGenerationError.invalidColorSpace
    }
    try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    let variants: [Appearance] = CommandLine.arguments.contains("--variants") ? Appearance.allCases : [.standard]
    for appearance in variants {
        try writeIcon(to: output, appearance: appearance, colorSpace: sRGB)
    }
} catch {
    fputs("Failed to build \(output.path): \(error.localizedDescription)\n", stderr)
    exit(1)
}
