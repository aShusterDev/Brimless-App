import Foundation
import Testing
@testable import BrimlessCore

@Suite("Leftover Matching")
struct LeftoverMatchingTests {
    private func makeApp(name: String, fileName: String? = nil, bundleID: String?) -> InstalledApp {
        let appFile = fileName ?? "\(name).app"
        let url = URL(fileURLWithPath: "/Applications/\(appFile)")
        return InstalledApp(
            id: url.path,
            name: name,
            bundleIdentifier: bundleID,
            version: "1.0.0",
            url: url,
            sizeBytes: 0,
            isSizeLoaded: false,
            lastUsedDate: nil
        )
    }

    @Test("Matches exact bundle ID and bundle ID suffixes in standard ~/Library directories")
    func matchesBundleIDAndSuffixes() {
        let bid = "com.example.widget"

        #expect(AppScannerService.matchesEntry(
            fileName: "com.example.widget",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))
        #expect(AppScannerService.matchesEntry(
            fileName: "com.example.widget.plist",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))
        #expect(AppScannerService.matchesEntry(
            fileName: "com.example.widget.savedState",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))
        #expect(AppScannerService.matchesEntry(
            fileName: "com.example.widget-helper.plist",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))

        // Partial prefix without dot/dash boundary must NOT match
        #expect(!AppScannerService.matchesEntry(
            fileName: "com.example.widgetpro",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))
        #expect(!AppScannerService.matchesEntry(
            fileName: "com.other.unrelated",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: false
        ))
    }

    @Test("Matches TEAMID and group. prefixes in Group Containers")
    func matchesGroupContainers() {
        let bid = "com.example.app"

        #expect(AppScannerService.matchesEntry(
            fileName: "UBF8T346G9.com.example.app",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: true
        ))
        #expect(AppScannerService.matchesEntry(
            fileName: "group.com.example.app",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: true
        ))
        #expect(AppScannerService.matchesEntry(
            fileName: "UBF8T346G9.com.example.app.shared",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: true
        ))

        // Different app under same team ID must NOT match
        #expect(!AppScannerService.matchesEntry(
            fileName: "UBF8T346G9.com.example.other",
            bundleID: bid,
            appNames: [],
            allowNameMatch: false,
            isGroupContainers: true
        ))
    }

    @Test("Name matching applies only when allowNameMatch is true")
    func nameMatchingRespectsFlag() {
        let app = makeApp(name: "Raycast", bundleID: "com.raycast.macos")
        let names = AppScannerService.candidateNames(for: app)
        #expect(names == ["raycast"])

        #expect(AppScannerService.matchesEntry(
            fileName: "Raycast",
            bundleID: "com.raycast.macos",
            appNames: names,
            allowNameMatch: true,
            isGroupContainers: false
        ))
        #expect(!AppScannerService.matchesEntry(
            fileName: "Raycast",
            bundleID: "com.raycast.macos",
            appNames: names,
            allowNameMatch: false,
            isGroupContainers: false
        ))

        // Compact name matching works for >= 6-char multi-word names when allowed
        let codeApp = makeApp(name: "Visual Studio Code", bundleID: "com.microsoft.VSCode")
        let codeNames = AppScannerService.candidateNames(for: codeApp)
        #expect(AppScannerService.matchesEntry(
            fileName: "VisualStudioCode",
            bundleID: "com.microsoft.VSCode",
            appNames: codeNames,
            allowNameMatch: true,
            isGroupContainers: false
        ))
    }

    @Test("Generic blocklist names and names under 4 characters are excluded from candidateNames")
    func blocksGenericAndShortNames() {
        let blockedGeneric = [
            "app", "core", "data", "home", "mail", "maps", "music", "news",
            "notes", "books", "clock", "files", "media", "photo", "photos",
            "store", "system", "tools", "apple", "helper", "update", "agent"
        ]

        for word in blockedGeneric {
            let app = makeApp(name: word.capitalized, fileName: "\(word.capitalized).app", bundleID: "com.thirdparty.\(word)")
            let names = AppScannerService.candidateNames(for: app)
            #expect(names.isEmpty, "Generic name '\(word)' must be blocked from candidateNames")
        }

        // Names shorter than 4 characters must never be used for name matching
        for shortName in ["Arc", "OBS", "Go", "Vim", "X"] {
            let app = makeApp(name: shortName, fileName: "\(shortName).app", bundleID: "com.example.\(shortName.lowercased())")
            #expect(
                AppScannerService.candidateNames(for: app).isEmpty,
                "Short name '\(shortName)' (<4 chars) must never be used for name matching"
            )
        }
    }

    @Test("Apple identifiers never match a third-party app")
    func appleIdentifiersNeverMatchThirdPartyApp() {
        let app = makeApp(name: "AcmeNotes", bundleID: "com.acme.notes")
        let names = AppScannerService.candidateNames(for: app)

        let appleEntries = [
            "com.apple.Safari",
            "com.apple.Notes",
            "com.apple.mail.plist",
            "group.com.apple.notes",
            "com.apple.coredata"
        ]

        for entry in appleEntries {
            #expect(!AppScannerService.matchesEntry(
                fileName: entry,
                bundleID: app.bundleIdentifier,
                appNames: names,
                allowNameMatch: true,
                isGroupContainers: false
            ))
            #expect(!AppScannerService.matchesEntry(
                fileName: entry,
                bundleID: app.bundleIdentifier,
                appNames: names,
                allowNameMatch: false,
                isGroupContainers: true
            ))
        }
    }
}
