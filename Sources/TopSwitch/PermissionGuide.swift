import AppKit
import SwiftUI
import TopSwitchCore

/// AppKit coordinates. Never overlay the switch or the list's add/remove buttons.
struct GuidePlacement: Equatable {
    enum Side: String { case below, left, right, above }
    let frame: CGRect
    let side: Side

    static func beside(_ target: CGRect, screens: [CGRect]) -> Self? {
        func overlap(_ screen: CGRect) -> CGFloat {
            let r = screen.intersection(target)
            return r.isNull ? 0 : r.width * r.height
        }
        guard let screen = screens.max(by: { overlap($0) < overlap($1) }), overlap(screen) > 0 else { return nil }
        let area = screen.insetBy(dx: 6, dy: 6)
        let gap: CGFloat = 8
        func fit(_ side: Side, width: CGFloat, height: CGFloat) -> Self? {
            guard width <= area.width, height <= area.height else { return nil }
            // Align with the content column, excluding the sidebar.
            var x = min(max(target.midX + min(110, target.width * 0.14) - width / 2, area.minX), area.maxX - width)
            var y = min(max(target.midY - height / 2, area.minY), area.maxY - height)
            switch side {
            case .below: y = target.minY - gap - height
            case .above: y = target.maxY + gap
            case .left: x = target.minX - width - gap
            case .right: x = target.maxX + gap
            }
            let rect = CGRect(x: x.rounded(), y: y.rounded(), width: width, height: height)
            return area.contains(rect) ? Self(frame: rect, side: side) : nil
        }
        if let below = fit(.below, width: 400, height: 138) { return below }
        let sides: [Side] = target.midX > area.midX ? [.left, .right] : [.right, .left]
        for width: CGFloat in [400, 304, 252] {
            for side in sides {
                if let match = fit(side, width: width, height: width == 400 ? 138 : 182) { return match }
            }
        }
        return fit(.above, width: 400, height: 138)
    }
}

/// Drag an actual file URL from anywhere in the row. A completed drop is not a permission check.
private final class BundleDragSource: NSView, NSDraggingSource {
    private var start: CGPoint?
    weak var model: PermissionOnboardingViewModel?
    var icon: NSImage?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { start = nil }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        guard let start, hypot(point.x - start.x, point.y - start.y) >= 3,
              let image = icon?.copy() as? NSImage else { return }
        self.start = nil
        let bundle = Bundle.main
        let url = bundle.bundleURL.pathExtension == "app" ? bundle.bundleURL : bundle.executableURL ?? bundle.bundleURL
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let cursor = convert(point, from: nil)
        image.size = NSSize(width: 42, height: 42)
        item.setDraggingFrame(NSRect(x: cursor.x - 21, y: cursor.y - 21, width: 42, height: 42), contents: image)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        model?.isDragging = true
        window?.ignoresMouseEvents = true
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        window?.ignoresMouseEvents = false
        model?.isDragging = false
        model?.dropped = !operation.isEmpty
    }
}

private struct DragSurface: NSViewRepresentable {
    let model: PermissionOnboardingViewModel
    @Environment(\.colorScheme) private var scheme
    func makeNSView(context: Context) -> BundleDragSource { BundleDragSource() }
    func updateNSView(_ view: BundleDragSource, context: Context) {
        view.model = model
        view.icon = AppBrandIconView.image(for: scheme)
    }
}

struct PermissionGuide: View {
    @ObservedObject var model: PermissionOnboardingViewModel
    @Environment(\.interfaceDisplay) private var display
    @ViewState private var hovering = false
    var compact = false
    private var secondary: Color { display.highContrast ? .primary : .secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                if model.guide == .opening && !display.reduceMotion {
                    ProgressView().controlSize(.small)
                }
                Text(L10n.string(model.guide == .opening ? "onboarding.opening" :
                        compact ? "onboarding.turn_on_short" : "onboarding.turn_on"))
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                if model.settingsBehind {
                    Button { model.onOpenSystemSettings?() } label: { Image(systemName: "gearshape") }
                        .help(L10n.string("onboarding.reopen_settings"))
                        .accessibilityLabel(L10n.string("onboarding.reopen_settings"))
                }
                Button { model.onCloseGuide?() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .help(L10n.string("onboarding.cancel"))
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(L10n.string("onboarding.cancel"))
            }
            .buttonStyle(.borderless)
            if case .positioned(let side) = model.guide {
                dragRow(side)
                Text(L10n.string(model.dropped ? "onboarding.confirm" : "onboarding.add"))
                    .foregroundStyle(secondary)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if display.reduceTransparency || display.highContrast { Color(nsColor: .windowBackgroundColor) }
            else { Rectangle().fill(.regularMaterial) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(.primary.opacity(display.highContrast ? 0.5 : 0.12)))
        .opacity(model.isDragging && !display.reduceTransparency ? 0.38 : 1)
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.14), value: model.isDragging)
        .animation(display.reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.guide)
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.14), value: model.settingsBehind)
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.14), value: model.dropped)
    }

    private func dragRow(_ side: GuidePlacement.Side) -> some View {
        let hint = L10n.string("onboarding.drag." + side.rawValue)
        return HStack(spacing: 8) {
            AppBrandIconView(size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.string("app.name")).font(.headline)
                if compact { Text(hint).font(.callout).foregroundStyle(secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: "hand.draw").font(.title3).foregroundColor(.accentColor)
            if !compact { Text(hint).font(.callout).foregroundStyle(secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(
            hovering ? Color.accentColor : .primary.opacity(display.highContrast ? 0.5 : 0.12)))
        .overlay(DragSurface(model: model).accessibilityHidden(true))
        .onHover { hovering = $0 }
        .animation(display.reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("app.name"))
        .accessibilityHint(hint + " " + L10n.string("onboarding.add"))
    }
}
