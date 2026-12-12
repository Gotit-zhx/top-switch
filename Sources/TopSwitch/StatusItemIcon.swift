import AppKit

/// Status items are masks. AppKit supplies the ink for the current menu bar and highlight.
enum StatusItemIcon: CaseIterable {
    case active, paused, permissionNeeded, attention

    var image: NSImage {
        switch self {
        case .active: return Self.activeImage
        case .paused: return Self.pausedImage
        case .permissionNeeded: return Self.permissionImage
        case .attention: return Self.attentionImage
        }
    }

    private static let activeImage = active.makeImage()
    private static let pausedImage = paused.makeImage()
    private static let permissionImage = permissionNeeded.makeImage()
    private static let attentionImage = attention.makeImage()

    private func makeImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(1.85)
            context.setLineJoin(.round)
            context.setLineCap(.round)
            for sign: CGFloat in [-1, 1] {
                context.move(to: CGPoint(x: 11 + 6.75 * sign, y: 12.25))
                context.addLine(to: CGPoint(x: 11 + 9.5 * sign, y: 9))
                context.addLine(to: CGPoint(x: 11 + 6.75 * sign, y: 5.75))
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
                capsule(7.2, 3.5, 2.8, 11)
                capsule(12, 3.5, 2.8, 11)
            case .permissionNeeded:
                capsule(8.5, 7, 5, 7)
                context.strokePath()
                context.addPath(CGPath(roundedRect: CGRect(x: 7, y: 3, width: 8, height: 7),
                                       cornerWidth: 1.6, cornerHeight: 1.6, transform: nil))
            case .attention:
                capsule(9.5, 7, 3, 9)
                capsule(9.5, 2.5, 3, 3)
            }
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }
}
