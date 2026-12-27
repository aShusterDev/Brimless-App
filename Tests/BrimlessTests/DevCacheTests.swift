import Foundation
import Testing
@testable import BrimlessCore

@Suite("Scoped Developer Caches")
struct DevCacheTests {
    private func makeFakeHome() throws -> URL {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-devcache-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func writeFile(at url: URL, bytes: Int = 8192) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x33, count: bytes).write(to: url)
    }

    @Test("isSafeDevCacheItem allows direct children of the 8 scoped dev cache directories and blocks dangerous paths")
    func devCacheSafetyGuard() throws {
        let fakeHome = try makeFakeHome()
        let outsideDir = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-devcache-out-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: fakeHome)
            try? FileManager.default.removeItem(at: outsideDir)
        }
        let home = fakeHome.path

        let allowedRoots = [
            "Library/Caches/Homebrew",
            "Library/Caches/pip",
            "Library/Caches/Yarn",
            "Library/Caches/pnpm",
            ".npm/_cacache",
            ".gradle/caches",
            ".cargo/registry/cache",
            ".cargo/registry/src"
        ]

        for rel in allowedRoots {
            let parent = fakeHome.appendingPathComponent(rel, isDirectory: true)
            let child = parent.appendingPathComponent("cache-entry")
            try writeFile(at: child)

            // Direct child is allowed by narrow dev-cache guard
            #expect(SystemSafetyGuard.isSafeDevCacheItem(child, homePath: home), "Expected \(rel)/cache-entry to be allowed")
            // The cache root itself is NEVER allowed
            #expect(!SystemSafetyGuard.isSafeDevCacheItem(parent, homePath: home), "Expected root \(rel) to be blocked")
        }

        // Core isSafeToTrash must STILL block dot-folder dev caches
        #expect(!SystemSafetyGuard.isSafeToTrash(fakeHome.appendingPathComponent(".npm/_cacache/cache-entry"), homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(fakeHome.appendingPathComponent(".gradle/caches/cache-entry"), homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(fakeHome.appendingPathComponent(".cargo/registry/cache/cache-entry"), homePath: home))

        // Dangerous adjacent paths must all be hard-blocked
        let blockedPaths = [
            "\(home)/.npm",
            "\(home)/.npm/_logs",
            "\(home)/.npm/npmrc",
            "\(home)/.cargo",
            "\(home)/.cargo/bin",
            "\(home)/.cargo/bin/rustc",
            "\(home)/.cargo/config.toml",
            "\(home)/.gradle",
            "\(home)/.gradle/gradle.properties",
            "\(home)/Documents/my-project/node_modules",
            "\(home)/Documents/my-project/node_modules/lodash",
            "\(home)/Developer/app/node_modules/react",
            "/System/Library/Caches"
        ]
        for path in blockedPaths {
            #expect(
                !SystemSafetyGuard.isSafeDevCacheItem(URL(fileURLWithPath: path), homePath: home),
                "Expected path to be blocked by isSafeDevCacheItem: \(path)"
            )
        }

        // Symlink inside ~/.npm/_cacache escaping outside home must be blocked
        let outsideTarget = outsideDir.appendingPathComponent("victim.txt")
        try writeFile(at: outsideTarget)
        let sneakyLink = fakeHome.appendingPathComponent(".npm/_cacache/escape-link")
        try FileManager.default.createSymbolicLink(at: sneakyLink, withDestinationURL: outsideTarget)
        #expect(!SystemSafetyGuard.isSafeDevCacheItem(sneakyLink, homePath: home))
    }

    @Test("Developer caches scan is strictly opt-in, does not duplicate Library caches, excludes Docker, and is excluded from Quick Scan")
    @MainActor
    func developerCachesOptInAndExcludedFromQuickScan() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/com.acme.editor/data.bin"), bytes: 16_384)
        try writeFile(at: fakeHome.appendingPathComponent("Library/Caches/Homebrew/downloads/pkg.tar.gz"), bytes: 32_768)
        try writeFile(at: fakeHome.appendingPathComponent(".npm/_cacache/content-v2/sha512.bin"), bytes: 24_576)
        try writeFile(at: fakeHome.appendingPathComponent(".cargo/registry/cache/index/crate.crate"), bytes: 12_288)
        try writeFile(at: fakeHome.appendingPathComponent("Documents/project/node_modules/pkg/index.js"), bytes: 65_536)

        let groups = JunkCleanerService.performScan(home: fakeHome, installedBundleIDs: ["com.acme.editor"])

        // No Docker category exists
        #expect(!JunkCategoryKind.allCases.contains { $0.rawValue.localizedCaseInsensitiveContains("docker") })

        // Homebrew is NOT duplicated in standard userCaches
        let userCaches = groups.first { $0.kind == .userCaches }
        #expect(userCaches != nil)
        #expect(!(userCaches?.items.contains { $0.name.lowercased() == "homebrew" } ?? false))

        // Developer Caches group exists, contains Homebrew/npm/Cargo, never node_modules, and ALL items default to isSelected == false
        let devGroup = groups.first { $0.kind == .developerCaches }
        #expect(devGroup != nil)
        #expect(devGroup?.items.count == 3)
        #expect(devGroup?.items.allSatisfy { !$0.isSelected } == true)
        #expect(!(devGroup?.items.contains { $0.url.path.contains("node_modules") } ?? false))
        #expect(JunkCategoryKind.developerCaches.isExcludedFromQuickScan)
    }
}
