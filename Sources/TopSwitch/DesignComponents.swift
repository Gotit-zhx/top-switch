import SwiftUI

/// 原生 macOS 连续曲率圆角应用图标（纯净 Apple 系统蓝渐变 + 顶部磨砂胶囊菜单栏 + 双向切屏箭头）
struct AppBrandIconView: View {
    let size: CGFloat

    var body: some View {
        let cornerRadius = size * 0.225
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.16, green: 0.59, blue: 1.0),
                            Color(red: 0.00, green: 0.34, blue: 0.84)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(spacing: 0) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.32))
                    .frame(width: size * 0.64, height: max(3, size * 0.115))
                    .padding(.top, size * 0.16)

                Spacer(minLength: 0)

                Image(systemName: "arrow.left.and.right")
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.96))

                Spacer(minLength: 0)
            }
            .padding(.bottom, size * 0.06)

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.34), Color.white.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.12), radius: size * 0.07, y: size * 0.035)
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
            return ("需辅助功能权限", .orange)
        }
        if !isEnabled {
            return ("已暂停", .secondary)
        }
        if isRunning {
            return ("运行中", .green)
        }
        return ("未启动", .orange)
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

/// 双栏可视化方向映射预览组件（同时支持桌面切换与 Option 应用切换）
struct DirectionMappingVisualizer: View {
    let invertWheel: Bool
    let invertSwipe: Bool
    let compact: Bool
    var primaryTarget: String = "左桌面"
    var secondaryTarget: String = "右桌面"

    var body: some View {
        HStack(spacing: 0) {
            mappingColumn(
                title: "鼠标滚轮",
                symbol: "computermouse",
                firstAction: "上滚",
                firstArrow: "arrow.up",
                firstTarget: invertWheel ? secondaryTarget : primaryTarget,
                secondAction: "下滚",
                secondArrow: "arrow.down",
                secondTarget: invertWheel ? primaryTarget : secondaryTarget
            )
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertWheel)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 0.5)
                .padding(.vertical, compact ? 4 : 6)

            mappingColumn(
                title: "触控板手势",
                symbol: "hand.draw",
                firstAction: "左滑",
                firstArrow: "arrow.left",
                firstTarget: invertSwipe ? secondaryTarget : primaryTarget,
                secondAction: "右滑",
                secondArrow: "arrow.right",
                secondTarget: invertSwipe ? primaryTarget : secondaryTarget
            )
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: invertSwipe)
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
        firstAction: String,
        firstArrow: String,
        firstTarget: String,
        secondAction: String,
        secondArrow: String,
        secondTarget: String
    ) -> some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 6) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 10 : 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            mappingRow(action: firstAction, arrow: firstArrow, target: firstTarget)
            mappingRow(action: secondAction, arrow: secondArrow, target: secondTarget)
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
