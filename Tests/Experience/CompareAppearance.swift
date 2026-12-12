import Foundation
import ImageIO

// Run after the two-architecture replay. Compare decoded sRGB pixels, ignoring PNG metadata.
// Color and font rasterization can differ between architectures, so flag differences for review.
private struct Frame {
    let width: Int
    let height: Int
    let bytes: Data

    init(_ url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        width = image.width
        height = image.height
        var data = Data(count: width * height * 4)
        try data.withUnsafeMutableBytes { buffer in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                throw CocoaError(.fileReadUnknown)
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        bytes = data
    }

    func largestChannelDifference(from other: Self) -> Int {
        if bytes == other.bytes { return 0 }
        return bytes.withUnsafeBytes { (a: UnsafeRawBufferPointer) in
            other.bytes.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
                var maximum = 0
                for i in a.indices where a[i] != b[i] {
                    maximum = max(maximum, abs(Int(a[i]) - Int(b[i])))
                }
                return maximum
            }
        }
    }
}

do {
    let args = CommandLine.arguments.dropFirst()
    let paths = args.isEmpty ? [".build/experience/screenshots-arm64", ".build/experience/screenshots-x86_64"] : Array(args)
    guard paths.count == 2 else {
        print("Usage: swift Tests/Experience/CompareAppearance.swift [first-directory second-directory]")
        exit(2)
    }
    let directories = paths.map { URL(fileURLWithPath: $0, isDirectory: true) }
    let names = try paths.map { try FileManager.default.contentsOfDirectory(atPath: $0).filter { $0.hasSuffix(".png") }.sorted() }
    guard names[0] == names[1], !names[0].isEmpty else {
        print("DIFF 两组截图为空或文件名不一致", Set(names[0]).symmetricDifference(names[1]).sorted())
        exit(1)
    }
    var exact = 0, peak = 0, review = 0
    for name in names[0] {
        try autoreleasepool {
            let pair = try directories.map { try Frame($0.appendingPathComponent(name)) }
            guard pair[0].width == pair[1].width, pair[0].height == pair[1].height else {
                print("DIFF 尺寸不一致", name)
                exit(1)
            }
            let delta = pair[0].largestChannelDifference(from: pair[1])
            if delta == 0 { exact += 1 }
            if delta > 3 {
                print("REVIEW", name, "最大通道差", delta)
                review += 1
            }
            peak = max(peak, delta)
        }
    }
    print("同名且同尺寸 \(names[0].count) 张，逐像素相同 \(exact) 张，最大通道差 \(peak)/255，差异超过 3 的 \(review) 张")
} catch {
    print("DIFF", error.localizedDescription)
    exit(1)
}
