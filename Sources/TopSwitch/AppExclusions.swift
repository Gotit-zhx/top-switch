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
        var id: String { bundleID.lowercased() }

        init?(bundleID: String?, name: String?) {
            guard let bundleID, !bundleID.isEmpty,
                  bundleID.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
                  bundleID.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            self.bundleID = bundleID
            let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.name = title.isEmpty ? bundleID : title
        }
    }

    private static let defaultsKey = "topswitch.excludedApps"
    private static let allowlistModeKey = "topswitch.exclusionsAllowlistMode"
    private let defaults: UserDefaults
    @Published private(set) var applications: [Application] = []
    @Published var isAllowlistMode: Bool = false {
        didSet {
            guard isAllowlistMode != oldValue else { return }
            defaults.set(isAllowlistMode, forKey: Self.allowlistModeKey)
            refreshExclusion()
        }
    }
    @Published private(set) var currentApp: Application?
    @Published private(set) var excludedAppName: String?
    @Published private(set) var feedbackKey: String?

    var currentAppName: String? { currentApp?.name }

    /// 保留打开菜单时显示的对象和操作，菜单展开期间切换前台也不会把规则加到其他应用。
    struct MenuAction {
        let app: Application
        let remove: Bool
        var title: String { L10n.format(remove ? "exclusions.remove" : "exclusions.add_named", app.name) }
    }

    var menuAction: MenuAction? {
        currentApp.map { MenuAction(app: $0, remove: excludedAppName != nil) }
    }

    func apply(_ action: MenuAction) {
        if action.remove {
            remove(action.app)
        } else if !applications.contains(where: { $0.id == action.app.id }) {
            addApplications([action.app])
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isAllowlistMode = defaults.bool(forKey: Self.allowlistModeKey)
        let saved = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        var seen = Set<String>()
        applications = saved.compactMap { key, value in
            guard let name = value as? String, let app = Application(bundleID: key, name: name),
                  !Self.isTopSwitch(app.id), seen.insert(app.id).inserted else { return nil }
            return app
        }.sorted(by: Self.precedes)
    }

    private static func isTopSwitch(_ id: String) -> Bool {
        id == "com.topswitch.app" || id == Bundle.main.bundleIdentifier?.lowercased()
    }

    private static func precedes(_ lhs: Application, _ rhs: Application) -> Bool {
        let order = lhs.name.localizedStandardCompare(rhs.name)
        return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
    }

    func updateFrontmost(_ app: NSRunningApplication?) {
        guard app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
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

    func addCurrent() {
        guard let currentApp else { return }
        addApplications([currentApp])
    }

    func removeCurrent() {
        guard let currentApp else { return }
        remove(currentApp)
    }

    func remove(_ app: Application) {
        feedbackKey = nil
        save(applications.filter { $0.id != app.id })
    }

    func reset() {
        feedbackKey = nil
        isAllowlistMode = false
        defaults.removeObject(forKey: Self.allowlistModeKey)
        save([])
    }

    func addApplications(at urls: [URL]) {
        let choices = urls.map { url -> Application? in
            guard url.isFileURL, url.pathExtension.lowercased() == "app",
                  let bundle = Bundle(url: url) else { return nil }
            let name = ["CFBundleDisplayName", "CFBundleName"].compactMap {
                bundle.object(forInfoDictionaryKey: $0) as? String
            }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return Application(bundleID: bundle.bundleIdentifier,
                               name: name ?? url.deletingPathExtension().lastPathComponent)
        }
        addApplications(choices)
    }

    private func addApplications(_ selections: [Application?]) {
        var known = Set(applications.map(\.id))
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

    private func save(_ apps: [Application]) {
        if apps.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            defaults.set(Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleID, $0.name) }),
                         forKey: Self.defaultsKey)
        }
        applications = apps
        refreshExclusion()
    }

    private func refreshExclusion() {
        let name = currentApp.flatMap { app -> String? in
            let listed = applications.contains(where: { $0.id == app.id })
            if isAllowlistMode {
                return listed ? nil : app.name
            }
            return listed ? app.name : nil
        }
        if name != excludedAppName { excludedAppName = name }
    }
}

struct AppExclusionsSection: View {
    @ObservedObject var model: AppExclusions

    var body: some View {
        let groups = Dictionary(grouping: model.applications, by: \.name)
        Section {
            Toggle(isOn: $model.isAllowlistMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("exclusions.mode.title"))
                    Text(L10n.string("exclusions.mode.subtitle"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
        }
        if let action = model.menuAction {
            Section {
                let app = action.app
                let ambiguous = groups[app.name]?.contains { $0.id != app.id } == true
                HStack(spacing: 10) {
                    appLabel(app, recent: true, showIdentifier: ambiguous)
                    Spacer(minLength: 6)
                    if action.remove {
                        Label(L10n.string("exclusions.active"), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    } else {
                        Button(L10n.string("exclusions.add")) { model.apply(action) }
                            .accessibilityLabel(ambiguous ? action.title + " · " + app.bundleID : action.title)
                            .fixedSize()
                    }
                }
                .padding(.vertical, 2)
            }
        }

        Section {
            if model.applications.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(L10n.string("exclusions.empty")).font(.headline)
                    Text(L10n.string("exclusions.explainer"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    chooseButton
                        .padding(.top, 4)
                    Text(L10n.string("exclusions.drop_hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    handleAppDrop(providers)
                }
            }
            if let key = model.feedbackKey {
                Label(L10n.string(key), systemImage: "info.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.applications) { app in
                let ambiguous = (groups[app.name]?.count ?? 0) > 1
                let name = ambiguous ? app.name + " · " + app.bundleID : app.name
                let removeLabel = L10n.format("exclusions.remove", name)
                HStack(spacing: 10) {
                    appLabel(app, recent: false, showIdentifier: ambiguous)
                    Spacer()
                    Button { model.remove(app) } label: {
                        Label(removeLabel, systemImage: "minus.circle")
                            .labelStyle(.iconOnly)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help(removeLabel)
                }
            }
        } header: {
            if !model.applications.isEmpty {
                HStack {
                    Text(L10n.format("exclusions.list", String(model.applications.count)))
                    Spacer()
                    chooseButton
                }
            }
        } footer: {
            if !model.applications.isEmpty {
                Text(L10n.string("exclusions.explainer") + " " + L10n.string("exclusions.drop_hint"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleAppDrop(providers)
        }
    }

    private func handleAppDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            accepted = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.isFileURL else { return }
                Task { @MainActor in
                    model.addApplications(at: [url])
                }
            }
        }
        return accepted
    }

    private var chooseButton: some View {
        Button(action: chooseApplications) {
            Label(L10n.string("exclusions.choose"), systemImage: "plus")
        }
        .help(L10n.string("exclusions.privacy"))
        .accessibilityHint(L10n.string("exclusions.privacy"))
        .keyboardShortcut("n", modifiers: .command)
        .buttonStyle(.bordered)
    }

    private func appLabel(_ app: AppExclusions.Application, recent: Bool, showIdentifier: Bool) -> some View {
        HStack(spacing: 10) {
            ExclusionIcon(app: app)
            VStack(alignment: .leading, spacing: 2) {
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
        .help(app.name + " · " + app.bundleID)
    }

    private func chooseApplications() {
        let picker = NSOpenPanel()
        picker.title = L10n.string("exclusions.choose_title")
        picker.prompt = L10n.string("exclusions.choose_confirm")
        picker.allowedContentTypes = [.applicationBundle]
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        picker.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        let completion: (NSApplication.ModalResponse) -> Void = { [weak model] response in
            if response == .OK { model?.addApplications(at: picker.urls) }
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

    var body: some View {
        Group {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "app.dashed").font(.title).foregroundStyle(.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}
