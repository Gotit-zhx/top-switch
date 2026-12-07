import SwiftUI
import TopSwitchCore

/// 仅底部圆角的矩形 Shape（兼容 macOS 13+）
private struct BottomRoundedTabShape: InsettableShape {
    let radius: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let cr = min(radius, min(r.width / 2, r.height))
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cr))
        path.addArc(
            tangent1End: CGPoint(x: r.maxX, y: r.maxY),
            tangent2End: CGPoint(x: r.maxX - cr, y: r.maxY),
            radius: cr
        )
        path.addLine(to: CGPoint(x: r.minX + cr, y: r.maxY))
        path.addArc(
            tangent1End: CGPoint(x: r.minX, y: r.maxY),
            tangent2End: CGPoint(x: r.minX, y: r.maxY - cr),
            radius: cr
        )
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// 原生 macOS 连续曲率圆角应用图标（严格还原参考图：天蓝至钴蓝渐变 + 顶部浅冰蓝菜单栏 + 立体滚轮胶囊 + 左右白尖角）
struct AppBrandIconView: View {
    let size: CGFloat

    private var ridgeCount: Int {
        if size <= 30 { return 4 }
        if size <= 48 { return 5 }
        return 7
    }

    var body: some View {
        let cornerRadius = size * 0.225
        let wheelWidth = size * 0.27
        let wheelHeight = size * 0.60
        let ridgeWidth = wheelWidth * 0.58
        let ridgeHeight = max(1.1, size * (size <= 30 ? 0.032 : 0.023))

        ZStack {
            // 天蓝 -> 蔚蓝 -> 钴蓝背景渐变
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.41, green: 0.85, blue: 1.00), location: 0.0),
                            .init(color: Color(red: 0.19, green: 0.62, blue: 1.00), location: 0.52),
                            .init(color: Color(red: 0.10, green: 0.36, blue: 1.00), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // 顶部浅冰蓝菜单栏标签（贴顶，先撑满 size×size 再按完整图标圆角裁切）
            VStack(spacing: 0) {
                BottomRoundedTabShape(radius: size * 0.042)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.88, green: 0.96, blue: 1.0).opacity(0.76),
                                Color(red: 0.76, green: 0.92, blue: 1.0).opacity(0.60)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        BottomRoundedTabShape(radius: size * 0.042)
                            .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5)
                    )
                    .frame(width: size * 0.675, height: size * 0.145)
                    .shadow(color: Color.blue.opacity(0.14), radius: size * 0.02, y: size * 0.01)

                Spacer(minLength: 0)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

            // 中央立体滚轮 + 左右白色尖角
            HStack(spacing: size * 0.085) {
                Image(systemName: "chevron.left")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(.white.opacity(0.96))

                ZStack {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color(red: 0.98, green: 0.99, blue: 1.00), location: 0.0),
                                    .init(color: Color(red: 0.93, green: 0.95, blue: 0.97), location: 0.60),
                                    .init(color: Color(red: 0.81, green: 0.85, blue: 0.90), location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: Color(red: 0.02, green: 0.10, blue: 0.34).opacity(0.24), radius: size * 0.04, y: size * 0.025)

                    VStack(spacing: (wheelHeight * 0.72 - CGFloat(ridgeCount) * ridgeHeight) / CGFloat(max(1, ridgeCount - 1))) {
                        ForEach(0..<ridgeCount, id: \.self) { _ in
                            Capsule(style: .continuous)
                                .fill(Color(red: 0.73, green: 0.76, blue: 0.81).opacity(0.92))
                                .frame(width: ridgeWidth, height: ridgeHeight)
                        }
                    }
                }
                .frame(width: wheelWidth, height: wheelHeight)

                Image(systemName: "chevron.right")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(.white.opacity(0.96))
            }
            .offset(y: size * 0.045)

            // 顶部微妙高光外框
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.36), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.14), radius: size * 0.07, y: size * 0.035)
    }
}

/// 仿 macOS「系统设置」行首彩色圆角语义图标徽章
struct SettingsCategoryBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 24

    var body: some View {
        let radius = size * 0.26
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.88), tint],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
        }
        .frame(width: size, height: size)
    }
}

/// 圆角胶囊运行状态指示器
struct StatusCapsuleBadge: View {
    let isTrusted: Bool
    let isEnabled: Bool
    let isRunning: Bool

    private var descriptor: (text: String, color: Color) {
        if !isTrusted {
            return (L10n.string("status.permission_needed"), .orange)
        }
        if !isEnabled {
            return (L10n.string("status.paused"), .secondary)
        }
        if isRunning {
            return (L10n.string("status.active"), .green)
        }
        return (L10n.string("status.stopped"), .orange)
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(descriptor.color)
                .frame(width: 6.5, height: 6.5)
            Text(descriptor.text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(descriptor.color == .secondary ? .secondary : descriptor.color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(descriptor.color.opacity(0.12))
        )
    }
}

/// 仿 macOS 键盘设置立体键帽组合
struct KeycapComboBadge: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 18, minHeight: 18)
                    .padding(.horizontal, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.6)
                            )
                    )
            }
        }
    }
}

/// 双栏可视化方向映射预览组件（同时展示鼠标与触控板各自的上下/左右方向映射）
struct DirectionMappingVisualizer: View {
    let invertWheelVertical: Bool
    let invertWheelHorizontal: Bool
    let invertSwipeVertical: Bool
    let invertSwipeHorizontal: Bool
    let compact: Bool
    var primaryTarget: String = L10n.string("direction.space.left")
    var secondaryTarget: String = L10n.string("direction.space.right")

    var body: some View {
        HStack(spacing: 0) {
            mappingColumn(
                title: L10n.string("direction.column.mouse"),
                symbol: "computermouse",
                verticalActions: (
                    (L10n.string("direction.mouse.up"), "arrow.up", invertWheelVertical ? secondaryTarget : primaryTarget),
                    (L10n.string("direction.mouse.down"), "arrow.down", invertWheelVertical ? primaryTarget : secondaryTarget)
                ),
                horizontalActions: (
                    (L10n.string("direction.mouse.left"), "arrow.left", invertWheelHorizontal ? secondaryTarget : primaryTarget),
                    (L10n.string("direction.mouse.right"), "arrow.right", invertWheelHorizontal ? primaryTarget : secondaryTarget)
                )
            )
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertWheelVertical)
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertWheelHorizontal)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 0.5)
                .padding(.vertical, compact ? 4 : 6)

            mappingColumn(
                title: L10n.string("direction.column.trackpad"),
                symbol: "hand.draw",
                verticalActions: (
                    (L10n.string("direction.trackpad.up"), "arrow.up", invertSwipeVertical ? secondaryTarget : primaryTarget),
                    (L10n.string("direction.trackpad.down"), "arrow.down", invertSwipeVertical ? primaryTarget : secondaryTarget)
                ),
                horizontalActions: (
                    (L10n.string("direction.trackpad.left"), "arrow.left", invertSwipeHorizontal ? secondaryTarget : primaryTarget),
                    (L10n.string("direction.trackpad.right"), "arrow.right", invertSwipeHorizontal ? primaryTarget : secondaryTarget)
                )
            )
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertSwipeVertical)
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertSwipeHorizontal)
        }
        .padding(.vertical, compact ? 8 : 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.038))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
                )
        )
    }

    private func mappingColumn(
        title: String,
        symbol: String,
        verticalActions: ((String, String, String), (String, String, String)),
        horizontalActions: ((String, String, String), (String, String, String))
    ) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 5) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 10 : 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 1)

            mappingRow(action: verticalActions.0.0, arrow: verticalActions.0.1, target: verticalActions.0.2)
            mappingRow(action: verticalActions.1.0, arrow: verticalActions.1.1, target: verticalActions.1.2)

            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 0.5)
                .padding(.vertical, 2)

            mappingRow(action: horizontalActions.0.0, arrow: horizontalActions.0.1, target: horizontalActions.0.2)
            mappingRow(action: horizontalActions.1.0, arrow: horizontalActions.1.1, target: horizontalActions.1.2)
        }
        .padding(.horizontal, compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func mappingRow(action: String, arrow: String, target: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: arrow)
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 11)
            Text(action)
                .font(.system(size: compact ? 11 : 12))
                .foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text(target)
                .font(.system(size: compact ? 11 : 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }
}

/// 数值标签胶囊（等宽字体，用于滑块右侧）
struct ValuePillBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
    }
}
