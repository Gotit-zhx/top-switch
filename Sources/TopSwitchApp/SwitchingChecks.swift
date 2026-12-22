import AppKit
import SwiftUI
import TopSwitchCore

/// 只在有界面时读取。使用每块屏幕内的坐标，避免读取过程中光标移动造成错配。
struct DisplayCheck: Identifiable, Sendable {
    struct Input: Sendable {
        let id: UInt32
        let name: String
        let point: CGPoint
    }

    enum Issue: Equatable, Sendable {
        case unknown
        case single
        case shortcut
    }

    let id: UInt32
    let name: String
    let spaces: SpaceDiagnostics

    @MainActor
    static func inputs(preferred: NSScreen?) -> [Input] {
        SkyLightHotKeyBridge.updateScreensHaveSeparateSpaces(NSScreen.screensHaveSeparateSpaces)
        let focus = preferred ?? NSScreen.main
        var inputs: [Input] = []
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let id = number.uint32Value
            let bounds = CGDisplayBounds(id)
            guard !bounds.isEmpty else { continue }
            let input = Input(id: id, name: screen.localizedName, point: CGPoint(x: bounds.midX, y: bounds.midY))
            if screen == focus {
                inputs.insert(input, at: 0)
            } else {
                inputs.append(input)
            }
        }
        return inputs
    }

    static func read(
        _ inputs: [Input],
        bridge: any SkyLightBridging = SkyLightHotKeyBridge.shared
    ) async -> [DisplayCheck] {
        await Task.detached(priority: .userInitiated) {
            inputs.map { input in
                DisplayCheck(
                    id: input.id,
                    name: input.name,
                    spaces: bridge.diagnostics(atQuartzPoint: input.point)
                )
            }
        }.value
    }

    var issue: Issue? {
        guard let count = spaces.count else { return .unknown }
        if count == 1 { return .single }
        for direction in [SpaceDirection.left, .right] {
            switch spaces.availability(direction) {
            case .ready, .atBoundary: continue
            case .shortcutDisabled, .shortcutUnavailable: return .shortcut
            case .spacesUnavailable: return .unknown
            case .singleSpace: return .single
            }
        }
        return nil
    }
}

struct SwitchingChecks: View {
    @ObservedObject var state: AppState

    var body: some View {
        Section {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                Button {
                    state.navigation.selectedTab = state.navigation.checksOrigin
                } label: {
                    Label(
                        L10n.format("checks.back", state.navigation.checksOrigin.windowTitle),
                        systemImage: "chevron.backward"
                    )
                }
                .controlSize(.small)
                .fixedSize()
                .keyboardShortcut("[", modifiers: .command)
                .accessibilityIdentifier("checks.back")

                Spacer(minLength: 0)

                Button {
                    state.refreshDisplays()
                } label: {
                    Label(L10n.string("checks.refresh"), systemImage: "arrow.clockwise")
                }
                .fixedSize()
                .controlSize(.small)
                .keyboardShortcut("r", modifiers: .command)
                .help(L10n.string("checks.read_only"))
                .accessibilityIdentifier("checks.refresh")
            }
            .padding(.vertical, DesignTokens.Row.verticalPadding)
        }

        if state.displays.isEmpty && state.hasReadDisplays {
            Section {
                Label(L10n.string("checks.unknown"), systemImage: "exclamationmark.triangle")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        ForEach(state.displays) { display in
            Section {
                if display.id == state.displays.first?.id || display.issue != nil {
                    displayTitle(display)
                    directions(display)
                } else {
                    DisclosureGroup {
                        directions(display)
                    } label: {
                        displayTitle(display)
                    }
                }
            }
        }

        Section {
            Button {
                state.navigation.selectedTab = .sensitivity
            } label: {
                HStack {
                    Label(L10n.string("checks.practice"), systemImage: SettingsTab.sensitivity.symbol)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .foregroundStyle(.secondary)
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("checks.practice")
        }
    }

    private func displayTitle(_ display: DisplayCheck) -> some View {
        HStack {
            Label(display.name, systemImage: "display")
                .font(.headline)
                .lineLimit(2)
                .truncationMode(.middle)
                .help(display.name)
            Spacer()
            if let position = display.spaces.position, let count = display.spaces.count {
                Text(L10n.format("checks.position", String(position), String(count)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func directions(_ display: DisplayCheck) -> some View {
        if let issue = display.issue {
            HStack(spacing: DesignTokens.Spacing.lg) {
                guidance(issue)
            }
            .font(.callout)
            .padding(.vertical, DesignTokens.Row.verticalPadding)
        }
        // 单桌面和读取失败时，不再把同一条限制重复呈现在左右方向。
        if display.issue == .shortcut || display.issue == nil {
            direction(.left, display.spaces)
            direction(.right, display.spaces)
        }
    }

    private func direction(_ direction: SpaceDirection, _ spaces: SpaceDiagnostics) -> some View {
        let binding = direction == .left ? spaces.left : spaces.right
        let availability = spaces.availability(direction)
        let text: String
        let symbol: String
        switch availability {
        case .ready:
            text = "checks.ready"
            symbol = "checkmark.circle"
        case .singleSpace, .atBoundary:
            text = "checks.edge"
            symbol = "minus.circle"
        case .spacesUnavailable:
            text = "checks.no_data"
            symbol = "questionmark.circle"
        case .shortcutDisabled:
            text = "checks.disabled"
            symbol = "exclamationmark.triangle"
        case .shortcutUnavailable:
            text = "checks.unbound"
            symbol = "exclamationmark.triangle"
        }
        return HStack(spacing: DesignTokens.Row.iconSpacing) {
            Label(direction.displayName, systemImage: direction == .left ? "arrow.left" : "arrow.right")
            if let binding, binding.isEnabled, availability != .shortcutUnavailable {
                Text(binding.displayString).foregroundStyle(.secondary)
            }
            Spacer()
            Text(L10n.string(text))
            Image(systemName: symbol)
                .foregroundStyle(availability == .ready ? Color.accentColor : Color.secondary)
                .frame(width: DesignTokens.Spacing.xxl)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func guidance(_ issue: DisplayCheck.Issue) -> some View {
        switch issue {
        case .single:
            helpText("checks.single")
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.exposelauncher") {
                Button(L10n.string("checks.open_mission")) { NSWorkspace.shared.open(url) }
                    .fixedSize()
                    .accessibilityIdentifier("checks.open_mission")
            }
        case .shortcut:
            helpText("checks.shortcut_help")
            Button(L10n.string("checks.open_keyboard")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
            .fixedSize()
            .accessibilityIdentifier("checks.open_keyboard")
        case .unknown:
            helpText("checks.unknown")
        }
    }

    private func helpText(_ key: String) -> some View {
        Text(L10n.string(key))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
