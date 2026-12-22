import Foundation
import Testing

@testable import TopSwitchCore

@Suite("Localization", .serialized)
struct LocalizationTests {
    private static func formatSpecifiers(in template: String) -> [String] {
        let pattern =
            "%(?:\\d+\\$)?[-+#0 ]*(?:\\d+|\\*)?(?:\\.(?:\\d+|\\*))?(?:hh|h|ll|l|q|L|z|t|j)?[@dDuUxXoOfeEgGcCsSpaAF]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(template.startIndex..<template.endIndex, in: template)
        return regex.matches(in: template, range: range).compactMap { match in
            Range(match.range, in: template).map { String(template[$0]) }
        }
    }

    @Test("Resolves preferredLanguages in order across all entries and falls back cleanly")
    func systemLanguageResolution() {
        let available = ["en", "zh-Hans"]
        let cases: [([String], String)] = [
            (["ZH_hans_cn"], "zh-Hans"),
            (["zh-Hant-HK"], "zh-Hans"),
            (["en-GB"], "en"),
            (["ja-JP", "zh-Hans-CN"], "zh-Hans"),
            (["fr-FR", "zh-Hans"], "zh-Hans"),
            (["fr-FR", "es-ES"], "en"),
            ([], "en")
        ]
        for (preferred, expected) in cases {
            #expect(
                L10n.resolveLocalizationCode(preferredLanguages: preferred, availableLocalizations: available)
                    == expected)
        }

        // Supports future .lproj bundles automatically
        #expect(
            L10n.resolveLocalizationCode(
                preferredLanguages: ["ja-JP"],
                availableLocalizations: ["en", "zh-Hans", "ja"]
            ) == "ja"
        )
    }

    @Test("Manual language switching, canonicalization, native names, and explicit sync (C18, C20-C21)")
    @MainActor
    func manualLanguageSwitchingAndPersistence() throws {
        let previousOverride = L10n.overrideLanguageCodeForTesting
        let previousPref = L10n.preferredLanguageOverride
        let suite = "com.topswitch.tests.l10n.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer {
            L10n.overrideLanguageCodeForTesting = previousOverride
            L10n.preferredLanguageOverride = previousPref
            defaults.removePersistentDomain(forName: suite)
        }

        L10n.overrideLanguageCodeForTesting = nil
        L10n.preferredLanguageOverride = nil

        let options = L10n.bundledLanguageOptions
        #expect(options.map(\.code) == ["en", "zh-Hans"])
        #expect(options.map(\.displayName) == ["English", "简体中文"])

        #expect(L10n.normalizedAppLanguageSetting(nil) == L10n.systemLanguageOption)
        #expect(L10n.normalizedAppLanguageSetting("system") == L10n.systemLanguageOption)
        #expect(L10n.normalizedAppLanguageSetting("zh-hans") == "zh-Hans")
        #expect(L10n.normalizedAppLanguageSetting("xx-Unknown") == L10n.systemLanguageOption)

        let settings = TopSwitchSettings(userDefaults: defaults)
        #expect(settings.appLanguage == L10n.systemLanguageOption)
        #expect(L10n.preferredLanguageOverride == nil)

        // Switching language persists normalized value and explicit apply syncs L10n
        settings.appLanguage = "en"
        settings.applyLanguagePreference()
        #expect(settings.appLanguage == "en")
        #expect(L10n.preferredLanguageOverride == "en")
        #expect(L10n.currentLanguageCode == "en")
        #expect(L10n.string("general.language.title") == "Language")
        #expect(ShortcutConflictDetector.validateCancelKeyCode(VirtualKeyCode.ansiQ).message?.contains("quits") == true)

        settings.appLanguage = "zh-hans"
        settings.applyLanguagePreference()
        #expect(settings.appLanguage == "zh-Hans")
        #expect(L10n.preferredLanguageOverride == "zh-Hans")
        #expect(L10n.currentLanguageCode == "zh-Hans")
        #expect(L10n.string("general.language.title") == "界面语言")
        #expect(ShortcutConflictDetector.validateCancelKeyCode(VirtualKeyCode.ansiQ).message?.contains("退出") == true)

        // Init does not mutate global L10n override
        L10n.preferredLanguageOverride = "en"
        let reloaded = TopSwitchSettings(userDefaults: defaults)
        #expect(reloaded.appLanguage == "zh-Hans")
        #expect(L10n.preferredLanguageOverride == "en")

        // Unknown persisted language normalizes to system
        defaults.set("xx-Unknown", forKey: "topswitch.appLanguage")
        #expect(TopSwitchSettings(userDefaults: defaults).appLanguage == L10n.systemLanguageOption)

        // Interpolation checks across both locales (C21)
        let occupied = SystemHotKeyEntry(name: "Test Conflict", combo: .defaultSettingsHotKey)
        for lang in ["en", "zh-Hans"] {
            L10n.overrideLanguageCodeForTesting = lang
            let combo = KeyCombo.defaultSettingsHotKey.displayString
            let hint = L10n.format("general.hide_menubar.subtitle.hotkey", combo)
            let error = ShortcutConflictDetector.validateGlobalSettingsHotKey(
                .defaultSettingsHotKey, systemHotKeys: [occupied])
            #expect(L10n.string("shortcuts.app_trigger.subtitle.direct").contains("0.85"))
            #expect(hint.contains(combo))
            #expect(!hint.contains("%@"))
            #expect(error.message?.contains(occupied.name) == true)
        }
    }

    @Test("100% key and format-specifier parity across all bundled .lproj tables")
    func localizationParityAcrossBundles() throws {
        let localizations = L10n.bundledLanguageOptions.map(\.code)
        #expect(localizations.contains("en"))
        #expect(localizations.contains("zh-Hans"))

        let base = try #require(L10n.stringsDictionary(forLocalization: "en"))
        #expect(!base.isEmpty)
        let baseKeys = Set(base.keys)

        for code in localizations where code != "en" {
            let table = try #require(L10n.stringsDictionary(forLocalization: code))
            let keys = Set(table.keys)
            #expect(
                keys == baseKeys,
                "Key mismatch in \(code): missing=\(baseKeys.subtracting(keys)), extra=\(keys.subtracting(baseKeys))")
            for (key, enValue) in base {
                let localized = try #require(table[key])
                #expect(
                    !localized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "Empty value for \(key) in \(code)")
                #expect(
                    Self.formatSpecifiers(in: localized).sorted() == Self.formatSpecifiers(in: enValue).sorted(),
                    "Format specifier mismatch for \(key) in \(code)"
                )
            }
        }
    }
}
