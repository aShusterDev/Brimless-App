import Foundation
import Testing
@testable import BrimlessCore

@Suite("Quick Scan & Junk Defaults")
struct QuickScanDefaultsTests {
    @MainActor
    @Test("Quick Scan starts with Memory, System Junk, and Unused Apps completely unchecked")
    func quickScanStartsUncheckedEverywhere() throws {
        let fakeHome = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-qs-defaults-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let cacheFile = fakeHome.appendingPathComponent("Library/Caches/com.acme.demo/data.bin")
        let logFile = fakeHome.appendingPathComponent("Library/Logs/AcmeDemo/run.log")
        try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x33, count: 16_384).write(to: cacheFile)
        try Data(repeating: 0x44, count: 8_192).write(to: logFile)

        let scannedGroups = JunkCleanerService.performScan(
            home: fakeHome,
            installedBundleIDs: ["com.installed.dummy"]
        )
        #expect(!scannedGroups.isEmpty)
        for group in scannedGroups {
            #expect(group.totalBytes > 0)
            #expect(group.selectedBytes == 0)
            #expect(group.items.allSatisfy { !$0.isSelected })
        }

        let quickScan = QuickScanService()
        let junkCleaner = JunkCleanerService()
        quickScan.includeMemoryFlush = true
        quickScan.selectedUnusedAppIDs = ["/Applications/Demo.app"]

        quickScan.resetDefaultsAfterScan(junkCleaner: junkCleaner)

        #expect(quickScan.includeMemoryFlush == false)
        #expect(quickScan.selectedUnusedAppIDs.isEmpty)
        #expect(junkCleaner.quickScanSelectedCount == 0)
    }
}
