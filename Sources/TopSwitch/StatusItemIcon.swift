import AppKit

/// Status items are masks. AppKit supplies the ink for the current menu bar and highlight.
enum StatusItemIcon: CaseIterable {
    case active, paused, attention

    var image: NSImage {
        switch self {
        case .active: return Self.activeImage
        case .paused: return Self.pausedImage
        case .attention: return Self.attentionImage
        }
    }

    private static let activeImage = active.makeImage()
    private static let pausedImage = paused.makeImage()
    private static let attentionImage = attention.makeImage()

    private func makeImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(1.65)
            context.setLineJoin(.round)
            context.setLineCap(.round)
            for sign: CGFloat in [-1, 1] {
                context.move(to: CGPoint(x: 11 + 6.6 * sign, y: 12.2))
                context.addLine(to: CGPoint(x: 11 + 9.7 * sign, y: 9))
                context.addLine(to: CGPoint(x: 11 + 6.6 * sign, y: 5.8))
            }
            context.strokePath()

            func capsule(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
                let radius = min(width, height) / 2
                context.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
                                       cornerWidth: radius, cornerHeight: radius, transform: nil))
            }
            switch self {
            case .active:
                capsule(7, 2, 8, 14)
                for y: CGFloat in [5.4, 8.4, 11.4] { capsule(9, y, 4, 1.2) }
            case .paused:
                capsule(7.5, 3.5, 2.5, 11)
                capsule(12, 3.5, 2.5, 11)
            case .attention:
                capsule(9.8, 7, 2.4, 9)
                capsule(9.7, 2.5, 2.6, 2.6)
            }
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }
}
