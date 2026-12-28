import Foundation
import Testing
@testable import BrimlessCore

@Suite("Applications Selection Flow")
struct AppSelectionFlowTests {
    private func makeApp(name: String, bundleID: String, size: UInt64) -> InstalledApp {
        let url = URL(fileURLWithPath: "/Applications/\(name).app", isDirectory: true)
        return InstalledApp(
            id: url.path,
            name: name,
            bundleIdentifier: bundleID,
            version: "1.0",
            url: url,
            sizeBytes: size,
            isSizeLoaded: true,
            lastUsedDate: nil
        )
    }

    private func makeItem(path: String, name: String, category: AssociatedFileCategory, isMain: Bool = false, selected: Bool = true) -> AssociatedFileItem {
        AssociatedFileItem(
            id: path,
            url: URL(fileURLWithPath: path),
            name: name,
            category: category,
            sizeBytes: 1024,
            isMainBundle: isMain,
            requiresAdmin: false,
            isSelected: selected
        )
    }

    @MainActor
    @Test("Switching between apps instantaneously preserves per-app leftover checkbox selections")
    func preservesPerAppSelectionsAcrossSwitches() {
        let scanner = AppScannerService()
        let appA = makeApp(name: "AlphaEditor", bundleID: "com.acme.alpha", size: 20_000)
        let appB = makeApp(name: "BetaPlayer", bundleID: "com.acme.beta", size: 10_000)

        let itemsA = [
            makeItem(path: appA.url.path, name: "AlphaEditor.app", category: .application, isMain: true, selected: true),
            makeItem(path: "/tmp/alpha-prefs.plist", name: "com.acme.alpha.plist", category: .preferences, selected: true),
            makeItem(path: "/tmp/alpha-cache", name: "com.acme.alpha", category: .caches, selected: true)
        ]
        let itemsB = [
            makeItem(path: appB.url.path, name: "BetaPlayer.app", category: .application, isMain: true, selected: true),
            makeItem(path: "/tmp/beta-support", name: "BetaPlayer", category: .appSupport, selected: true)
        ]

        scanner.seedAssociatedFilesCache(itemsA, for: appA.id)
        scanner.seedAssociatedFilesCache(itemsB, for: appB.id)

        // Select App A -> hits cache immediately (no scanning spinner)
        scanner.selectApp(appA)
        #expect(scanner.isScanningAssociated == false)
        #expect(scanner.associatedFiles.count == 3)

        // Uncheck preferences on App A
        scanner.toggleAssociatedFile(id: "/tmp/alpha-prefs.plist")
        #expect(scanner.associatedFiles.first { $0.id == "/tmp/alpha-prefs.plist" }?.isSelected == false)

        // Switch to App B and deselect all
        scanner.selectApp(appB)
        #expect(scanner.isScanningAssociated == false)
        #expect(scanner.selectedAppID == appB.id)
        scanner.setAllAssociatedFilesSelected(false)
        #expect(scanner.selectedAssociatedCount == 0)

        // Switch back to App A -> previous preferences tweak is still preserved without re-scanning
        scanner.selectApp(appA)
        #expect(scanner.isScanningAssociated == false)
        #expect(scanner.associatedFiles.first { $0.id == "/tmp/alpha-prefs.plist" }?.isSelected == false)
        #expect(scanner.associatedFiles.first { $0.id == "/tmp/alpha-cache" }?.isSelected == true)
        #expect(scanner.selectedAssociatedCount == 2)

        // Switch back to App B -> still 0 selected
        scanner.selectApp(appB)
        #expect(scanner.selectedAssociatedCount == 0)
    }
}
