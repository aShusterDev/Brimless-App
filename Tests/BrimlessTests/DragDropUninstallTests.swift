import Foundation
import Testing
@testable import BrimlessCore

@Suite("Drag-and-Drop Uninstall")
struct DragDropUninstallTests {
    private func makeFakeHome() throws -> URL {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-dragdrop-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func writeAppBundle(at appURL: URL, bundleIdentifier: String, displayName: String? = nil) throws {
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleDisplayName": displayName ?? appURL.deletingPathExtension().lastPathComponent,
            "CFBundleShortVersionString": "1.2.3"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    @Test("Accepts a valid third-party app bundle and selects it in AppScannerService")
    @MainActor
    func acceptsValidThirdPartyApp() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let appURL = fakeHome.appendingPathComponent("Applications/AcmeNotes.app")
        try writeAppBundle(at: appURL, bundleIdentifier: "com.acme.notes", displayName: "Acme Notes")

        let scanner = AppScannerService()
        let result = scanner.inspectDroppedApp(at: appURL, homePath: home)

        guard case .accepted(let app) = result else {
            Issue.record("Expected valid third-party app to be accepted, got: \(result)")
            return
        }

        #expect(app.name == "Acme Notes")
        #expect(app.bundleIdentifier == "com.acme.notes")
        #expect(app.version == "1.2.3")
        #expect(scanner.selectedAppID == app.id)
        #expect(scanner.dropFeedbackMessage == nil)
    }

    @Test("Calmly rejects non-app files and plain folders")
    @MainActor
    func rejectsNonAppFiles() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let textFile = fakeHome.appendingPathComponent("Downloads/readme.txt")
        try FileManager.default.createDirectory(at: textFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: textFile.path, contents: Data("hello".utf8))

        let scanner = AppScannerService()
        let result = scanner.inspectDroppedApp(at: textFile, homePath: home)

        guard case .rejected(let reason) = result else {
            Issue.record("Expected non-.app file to be rejected")
            return
        }
        #expect(reason.contains(".app"))
        #expect(scanner.dropFeedbackMessage == reason)
        #expect(scanner.selectedAppID == nil)
    }

    @Test("Calmly rejects Apple system apps, Brimless itself, apps outside Applications, and /System symlinks")
    func rejectsProtectedAndUnsafeDroppedApps() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let userApps = fakeHome.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: userApps, withIntermediateDirectories: true)

        // Apple bundle ID disguised inside ~/Applications
        let appleApp = userApps.appendingPathComponent("SafariCopy.app")
        try writeAppBundle(at: appleApp, bundleIdentifier: "com.apple.Safari")
        if case .accepted = AppScannerService.validateDroppedApp(at: appleApp, homePath: home) {
            Issue.record("Apple bundle ID must be rejected on drop")
        }

        // Brimless itself
        let selfApp = userApps.appendingPathComponent("Brimless.app")
        try writeAppBundle(at: selfApp, bundleIdentifier: "com.brimless.mac")
        if case .accepted = AppScannerService.validateDroppedApp(at: selfApp, homePath: home) {
            Issue.record("Brimless must reject uninstalling itself on drop")
        }

        // App outside /Applications and ~/Applications (e.g., ~/Downloads)
        let downloadsApp = fakeHome.appendingPathComponent("Downloads/TempTool.app")
        try writeAppBundle(at: downloadsApp, bundleIdentifier: "com.example.temptool")
        if case .accepted = AppScannerService.validateDroppedApp(at: downloadsApp, homePath: home) {
            Issue.record("App outside /Applications or ~/Applications must be rejected on drop")
        }

        // Symlink inside ~/Applications pointing to /System/Applications/Safari.app
        let symlinkApp = userApps.appendingPathComponent("SneakySafari.app")
        try FileManager.default.createSymbolicLink(
            at: symlinkApp,
            withDestinationURL: URL(fileURLWithPath: "/System/Applications/Safari.app")
        )
        if case .accepted = AppScannerService.validateDroppedApp(at: symlinkApp, homePath: home) {
            Issue.record("Symlink to /System app must be rejected on drop")
        }
    }
}
