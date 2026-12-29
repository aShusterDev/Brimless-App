import Foundation
import Testing
@testable import BrimlessCore

@Suite("Localization & RTL Readiness")
struct LocalizationTests {
    static let expectedLocales = ["en", "ru", "he", "es", "fr", "de", "pt-BR", "ja"]

    @Test("Every bundled locale parses cleanly, covers 100% of required keys, and obeys single-sentence rules")
    func allBundledLocalesCompleteAndValid() throws {
        let bundle = BrimStrings.resourceBundle

        for code in Self.expectedLocales {
            let lprojURL = BrimStrings.lprojURL(for: code)
            #expect(lprojURL != nil, "Missing \(code).lproj in resource bundle (available: \(bundle.localizations))")

            let preferred = Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: [code]).first
            #expect(preferred.map { Locale.canonicalLanguageIdentifier(from: $0) } == Locale.canonicalLanguageIdentifier(from: code),
                    "Bundle failed to resolve preferred localization for \(code) (got: \(preferred ?? "nil"))")

            let stringsURL = lprojURL?.appendingPathComponent("Localizable.strings")
            #expect(stringsURL != nil && FileManager.default.fileExists(atPath: stringsURL!.path),
                    "Missing Localizable.strings for \(code)")

            if let stringsURL {
                let data = try Data(contentsOf: stringsURL)
                let parsed = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
                #expect(parsed != nil, "Localizable.strings failed to parse as property list for \(code)")
                #expect((parsed?.count ?? 0) >= BrimStrings.requiredKeys.count,
                        "\(code) has fewer keys (\(parsed?.count ?? 0)) than required (\(BrimStrings.requiredKeys.count))")
            }

            for key in BrimStrings.requiredKeys {
                let resolved = BrimStrings.localized(key, localeCode: code)
                #expect(resolved != nil, "Missing key '\(key)' in locale '\(code)'")
                if let resolved {
                    let trimmed = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
                    #expect(!trimmed.isEmpty, "Empty string for key '\(key)' in locale '\(code)'")
                    #expect(trimmed != key, "Untranslated raw key '\(key)' in locale '\(code)'")
                }
            }

            for key in BrimStrings.singleSentenceKeys {
                let text = BrimStrings.localized(key, localeCode: code) ?? ""
                #expect(!text.contains(". "), "Expected single-sentence copy for '\(key)' in '\(code)', got: \(text)")
            }
        }

        // Naming discipline in English base: Big Files (never Large Files), Refresh Caches (never Flush Memory)
        #expect(BrimStrings.localized("nav.big_files", localeCode: "en") == "Big Files")
        #expect(BrimStrings.localized("big_files.title", localeCode: "en") == "Big Files")
        #expect(!(BrimStrings.localized("big_files.coverage_notice", localeCode: "en") ?? "").contains("Large Files"))
        #expect(BrimStrings.localized("action.refresh_caches", localeCode: "en") == "Refresh Caches")
        #expect(!(BrimStrings.localized("memory.subtitle", localeCode: "en") ?? "").localizedCaseInsensitiveContains("flush memory"))
    }

    @Test("Hebrew is recognized as RTL and LTR isolation preserves paths and version arrows")
    func hebrewRTLAndLTRIsolation() {
        #expect(Locale.Language(identifier: "he").characterDirection == .rightToLeft)
        #expect(Locale.Language(identifier: "ru").characterDirection == .leftToRight)
        #expect(Locale.Language(identifier: "en").characterDirection == .leftToRight)

        let isolated = BrimStrings.ltrIsolate("v2.0.0 → v2.0.1")
        #expect(isolated.hasPrefix("\u{2066}"))
        #expect(isolated.hasSuffix("\u{2069}"))
        #expect(isolated.contains("v2.0.0 → v2.0.1"))
    }

    @Test("Resolves lowercased SwiftPM native .lproj folders such as pt-br.lproj for pt-BR")
    func resolvesLowercasedNativeSpmLproj() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrimlessLocaleNorm-\(UUID().uuidString).bundle", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let lprojDir = tmpRoot.appendingPathComponent("pt-br.lproj", isDirectory: true)
        try FileManager.default.createDirectory(at: lprojDir, withIntermediateDirectories: true)
        try "\"nav.big_files\" = \"Arquivos Grandes\";\n".write(
            to: lprojDir.appendingPathComponent("Localizable.strings"),
            atomically: true,
            encoding: .utf8
        )

        let syntheticBundle = try #require(Bundle(url: tmpRoot))
        let resolvedURL = BrimStrings.lprojURL(for: "pt-BR", in: syntheticBundle)
        #expect(resolvedURL?.lastPathComponent == "pt-br.lproj")
        #expect(BrimStrings.localized("nav.big_files", localeCode: "pt-BR", in: syntheticBundle) == "Arquivos Grandes")
        #expect(BrimStrings.lprojURL(for: "zz-ZZ", in: syntheticBundle) == nil)
    }
}
