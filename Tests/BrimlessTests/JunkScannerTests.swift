import Foundation
import Testing
@testable import BrimlessCore

@Suite("Junk Scanner")
struct JunkScannerTests {
    private func makeFakeHome() throws -> URL {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-junk-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func writeFile(at url: URL, byteCount: Int) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = Data(repeating: 0x42, count: byteCount)
        try data.write(to: url)
    }

    @Test("Scans only allowlisted categories and never touches personal or protected directories")
    func scansOnlyAllowlistedCategories() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        // Allowlisted items
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Caches/com.acme.browser/cache.bin"),
            byteCount: 16_384
        )
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Logs/AcmeTool/app.log"),
            byteCount: 8_192
        )
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Developer/Xcode/DerivedData/Demo-abc/build.o"),
            byteCount: 12_288
        )

        // Personal & protected folders outside allowlist (must NEVER be scanned)
        try writeFile(at: fakeHome.appendingPathComponent("Documents/taxes.pdf"), byteCount: 32_768)
        try writeFile(at: fakeHome.appendingPathComponent("Desktop/notes.txt"), byteCount: 16_384)
        try writeFile(at: fakeHome.appendingPathComponent("Downloads/archive.dmg"), byteCount: 65_536)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Keychains/login.keychain-db"), byteCount: 16_384)

        let groups = JunkCleanerService.performScan(
            home: fakeHome,
            installedBundleIDs: ["com.installed.dummy"]
        )

        let allItems = groups.flatMap(\.items)
        #expect(!allItems.isEmpty)

        // Every discovered item must reside strictly inside the fake home
        for item in allItems {
            #expect(item.url.standardizedFileURL.resolvingSymlinksInPath().path.hasPrefix(fakeHome.path + "/"))
            #expect(!item.id.contains("/Documents/"))
            #expect(!item.id.contains("/Desktop/"))
            #expect(!item.id.contains("/Downloads/"))
            #expect(!item.id.contains("/Keychains/"))
        }

        let cachesGroup = groups.first { $0.kind == .userCaches }
        let logsGroup = groups.first { $0.kind == .userLogs }
        let xcodeGroup = groups.first { $0.kind == .xcodeDerived }

        #expect(cachesGroup?.items.map(\.name) == ["com.acme.browser"])
        #expect(logsGroup?.items.map(\.name) == ["AcmeTool"])
        #expect(xcodeGroup?.items.map(\.name) == ["Demo-abc"])

        // Every discovered junk category defaults to opt-in (unchecked) everywhere
        for item in allItems {
            #expect(item.isSelected == false, "Expected \(item.category.rawValue)/\(item.name) to default to unchecked")
        }

        // Byte sizes are computed accurately (allocated size >= written bytes)
        #expect((cachesGroup?.totalBytes ?? 0) >= 16_384)
        #expect((logsGroup?.totalBytes ?? 0) >= 8_192)
        #expect((xcodeGroup?.totalBytes ?? 0) >= 12_288)
    }

    @Test("Skips Apple, CloudKit, Brimless, and sensitive names inside Caches and Logs")
    func skipsProtectedNames() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/com.apple.Safari/db"), byteCount: 8_192)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/CloudKit/store"), byteCount: 8_192)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/com.brimless.mac/cache"), byteCount: 8_192)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/Mail/envelope"), byteCount: 8_192)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/com.acme.safe/data.bin"), byteCount: 8_192)

        try writeFile(at: fakeHome.appendingPathComponent("Library/Logs/DiagnosticReports/crash.ips"), byteCount: 8_192)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Logs/AcmeLogs/run.log"), byteCount: 8_192)

        let groups = JunkCleanerService.performScan(
            home: fakeHome,
            installedBundleIDs: ["com.installed.dummy"]
        )

        let cacheNames = Set(groups.first { $0.kind == .userCaches }?.items.map(\.name) ?? [])
        let logNames = Set(groups.first { $0.kind == .userLogs }?.items.map(\.name) ?? [])

        #expect(cacheNames == ["com.acme.safe"])
        #expect(logNames == ["AcmeLogs"])
    }

    @Test("Orphaned leftovers detects only uninstalled reverse-DNS apps, stays opt-in, and skips installed or shared vendors")
    func orphanedLeftoversAreConservative() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        // Should be detected as orphaned (reverse-DNS, >= 4 KB, not installed, not shared vendor)
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Application Support/com.retiredvendor.oldtool/data.bin"),
            byteCount: 16_384
        )
        // Installed app must NOT be flagged
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Application Support/com.activevendor.editor/data.bin"),
            byteCount: 16_384
        )
        // Shared conservative vendor prefix must NOT be flagged
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Application Support/com.google.updater/data.bin"),
            byteCount: 16_384
        )
        // Apple prefix must NOT be flagged
        try writeFile(
            at: fakeHome.appendingPathComponent("Library/Application Support/com.apple.notes/data.bin"),
            byteCount: 16_384
        )

        let groups = JunkCleanerService.performScan(
            home: fakeHome,
            installedBundleIDs: ["com.activevendor.editor"]
        )

        let orphanGroup = groups.first { $0.kind == .orphanedLeftovers }
        #expect(orphanGroup?.items.map(\.name) == ["com.retiredvendor.oldtool"])
        #expect(orphanGroup?.items.first?.isSelected == false)
    }
}
