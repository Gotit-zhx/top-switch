import AppKit
import SwiftUI
import TopSwitchCore
import UniformTypeIdentifiers

/// 仅保存用户明确选择的应用。前台应用由 NSWorkspace 通知更新，不轮询或记录切换历史。
@MainActor
final class AppExclusions: ObservableObject {
    struct Application: Identifiable, Equatable {
        let bundleID: String
        let name: String
        let id: String

        init?(bundleID: String?, name: String?) {
            guard let bundleID, !bundleID.isEmpty,
                bundleID.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
                bundleID.rangeOfCharacter(from: .controlCharacters) == nil
            else {
                return nil
            }
            self.bundleID = bundleID
            self.id = bundleID.lowercased()
            let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.name = title.isEmpty ? bundleID : title
        }
    }

    /// 未识别前台应用时，白名单不能默认放行，也不能提供一个虚假的应用作为操作对象。
    enum Exclusion: Equatable {
        case application(String)
        case unidentified

        var name: String {
            switch self {
            case .application(let name): return name
            case .unidentified: return L10n.string("exclusions.unidentified")
            }
        }
    }

    /// 保留打开菜单时显示的对象和操作，菜单展开期间切换前台也不会把规则加到其他应用。
    struct MenuAction: Equatable {
        let app: Application
        let remove: Bool
        let allowlist: Bool

        // 是否移除只由成员关系决定。名单模式只改变这条规则的效果。
        var currentlyPaused: Bool { remove != allowlist }

        var title: String {
            let key =
                allowlist
                ? (remove ? "exclusions.disallow_named" : "exclusions.allow_named")
                : (remove ? "exclusions.remove" : "exclusions.add_named")
            return L10n.format(key, app.name)
        }

        var shortTitle: String {
            let key =
                allowlist
                ? (remove ? "exclusions.disallow" : "exclusions.allow")
                : (remove ? "exclusions.remove_short" : "exclusions.add")
            return L10n.string(key)
        }
    }

    private static let defaultsKey = "topswitch.excludedApps"
    private static let allowlistModeKey = "topswitch.exclusionsAllowlistMode"
    private let defaults: UserDefaults
    private var listedIDs = Set<String>()

    @Published private(set) var applications: [Application] = []
    @Published var isAllowlistMode: Bool = false {
        didSet {
            guard isAllowlistMode != oldValue else { return }
            defaults.set(isAllowlistMode, forKey: Self.allowlistModeKey)
            refreshExclusion()
        }
    }
    @Published private(set) var currentApp: Application?
    @Published private(set) var exclusion: Exclusion?
    @Published private(set) var feedbackKey: String?

    var excludedAppName: String? { exclusion?.name }
    var currentAppName: String? { currentApp?.name }

    var menuAction: MenuAction? {
        currentApp.map { MenuAction(app: $0, remove: listedIDs.contains($0.id), allowlist: isAllowlistMode) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isAllowlistMode = defaults.bool(forKey: Self.allowlistModeKey)
        let saved = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        var seen = Set<String>()
        applications = saved.compactMap { key, value in
            guard let name = value as? String,
                let app = Application(bundleID: key, name: name),
                !Self.isTopSwitch(app.id),
                seen.insert(app.id).inserted
            else {
                return nil
            }
            return app
        }.sorted(by: Self.precedes)
        listedIDs = seen
        refreshExclusion()
    }

    func apply(_ action: MenuAction) {
        // 菜单打开期间若规则模式/成员发生改变，丢弃已经过期的操作。
        guard action.allowlist == isAllowlistMode, action.remove == listedIDs.contains(action.app.id) else { return }
        if action.remove {
            remove(action.app)
        } else {
            addApplications([action.app])
        }
    }

    func updateFrontmost(_ app: NSRunningApplication?) {
        guard app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        if app != nil && app?.bundleIdentifier == nil && !isAllowlistMode { return }
        updateFrontmost(bundleID: app?.bundleIdentifier, name: app?.localizedName)
    }

    func updateFrontmost(bundleID: String?, name: String?) {
        let next = Application(bundleID: bundleID, name: name)
        // 点开自身菜单或设置不会覆盖用户刚刚在用的应用，也不会解除其例外。
        if let next, Self.isTopSwitch(next.id) { return }
        guard next != currentApp else { return }
        currentApp = next
        refreshExclusion()
    }

    func remove(_ app: Application) {
        feedbackKey = nil
        save(applications.filter { $0.id != app.id })
    }

    func reset() {
        feedbackKey = nil
        // 先清空成员，再按重置后的模式计算一次结果，避免短暂停止并重启监听。
        listedIDs.removeAll()
        applications = []
        defaults.removeObject(forKey: Self.defaultsKey)
        isAllowlistMode = false
        defaults.removeObject(forKey: Self.allowlistModeKey)
        refreshExclusion()
    }

    func addApplications(at urls: [URL]) {
        let choices = urls.map { url -> Application? in
            guard url.isFileURL,
                url.pathExtension.lowercased() == "app",
                let bundle = Bundle(url: url)
            else {
                return nil
            }
            let name = ["CFBundleDisplayName", "CFBundleName"].compactMap {
                bundle.object(forInfoDictionaryKey: $0) as? String
            }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return Application(
                bundleID: bundle.bundleIdentifier,
                name: name ?? url.deletingPathExtension().lastPathComponent
            )
        }
        addApplications(choices)
    }

    func addApplications(_ selections: [Application?]) {
        var known = listedIDs
        var additions: [Application] = []
        var error: String?
        for selection in selections {
            guard let app = selection else {
                error = "exclusions.invalid"
                continue
            }
            guard !Self.isTopSwitch(app.id) else {
                error = "exclusions.self"
                continue
            }
            if known.insert(app.id).inserted { additions.append(app) }
        }
        feedbackKey = error ?? (additions.isEmpty ? "exclusions.duplicate" : nil)
        if !additions.isEmpty {
            save((applications + additions).sorted(by: Self.precedes))
        }
    }

    private static func isTopSwitch(_ id: String) -> Bool {
        id == "com.topswitch.app" || id == Bundle.main.bundleIdentifier?.lowercased()
    }

    private static func precedes(_ lhs: Application, _ rhs: Application) -> Bool {
        let order = lhs.name.localizedStandardCompare(rhs.name)
        return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
    }

    private func save(_ apps: [Application]) {
        if apps.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            defaults.set(
                Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleID, $0.name) }),
                forKey: Self.defaultsKey
            )
        }
        listedIDs = Set(apps.map(\.id))
        applications = apps
        refreshExclusion()
    }

    private func refreshExclusion() {
        let next: Exclusion?
        if let action = menuAction {
            next = action.currentlyPaused ? .application(action.app.name) : nil
        } else {
            next = isAllowlistMode ? .unidentified : nil
        }
        if next != exclusion { exclusion = next }
    }
}

struct AppExclusionsSection: View {
    @ObservedObject var model: AppExclusions

    @Environment(\.interfaceDisplay) private var display
    @ViewState private var dragging = false
    @ViewState private var query = ""

    private var editAnimation: Animation? {
        display.reduceMotion ? nil : .easeInOut(duration: DesignTokens.Animation.smooth)
    }

    private var filteredApplications: [AppExclusions.Application] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return model.applications }
        return model.applications.filter {
            $0.name.localizedStandardContains(term) || $0.bundleID.localizedStandardContains(term)
        }
    }

    var body: some View {
        let groups = Dictionary(grouping: model.applications, by: \.name)
        let displayed = filteredApplications
        Section {
            HStack(spacing: DesignTokens.Row.iconSpacing) {
                SettingsRowIcon(symbol: "slider.horizontal.below.rectangle")
                Text(L10n.string("exclusions.mode.title"))
                Spacer()
                Picker(L10n.string("exclusions.mode.title"), selection: $model.isAllowlistMode) {
                    Text(L10n.string("exclusions.mode.exclude")).tag(false)
                    Text(L10n.string("exclusions.mode.allow")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel(L10n.string("exclusions.mode.title"))
                .accessibilityIdentifier("exclusions.mode.picker")
            }
            .padding(.vertical, DesignTokens.Row.verticalPadding)

            if let action = model.menuAction, !action.remove {
                let app = action.app
                let ambiguous = groups[app.name] != nil
                HStack(spacing: DesignTokens.Row.iconSpacing) {
                    appLabel(app, recent: true, showIdentifier: ambiguous)
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    Button(action.shortTitle) {
                        withAnimation(editAnimation) { model.apply(action) }
                    }
                    .accessibilityLabel(
                        ambiguous ? L10n.format("exclusions.named_with_id", action.title, app.bundleID) : action.title
                    )
                    .accessibilityIdentifier("exclusions.current.apply")
                    .fixedSize()
                }
                .frame(minHeight: DesignTokens.Row.minHeight)
                .padding(.vertical, DesignTokens.Row.verticalPadding)
            }
        }

        Section {
            if let key = model.feedbackKey {
                Label(L10n.string(key), systemImage: "info.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.applications.isEmpty {
                VStack(spacing: DesignTokens.Spacing.sm) {
                    Text(L10n.string(model.isAllowlistMode ? "exclusions.empty_allow" : "exclusions.empty"))
                        .fontWeight(.medium)
                    Text(L10n.string("exclusions.drop_hint"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DesignTokens.Spacing.section)
            } else if displayed.isEmpty {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    Text(L10n.string("exclusions.search.empty"))
                        .foregroundStyle(.secondary)
                    Button(L10n.string("exclusions.search.clear")) { query = "" }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("exclusions.search.clear")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, DesignTokens.Spacing.lg)
            } else {
                ForEach(displayed) { app in
                    let ambiguous = (groups[app.name]?.count ?? 0) > 1
                    let action = AppExclusions.MenuAction(app: app, remove: true, allowlist: model.isAllowlistMode)
                    let removeLabel =
                        ambiguous
                        ? L10n.format("exclusions.named_with_id", action.title, app.bundleID)
                        : action.title
                    HStack(spacing: DesignTokens.Row.iconSpacing) {
                        appLabel(app, recent: model.currentApp?.id == app.id, showIdentifier: ambiguous)
                        Spacer()
                        Button {
                            withAnimation(editAnimation) { model.apply(action) }
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(.secondary)
                                .frame(width: DesignTokens.Row.iconSize, height: DesignTokens.Row.iconSize)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(removeLabel)
                        .accessibilityIdentifier("exclusions.remove.\(app.id)")
                        .help(removeLabel)
                    }
                    .frame(minHeight: DesignTokens.Row.minHeight)
                    .padding(.vertical, DesignTokens.Row.verticalPadding)
                }
            }
        } header: {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                HStack {
                    Text(L10n.format("exclusions.list", String(model.applications.count)))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    chooseButton
                }
                if model.applications.count > 5 || !query.isEmpty {
                    ExclusionSearchField(query: $query)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 1)
                }
            }
        }
        .contentShape(Rectangle())
        .background(dropBackground)
        .overlay(dropBorder)
        .animation(display.reduceMotion ? nil : .easeOut(duration: DesignTokens.Animation.quick), value: dragging)
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
            withAnimation(editAnimation) { model.addApplications(at: urls) }
            return true
        } isTargeted: {
            dragging = $0
        }
        .onChange(of: model.applications.isEmpty) { empty in
            if empty { query = "" }
        }
    }

    private var dropBackground: Color {
        guard dragging else { return .clear }
        return display.highContrast
            ? Color.primary.opacity(DesignTokens.Opacity.highlight)
            : Color.accentColor.opacity(DesignTokens.Opacity.highlight)
    }

    @ViewBuilder
    private var dropBorder: some View {
        if dragging {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(
                    display.highContrast ? Color.primary : Color.accentColor,
                    lineWidth: display.highContrast ? 2 : 1
                )
        }
    }

    private var chooseButton: some View {
        Button(action: chooseApplications) {
            Label(L10n.string("exclusions.choose"), systemImage: "plus")
        }
        .help(L10n.string("exclusions.privacy"))
        .accessibilityHint(L10n.string("exclusions.privacy"))
        .accessibilityIdentifier("exclusions.choose")
        .keyboardShortcut("n", modifiers: .command)
        .buttonStyle(.bordered)
    }

    private func appLabel(_ app: AppExclusions.Application, recent: Bool, showIdentifier: Bool) -> some View {
        HStack(spacing: DesignTokens.Row.iconSpacing) {
            ExclusionIcon(app: app)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(app.name)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                    .truncationMode(.middle)
                if recent {
                    Text(L10n.string("exclusions.recent"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if showIdentifier {
                    Text(app.bundleID)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .help(L10n.format("exclusions.named_with_id", app.name, app.bundleID))
    }

    private func chooseApplications() {
        let picker = NSOpenPanel()
        picker.title = L10n.string(model.isAllowlistMode ? "exclusions.choose_allowed" : "exclusions.choose_title")
        picker.prompt = L10n.string("exclusions.choose_confirm")
        picker.allowedContentTypes = [.applicationBundle]
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        picker.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        let completion: (NSApplication.ModalResponse) -> Void = { [weak model, editAnimation] response in
            guard response == .OK else { return }
            withAnimation(editAnimation) { model?.addApplications(at: picker.urls) }
        }
        if let window = NSApp.keyWindow {
            picker.beginSheetModal(for: window, completionHandler: completion)
        } else {
            picker.begin(completionHandler: completion)
        }
    }
}

/// 只在设置页显示某个条目时查询图标。按标识查找可兼容应用移动或重新安装。
private struct ExclusionIcon: View {
    let app: AppExclusions.Application
    @ViewState private var icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "app.dashed")
                    .font(.title)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .task(id: app.id) {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
            icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        .accessibilityHidden(true)
    }
}

/// 原生搜索框，保留焦点环、清除按钮、Esc 清除及语言热更新。
private struct ExclusionSearchField: NSViewRepresentable {
    @Binding var query: String

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var query: Binding<String>

        init(_ query: Binding<String>) {
            self.query = query
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            query.wrappedValue = field.stringValue
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($query) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.setAccessibilityIdentifier("exclusions.search.field")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        applyLocalizedLabels(to: field)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.query = $query
        applyLocalizedLabels(to: field)
        if field.stringValue != query { field.stringValue = query }
    }

    private func applyLocalizedLabels(to field: NSSearchField) {
        let label = L10n.string("exclusions.search")
        if field.placeholderString != label {
            field.placeholderString = label
        }
        if field.accessibilityLabel() != label {
            field.setAccessibilityLabel(label)
        }
    }
}
