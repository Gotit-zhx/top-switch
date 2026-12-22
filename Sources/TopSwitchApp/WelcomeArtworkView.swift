import AppKit
import QuartzCore
import SwiftUI

/// 一次性的品牌动效。静置后不再更新图层，状态切换时复用同一图标。
final class TopSwitchWelcomeArtworkNSView: NSView, NSDraggingSource {
    static let stageSize = NSSize(width: 164, height: 112)
    static let iconSize: CGFloat = 92

    private let pulseRingLayer = CAShapeLayer()
    private let shadowLayer = CALayer()
    private let iconHostLayer = CALayer()
    private let tileLayer = CAGradientLayer()
    private let topGlowLayer = CAGradientLayer()
    private let tileRimGradientLayer = CAGradientLayer()
    private let tileRimMaskLayer = CAShapeLayer()

    private let wheelShadowLayer = CAShapeLayer()
    private let wheelGradientLayer = CAGradientLayer()
    private let wheelMaskLayer = CAShapeLayer()

    private let grooveGradientLayers: [CAGradientLayer] = [CAGradientLayer(), CAGradientLayer(), CAGradientLayer()]
    private let grooveMaskLayers: [CAShapeLayer] = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]

    private let leftChevronShadowLayer = CAShapeLayer()
    private let leftChevronGradientLayer = CAGradientLayer()
    private let leftChevronMaskLayer = CAShapeLayer()

    private let rightChevronShadowLayer = CAShapeLayer()
    private let rightChevronGradientLayer = CAGradientLayer()
    private let rightChevronMaskLayer = CAShapeLayer()

    private let sheenContainerLayer = CALayer()
    private let sheenLayer = CAGradientLayer()

    private var reduceMotion: Bool
    private var isDark: Bool
    #if DEBUG
        private var slowMotion: Bool
    #endif
    private var hasPlayedEntrance = false
    private var stopped = false
    private var dragStart: NSPoint?
    private let appURL: URL

    init(reduceMotion: Bool, isDark: Bool, slowMotion: Bool = false) {
        self.reduceMotion = reduceMotion
        self.isDark = isDark
        #if DEBUG
            self.slowMotion = slowMotion
        #endif
        self.appURL = AppBundleDragNSView.currentAppBundleURL
        super.init(frame: NSRect(origin: .zero, size: Self.stageSize))
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        buildLayers()
        applyAppearanceColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(iconHostLayer.frame, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
    }

    override func mouseDragged(with event: NSEvent) {
        let icon = AppBrandIconView.image(for: isDark ? .dark : .light)
        guard let start = dragStart,
            hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3,
            let dragImage = icon.copy() as? NSImage
        else {
            return
        }
        dragStart = nil
        let draggingItem = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        let frame = iconHostLayer.frame
        dragImage.size = frame.size
        draggingItem.setDraggingFrame(frame, contents: dragImage)
        let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    #if DEBUG
        override func rightMouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            if iconHostLayer.frame.contains(point) {
                replayEntrance(slowMotion: event.modifierFlags.contains(.shift))
                return
            }
            super.rightMouseDown(with: event)
        }
    #endif

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyAppearanceColors()
    }

    override func layout() {
        super.layout()
        layoutVectorArtwork()
    }

    func update(reduceMotion: Bool, isDark: Bool) {
        if self.isDark != isDark {
            self.isDark = isDark
            applyAppearanceColors()
        }
        if self.reduceMotion != reduceMotion {
            self.reduceMotion = reduceMotion
            if reduceMotion { snapToSettled() }
        }
    }

    func playEntranceIfNeeded() {
        guard !stopped, !hasPlayedEntrance else { return }
        hasPlayedEntrance = true
        if reduceMotion || window?.isVisible == false {
            snapToSettled()
            return
        }
        #if DEBUG
            let speed: Float = slowMotion ? 0.32 : 1.35
        #else
            let speed: Float = 1.35
        #endif
        runTwoActEntrance(speed: speed)
    }

    #if DEBUG
        func replayEntrance(slowMotion: Bool) {
            guard !stopped else { return }
            self.slowMotion = slowMotion
            hasPlayedEntrance = true
            if reduceMotion {
                snapToSettled()
                return
            }
            runTwoActEntrance(speed: slowMotion ? 0.32 : 1.35)
        }
    #endif

    func triggerSuccessPulse() {
        guard !stopped else { return }
        layoutVectorArtwork()
        guard !reduceMotion else {
            pulseRingLayer.opacity = 0
            return
        }
        pulseRingLayer.removeAllAnimations()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            pulseRingLayer.strokeColor = NSColor.systemGreen.cgColor
        }

        let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
        scaleAnim.fromValue = 0.96
        scaleAnim.toValue = 1.12
        scaleAnim.duration = 0.72
        scaleAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let fadeAnim = CAKeyframeAnimation(keyPath: "opacity")
        fadeAnim.values = [0.0, 0.85, 0.0]
        fadeAnim.keyTimes = [0.0, 0.22, 1.0]
        fadeAnim.duration = 0.72

        let group = CAAnimationGroup()
        group.animations = [scaleAnim, fadeAnim]
        group.duration = 0.72
        group.isRemovedOnCompletion = true
        pulseRingLayer.add(group, forKey: "successPulse")

        let pop = CASpringAnimation(keyPath: "transform.scale")
        pop.fromValue = 1.035
        pop.toValue = 1.0
        pop.mass = 0.75
        pop.stiffness = 280
        pop.damping = 17
        pop.duration = pop.settlingDuration
        iconHostLayer.add(pop, forKey: "successPop")

        triggerSheenSweep(beginTime: CACurrentMediaTime(), speed: 1.0)
    }

    func stop() {
        stopped = true
        let allAnimated: [CALayer] =
            [
                pulseRingLayer, iconHostLayer, wheelShadowLayer, wheelGradientLayer,
                leftChevronShadowLayer, leftChevronGradientLayer,
                rightChevronShadowLayer, rightChevronGradientLayer,
                sheenContainerLayer, sheenLayer
            ] + grooveGradientLayers
        for sub in allAnimated {
            sub.removeAllAnimations()
        }
        sheenContainerLayer.opacity = 0
        pulseRingLayer.opacity = 0
    }

    // MARK: - Layer Construction

    private func buildLayers() {
        guard let root = layer else { return }

        pulseRingLayer.fillColor = nil
        pulseRingLayer.lineWidth = 2.6
        pulseRingLayer.opacity = 0
        root.addSublayer(pulseRingLayer)

        shadowLayer.shadowOpacity = 1.0
        shadowLayer.shadowRadius = 14
        shadowLayer.shadowOffset = CGSize(width: 0, height: -6)
        root.addSublayer(shadowLayer)

        iconHostLayer.masksToBounds = false
        root.addSublayer(iconHostLayer)

        configureVerticalGradient(tileLayer)
        tileLayer.cornerCurve = .continuous
        tileLayer.masksToBounds = true
        iconHostLayer.addSublayer(tileLayer)

        topGlowLayer.type = .radial
        topGlowLayer.startPoint = CGPoint(x: 0.25, y: 0.92)
        topGlowLayer.endPoint = CGPoint(x: 0.92, y: 0.12)
        tileLayer.addSublayer(topGlowLayer)

        configureVerticalGradient(tileRimGradientLayer)
        tileRimMaskLayer.fillColor = nil
        tileRimMaskLayer.strokeColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        tileRimMaskLayer.lineWidth = 1.25
        tileRimGradientLayer.mask = tileRimMaskLayer
        tileLayer.addSublayer(tileRimGradientLayer)

        configureForegroundGroup(
            shadow: leftChevronShadowLayer, gradient: leftChevronGradientLayer, mask: leftChevronMaskLayer,
            isStroke: true)
        configureForegroundGroup(
            shadow: rightChevronShadowLayer, gradient: rightChevronGradientLayer, mask: rightChevronMaskLayer,
            isStroke: true)
        configureForegroundGroup(
            shadow: wheelShadowLayer, gradient: wheelGradientLayer, mask: wheelMaskLayer, isStroke: false)

        for index in grooveGradientLayers.indices {
            let gradient = grooveGradientLayers[index]
            let mask = grooveMaskLayers[index]
            configureVerticalGradient(gradient)
            mask.fillColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            gradient.mask = mask
            tileLayer.addSublayer(gradient)
        }

        sheenContainerLayer.opacity = 0
        sheenLayer.colors = [
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
        ]
        sheenLayer.locations = [0.0, 0.5, 1.0]
        sheenLayer.startPoint = CGPoint(x: 0.0, y: 0.85)
        sheenLayer.endPoint = CGPoint(x: 1.0, y: 0.15)
        sheenContainerLayer.addSublayer(sheenLayer)
        tileLayer.addSublayer(sheenContainerLayer)

        updateContentsScale()
    }

    private func configureVerticalGradient(_ layer: CAGradientLayer) {
        layer.startPoint = CGPoint(x: 0.5, y: 1.0)
        layer.endPoint = CGPoint(x: 0.5, y: 0.0)
    }

    private func configureForegroundGroup(
        shadow: CAShapeLayer,
        gradient: CAGradientLayer,
        mask: CAShapeLayer,
        isStroke: Bool
    ) {
        if isStroke {
            shadow.fillColor = nil
            shadow.lineCap = .round
            shadow.lineJoin = .round
            shadow.shadowRadius = 3.5
            shadow.shadowOffset = CGSize(width: 0, height: -1.5)
            mask.fillColor = nil
            mask.strokeColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            mask.lineCap = .round
            mask.lineJoin = .round
        } else {
            shadow.shadowRadius = 4.2
            shadow.shadowOffset = CGSize(width: 0, height: -2)
            mask.fillColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        }
        shadow.shadowOpacity = 1.0
        tileLayer.addSublayer(shadow)

        configureVerticalGradient(gradient)
        gradient.mask = mask
        tileLayer.addSublayer(gradient)
    }

    private func applyAppearanceColors() {
        typealias Palette = DesignTokens.BrandPalette
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let dropShadow = Palette.dropShadowColor(isDark: isDark)
        let fgColors = Palette.foregroundColors(isDark: isDark)
        let grooveColors = Palette.grooveColors(isDark: isDark)
        let baseFill = Palette.srgb(isDark ? 0x3267EF : 0xCBE0FF)

        shadowLayer.shadowColor = dropShadow
        tileLayer.colors = Palette.tileColors(isDark: isDark)
        topGlowLayer.colors = Palette.topGlowColors(isDark: isDark)
        tileRimGradientLayer.colors = Palette.rimColors

        wheelShadowLayer.fillColor = baseFill
        wheelShadowLayer.shadowColor = dropShadow
        wheelGradientLayer.colors = fgColors

        leftChevronShadowLayer.strokeColor = baseFill
        leftChevronShadowLayer.shadowColor = dropShadow
        leftChevronGradientLayer.colors = fgColors

        rightChevronShadowLayer.strokeColor = baseFill
        rightChevronShadowLayer.shadowColor = dropShadow
        rightChevronGradientLayer.colors = fgColors

        for groove in grooveGradientLayers {
            groove.colors = grooveColors
        }

        effectiveAppearance.performAsCurrentDrawingAppearance {
            pulseRingLayer.strokeColor = NSColor.systemGreen.cgColor
        }

        CATransaction.commit()
    }

    private func updateContentsScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let allLayers: [CALayer] =
            [
                pulseRingLayer, shadowLayer, iconHostLayer, tileLayer, topGlowLayer,
                tileRimGradientLayer, tileRimMaskLayer,
                wheelShadowLayer, wheelGradientLayer, wheelMaskLayer,
                leftChevronShadowLayer, leftChevronGradientLayer, leftChevronMaskLayer,
                rightChevronShadowLayer, rightChevronGradientLayer, rightChevronMaskLayer,
                sheenContainerLayer, sheenLayer
            ] + grooveGradientLayers + grooveMaskLayers
        for sub in allLayers {
            sub.contentsScale = scale
        }
    }

    private func layoutVectorArtwork() {
        let iconRect = CGRect(
            x: round((bounds.width - Self.iconSize) * 0.5),
            y: round((bounds.height - Self.iconSize) * 0.5),
            width: Self.iconSize,
            height: Self.iconSize
        )
        let radius = Self.iconSize * 0.225

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        iconHostLayer.frame = iconRect
        tileLayer.frame = iconHostLayer.bounds
        tileLayer.cornerRadius = radius
        topGlowLayer.frame = tileLayer.bounds

        let local = tileLayer.bounds
        tileRimGradientLayer.frame = local
        tileRimMaskLayer.frame = local
        tileRimMaskLayer.path = CGPath(
            roundedRect: local.insetBy(dx: 0.75, dy: 0.75),
            cornerWidth: radius - 0.75,
            cornerHeight: radius - 0.75,
            transform: nil
        )

        shadowLayer.frame = bounds
        shadowLayer.shadowPath = CGPath(
            roundedRect: iconRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        let ringRect = iconRect.insetBy(dx: -4, dy: -4)
        pulseRingLayer.frame = bounds
        pulseRingLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        pulseRingLayer.path = CGPath(
            roundedRect: ringRect, cornerWidth: radius + 4, cornerHeight: radius + 4, transform: nil)

        // Exact proportional geometry matching scripts/generate_icon.swift (tile 824×824)
        let scale = Self.iconSize / 824.0
        let cx = local.midX
        let cy = local.midY

        let wheelW = 232.0 * scale
        let wheelH = 478.0 * scale
        let wheelRect = CGRect(x: cx - wheelW * 0.5, y: cy - wheelH * 0.5, width: wheelW, height: wheelH)
        let wheelPath = CGPath(
            roundedRect: wheelRect, cornerWidth: wheelW * 0.5, cornerHeight: wheelW * 0.5, transform: nil)
        wheelShadowLayer.frame = local
        wheelShadowLayer.path = wheelPath
        wheelGradientLayer.frame = local
        wheelMaskLayer.frame = local
        wheelMaskLayer.path = wheelPath

        let grooveW = 128.0 * scale
        let grooveH = 33.0 * scale
        let offsets: [CGFloat] = [82.0, 0.0, -82.0]
        for (idx, dy) in offsets.enumerated() {
            let rect = CGRect(
                x: cx - grooveW * 0.5, y: cy + dy * scale - grooveH * 0.5, width: grooveW, height: grooveH)
            let path = CGPath(
                roundedRect: rect, cornerWidth: grooveH * 0.5, cornerHeight: grooveH * 0.5, transform: nil)
            grooveGradientLayers[idx].frame = local
            grooveMaskLayers[idx].frame = local
            grooveMaskLayers[idx].path = path
        }

        let strokeW = 52.0 * scale
        let near = 214.0 * scale
        let far = 295.0 * scale
        let extent = 92.0 * scale

        let leftPath = CGMutablePath()
        leftPath.move(to: CGPoint(x: cx - near, y: cy + extent))
        leftPath.addLine(to: CGPoint(x: cx - far, y: cy))
        leftPath.addLine(to: CGPoint(x: cx - near, y: cy - extent))
        leftChevronShadowLayer.frame = local
        leftChevronShadowLayer.lineWidth = strokeW
        leftChevronShadowLayer.path = leftPath
        leftChevronGradientLayer.frame = local
        leftChevronMaskLayer.frame = local
        leftChevronMaskLayer.lineWidth = strokeW
        leftChevronMaskLayer.path = leftPath

        let rightPath = CGMutablePath()
        rightPath.move(to: CGPoint(x: cx + near, y: cy + extent))
        rightPath.addLine(to: CGPoint(x: cx + far, y: cy))
        rightPath.addLine(to: CGPoint(x: cx + near, y: cy - extent))
        rightChevronShadowLayer.frame = local
        rightChevronShadowLayer.lineWidth = strokeW
        rightChevronShadowLayer.path = rightPath
        rightChevronGradientLayer.frame = local
        rightChevronMaskLayer.frame = local
        rightChevronMaskLayer.lineWidth = strokeW
        rightChevronMaskLayer.path = rightPath

        sheenContainerLayer.frame = local
        sheenLayer.frame = CGRect(
            x: -local.width * 0.9,
            y: -local.height * 0.2,
            width: local.width * 0.85,
            height: local.height * 1.4
        )

        CATransaction.commit()
    }

    private func snapToSettled() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let layers: [CALayer] =
            [
                iconHostLayer, wheelShadowLayer, wheelGradientLayer,
                leftChevronShadowLayer, leftChevronGradientLayer,
                rightChevronShadowLayer, rightChevronGradientLayer
            ] + grooveGradientLayers
        for layer in layers {
            layer.removeAllAnimations()
            layer.opacity = 1
            layer.transform = CATransform3DIdentity
        }
        sheenContainerLayer.removeAllAnimations()
        sheenLayer.removeAllAnimations()
        sheenContainerLayer.opacity = 0
        CATransaction.commit()
    }

    private func runTwoActEntrance(speed: Float) {
        layoutVectorArtwork()
        snapToSettled()
        let t0 = CACurrentMediaTime()

        let hostScale = CAKeyframeAnimation(keyPath: "transform.scale")
        hostScale.values = [0.9, 1.018, 1.0]
        hostScale.keyTimes = [0.0, 0.48, 1.0]
        hostScale.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0),
            CAMediaTimingFunction(controlPoints: 0.33, 0.0, 0.20, 1.0)
        ]
        hostScale.duration = 0.88

        let hostY = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hostY.values = [-7.0, -1.5, 0.0]
        hostY.keyTimes = [0.0, 0.48, 1.0]
        hostY.duration = 0.88

        let hostFade = CABasicAnimation(keyPath: "opacity")
        hostFade.fromValue = 0.0
        hostFade.toValue = 1.0
        hostFade.duration = 0.26

        let hostGroup = CAAnimationGroup()
        hostGroup.animations = [hostScale, hostY, hostFade]
        hostGroup.duration = 0.88
        hostGroup.beginTime = t0
        hostGroup.speed = speed
        hostGroup.fillMode = .backwards
        iconHostLayer.add(hostGroup, forKey: "heroEntrance")

        let wheelSpring = CASpringAnimation(keyPath: "transform.scale")
        wheelSpring.fromValue = 0.65
        wheelSpring.toValue = 1.0
        wheelSpring.mass = 0.8
        wheelSpring.stiffness = 260
        wheelSpring.damping = 20
        wheelSpring.duration = wheelSpring.settlingDuration
        wheelSpring.beginTime = t0 + 0.12 / Double(speed)
        wheelSpring.fillMode = .backwards
        wheelSpring.speed = speed
        wheelShadowLayer.add(wheelSpring, forKey: "wheelSpring")
        wheelGradientLayer.add(wheelSpring, forKey: "wheelSpring")

        for (idx, groove) in grooveGradientLayers.enumerated() {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.18
            fade.beginTime = t0 + (0.20 + Double(idx) * 0.065) / Double(speed)
            fade.fillMode = .backwards
            fade.speed = speed
            groove.add(fade, forKey: "grooveTick")
        }

        let chevronPairs: [(CALayer, CALayer, Double)] = [
            (leftChevronShadowLayer, leftChevronGradientLayer, 10.0),
            (rightChevronShadowLayer, rightChevronGradientLayer, -10.0)
        ]
        for (shadow, gradient, offset) in chevronPairs {
            let slide = CASpringAnimation(keyPath: "transform.translation.x")
            slide.fromValue = offset
            slide.toValue = 0.0
            slide.mass = 0.82
            slide.stiffness = 250
            slide.damping = 18
            slide.duration = slide.settlingDuration
            slide.beginTime = t0 + 0.28 / Double(speed)
            slide.fillMode = .backwards
            slide.speed = speed

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.22
            fade.beginTime = t0 + 0.28 / Double(speed)
            fade.fillMode = .backwards
            fade.speed = speed

            shadow.add(slide, forKey: "chevronSlide")
            shadow.add(fade, forKey: "chevronFade")
            gradient.add(slide, forKey: "chevronSlide")
            gradient.add(fade, forKey: "chevronFade")
        }

        triggerSheenSweep(beginTime: t0 + 0.48 / Double(speed), speed: speed)
    }

    private func triggerSheenSweep(beginTime: CFTimeInterval, speed: Float) {
        sheenContainerLayer.removeAllAnimations()
        sheenLayer.removeAllAnimations()

        let containerOpacity = CAKeyframeAnimation(keyPath: "opacity")
        containerOpacity.values = [0.0, 1.0, 1.0, 0.0]
        containerOpacity.keyTimes = [0.0, 0.15, 0.85, 1.0]
        containerOpacity.duration = 0.56
        containerOpacity.beginTime = beginTime
        containerOpacity.speed = speed
        sheenContainerLayer.add(containerOpacity, forKey: "sheenVisible")

        let sweep = CABasicAnimation(keyPath: "transform.translation.x")
        sweep.fromValue = 0.0
        sweep.toValue = Self.iconSize * 2.1
        sweep.duration = 0.56
        sweep.beginTime = beginTime
        sweep.speed = speed
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sheenLayer.add(sweep, forKey: "sheenSweep")
    }
}

struct TopSwitchWelcomeArtworkRepresentable: NSViewRepresentable {
    let reduceMotion: Bool
    let isDark: Bool
    let isAuthorized: Bool
    let slowMotion: Bool

    final class Coordinator {
        var wasAuthorized = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> TopSwitchWelcomeArtworkNSView {
        let view = TopSwitchWelcomeArtworkNSView(reduceMotion: reduceMotion, isDark: isDark, slowMotion: slowMotion)
        context.coordinator.wasAuthorized = isAuthorized
        DispatchQueue.main.async {
            MainActor.assumeIsolated { view.playEntranceIfNeeded() }
        }
        return view
    }

    func updateNSView(_ nsView: TopSwitchWelcomeArtworkNSView, context: Context) {
        nsView.update(reduceMotion: reduceMotion, isDark: isDark)
        if isAuthorized && !context.coordinator.wasAuthorized {
            nsView.triggerSuccessPulse()
        }
        context.coordinator.wasAuthorized = isAuthorized
    }

    static func dismantleNSView(_ nsView: TopSwitchWelcomeArtworkNSView, coordinator: Coordinator) {
        nsView.stop()
    }
}
