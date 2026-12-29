import Foundation
import Testing
@testable import BrimlessCore

@Suite("BigFiles")
struct BigFilesTests {
    private func makeFakeHome() throws -> URL {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-bigfiles-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func writeFile(at url: URL, byteCount: Int) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let payload = Data(repeating: 0x42, count: byteCount)
        try payload.write(to: url)
    }

    @Test("Default scan includes only Library roots (zero personal folders) and respects threshold & sorting")
    func defaultScanScopeThresholdAndSorting() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        // Populate Library caches & logs with files above and below a 16 KB test threshold
        let bigCache = fakeHome.appendingPathComponent("Library/Caches/com.acme.render/big-render.bin")
        let mediumLog = fakeHome.appendingPathComponent("Library/Logs/com.acme.render/session.log")
        let tinyCache = fakeHome.appendingPathComponent("Library/Caches/com.acme.render/tiny.txt")
        let appleCache = fakeHome.appendingPathComponent("Library/Caches/com.apple.Safari/huge-apple.bin")
        let personalDownload = fakeHome.appendingPathComponent("Downloads/iso-image.iso")

        try writeFile(at: bigCache, byteCount: 64 * 1024)
        try writeFile(at: mediumLog, byteCount: 32 * 1024)
        try writeFile(at: tinyCache, byteCount: 1024)
        try writeFile(at: appleCache, byteCount: 96 * 1024)
        try writeFile(at: personalDownload, byteCount: 128 * 1024)

        // Default roots must NOT include Downloads, Documents, or Desktop
        #expect(BigFilesScanRoot.defaultLibraryRoots.allSatisfy { !$0.isPersonal })

        let result = BigFilesService.scanRoots(
            BigFilesScanRoot.defaultLibraryRoots,
            thresholdBytes: 16 * 1024,
            homePath: home
        )

        #expect(!result.wasCancelled)
        #expect(result.items.count == 2)
        // Sorted largest first
        #expect(result.items.first?.url.lastPathComponent == "big-render.bin")
        #expect(result.items.last?.url.lastPathComponent == "session.log")
        // Apple caches & personal Downloads are excluded
        #expect(!result.items.contains { $0.url.lastPathComponent == "huge-apple.bin" })
        #expect(!result.items.contains { $0.url.lastPathComponent == "iso-image.iso" })
        // Never auto-selected
        #expect(result.items.allSatisfy { !$0.isSelected })
    }

    @Test("Personal folders are opt-in, never auto-selected, and never part of Quick Scan")
    @MainActor
    func personalFoldersOptInAndNeverAutoSelected() async throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let downloadFile = fakeHome.appendingPathComponent("Downloads/movie-clip.mp4")
        let docFile = fakeHome.appendingPathComponent("Documents/archive.zip")
        try writeFile(at: downloadFile, byteCount: 48 * 1024)
        try writeFile(at: docFile, byteCount: 32 * 1024)

        // Service starts with ZERO personal roots enabled (zero TCC prompts on tab open)
        let service = BigFilesService(homePath: home)
        #expect(service.enabledPersonalRoots.isEmpty)
        #expect(service.activeRoots == BigFilesScanRoot.defaultLibraryRoots)

        // Quick Scan has no Big Files or personal-folder step, and core isSafeToTrash blocks personal files
        #expect(!QuickScanStep.allCases.map(\.rawValue).contains("Big Files"))
        #expect(!SystemSafetyGuard.isSafeToTrash(downloadFile, homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(docFile, homePath: home))

        // Explicitly scanning personal roots returns them unchecked (never auto-selected)
        let personalResult = BigFilesService.scanRoots(
            [.downloads, .documents],
            thresholdBytes: 16 * 1024,
            homePath: home
        )
        #expect(personalResult.items.count == 2)
        #expect(personalResult.items.allSatisfy { $0.isSelected == false })
    }

    @Test("Deduplicates hardlinks and skips opaque bundles and symlinks")
    func deduplicatesHardlinksAndSkipsBundlesAndSymlinks() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let downloads = fakeHome.appendingPathComponent("Downloads", isDirectory: true)
        let original = downloads.appendingPathComponent("original.bin")
        let hardlink = downloads.appendingPathComponent("hardlink.bin")
        let symlink = downloads.appendingPathComponent("symlink.bin")
        try writeFile(at: original, byteCount: 40 * 1024)
        try FileManager.default.linkItem(at: original, to: hardlink)
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: original)

        // Opaque .app bundle with a huge file inside must not be descended into
        let bundledPayload = downloads.appendingPathComponent("Sample.app/Contents/Resources/huge.pak")
        try writeFile(at: bundledPayload, byteCount: 64 * 1024)

        let result = BigFilesService.scanRoots(
            [.downloads],
            thresholdBytes: 16 * 1024,
            homePath: home
        )

        #expect(result.items.count == 1)
        #expect(result.items.first?.url.lastPathComponent == "original.bin" || result.items.first?.url.lastPathComponent == "hardlink.bin")
    }

    @Test("Cancelling an active Big Files scan genuinely stops filesystem traversal mid-scan")
    func cancellationActuallyStopsWorkMidScan() async throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        // Create 200 distinct files inside Library/Caches/com.acme.bulk
        let bulkDir = fakeHome.appendingPathComponent("Library/Caches/com.acme.bulk", isDirectory: true)
        try FileManager.default.createDirectory(at: bulkDir, withIntermediateDirectories: true)
        for idx in 0..<200 {
            let fileURL = bulkDir.appendingPathComponent(String(format: "chunk-%03d.dat", idx))
            try writeFile(at: fileURL, byteCount: 4096)
        }

        // Launch scan in a cancellable task and cancel it right after visiting the 5th file.
        final class CancelBox: @unchecked Sendable {
            var cancel: (@Sendable () -> Void)?
        }
        let box = CancelBox()
        let (readyStream, readyContinuation) = AsyncStream.makeStream(of: Void.self)

        let task = Task.detached(priority: .userInitiated) {
            for await _ in readyStream { break }
            return BigFilesService.scanRoots(
                [.libraryCaches],
                thresholdBytes: 1024,
                homePath: home,
                onFileVisited: { visitedCount in
                    if visitedCount >= 5 {
                        box.cancel?()
                    }
                }
            )
        }
        box.cancel = { task.cancel() }
        readyContinuation.yield(())
        readyContinuation.finish()

        let result = await task.value

        #expect(result.wasCancelled, "Expected scan to report cancellation")
        #expect(
            result.scannedFileCount <= 10 && result.scannedFileCount < 200,
            "Cancellation must stop traversal mid-scan (visited \(result.scannedFileCount) of 200 files)"
        )
    }
}
