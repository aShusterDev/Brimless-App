import Foundation
import Testing
@testable import BrimlessCore

@Suite("Localization Readiness")
struct LocalizationTests {
    @Test("English base Localizable.strings loads cleanly and resolves every required key")
    func englishBaseTableResolvesAllRequiredKeys() throws {
        let bundle = BrimStrings.resourceBundle
        let stringsURL = bundle.url(forResource: "Localizable", withExtension: "strings")
        #expect(stringsURL != nil, "Expected en.lproj/Localizable.strings in resource bundle")

        if let stringsURL {
            let data = try Data(contentsOf: stringsURL)
            let parsed = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
            #expect(parsed != nil, "Localizable.strings must parse cleanly as a strings property list")
            #expect((parsed?.count ?? 0) >= BrimStrings.requiredKeys.count)
        }

        for key in BrimStrings.requiredKeys {
            let value = BrimStrings.localized(key)
            #expect(value != key, "Missing English localization value for key: \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty localization for key: \(key)")
        }

        // Spot-check naming discipline: Big Files (never Large Files) and Refresh Caches (never Flush Memory)
        #expect(BrimStrings.localized("nav.big_files") == "Big Files")
        #expect(BrimStrings.localized("big_files.title") == "Big Files")
        #expect(!BrimStrings.localized("big_files.coverage_notice").contains("Large Files"))
        #expect(BrimStrings.localized("action.refresh_caches") == "Refresh Caches")
        #expect(!BrimStrings.localized("memory.subtitle").localizedCaseInsensitiveContains("flush memory"))

        // One-sentence copy discipline across main view subtitles and banners
        let singleSentenceKeys = [
            "memory.subtitle",
            "big_files.subtitle",
            "big_files.coverage_notice",
            "apps.drop_subtitle",
            "history.subtitle",
            "junk.subtitle",
            "settings.subtitle"
        ]
        for key in singleSentenceKeys {
            let text = BrimStrings.localized(key)
            #expect(!text.contains(". "), "Expected single-sentence copy for \(key), got: \(text)")
        }
    }

    @Test("Only English base localization is bundled (no machine-translated locales)")
    func onlyEnglishBaseLocalizationBundled() {
        let bundle = BrimStrings.resourceBundle
        let nonBaseLocalizations = bundle.localizations.filter { $0 != "Base" && $0 != "en" }
        #expect(
            nonBaseLocalizations.isEmpty,
            "Expected English-only base localization, found extra locales: \(nonBaseLocalizations)"
        )
    }
}
