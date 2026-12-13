import AppKit
import QuartzCore
import SwiftUI

/// 纯原生 CoreAnimation 两幕 Hero 图标动效（精准复刻 TopSwitch 几何图标，零第三方依赖，关闭即销毁）
/// Act 1: 蓝色/深色圆角底座展开 → 中央白色胶囊滚轮与三条凹槽依次点亮 → 左右尖括号对称弹簧舒展 + 流光扫过
/// Act 2: 丝滑归位，触发下方标题与 3 条核心价值卡片交错淡入
final class TopSwitchWelcomeArtworkNSView: NSView, NSDraggingSource {
    static let stageSize = NSSize(width: 164, height: 112)
    static let iconSize: CGFloat = 92

    private let pulseRingLayer = CAShapeLayer()
    private let shadowLayer = CALayer()
    private let iconHostLayer = CALayer()
    private let tileLayer = CAGradientLayer()
    private let topGlowLayer = CAGradientLayer()
    private let tileRimLayer = CAShapeLayer()
    private let wheelLayer = CAShapeLayer()
    private let grooveLayers: [CAShapeLayer] = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
    private let leftChevronLayer = CAShapeLayer()
    private let rightChevronLayer = CAShapeLayer()
    private let sheenContainerLayer = CALayer()
    private let sheenLayer = CAGradientLayer()

    private var reduceMotion: Bool
    private var slowMotion: Bool
    private var isDark: Bool
    private var hasPlayedEntrance = false
    private var stopped = false
    private var dragStart: NSPoint?
    private let appURL: URL

    var onEntranceSettled: (() -> Void)?

    init(reduceMotion: Bool, isDark: Bool, slowMotion: Bool = false) {
        self.reduceMotion = reduceMotion
        self.isDark = isDark
        self.slowMotion = slowMotion
        let bundle = Bundle.main
        self.appURL = bundle.bundleURL.pathExtension == "app"
            ? bundle.bundleURL
            : (bundle.executableURL ?? bundle.bundleURL)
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

    deinit { stop() }

    override var mouseDownCanMoveWindow: Bool { false }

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
              let dragImage = icon.copy() as? NSImage else { return }
        dragStart = nil
        let draggingItem = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        let frame = iconHostLayer.frame
        dragImage.size = frame.size
        draggingItem.setDraggingFrame(frame, contents: dragImage)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if iconHostLayer.frame.contains(point) {
            replayEntrance(slowMotion: event.modifierFlags.contains(.shift))
            return
        }
        super.rightMouseDown(with: event)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContentsScale()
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
            onEntranceSettled?()
            return
        }
        runTwoActEntrance(speed: slowMotion ? 0.32 : 1.0)
    }

    func replayEntrance(slowMotion: Bool) {
        guard !stopped else { return }
        self.slowMotion = slowMotion
        hasPlayedEntrance = true
        if reduceMotion {
            snapToSettled()
            return
        }
        runTwoActEntrance(speed: slowMotion ? 0.32 : 1.0)
    }

    func triggerSuccessPulse() {
        guard !stopped else { return }
        layoutVectorArtwork()
        guard !reduceMotion else {
            pulseRingLayer.opacity = 0
            return
        }
        pulseRingLayer.removeAllAnimations()
        pulseRingLayer.strokeColor = NSColor.systemGreen.cgColor

        let scaleAnim = CABasicAnimation(keyPath: "transform.scale")
        scaleAnim.fromValue = 0.96
        scaleAnim.toValue = 1.28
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
        pop.fromValue = 1.08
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
        pulseRingLayer.removeAllAnimations()
        iconHostLayer.removeAllAnimations()
        wheelLayer.removeAllAnimations()
        grooveLayers.forEach { $0.removeAllAnimations() }
        leftChevronLayer.removeAllAnimations()
        rightChevronLayer.removeAllAnimations()
        sheenContainerLayer.removeAllAnimations()
        sheenLayer.removeAllAnimations()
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

        tileLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        tileLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        tileLayer.cornerCurve = .continuous
        tileLayer.masksToBounds = true
        iconHostLayer.addSublayer(tileLayer)

        topGlowLayer.type = .radial
        topGlowLayer.startPoint = CGPoint(x: 0.25, y: 0.92)
        topGlowLayer.endPoint = CGPoint(x: 0.92, y: 0.12)
        tileLayer.addSublayer(topGlowLayer)

        tileRimLayer.fillColor = nil
        tileRimLayer.lineWidth = 1.25
        tileLayer.addSublayer(tileRimLayer)

        wheelLayer.shadowOpacity = 1.0
        wheelLayer.shadowRadius = 4.2
        wheelLayer.shadowOffset = CGSize(width: 0, height: -2)
        tileLayer.addSublayer(wheelLayer)

        for groove in grooveLayers {
            tileLayer.addSublayer(groove)
        }

        for chevron in [leftChevronLayer, rightChevronLayer] {
            chevron.fillColor = nil
            chevron.lineCap = .round
            chevron.lineJoin = .round
            chevron.shadowOpacity = 1.0
            chevron.shadowRadius = 3.5
            chevron.shadowOffset = CGSize(width: 0, height: -1.5)
            tileLayer.addSublayer(chevron)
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

    private func applyAppearanceColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isDark {
            shadowLayer.shadowColor = CGColor(srgbRed: 0.0, green: 0.42, blue: 1.0, alpha: 0.22)
            tileLayer.colors = [
                CGColor(srgbRed: 0.133, green: 0.161, blue: 0.212, alpha: 1.0),
                CGColor(srgbRed: 0.067, green: 0.086, blue: 0.137, alpha: 1.0),
                CGColor(srgbRed: 0.035, green: 0.055, blue: 0.094, alpha: 1.0)
            ]
            topGlowLayer.colors = [
                CGColor(srgbRed: 0.28, green: 0.45, blue: 0.67, alpha: 0.28),
                CGColor(srgbRed: 0.28, green: 0.45, blue: 0.67, alpha: 0.0)
            ]
            tileRimLayer.strokeColor = CGColor(srgbRed: 0.61, green: 0.84, blue: 1.0, alpha: 0.22)
            let fg = CGColor(srgbRed: 0.35, green: 0.78, blue: 1.0, alpha: 1.0)
            wheelLayer.fillColor = fg
            wheelLayer.shadowColor = CGColor(srgbRed: 0.0, green: 0.42, blue: 1.0, alpha: 0.30)
            for groove in grooveLayers {
                groove.fillColor = CGColor(srgbRed: 0.07, green: 0.10, blue: 0.17, alpha: 0.85)
            }
            leftChevronLayer.strokeColor = fg
            rightChevronLayer.strokeColor = fg
            leftChevronLayer.shadowColor = CGColor(srgbRed: 0.0, green: 0.42, blue: 1.0, alpha: 0.28)
            rightChevronLayer.shadowColor = CGColor(srgbRed: 0.0, green: 0.42, blue: 1.0, alpha: 0.28)
        } else {
            shadowLayer.shadowColor = CGColor(srgbRed: 0.02, green: 0.15, blue: 0.44, alpha: 0.32)
            tileLayer.colors = [
                CGColor(srgbRed: 0.145, green: 0.757, blue: 1.0, alpha: 1.0),
                CGColor(srgbRed: 0.031, green: 0.482, blue: 1.0, alpha: 1.0),
                CGColor(srgbRed: 0.090, green: 0.290, blue: 0.937, alpha: 1.0)
            ]
            topGlowLayer.colors = [
                CGColor(srgbRed: 0.68, green: 1.0, blue: 1.0, alpha: 0.40),
                CGColor(srgbRed: 0.68, green: 1.0, blue: 1.0, alpha: 0.0)
            ]
            tileRimLayer.strokeColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30)
            let fg = CGColor(srgbRed: 0.98, green: 0.99, blue: 1.0, alpha: 1.0)
            wheelLayer.fillColor = fg
            wheelLayer.shadowColor = CGColor(srgbRed: 0.02, green: 0.15, blue: 0.44, alpha: 0.32)
            for groove in grooveLayers {
                groove.fillColor = CGColor(srgbRed: 0.07, green: 0.43, blue: 0.96, alpha: 0.92)
            }
            leftChevronLayer.strokeColor = fg
            rightChevronLayer.strokeColor = fg
            leftChevronLayer.shadowColor = CGColor(srgbRed: 0.02, green: 0.15, blue: 0.44, alpha: 0.28)
            rightChevronLayer.shadowColor = CGColor(srgbRed: 0.02, green: 0.15, blue: 0.44, alpha: 0.28)
        }
        CATransaction.commit()
    }

    private func updateContentsScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        for sub in [pulseRingLayer, shadowLayer, iconHostLayer, tileLayer, topGlowLayer, tileRimLayer,
                    wheelLayer, leftChevronLayer, rightChevronLayer, sheenContainerLayer, sheenLayer] + grooveLayers {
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
        let r = Self.iconSize * 0.225

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        iconHostLayer.frame = iconRect
        tileLayer.frame = iconHostLayer.bounds
        tileLayer.cornerRadius = r
        topGlowLayer.frame = tileLayer.bounds

        let local = tileLayer.bounds
        tileRimLayer.frame = local
        tileRimLayer.path = CGPath(roundedRect: local.insetBy(dx: 0.75, dy: 0.75),
                                   cornerWidth: r - 0.75, cornerHeight: r - 0.75, transform: nil)

        shadowLayer.frame = bounds
        shadowLayer.shadowPath = CGPath(roundedRect: iconRect, cornerWidth: r, cornerHeight: r, transform: nil)

        let ringRect = iconRect.insetBy(dx: -4, dy: -4)
        pulseRingLayer.frame = bounds
        pulseRingLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        pulseRingLayer.path = CGPath(roundedRect: ringRect, cornerWidth: r + 4, cornerHeight: r + 4, transform: nil)

        // Exact proportional geometry matching scripts/generate_icon.swift (tile 824×824)
        let s = Self.iconSize / 824.0
        let cx = local.midX
        let cy = local.midY

        // Center scroll wheel capsule: 232 × 478
        let wheelW = 232.0 * s
        let wheelH = 478.0 * s
        let wheelRect = CGRect(x: cx - wheelW * 0.5, y: cy - wheelH * 0.5, width: wheelW, height: wheelH)
        wheelLayer.frame = local
        wheelLayer.path = CGPath(roundedRect: wheelRect, cornerWidth: wheelW * 0.5, cornerHeight: wheelW * 0.5, transform: nil)

        // 3 grooves at dy = [-82, 0, +82], width = 128, height = 33
        let grooveW = 128.0 * s
        let grooveH = 33.0 * s
        let offsets: [CGFloat] = [82.0, 0.0, -82.0]
        for (idx, dy) in offsets.enumerated() {
            let rect = CGRect(x: cx - grooveW * 0.5, y: cy + dy * s - grooveH * 0.5, width: grooveW, height: grooveH)
            grooveLayers[idx].frame = local
            grooveLayers[idx].path = CGPath(roundedRect: rect, cornerWidth: grooveH * 0.5, cornerHeight: grooveH * 0.5, transform: nil)
        }

        // Left & right chevrons (near=214, far=295, extent=92, stroke=52)
        let strokeW = 52.0 * s
        let near = 214.0 * s
        let far = 295.0 * s
        let extent = 92.0 * s

        let leftPath = CGMutablePath()
        leftPath.move(to: CGPoint(x: cx - near, y: cy + extent))
        leftPath.addLine(to: CGPoint(x: cx - far, y: cy))
        leftPath.addLine(to: CGPoint(x: cx - near, y: cy - extent))
        leftChevronLayer.frame = local
        leftChevronLayer.lineWidth = strokeW
        leftChevronLayer.path = leftPath

        let rightPath = CGMutablePath()
        rightPath.move(to: CGPoint(x: cx + near, y: cy + extent))
        rightPath.addLine(to: CGPoint(x: cx + far, y: cy))
        rightPath.addLine(to: CGPoint(x: cx + near, y: cy - extent))
        rightChevronLayer.frame = local
        rightChevronLayer.lineWidth = strokeW
        rightChevronLayer.path = rightPath

        sheenContainerLayer.frame = local
        sheenLayer.frame = CGRect(x: -local.width * 0.9, y: -local.height * 0.2, width: local.width * 0.85, height: local.height * 1.4)

        CATransaction.commit()
    }

    private func snapToSettled() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        iconHostLayer.removeAllAnimations()
        wheelLayer.removeAllAnimations()
        grooveLayers.forEach { $0.removeAllAnimations(); $0.opacity = 1 }
        leftChevronLayer.removeAllAnimations()
        rightChevronLayer.removeAllAnimations()
        sheenContainerLayer.removeAllAnimations()
        sheenLayer.removeAllAnimations()
        iconHostLayer.opacity = 1
        iconHostLayer.transform = CATransform3DIdentity
        wheelLayer.opacity = 1
        wheelLayer.transform = CATransform3DIdentity
        leftChevronLayer.opacity = 1
        leftChevronLayer.transform = CATransform3DIdentity
        rightChevronLayer.opacity = 1
        rightChevronLayer.transform = CATransform3DIdentity
        sheenContainerLayer.opacity = 0
        CATransaction.commit()
    }

    private func runTwoActEntrance(speed: Float) {
        layoutVectorArtwork()
        snapToSettled()
        let t0 = CACurrentMediaTime()

        let hostScale = CAKeyframeAnimation(keyPath: "transform.scale")
        hostScale.values = [0.74, 1.07, 1.0]
        hostScale.keyTimes = [0.0, 0.48, 1.0]
        hostScale.timingFunctions = [
            CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0),
            CAMediaTimingFunction(controlPoints: 0.33, 0.0, 0.20, 1.0)
        ]
        hostScale.duration = 0.88

        let hostY = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hostY.values = [-12.0, -3.0, 0.0]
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

        // Center capsule springs in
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
        wheelLayer.add(wheelSpring, forKey: "wheelSpring")

        // 3 grooves light up top -> bottom like a tactile scroll tick
        for (idx, groove) in grooveLayers.enumerated() {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.18
            fade.beginTime = t0 + (0.20 + Double(idx) * 0.065) / Double(speed)
            fade.fillMode = .backwards
            fade.speed = speed
            groove.add(fade, forKey: "grooveTick")
        }

        // Left & right chevrons expand outward on damped springs
        for (layer, offset) in [(leftChevronLayer, 10.0), (rightChevronLayer, -10.0)] {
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
            layer.add(slide, forKey: "chevronSlide")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.22
            fade.beginTime = t0 + 0.28 / Double(speed)
            fade.fillMode = .backwards
            fade.speed = speed
            layer.add(fade, forKey: "chevronFade")
        }

        triggerSheenSweep(beginTime: t0 + 0.48 / Double(speed), speed: speed)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30 / Double(speed)) { [weak self] in
            guard let self, !self.stopped else { return }
            self.onEntranceSettled?()
        }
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

/// 零第三方依赖的原生 CAEmitterLayer 双角彩纸庆祝层（严格遵守 Reduce Motion，播完即彻底销毁）
@MainActor
final class WelcomeCelebrationOverlay {
    private var windows: [NSWindow] = []
    private var finishWork: DispatchWorkItem?
    private var motionObserver: NSObjectProtocol?

    func celebrate() {
        stop()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        let targetScreens = NSScreen.screens.isEmpty ? [] : [NSScreen.main ?? NSScreen.screens[0]]
        for screen in targetScreens {
            let panel = NonActivatingCelebrationPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            panel.isReleasedWhenClosed = false

            let host = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            if let rootLayer = host.layer {
                rootLayer.addSublayer(makeCannon(in: rootLayer.bounds, isLeft: true))
                rootLayer.addSublayer(makeCannon(in: rootLayer.bounds, isLeft: false))
            }
            panel.contentView = host
            panel.orderFrontRegardless()
            windows.append(panel)
        }

        motionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { self?.stop() }
            }
        }

        let stopBirth = DispatchWorkItem { [weak self] in
            for window in self?.windows ?? [] {
                for sub in window.contentView?.layer?.sublayers ?? [] {
                    (sub as? CAEmitterLayer)?.birthRate = 0
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: stopBirth)

        let cleanup = DispatchWorkItem { [weak self] in self?.stop() }
        finishWork = cleanup
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.35, execute: cleanup)
    }

    func stop() {
        finishWork?.cancel()
        finishWork = nil
        if let observer = motionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            motionObserver = nil
        }
        for window in windows {
            window.contentView?.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        windows.removeAll()
    }

    private func makeCannon(in bounds: CGRect, isLeft: Bool) -> CAEmitterLayer {
        let emitter = CAEmitterLayer()
        emitter.emitterPosition = CGPoint(x: isLeft ? 24 : bounds.width - 24, y: 24)
        emitter.emitterSize = CGSize(width: 24, height: 24)
        emitter.emitterShape = .rectangle
        emitter.renderMode = .unordered

        let palette: [NSColor] = [
            NSColor(srgbRed: 0.14, green: 0.68, blue: 1.00, alpha: 1),
            NSColor(srgbRed: 0.16, green: 0.85, blue: 0.55, alpha: 1),
            NSColor(srgbRed: 1.00, green: 0.78, blue: 0.18, alpha: 1),
            NSColor(srgbRed: 1.00, green: 0.36, blue: 0.44, alpha: 1),
            NSColor(srgbRed: 0.68, green: 0.40, blue: 1.00, alpha: 1)
        ]
        let particleImage = Self.confettiParticleCGImage()

        emitter.emitterCells = palette.map { color in
            let cell = CAEmitterCell()
            cell.contents = particleImage
            cell.color = color.cgColor
            cell.birthRate = 28
            cell.lifetime = 1.9
            cell.lifetimeRange = 0.45
            cell.velocity = 760
            cell.velocityRange = 220
            cell.emissionLongitude = isLeft ? (.pi * 0.34) : (.pi * 0.66)
            cell.emissionRange = .pi * 0.22
            cell.yAcceleration = -520
            cell.spin = 3.2
            cell.spinRange = 5.0
            cell.scale = 0.65
            cell.scaleRange = 0.30
            cell.alphaSpeed = -0.45
            return cell
        }
        return emitter
    }

    private static func confettiParticleCGImage() -> CGImage? {
        let size = NSSize(width: 16, height: 8)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 2.5, yRadius: 2.5).fill()
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}

private final class NonActivatingCelebrationPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct TopSwitchWelcomeArtworkRepresentable: NSViewRepresentable {
    let reduceMotion: Bool
    let isDark: Bool
    let isAuthorized: Bool
    let slowMotion: Bool
    let onEntranceSettled: () -> Void

    final class Coordinator {
        var wasAuthorized = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> TopSwitchWelcomeArtworkNSView {
        let view = TopSwitchWelcomeArtworkNSView(reduceMotion: reduceMotion, isDark: isDark, slowMotion: slowMotion)
        view.onEntranceSettled = onEntranceSettled
        context.coordinator.wasAuthorized = isAuthorized
        DispatchQueue.main.async { view.playEntranceIfNeeded() }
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
