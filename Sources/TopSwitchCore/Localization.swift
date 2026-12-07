import Foundation

/// 多语言资源加载与系统语言解析器（标准 Apple `.lproj/Localizable.strings` 架构）
///
/// 新增语言只需在 `Sources/TopSwitchCore/Resources/` 下添加 `<lang>.lproj/Localizable.strings`，
/// 运行时会自动发现并匹配系统首选语言，未收录语言自动回退至英文（`en.lproj`），无需修改任何业务 Swift 代码。
public enum L10n {
    public static let defaultLanguageCode = "en"

    private static let lock = NSLock()
    private static var _overrideLanguageCodeForTesting: String?
    private static var cachedBundles: [String: Bundle] = [:]

    /// 供单元测试或离线截图临时覆盖语言代码（如 `"en"` / `"zh-Hans"`）
    public static var overrideLanguageCodeForTesting: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _overrideLanguageCodeForTesting
        }
        set {
            lock.lock()
            _overrideLanguageCodeForTesting = newValue
            lock.unlock()
        }
    }

    /// 自动发现当前资源 Bundle 中所有可用的 `.lproj` 语言代码（排除 Base）
    public static var availableLocalizations: [String] {
        Bundle.module.localizations.filter { $0.lowercased() != "base" }
    }

    /// 当前解析出的目标语言代码
    public static var currentLanguageCode: String {
        if let forced = overrideLanguageCodeForTesting {
            return forced
        }
        return resolveLocalizationCode(
            preferredLanguages: Locale.preferredLanguages,
            availableLocalizations: availableLocalizations
        )
    }

    /// 根据系统首选语言列表与已安装的 `.lproj` 列表解析目标语言：
    /// 1. 优先匹配系统第一首选语言（支持精确匹配、前缀/主语言匹配及繁简中文映射）；
    /// 2. 若系统第一首选语言不在已支持的 `.lproj` 列表中（非中文/英文或尚未提供该语种），默认回退到 `"en"`。
    public static func resolveLocalizationCode(
        preferredLanguages: [String] = Locale.preferredLanguages,
        availableLocalizations: [String]
    ) -> String {
        let normalizedMap: [(lower: String, original: String)] = availableLocalizations.map {
            ($0.lowercased().replacingOccurrences(of: "_", with: "-"), $0)
        }

        guard let rawPrimary = preferredLanguages.first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-"),
            !rawPrimary.isEmpty else {
            return fallbackEnglishCode(in: normalizedMap)
        }

        let primary = rawPrimary.lowercased()

        // 1. 精确匹配（例如 zh-Hans、zh-Hant、en、ja、pt-BR）
        if let exact = normalizedMap.first(where: { $0.lower == primary }) {
            return exact.original
        }

        // 2. 去掉地区后缀前缀匹配（例如 zh-Hans-CN -> zh-Hans，ja-JP -> ja，en-GB -> en）
        let components = primary.split(separator: "-").map(String.init)
        if components.count >= 2 {
            let langScript = "\(components[0])-\(components[1])"
            if let match = normalizedMap.first(where: { $0.lower == langScript }) {
                return match.original
            }
        }
        if let baseLang = components.first {
            if baseLang == "zh" {
                // 繁体地区（HK/TW/MO/Hant）若未来新增了 zh-Hant.lproj 会自动优先匹配，否则回退 zh-Hans
                let prefersTraditional = components.contains("hant")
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
            if let baseMatch = normalizedMap.first(where: { $0.lower == baseLang }) {
                return baseMatch.original
            }
        }

        // 3. 非已支持语言一律回退英文
        return fallbackEnglishCode(in: normalizedMap)
    }

    /// 读取指定 Key 的本地化字符串（若目标语言缺失该 Key，自动回退英文 `en.lproj`）
    public static func string(_ key: String) -> String {
        let missingSentinel = "__TOPSWITCH_L10N_MISSING__"
        let lang = currentLanguageCode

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

    /// 读取带格式化占位符的本地化字符串
    public static func format(_ key: String, _ args: CVarArg...) -> String {
        let template = string(key)
        return String(format: template, locale: Locale(identifier: currentLanguageCode), arguments: args)
    }

    /// 读取指定语言 `Localizable.strings` 的完整字典（供单元测试检查多语言 Key 完整度）
    public static func stringsDictionary(forLocalization code: String) -> [String: String]? {
        guard let url = Bundle.module.url(
            forResource: "Localizable",
            withExtension: "strings",
            subdirectory: nil,
            localization: code
        ) else {
            return nil
        }
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func fallbackEnglishCode(in normalizedMap: [(lower: String, original: String)]) -> String {
        normalizedMap.first(where: { $0.lower == defaultLanguageCode })?.original ?? defaultLanguageCode
    }

    private static func bundle(forLocalization code: String) -> Bundle? {
        lock.lock()
        if let cached = cachedBundles[code] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let path = Bundle.module.path(forResource: code, ofType: "lproj"),
              let lprojBundle = Bundle(path: path) else {
            return nil
        }

        lock.lock()
        cachedBundles[code] = lprojBundle
        lock.unlock()
        return lprojBundle
    }
}
