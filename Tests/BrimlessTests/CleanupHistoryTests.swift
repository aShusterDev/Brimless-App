import Foundation
import Testing
@testable import BrimlessCore

@Suite("Cleanup History & Put Back")
struct CleanupHistoryTests {
    private func makeSandbox() throws -> (home: URL, trash: URL, storageURL: URL) {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-history-test-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        let fm = FileManager.default
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        let resolvedBase = base.resolvingSymlinksInPath()
        let trash = resolvedBase.appendingPathComponent(".Trash", isDirectory: true)
        try fm.createDirectory(at: trash, withIntermediateDirectories: true)
        let storage = resolvedBase.appendingPathComponent("Library/Application Support/Brimless/cleanup-history.json")
        return (resolvedBase, trash, storage)
    }

    @Test("Records entries, persists to JSON, and reloads across service instances")
    @MainActor
    func recordsPersistsAndReloads() throws {
        let box = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: box.home) }

        let service = CleanupHistoryService(storageURL: box.storageURL, homePath: box.home.path)
        let orig = box.home.appendingPathComponent("Library/Caches/com.acme.app")
        let trashed = box.trash.appendingPathComponent("com.acme.app")

        service.record(source: .junk, itemName: "com.acme.app", originalURL: orig, trashedURL: trashed, sizeBytes: 42_000)
        #expect(service.entries.count == 1)
        #expect(service.totalReclaimedBytes == 42_000)

        let reloaded = CleanupHistoryService(storageURL: box.storageURL, homePath: box.home.path)
        #expect(reloaded.entries.count == 1)
        #expect(reloaded.entries.first?.itemName == "com.acme.app")
        #expect(reloaded.entries.first?.originalPath == orig.path)
        #expect(reloaded.entries.first?.trashedPath == trashed.path)
    }

    @Test("Auto-prunes entries older than 90 days and caps log at 500 entries")
    @MainActor
    func retentionCapPrunesByAgeAndCount() throws {
        let box = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: box.home) }

        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = CleanupHistoryService(
            storageURL: box.storageURL,
            homePath: box.home.path,
            nowProvider: { fixedNow }
        )

        // 1. Entries older than 90 days are pruned
        let oldDate = fixedNow.addingTimeInterval(-91 * 86_400)
        let recentDate = fixedNow.addingTimeInterval(-2 * 86_400)
        let oldEntry = CleanupHistoryEntry(
            timestamp: oldDate,
            source: .junk,
            itemName: "ancient.cache",
            originalPath: box.home.appendingPathComponent("Library/Caches/ancient.cache").path,
            trashedPath: nil,
            sizeBytes: 100
        )
        let recentEntry = CleanupHistoryEntry(
            timestamp: recentDate,
            source: .junk,
            itemName: "recent.cache",
            originalPath: box.home.appendingPathComponent("Library/Caches/recent.cache").path,
            trashedPath: nil,
            sizeBytes: 200
        )
        service.record(entries: [oldEntry, recentEntry])
        #expect(service.entries.count == 1)
        #expect(service.entries.first?.itemName == "recent.cache")

        // 2. Cap at 500 entries, keeping the newest 500
        let bulk = (0..<540).map { i in
            CleanupHistoryEntry(
                timestamp: fixedNow.addingTimeInterval(-Double(i) * 60),
                source: .bigFiles,
                itemName: "file-\(i).bin",
                originalPath: box.home.appendingPathComponent("Downloads/file-\(i).bin").path,
                trashedPath: nil,
                sizeBytes: 1024
            )
        }
        service.clearHistory()
        service.record(entries: bulk)
        #expect(service.entries.count == CleanupHistoryService.maxEntries)
        #expect(service.entries.first?.itemName == "file-0.bin")
        #expect(service.entries.last?.itemName == "file-499.bin")
    }

    @Test("putBack restores item from Trash and recreates deleted parent directory when safe")
    @MainActor
    func putBackRestoresAndRecreatesParentDirectory() throws {
        let box = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: box.home) }
        let fm = FileManager.default

        // Simulate a file moved to Trash whose original nested parent folder in Downloads was later deleted
        let original = box.home.appendingPathComponent("Downloads/DeletedProject/Exports/demo.mov")
        let trashed = box.trash.appendingPathComponent("demo.mov")
        try Data("video-bytes".utf8).write(to: trashed)
        #expect(!fm.fileExists(atPath: original.deletingLastPathComponent().path))

        let service = CleanupHistoryService(storageURL: box.storageURL, homePath: box.home.path)
        service.record(source: .bigFiles, itemName: "demo.mov", originalURL: original, trashedURL: trashed, sizeBytes: 11)

        guard let entry = service.entries.first else {
            Issue.record("Expected recorded entry")
            return
        }
        #expect(service.canPutBack(entry))

        let outcome = service.putBack(entry)
        #expect(outcome == .restored(toPath: original.path))
        #expect(fm.fileExists(atPath: original.path))
        #expect(!fm.fileExists(atPath: trashed.path))
        #expect(service.entries.first?.restoredAt != nil)
        #expect(!service.canPutBack(service.entries[0]))
    }

    @Test("putBack handles missing Trash item, destination collision, and guard-blocked tampered paths")
    @MainActor
    func putBackEdgeCasesAndSafetyGuard() throws {
        let box = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: box.home) }
        let fm = FileManager.default

        let service = CleanupHistoryService(storageURL: box.storageURL, homePath: box.home.path)

        // 1. Item no longer in Trash (Trash emptied)
        let emptiedOrig = box.home.appendingPathComponent("Downloads/gone.zip")
        let missingTrash = box.trash.appendingPathComponent("gone.zip")
        service.record(source: .bigFiles, itemName: "gone.zip", originalURL: emptiedOrig, trashedURL: missingTrash, sizeBytes: 500)
        if case .missingFromTrash = service.putBack(service.entries[0]) {
            // expected
        } else {
            Issue.record("Expected missingFromTrash when trashed file no longer exists")
        }

        // 2. Destination collision: never overwrite existing file
        let collidingOrig = box.home.appendingPathComponent("Downloads/report.pdf")
        let collidingTrash = box.trash.appendingPathComponent("report.pdf")
        try fm.createDirectory(at: collidingOrig.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("new-version".utf8).write(to: collidingOrig)
        try Data("old-version".utf8).write(to: collidingTrash)
        service.record(source: .bigFiles, itemName: "report.pdf", originalURL: collidingOrig, trashedURL: collidingTrash, sizeBytes: 11)

        let collisionOutcome = service.putBack(service.entries[0])
        #expect(collisionOutcome == .destinationExists(path: collidingOrig.path))
        #expect(String(data: try Data(contentsOf: collidingOrig), encoding: .utf8) == "new-version")

        // 3. Tampered history pointing to /etc/evil or ~/Library/Keychains must be blocked by guard
        let evilTrash = box.trash.appendingPathComponent("evil.plist")
        try Data("x".utf8).write(to: evilTrash)
        let tampered = CleanupHistoryEntry(
            source: .junk,
            itemName: "evil.plist",
            originalPath: "/etc/evil.plist",
            trashedPath: evilTrash.path,
            sizeBytes: 1
        )
        service.record(entries: [tampered])
        if case .blockedByGuard = service.putBack(tampered) {
            // expected
        } else {
            Issue.record("Tampered /etc destination must be blocked by SystemSafetyGuard")
        }

        // 4. Clear history removes entries and persisted JSON file
        service.clearHistory()
        #expect(service.entries.isEmpty)
        #expect(!fm.fileExists(atPath: box.storageURL.path))
    }

    @Test("putBack restores uninstalled third-party .app bundles and matches trailing-slash recycle URLs")
    @MainActor
    func putBackRestoresAppBundleAndMatchesRecycleURLs() throws {
        let box = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: box.home) }
        let fm = FileManager.default

        // Build a realistic third-party .app bundle inside fake ~/.Trash (simulating an uninstalled Paper.app)
        let trashedApp = box.trash.appendingPathComponent("Paper.app", isDirectory: true)
        let contentsDir = trashedApp.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.paper",
            "CFBundleName": "Paper"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsDir.appendingPathComponent("Info.plist"))

        let originalApp = box.home.appendingPathComponent("Applications/Paper.app", isDirectory: true)
        try fm.createDirectory(at: originalApp.deletingLastPathComponent(), withIntermediateDirectories: true)

        // Verify NSWorkspace.recycle trailing-slash key mismatch is handled cleanly
        let nonSlashKey = URL(fileURLWithPath: "/Applications/Paper.app", isDirectory: false)
        let trailingSlashKey = URL(fileURLWithPath: "/Applications/Paper.app/", isDirectory: true)
        let recycledMap: [URL: URL] = [trailingSlashKey: trashedApp]
        let matched = AppScannerService.matchRecycledURL(for: nonSlashKey, in: recycledMap)
        #expect(matched?.path == trashedApp.standardizedFileURL.path)

        // Verify locateInUserTrash finds exact & collision-timestamped .app bundles in Trash
        #expect(AppScannerService.locateInUserTrash(named: "Paper.app", trashDirectory: box.trash) == trashedApp.standardizedFileURL.path)

        // Record & restore Paper.app via CleanupHistoryService.putBack
        let service = CleanupHistoryService(storageURL: box.storageURL, homePath: box.home.path)
        service.record(
            source: .applications,
            itemName: "Paper.app",
            originalURL: originalApp,
            trashedURL: trashedApp,
            sizeBytes: 12_000_000
        )

        guard let entry = service.entries.first else {
            Issue.record("Expected Paper.app history entry")
            return
        }
        #expect(service.canPutBack(entry))

        let outcome = service.putBack(entry)
        #expect(outcome == .restored(toPath: originalApp.standardizedFileURL.path))
        #expect(fm.fileExists(atPath: originalApp.appendingPathComponent("Contents/Info.plist").path))
        #expect(!fm.fileExists(atPath: trashedApp.path))

        // Verify Apple system .app restore target is still blocked by SystemSafetyGuard
        let fakeAppleTrash = box.trash.appendingPathComponent("Safari.app", isDirectory: true)
        try fm.createDirectory(at: fakeAppleTrash, withIntermediateDirectories: true)
        let appleEntry = CleanupHistoryEntry(
            source: .applications,
            itemName: "Safari.app",
            originalPath: "/System/Applications/Safari.app",
            trashedPath: fakeAppleTrash.path,
            sizeBytes: 100
        )
        service.record(entries: [appleEntry])
        if case .blockedByGuard = service.putBack(appleEntry) {
            // expected
        } else {
            Issue.record("Apple /System app restore must be blocked by SystemSafetyGuard")
        }
    }
}
