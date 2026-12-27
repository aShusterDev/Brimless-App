import Foundation
import Testing
@testable import BrimlessCore

@Suite("SystemSafetyGuard")
struct SystemSafetyGuardTests {
    private static let allowlistedRelativeDirs: [String] = [
        "Library/Application Support",
        "Library/Caches",
        "Library/Preferences",
        "Library/Preferences/ByHost",
        "Library/Containers",
        "Library/Group Containers",
        "Library/Saved Application State",
        "Library/Logs",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/Application Scripts",
        "Library/LaunchAgents",
        "Library/Developer/Xcode/DerivedData"
    ]

    /// Creates an isolated fake home directory in `/tmp` and returns its resolved URL.
    private func makeFakeHome() throws -> URL {
        let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-guard-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func writeAppBundle(at appURL: URL, bundleIdentifier: String) throws {
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleName": appURL.deletingPathExtension().lastPathComponent
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    // MARK: - System & Root Protections

    @Test("Blocks all OS system directories and top-level protected locations")
    func blocksSystemPaths() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let blockedPaths = [
            "/",
            "/System",
            "/System/Library/CoreServices",
            "/System/Applications/Safari.app",
            "/Library",
            "/Library/Preferences/com.apple.loginwindow.plist",
            "/usr",
            "/usr/bin/env",
            "/bin/sh",
            "/sbin/launchd",
            "/private",
            "/private/etc/hosts",
            "/private/var/db",
            "/etc/hosts",
            "/var/log/system.log",
            "/Volumes",
            "/Volumes/ExternalDrive/Data",
            "/Applications",
            "/Applications/Utilities/Terminal.app",
            "/Applications/Utilities/Disk Utility.app",
            home,
            "\(home)/Applications",
            "\(home)/Library",
            "\(home)/Desktop/report.pdf",
            "\(home)/Documents/taxes.pdf",
            "\(home)/Downloads/archive.zip"
        ]

        for path in blockedPaths {
            let url = URL(fileURLWithPath: path)
            #expect(
                !SystemSafetyGuard.isSafeToTrash(url, homePath: home),
                "Expected path to be blocked: \(path)"
            )
        }
    }

    @Test("Blocks allowlisted parent directories themselves from ever being trashed")
    func blocksAllowlistedParentFoldersThemselves() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        for rel in Self.allowlistedRelativeDirs {
            let parentURL = fakeHome.appendingPathComponent(rel, isDirectory: true)
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            #expect(
                !SystemSafetyGuard.isSafeToTrash(parentURL, homePath: home),
                "Allowlisted parent folder must never be trashable: \(rel)"
            )
        }
    }

    @Test("Blocks Apple, Brimless, and sensitive user data names inside allowlisted directories")
    func blocksProtectedNamesInsideAllowlistedDirs() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let cachesDir = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
        let groupDir = fakeHome.appendingPathComponent("Library/Group Containers", isDirectory: true)
        let prefsDir = fakeHome.appendingPathComponent("Library/Preferences", isDirectory: true)
        try FileManager.default.createDirectory(at: cachesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: groupDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: prefsDir, withIntermediateDirectories: true)

        let protectedNames = [
            "com.apple.Safari",
            "com.apple.mail",
            "com.apple.finder",
            "apple.coreaudio",
            "com.brimless.mac",
            "Keychains",
            "Safari",
            "Mail",
            "Messages",
            "Photos",
            "CloudKit",
            "DiagnosticReports",
            "MobileSync",
            "Spotlight",
            "Siri",
            "PassKit",
            "CoreDuet",
            "IdentityServices",
            "Accounts",
            "Calendars",
            "Contacts",
            "Biome"
        ]

        for name in protectedNames {
            #expect(
                !SystemSafetyGuard.isSafeToTrash(cachesDir.appendingPathComponent(name), homePath: home),
                "Expected protected name to be blocked: \(name)"
            )
        }

        #expect(!SystemSafetyGuard.isSafeToTrash(prefsDir.appendingPathComponent(".GlobalPreferences.plist"), homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(prefsDir.appendingPathComponent("loginwindow.plist"), homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(groupDir.appendingPathComponent("group.com.apple.notes"), homePath: home))
    }

    // MARK: - App Bundle Guards

    @Test("Blocks Apple apps, Brimless itself, Utilities apps, and apps outside Applications")
    func blocksUnsafeAppBundles() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let userApps = fakeHome.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: userApps, withIntermediateDirectories: true)

        // Parameter-based bundle ID checks
        let thirdPartyURL = userApps.appendingPathComponent("SomeApp.app")
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(thirdPartyURL, bundleIdentifier: "com.apple.Safari", homePath: home))
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(thirdPartyURL, bundleIdentifier: "com.brimless.mac", homePath: home))

        // On-disk Info.plist checks (even when bundleIdentifier parameter is nil)
        let disguisedAppleApp = userApps.appendingPathComponent("DisguisedApple.app")
        try writeAppBundle(at: disguisedAppleApp, bundleIdentifier: "com.apple.dt.Xcode")
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(disguisedAppleApp, homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(disguisedAppleApp, homePath: home))

        let selfApp = userApps.appendingPathComponent("Brimless.app")
        try writeAppBundle(at: selfApp, bundleIdentifier: "com.brimless.mac")
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(selfApp, homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(selfApp, homePath: home))

        // Utilities folder blocked
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(URL(fileURLWithPath: "/Applications/Utilities/Terminal.app"), homePath: home))

        // Apps outside /Applications and ~/Applications blocked
        let downloadsApp = fakeHome.appendingPathComponent("Downloads/Random.app")
        try writeAppBundle(at: downloadsApp, bundleIdentifier: "com.example.random")
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(downloadsApp, homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(downloadsApp, homePath: home))

        // Symlink inside ~/Applications pointing into /System/Applications blocked
        let symlinkApp = userApps.appendingPathComponent("SneakySafari.app")
        try FileManager.default.createSymbolicLink(
            at: symlinkApp,
            withDestinationURL: URL(fileURLWithPath: "/System/Applications/Safari.app")
        )
        #expect(!SystemSafetyGuard.isSafeThirdPartyAppBundle(symlinkApp, homePath: home))
        #expect(!SystemSafetyGuard.isSafeToTrash(symlinkApp, homePath: home))
    }

    @Test("Allows legitimate third-party apps in /Applications and ~/Applications")
    func allowsLegitimateThirdPartyApps() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let userApps = fakeHome.appendingPathComponent("Applications", isDirectory: true)
        let userApp = userApps.appendingPathComponent("AcmeTool.app")
        try writeAppBundle(at: userApp, bundleIdentifier: "com.acme.tool")

        #expect(SystemSafetyGuard.isSafeThirdPartyAppBundle(userApp, bundleIdentifier: "com.acme.tool", homePath: home))
        #expect(SystemSafetyGuard.isSafeToTrash(userApp, homePath: home))

        let globalApp = URL(fileURLWithPath: "/Applications/AcmeTool.app")
        #expect(SystemSafetyGuard.isSafeThirdPartyAppBundle(globalApp, bundleIdentifier: "com.acme.tool", homePath: home))
        #expect(SystemSafetyGuard.isSafeToTrash(globalApp, homePath: home))
    }

    // MARK: - Allowlisted ~/Library Children

    @Test("Allows direct non-Apple children of every allowlisted ~/Library folder and blocks nested grandchildren")
    func allowsDirectChildrenOfAllowlistedDirs() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        for rel in Self.allowlistedRelativeDirs {
            let parent = fakeHome.appendingPathComponent(rel, isDirectory: true)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

            let child = parent.appendingPathComponent("com.acme.widget", isDirectory: true)
            try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
            #expect(
                SystemSafetyGuard.isSafeToTrash(child, homePath: home),
                "Expected direct child of \(rel) to be allowed"
            )

            let grandchild = child.appendingPathComponent("nested.cache")
            FileManager.default.createFile(atPath: grandchild.path, contents: Data("x".utf8))
            #expect(
                !SystemSafetyGuard.isSafeToTrash(grandchild, homePath: home),
                "Nested grandchild inside \(rel) should not pass direct-child allowlist"
            )
        }
    }

    // MARK: - Symlink Escape Protection

    @Test("Blocks symlinks inside allowlisted folders pointing outside home or to system paths")
    func blocksSymlinkEscapes() throws {
        let fakeHome = try makeFakeHome()
        let outsideDir = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-outside-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: fakeHome)
            try? FileManager.default.removeItem(at: outsideDir)
        }
        let home = fakeHome.path

        let cachesDir = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: cachesDir, withIntermediateDirectories: true)

        // Symlink pointing outside home directory
        let outsideTarget = outsideDir.appendingPathComponent("victim.txt")
        FileManager.default.createFile(atPath: outsideTarget.path, contents: Data("important".utf8))
        let outsideSymlink = cachesDir.appendingPathComponent("com.acme.outside-link")
        try FileManager.default.createSymbolicLink(at: outsideSymlink, withDestinationURL: outsideTarget)
        #expect(!SystemSafetyGuard.isSafeToTrash(outsideSymlink, homePath: home))

        // Symlink pointing into /System
        let systemSymlink = cachesDir.appendingPathComponent("com.acme.system-link")
        try FileManager.default.createSymbolicLink(
            at: systemSymlink,
            withDestinationURL: URL(fileURLWithPath: "/System/Library")
        )
        #expect(!SystemSafetyGuard.isSafeToTrash(systemSymlink, homePath: home))

        // Symlink pointing into /etc/hosts
        let etcSymlink = cachesDir.appendingPathComponent("com.acme.etc-link")
        try FileManager.default.createSymbolicLink(
            at: etcSymlink,
            withDestinationURL: URL(fileURLWithPath: "/etc/hosts")
        )
        #expect(!SystemSafetyGuard.isSafeToTrash(etcSymlink, homePath: home))

        // Symlink pointing back to the allowlisted parent folder itself
        let selfParentSymlink = cachesDir.appendingPathComponent("com.acme.parent-loop")
        try FileManager.default.createSymbolicLink(at: selfParentSymlink, withDestinationURL: cachesDir)
        #expect(!SystemSafetyGuard.isSafeToTrash(selfParentSymlink, homePath: home))
    }

    // MARK: - Trash Permanent-Empty Guard

    @Test("isSafeToPermanentlyEmptyFromTrash allows only direct ~/.Trash children and blocks escapes")
    func trashPermanentEmptyGuard() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let trashDir = fakeHome.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDir, withIntermediateDirectories: true)

        // Direct child of ~/.Trash is allowed
        let directFile = trashDir.appendingPathComponent("old-log.txt")
        FileManager.default.createFile(atPath: directFile.path, contents: Data("bye".utf8))
        #expect(SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(directFile, homePath: home))

        // ~/.Trash itself is blocked
        #expect(!SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(trashDir, homePath: home))

        // Nested child inside ~/.Trash/subdir is blocked
        let subDir = trashDir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let nestedFile = subDir.appendingPathComponent("nested.txt")
        FileManager.default.createFile(atPath: nestedFile.path, contents: Data("nested".utf8))
        #expect(!SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(nestedFile, homePath: home))

        // Dot-dot traversal escaping ~/.Trash is blocked
        let traversalURL = URL(fileURLWithPath: "\(home)/.Trash/../Library")
        #expect(!SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(traversalURL, homePath: home))

        // Non-Trash path is blocked even if allowlisted for Trash moving
        let cacheItem = fakeHome.appendingPathComponent("Library/Caches/com.acme.cache")
        #expect(!SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(cacheItem, homePath: home))

        // Symlink inside ~/.Trash resolving to a system path is blocked
        let systemTrashLink = trashDir.appendingPathComponent("evil-system-link")
        try FileManager.default.createSymbolicLink(
            at: systemTrashLink,
            withDestinationURL: URL(fileURLWithPath: "/System/Library")
        )
        #expect(!SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(systemTrashLink, homePath: home))
    }

    // MARK: - Narrow Big Files Personal & Library Guards

    @Test("isSafeUserSelectedPersonalFile allows only non-hidden files inside Downloads/Documents/Desktop while isSafeToTrash still blocks them")
    func bigFilesPersonalFileGuard() throws {
        let fakeHome = try makeFakeHome()
        let outsideDir = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("brimless-outside-personal-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: fakeHome)
            try? FileManager.default.removeItem(at: outsideDir)
        }
        let home = fakeHome.path

        for folder in ["Downloads", "Documents", "Desktop"] {
            let root = fakeHome.appendingPathComponent(folder, isDirectory: true)
            let nestedDir = root.appendingPathComponent("Projects/Media", isDirectory: true)
            try FileManager.default.createDirectory(at: nestedDir, withIntermediateDirectories: true)

            let normalFile = nestedDir.appendingPathComponent("video-export.mov")
            FileManager.default.createFile(atPath: normalFile.path, contents: Data("abc".utf8))

            // Allowed ONLY by the narrow user-selected personal guard
            #expect(SystemSafetyGuard.isSafeUserSelectedPersonalFile(normalFile, homePath: home))
            // Core isSafeToTrash MUST remain false for personal folders (protects Quick Scan & Junk Cleaner)
            #expect(!SystemSafetyGuard.isSafeToTrash(normalFile, homePath: home))

            // The personal folder root itself is always blocked
            #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(root, homePath: home))

            // Hidden dotfiles & dot-directories are blocked
            let dotFile = root.appendingPathComponent(".DS_Store")
            FileManager.default.createFile(atPath: dotFile.path, contents: Data("x".utf8))
            #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(dotFile, homePath: home))

            let gitBlob = root.appendingPathComponent(".git/objects/pack.idx")
            try FileManager.default.createDirectory(at: gitBlob.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: gitBlob.path, contents: Data("x".utf8))
            #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(gitBlob, homePath: home))

            // .app bundles inside personal folders are blocked (belong in Applications uninstaller)
            let appInPersonal = root.appendingPathComponent("Installer.app")
            try writeAppBundle(at: appInPersonal, bundleIdentifier: "com.acme.installer")
            #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(appInPersonal, homePath: home))
        }

        // Other personal/system folders outside Downloads/Documents/Desktop are blocked
        let sshKey = fakeHome.appendingPathComponent(".ssh/id_ed25519")
        let picturesFile = fakeHome.appendingPathComponent("Pictures/vacation.jpg")
        let libraryKeychain = fakeHome.appendingPathComponent("Library/Keychains/login.keychain-db")
        let systemFile = URL(fileURLWithPath: "/System/Library/CoreServices/SystemVersion.plist")
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(sshKey, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(picturesFile, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(libraryKeychain, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(systemFile, homePath: home))

        // Symlink inside Downloads escaping outside personal folders (both file symlink and parent dir symlink)
        let downloads = fakeHome.appendingPathComponent("Downloads", isDirectory: true)
        let outsideTarget = outsideDir.appendingPathComponent("secret.txt")
        FileManager.default.createFile(atPath: outsideTarget.path, contents: Data("secret".utf8))

        let fileEscape = downloads.appendingPathComponent("escape.bin")
        try FileManager.default.createSymbolicLink(at: fileEscape, withDestinationURL: outsideTarget)
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(fileEscape, homePath: home))

        let dirEscape = downloads.appendingPathComponent("sneaky-dir")
        try FileManager.default.createSymbolicLink(at: dirEscape, withDestinationURL: outsideDir)
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(dirEscape.appendingPathComponent("secret.txt"), homePath: home))

        let etcEscape = downloads.appendingPathComponent("etc-link")
        try FileManager.default.createSymbolicLink(at: etcEscape, withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
        #expect(!SystemSafetyGuard.isSafeUserSelectedPersonalFile(etcEscape, homePath: home))
    }

    @Test("isSafeUserSelectedBigLibraryFile allows nested third-party cache files while blocking Apple, Brimless, roots, and symlink escapes")
    func bigFilesLibraryGuard() throws {
        let fakeHome = try makeFakeHome()
        defer { try? FileManager.default.removeItem(at: fakeHome) }
        let home = fakeHome.path

        let thirdPartyCacheFile = fakeHome.appendingPathComponent("Library/Caches/com.acme.video/render.bin")
        try FileManager.default.createDirectory(at: thirdPartyCacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: thirdPartyCacheFile.path, contents: Data("data".utf8))
        #expect(SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(thirdPartyCacheFile, homePath: home))

        let derivedDataFile = fakeHome.appendingPathComponent("Library/Developer/Xcode/DerivedData/MyApp-abc/Build/huge.o")
        try FileManager.default.createDirectory(at: derivedDataFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: derivedDataFile.path, contents: Data("obj".utf8))
        #expect(SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(derivedDataFile, homePath: home))

        // Protected Apple / Brimless / Safari / Keychains subtrees are hard-blocked
        let safariCache = fakeHome.appendingPathComponent("Library/Caches/com.apple.Safari/fsCachedData/blob.bin")
        let brimlessCache = fakeHome.appendingPathComponent("Library/Caches/com.brimless.mac/temp.bin")
        let appSupportFile = fakeHome.appendingPathComponent("Library/Application Support/com.acme.app/database.sqlite")
        let cachesRoot = fakeHome.appendingPathComponent("Library/Caches")
        #expect(!SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(safariCache, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(brimlessCache, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(appSupportFile, homePath: home))
        #expect(!SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(cachesRoot, homePath: home))

        // Symlink inside third-party cache pointing to an Apple sibling cache is blocked
        let appleSibling = fakeHome.appendingPathComponent("Library/Caches/com.apple.Safari", isDirectory: true)
        try FileManager.default.createDirectory(at: appleSibling, withIntermediateDirectories: true)
        let appleFile = appleSibling.appendingPathComponent("history.db")
        FileManager.default.createFile(atPath: appleFile.path, contents: Data("apple".utf8))
        let sneakyLink = fakeHome.appendingPathComponent("Library/Caches/com.acme.video/linked.db")
        try FileManager.default.createSymbolicLink(at: sneakyLink, withDestinationURL: appleFile)
        #expect(!SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(sneakyLink, homePath: home))
    }
}
