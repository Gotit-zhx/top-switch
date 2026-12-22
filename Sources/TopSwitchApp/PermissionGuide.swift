import AppKit
import SwiftUI
import TopSwitchCore

/// AppKit coordinates. Never overlay the switch or the list's add/remove buttons.
struct GuidePlacement: Equatable {
    enum Side: String {
        case below
        case left
        case right
        case above
    }

    let frame: CGRect
    let side: Side

    static func beside(_ target: CGRect, screens: [CGRect]) -> Self? {
        func overlap(_ screen: CGRect) -> CGFloat {
            let rect = screen.intersection(target)
            return rect.isNull ? 0 : rect.width * rect.height
        }
        guard let screen = screens.max(by: { overlap($0) < overlap($1) }), overlap(screen) > 0 else { return nil }
        let area = screen.insetBy(dx: DesignTokens.Spacing.sm, dy: DesignTokens.Spacing.sm)
        let gap: CGFloat = DesignTokens.Spacing.md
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

struct PermissionGuide: View {
    @ObservedObject var model: PermissionOnboardingViewModel
    @Environment(\.interfaceDisplay) private var display
    @ViewState private var hovering = false
    var compact = false

    private var secondary: Color { display.highContrast ? .primary : .secondary }
    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
    }
    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
    }

    var body: some View {
        guideSurface
            .opacity(model.isDragging && !display.reduceTransparency ? DesignTokens.Opacity.dragDim : 1)
            .animation(
                display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.quick),
                value: model.isDragging
            )
            .animation(
                display.reduceMotion ? nil : .easeInOut(duration: DesignTokens.Animation.smooth),
                value: model.guide
            )
            .animation(
                display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.quick),
                value: model.settingsBehind
            )
            .animation(
                display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.quick),
                value: model.dropped
            )
    }

    @ViewBuilder
    private var guideSurface: some View {
        let content = VStack(alignment: .leading, spacing: DesignTokens.Spacing.standard) {
            HStack(spacing: DesignTokens.Spacing.md) {
                if model.guide == .opening {
                    if display.reduceMotion {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(secondary)
                            .accessibilityHidden(true)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                Text(
                    L10n.string(
                        model.guide == .opening
                            ? "onboarding.opening"
                            : (compact ? "onboarding.turn_on_short" : "onboarding.turn_on")
                    )
                )
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DesignTokens.Spacing.xxs)
                if model.settingsBehind {
                    Button {
                        model.onOpenSystemSettings?()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .help(L10n.string("onboarding.reopen_settings"))
                    .accessibilityLabel(L10n.string("onboarding.reopen_settings"))
                    .accessibilityIdentifier("onboarding.guide.reopen")
                }
                Button {
                    model.onCloseGuide?()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
                        .contentShape(Rectangle())
                }
                .help(L10n.string("onboarding.cancel"))
                .accessibilityLabel(L10n.string("onboarding.cancel"))
                .accessibilityIdentifier("onboarding.guide.close")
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
        .padding(.horizontal, DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        if display.reduceTransparency || display.highContrast {
            content
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(panelShape)
                .overlay(
                    panelShape.strokeBorder(
                        .primary.opacity(
                            display.highContrast
                                ? DesignTokens.Opacity.highContrastBorder
                                : DesignTokens.Opacity.subtleBorder
                        )
                    )
                )
        } else if #available(macOS 26, *) {
            content
                .glassEffect(.regular, in: panelShape)
                .overlay(panelShape.strokeBorder(.primary.opacity(DesignTokens.Opacity.subtleBorder)))
        } else {
            content
                .background(Rectangle().fill(.regularMaterial))
                .clipShape(panelShape)
                .overlay(panelShape.strokeBorder(.primary.opacity(DesignTokens.Opacity.subtleBorder)))
        }
    }

    private func dragRow(_ side: GuidePlacement.Side) -> some View {
        let hint = L10n.string("onboarding.drag." + side.rawValue)
        return HStack(spacing: DesignTokens.Spacing.md) {
            AppBrandIconView(size: 38)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(L10n.string("app.name")).font(.headline)
                if compact {
                    Text(hint).font(.callout).foregroundStyle(secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "hand.draw")
                .font(.title3)
                .foregroundStyle(display.highContrast ? Color.primary : Color.accentColor)
            if !compact {
                Text(hint).font(.callout).foregroundStyle(secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, DesignTokens.Spacing.standard)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(Color(nsColor: .controlBackgroundColor), in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                hovering
                    ? Color.accentColor
                    : .primary.opacity(
                        display.highContrast
                            ? DesignTokens.Opacity.highContrastBorder
                            : DesignTokens.Opacity.subtleBorder
                    )
            )
        )
        .overlay(
            AppBundleDragView(
                onDragStateChanged: { model.isDragging = $0 },
                onDropCompleted: { model.dropped = $0 }
            )
            .accessibilityHidden(true)
        )
        .onHover { hovering = $0 }
        .animation(display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.fast), value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("app.name"))
        .accessibilityHint(L10n.format("onboarding.drag_accessibility_hint", hint, L10n.string("onboarding.add")))
        .accessibilityIdentifier("onboarding.guide.drag_row")
    }
}
