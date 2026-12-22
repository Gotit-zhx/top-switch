import Foundation
import os

/// 多语言资源加载与系统语言解析器（标准 Apple `.lproj/Localizable.strings` 架构）
///
/// 新增语言只需在 `Sources/TopSwitchCore/Resources/` 下添加 `<lang>.lproj/Localizable.strings`，
/// 运行时会自动发现并匹配系统首选语言（同时自动出现在设置页的“界面语言”选择器中），
/// 未收录语言自动回退至英文（`en.lproj`），无需修改任何业务 Swift 代码。
public enum L10n {
    /// 默认回退语言代码
    public static let defaultLanguageCode = "en"
    /// 跟随系统语言设置标识
    public static let systemLanguageOption = "system"

    /// 界面语言选择器中的单个语种选项
    public struct LanguageOption: Identifiable, Equatable, Sendable {
        /// 规范化 BCP-47 语言代码
        public let code: String
        /// 该语种的原生自称名称
        public let displayName: String

        /// 唯一标识（与语言代码一致）
        public var id: String { code }

        /// 初始化语种选项
        public init(code: String, displayName: String) {
            self.code = code
            self.displayName = displayName
        }
    }

    private struct State: @unchecked Sendable {
        var overrideLanguageCodeForTesting: String?
        var preferredLanguageOverride: String?
        var cachedBundles: [String: Bundle] = [:]
    }

    private struct ResourceCatalog: Sendable {
        let lprojURLsByNormalizedCode: [String: URL]
        let availableLocalizations: [String]
        let bundledLanguageOptions: [LanguageOption]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    private static let catalog: ResourceCatalog = {
        var urlMap: [String: URL] = [:]
        for url in discoveredLprojURLs() {
            let key = normalizeKey(url.deletingPathExtension().lastPathComponent)
            if urlMap[key] == nil {
                urlMap[key] = url
            }
        }

        var available: [String] = []
        var seenLower: Set<String> = []

        func appendIfNew(_ raw: String) {
            let canonical = canonicalCode(raw)
            let lower = canonical.lowercased()
            guard !canonical.isEmpty, lower != "base", !seenLower.contains(lower) else { return }
            seenLower.insert(lower)
            available.append(canonical)
        }

        for url in urlMap.values {
            appendIfNew(url.deletingPathExtension().lastPathComponent)
        }
        for code in Bundle.module.localizations {
            appendIfNew(code)
        }

        let sortedAvailable = available.sorted { lhs, rhs in
            if lhs.caseInsensitiveCompare(defaultLanguageCode) == .orderedSame { return true }
            if rhs.caseInsensitiveCompare(defaultLanguageCode) == .orderedSame { return false }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }

        let options = sortedAvailable.map { code in
            LanguageOption(code: code, displayName: nativeDisplayName(forLocalization: code, urlMap: urlMap))
        }

        return ResourceCatalog(
            lprojURLsByNormalizedCode: urlMap,
            availableLocalizations: sortedAvailable,
            bundledLanguageOptions: options
        )
    }()

    /// 供单元测试或离线截图临时覆盖语言代码（如 `"en"` / `"zh-Hans"`），优先级高于用户手动设置
    package static var overrideLanguageCodeForTesting: String? {
        get { state.withLock { $0.overrideLanguageCodeForTesting } }
        set { state.withLock { $0.overrideLanguageCodeForTesting = newValue } }
    }

    /// 用户在应用设置中手动选择的语言代码；`nil` 或 `"system"` 表示跟随系统语言
    public static var preferredLanguageOverride: String? {
        get { state.withLock { $0.preferredLanguageOverride } }
        set {
            let trimmed = newValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized: String?
            if let value = trimmed, !value.isEmpty,
                value.caseInsensitiveCompare(systemLanguageOption) != .orderedSame
            {
                normalized = canonicalCode(value)
            } else {
                normalized = nil
            }
            state.withLock { $0.preferredLanguageOverride = normalized }
        }
    }

    /// 自动发现当前资源 Bundle 中所有可用的 `.lproj` 语言代码（排除 Base，统一规范为标准 BCP-47 大小写）
    public static var availableLocalizations: [String] { catalog.availableLocalizations }

    /// 供设置页语言选择器展示的所有具体语种选项（不含「跟随系统」）
    public static var bundledLanguageOptions: [LanguageOption] { catalog.bundledLanguageOptions }

    /// 系统自动解析出的语言代码（忽略用户手动覆盖，用于「跟随系统」副标题展示当前实际匹配到的语种）
    public static var systemResolvedLanguageCode: String {
        resolveLocalizationCode(
            preferredLanguages: Locale.preferredLanguages,
            availableLocalizations: availableLocalizations
        )
    }

    /// 当前生效的目标语言代码（优先级：测试覆盖 > 用户手动选择 > 系统首选语言自动匹配）
    public static var currentLanguageCode: String {
        let (forced, manual) = state.withLock { ($0.overrideLanguageCodeForTesting, $0.preferredLanguageOverride) }
        if let forced {
            return forced
        }
        let available = catalog.availableLocalizations
        if let manual,
            let matched = available.first(where: { $0.caseInsensitiveCompare(manual) == .orderedSame })
        {
            return matched
        }
        return resolveLocalizationCode(
            preferredLanguages: Locale.preferredLanguages,
            availableLocalizations: available
        )
    }

    /// 规范化 BCP-47 语言代码大小写（例如 `zh-hans` -> `zh-Hans`，`pt-br` -> `pt-BR`，`en` -> `en`）
    public static func canonicalCode(_ raw: String) -> String {
        let trimmed =
            raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
        guard !trimmed.isEmpty else { return "" }

        let parts = trimmed.split(separator: "-").map(String.init)
        return parts.enumerated().map { index, part in
            if index == 0 {
                return part.lowercased()
            }
            if part.count == 4 {
                return part.prefix(1).uppercased() + part.dropFirst().lowercased()
            }
            if part.count == 2 {
                return part.uppercased()
            }
            return part
        }.joined(separator: "-")
    }

    /// 返回某语种的原生自称（Autonym，例如 `English`、`简体中文`、`日本語`），避免误切外语后找不到切回入口
    public static func nativeDisplayName(forLocalization code: String) -> String {
        nativeDisplayName(forLocalization: code, urlMap: catalog.lprojURLsByNormalizedCode)
    }

    /// 规范化存储的语言选项（无效或未安装的语言代码自动回退为 `"system"`）
    public static func normalizedAppLanguageSetting(
        _ raw: String?,
        availableLocalizations: [String] = L10n.availableLocalizations
    ) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
            !trimmed.isEmpty,
            trimmed.caseInsensitiveCompare(systemLanguageOption) != .orderedSame
        else {
            return systemLanguageOption
        }
        let canonical = canonicalCode(trimmed)
        if let installed = availableLocalizations.first(where: { $0.caseInsensitiveCompare(canonical) == .orderedSame })
        {
            return installed
        }
        return systemLanguageOption
    }

    /// 按系统首选语言列表顺序遍历匹配已安装的 `.lproj`（支持精确匹配、前缀/主语言匹配及繁简中文映射），
    /// 若全部首选语言均不在已支持列表中，回退至英文（`"en"`）。
    public static func resolveLocalizationCode(
        preferredLanguages: [String] = Locale.preferredLanguages,
        availableLocalizations: [String]
    ) -> String {
        let normalizedMap: [(lower: String, original: String)] = availableLocalizations.map {
            (normalizeKey($0), $0)
        }

        for rawPreferred in preferredLanguages {
            if let matched = matchLocalization(rawPreferred, in: normalizedMap) {
                return matched
            }
        }
        return fallbackEnglishCode(in: normalizedMap)
    }

    /// 读取指定 Key 的本地化字符串（若目标语言缺失该 Key，自动回退英文 `en.lproj`）
    public static func string(_ key: String) -> String {
        string(key, forLocalization: currentLanguageCode)
    }

    /// 读取带格式化占位符的本地化字符串
    public static func format(_ key: String, _ args: CVarArg...) -> String {
        let lang = currentLanguageCode
        let template = string(key, forLocalization: lang)
        return String(format: template, locale: Locale(identifier: lang), arguments: args)
    }

    /// 读取指定语言 `Localizable.strings` 的完整字典（供单元测试检查多语言 Key 完整度）
    public static func stringsDictionary(forLocalization code: String) -> [String: String]? {
        stringsDictionary(forLocalization: code, urlMap: catalog.lprojURLsByNormalizedCode)
    }

    // MARK: - Private Helpers

    private static func normalizeKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
    }

    private static func matchLocalization(
        _ rawPreferred: String,
        in normalizedMap: [(lower: String, original: String)]
    ) -> String? {
        let primary = normalizeKey(rawPreferred)
        guard !primary.isEmpty else { return nil }

        if let exact = normalizedMap.first(where: { $0.lower == primary }) {
            return exact.original
        }

        let components = primary.split(separator: "-").map(String.init)
        if components.count >= 2 {
            let langScript = "\(components[0])-\(components[1])"
            if let match = normalizedMap.first(where: { $0.lower == langScript }) {
                return match.original
            }
        }

        guard let baseLang = components.first else { return nil }
        if baseLang == "zh" {
            let prefersTraditional =
                components.contains("hant")
                || components.contains("tw")
                || components.contains("hk")
                || components.contains("mo")
            if prefersTraditional, let trad = normalizedMap.first(where: { $0.lower == "zh-hant" }) {
                return trad.original
            }
            if let hans = normalizedMap.first(where: { $0.lower == "zh-hans" || $0.lower == "zh" }) {
                return hans.original
            }
        }
        return normalizedMap.first(where: { $0.lower == baseLang })?.original
    }

    private static func nativeDisplayName(forLocalization code: String, urlMap: [String: URL]) -> String {
        let canonical = canonicalCode(code)
        if let dict = stringsDictionary(forLocalization: canonical, urlMap: urlMap),
            let custom = dict["language.native_name"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            !custom.isEmpty
        {
            return custom
        }
        let locale = Locale(identifier: canonical)
        if let localized = locale.localizedString(forIdentifier: canonical), !localized.isEmpty {
            return localized.prefix(1).uppercased() + localized.dropFirst()
        }
        return canonical
    }

    private static func string(_ key: String, forLocalization lang: String) -> String {
        let missingSentinel = "__TOPSWITCH_L10N_MISSING__"

        if let langBundle = bundle(forLocalization: lang) {
            let value = langBundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel {
                return value
            }
        }

        if lang != defaultLanguageCode, let enBundle = bundle(forLocalization: defaultLanguageCode) {
            let fallback = enBundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if fallback != missingSentinel {
                return fallback
            }
        }

        return Bundle.module.localizedString(forKey: key, value: key, table: "Localizable")
    }

    private static func stringsDictionary(forLocalization code: String, urlMap: [String: URL]) -> [String: String]? {
        if let lprojURL = lprojURL(forLocalization: code, urlMap: urlMap) {
            let stringsURL = lprojURL.appendingPathComponent("Localizable.strings")
            if let dict = NSDictionary(contentsOf: stringsURL) as? [String: String] {
                return dict
            }
        }
        guard
            let url = Bundle.module.url(
                forResource: "Localizable",
                withExtension: "strings",
                subdirectory: nil,
                localization: code
            )
        else {
            return nil
        }
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func fallbackEnglishCode(in normalizedMap: [(lower: String, original: String)]) -> String {
        normalizedMap.first(where: { $0.lower == defaultLanguageCode })?.original ?? defaultLanguageCode
    }

    private static func discoveredLprojURLs() -> [URL] {
        let fm = FileManager.default
        var candidateRoots: [URL] = []
        if let resourceURL = Bundle.module.resourceURL {
            candidateRoots.append(resourceURL)
        }
        let bundleURL = Bundle.module.bundleURL
        if !candidateRoots.contains(bundleURL) {
            candidateRoots.append(bundleURL)
        }

        var urls: [URL] = []
        var seenPaths: Set<String> = []
        for root in candidateRoots {
            let items: [URL]
            do {
                items = try fm.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            } catch {
                TopSwitchLog.l10n.error(
                    "Failed to enumerate localization directory \(root.path, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
                continue
            }
            for item in items where item.pathExtension.lowercased() == "lproj" {
                let path = item.standardizedFileURL.path
                if seenPaths.insert(path).inserted {
                    urls.append(item)
                }
            }
        }
        return urls
    }

    private static func lprojURL(forLocalization code: String, urlMap: [String: URL]) -> URL? {
        let normalizedTarget = normalizeKey(code)
        if let match = urlMap[normalizedTarget] {
            return match
        }
        return Bundle.module.url(forResource: code, withExtension: "lproj")
    }

    private static func bundle(forLocalization code: String) -> Bundle? {
        let cacheKey = code.lowercased()
        if let cached = state.withLock({ $0.cachedBundles[cacheKey] }) {
            return cached
        }

        guard let url = lprojURL(forLocalization: code, urlMap: catalog.lprojURLsByNormalizedCode),
            let lprojBundle = Bundle(url: url)
        else {
            return nil
        }

        return state.withLock { state in
            if let existing = state.cachedBundles[cacheKey] {
                return existing
            }
            state.cachedBundles[cacheKey] = lprojBundle
            return lprojBundle
        }
    }
}
