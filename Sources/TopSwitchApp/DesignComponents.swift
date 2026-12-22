import AppKit
import SwiftUI
import TopSwitchCore

// Swift 6.4 命令行工具不附带 SwiftUIMacros，显式使用兼容旧系统的属性包装器。
typealias ViewState<Value> = SwiftUI.State<Value>

/// Resolve system preferences at render time, including when a visible window changes appearance.
/// A preview can supply the same values locally without writing the user's accessibility settings.
struct InterfaceDisplay: Equatable {
    let highContrast: Bool
    let reduceTransparency: Bool
    let reduceMotion: Bool
}

private enum DisplayOverride: EnvironmentKey {
    static let defaultValue: InterfaceDisplay? = nil
}

extension EnvironmentValues {
    var interfaceDisplay: InterfaceDisplay {
        get {
            self[DisplayOverride.self]
                ?? InterfaceDisplay(
                    highContrast: colorSchemeContrast == .increased,
                    reduceTransparency: accessibilityReduceTransparency,
                    reduceMotion: accessibilityReduceMotion
                )
        }
        set { self[DisplayOverride.self] = newValue }
    }
}

/// The app, onboarding and menu use the very same artwork at the appropriate backing scale.
struct AppBrandIconView: View {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static func image(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    }

    private static let standard: NSImage =
        image("AppIcon")
        ?? NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: L10n.string("app.name"))
        ?? NSImage(named: NSImage.applicationIconName)
        ?? NSImage()
    private static let dark: NSImage = image("AppIconDark") ?? standard

    static func image(for scheme: ColorScheme) -> NSImage {
        scheme == .dark ? dark : standard
    }

    var body: some View {
        Image(nsImage: Self.image(for: scheme))
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Form rows use semantic typography and alignment matching system preferences.
struct SettingsRowIcon: View {
    let symbol: String
    var size: CGFloat = DesignTokens.Row.iconSize

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.body)
            .imageScale(.medium)
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct KeycapComboBadge: View {
    let keys: [String]

    var body: some View {
        Text(verbatim: keys.joined())
            .font(.body.monospacedDigit())
            .lineLimit(1)
            .fixedSize()
    }
}

/// Shared application bundle drag source for onboarding windows and floating guides.
final class AppBundleDragNSView: NSView, NSDraggingSource {
    private var start: CGPoint?
    var icon: NSImage?
    var dragImageSize: CGFloat = 42
    var hidesWindowFromHitTestingWhileDragging = true
    var onDragStateChanged: ((Bool) -> Void)?
    var onDropCompleted: ((Bool) -> Void)?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func mouseUp(with event: NSEvent) { start = nil }

    static var currentAppBundleURL: URL {
        let bundle = Bundle.main
        return bundle.bundleURL.pathExtension == "app"
            ? bundle.bundleURL
            : (bundle.executableURL ?? bundle.bundleURL)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        guard let start,
            hypot(point.x - start.x, point.y - start.y) >= 3,
            let image = icon?.copy() as? NSImage
        else {
            return
        }
        self.start = nil
        let item = NSDraggingItem(pasteboardWriter: Self.currentAppBundleURL as NSURL)
        let cursor = convert(point, from: nil)
        let half = dragImageSize / 2
        image.size = NSSize(width: dragImageSize, height: dragImageSize)
        item.setDraggingFrame(
            NSRect(x: cursor.x - half, y: cursor.y - half, width: dragImageSize, height: dragImageSize),
            contents: image
        )
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragStateChanged?(true)
        if hidesWindowFromHitTestingWhileDragging {
            window?.ignoresMouseEvents = true
        }
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        if hidesWindowFromHitTestingWhileDragging {
            window?.ignoresMouseEvents = false
        }
        onDragStateChanged?(false)
        onDropCompleted?(!operation.isEmpty)
    }
}

struct AppBundleDragView: NSViewRepresentable {
    var dragImageSize: CGFloat = 42
    var hidesWindowFromHitTestingWhileDragging = true
    var onDragStateChanged: ((Bool) -> Void)?
    var onDropCompleted: ((Bool) -> Void)?
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> AppBundleDragNSView {
        AppBundleDragNSView()
    }

    func updateNSView(_ view: AppBundleDragNSView, context: Context) {
        view.icon = AppBrandIconView.image(for: scheme)
        view.dragImageSize = dragImageSize
        view.hidesWindowFromHitTestingWhileDragging = hidesWindowFromHitTestingWhileDragging
        view.onDragStateChanged = onDragStateChanged
        view.onDropCompleted = onDropCompleted
    }
}

struct SettingsRowLink {
    let title: String
    let identifier: String?
    let action: () -> Void

    init(title: String, identifier: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.identifier = identifier
        self.action = action
    }
}

/// 通用设置切换行，统一图标、辅助信息与可访问性标识
struct SettingsToggleRow: View {
    let symbol: String
    let title: String
    var subtitle: String?
    var subtitleIsError: Bool = false
    var hint: String?
    var link: SettingsRowLink?
    var identifier: String?
    @Binding var isOn: Bool
    @Environment(\.interfaceDisplay) private var display

    var body: some View {
        let row = VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            toggleControl
            if subtitle != nil || link != nil {
                HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.sm) {
                    if let subtitle {
                        if subtitleIsError {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(display.highContrast ? Color.primary : .orange)
                                .accessibilityHidden(true)
                        }
                        Text(subtitle)
                            .foregroundStyle(subtitleIsError ? .primary : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let link {
                        linkButton(link)
                    }
                }
                .font(.callout)
                .padding(.leading, DesignTokens.Row.indent)
            }
        }
        .padding(.vertical, DesignTokens.Row.verticalPadding)

        if let hint {
            row.help(hint)
        } else {
            row
        }
    }

    @ViewBuilder
    private var toggleControl: some View {
        let base = Toggle(isOn: $isOn) {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                SettingsRowIcon(symbol: symbol)
                Text(title)
                Spacer(minLength: 0)
            }
        }
        .toggleStyle(.switch)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")

        if let identifier {
            base.accessibilityIdentifier(identifier)
        } else {
            base
        }
    }

    @ViewBuilder
    private func linkButton(_ link: SettingsRowLink) -> some View {
        let button = Button(link.title, action: link.action)
            .buttonStyle(.link)
            .fixedSize()
        if let id = link.identifier {
            button.accessibilityIdentifier(id)
        } else {
            button
        }
    }
}
