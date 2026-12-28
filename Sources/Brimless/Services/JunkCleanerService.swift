import Foundation
import Observation

enum JunkCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches = "App Caches"
    case userLogs = "Application Logs"
    case orphanedLeftovers = "Orphaned App Leftovers"
    case xcodeDerived = "Xcode Derived Data"
    case developerCaches = "Developer Caches"

    var id: String { rawValue }

    var isExcludedFromQuickScan: Bool {
        self == .developerCaches
    }

    var subtitle: String {
        switch self {
        case .userCaches:
            return "Safe temporary cache files in ~/Library/Caches"
        case .userLogs:
            return "Diagnostic and crash logs in ~/Library/Logs"
        case .orphanedLeftovers:
            return "Ghost support files & saved states left behind by deleted apps (opt-in)"
        case .xcodeDerived:
            return "Re-buildable Xcode build intermediates"
        case .developerCaches:
            return "Opt-in package caches (Homebrew, npm, Yarn, pnpm, pip, Gradle, Cargo) — rebuilt on next install. Excluded from Quick Scan."
        }
    }

    var systemImage: String {
        switch self {
        case .userCaches: return "archivebox"
        case .userLogs: return "doc.text"
        case .orphanedLeftovers: return "wand.and.stars"
        case .xcodeDerived: return "hammer"
        case .developerCaches: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

struct JunkItem: Identifiable, Sendable, Equatable {
    let id: String
    let url: URL
    let name: String
    let sizeBytes: UInt64
    let category: JunkCategoryKind
    var isSelected: Bool

    func displayPath(homePath: String = SystemSafetyGuard.defaultHomePath) -> String {
        if url.path.hasPrefix(homePath) {
            return "~" + url.path.dropFirst(homePath.count)
        }
        return url.path
    }
}

struct JunkCategoryGroup: Identifiable, Sendable, Equatable {
    let kind: JunkCategoryKind
    var items: [JunkItem]

    var id: JunkCategoryKind { kind }

    var totalBytes: UInt64 {
        items.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedBytes: UInt64 {
        items.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var allSelected: Bool {
        !items.isEmpty && items.allSatisfy(\.isSelected)
    }

    var isPartiallySelected: Bool {
        !allSelected && items.contains(where: \.isSelected)
    }
}

@MainActor
@Observable
final class JunkCleanerService {
    private(set) var groups: [JunkCategoryGroup] = []
    private(set) var isScanning: Bool = false
    private(set) var isCleaning: Bool = false
    private(set) var isEmptyingTrash: Bool = false
    private(set) var trashBytes: UInt64 = 0
    private(set) var trashItemCount: Int = 0
    private(set) var canReadTrash: Bool = false
    private(set) var lastCleanedBytes: UInt64?
    private(set) var lastCleanedCount: Int = 0
    private(set) var errorMessage: String?
    weak var historyService: CleanupHistoryService?

    var orphanedLeftoverCount: Int {
        groups.first(where: { $0.kind == .orphanedLeftovers })?.items.count ?? 0
    }

    var orphanedLeftoverBytes: UInt64 {
        groups.first(where: { $0.kind == .orphanedLeftovers })?.totalBytes ?? 0
    }

    var totalFoundBytes: UInt64 {
        groups.reduce(0) { $0 + $1.totalBytes }
    }

    var totalSelectedBytes: UInt64 {
        groups.reduce(0) { $0 + $1.selectedBytes }
    }

    var totalSelectedCount: Int {
        groups.reduce(0) { $0 + $1.items.filter(\.isSelected).count }
    }

    /// Groups eligible for Quick Scan (strictly excludes opt-in Developer Caches).
    var quickScanGroups: [JunkCategoryGroup] {
        groups.filter { !$0.kind.isExcludedFromQuickScan }
    }

    var quickScanTotalBytes: UInt64 {
        quickScanGroups.reduce(0) { $0 + $1.totalBytes }
    }

    var quickScanSelectedBytes: UInt64 {
        quickScanGroups.reduce(0) { $0 + $1.selectedBytes }
    }

    var quickScanSelectedCount: Int {
        quickScanGroups.reduce(0) { $0 + $1.items.filter(\.isSelected).count }
    }

    var allQuickScanItemsSelected: Bool {
        !quickScanGroups.isEmpty && quickScanGroups.allSatisfy(\.allSelected)
    }

    var allItemsSelected: Bool {
        !groups.isEmpty && groups.allSatisfy(\.allSelected)
    }

    func setAllSelected(_ selected: Bool, excludingCategories: Set<JunkCategoryKind> = []) {
        for gIdx in groups.indices where !excludingCategories.contains(groups[gIdx].kind) {
            for iIdx in groups[gIdx].items.indices {
                groups[gIdx].items[iIdx].isSelected = selected
            }
        }
    }

    func scan() {
        Task {
            await scanAndWait()
        }
    }

    func scanAndWait() async {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        lastCleanedBytes = nil

        let scanned = await Task.detached(priority: .userInitiated) {
            (Self.performScan(), Self.measureTrashSafely())
        }.value
        self.groups = scanned.0
        self.trashBytes = scanned.1.bytes
        self.trashItemCount = scanned.1.count
        self.canReadTrash = scanned.1.readable
        self.isScanning = false
    }

    @discardableResult
    func emptyTrash() async -> (reclaimedBytes: UInt64, removedCount: Int)? {
        guard !isEmptyingTrash, canReadTrash, trashItemCount > 0 else { return nil }
        isEmptyingTrash = true
        errorMessage = nil

        let result = await Task.detached(priority: .userInitiated) { () -> (UInt64, Int) in
            let fm = FileManager.default
            let trashDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
            guard let entries = try? fm.contentsOfDirectory(at: trashDir, includingPropertiesForKeys: nil, options: []) else {
                return (0, 0)
            }
            var reclaimed: UInt64 = 0
            var removed = 0
            for entry in entries {
                guard SystemSafetyGuard.isSafeToPermanentlyEmptyFromTrash(entry) else { continue }
                let size = FileSizing.sizeOfItem(at: entry)
                do {
                    try fm.removeItem(at: entry)
                    reclaimed += size
                    removed += 1
                } catch {
                    // Skip locked items cleanly
                }
            }
            return (reclaimed, removed)
        }.value

        isEmptyingTrash = false
        let updatedTrash = await Task.detached(priority: .utility) { Self.measureTrashSafely() }.value
        trashBytes = updatedTrash.bytes
        trashItemCount = updatedTrash.count
        canReadTrash = updatedTrash.readable
        return result.1 > 0 ? result : nil
    }

    func toggleCategory(_ kind: JunkCategoryKind) {
        guard let idx = groups.firstIndex(where: { $0.kind == kind }) else { return }
        let targetState = !groups[idx].allSelected
        for itemIdx in groups[idx].items.indices {
            groups[idx].items[itemIdx].isSelected = targetState
        }
    }

    func toggleItem(category: JunkCategoryKind, itemID: String) {
        guard let gIdx = groups.firstIndex(where: { $0.kind == category }),
              let iIdx = groups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
        groups[gIdx].items[iIdx].isSelected.toggle()
    }

    @discardableResult
    func cleanSelected(excludingCategories: Set<JunkCategoryKind> = []) async -> (reclaimedBytes: UInt64, removedCount: Int)? {
        guard !isCleaning else { return nil }
        let selectedItems = groups
            .filter { !excludingCategories.contains($0.kind) }
            .flatMap { $0.items.filter(\.isSelected) }
        guard !selectedItems.isEmpty else { return nil }

        isCleaning = true
        errorMessage = nil

        let result = await Task.detached(priority: .userInitiated) { () -> (UInt64, Int, [RecordedTrashMove]) in
            let fm = FileManager.default
            var reclaimed: UInt64 = 0
            var removed = 0
            var moves: [RecordedTrashMove] = []

            for item in selectedItems {
                let passesGuard: Bool
                if item.category == .developerCaches {
                    passesGuard = SystemSafetyGuard.isSafeDevCacheItem(item.url)
                } else {
                    passesGuard = SystemSafetyGuard.isSafeToTrash(item.url)
                }
                guard fm.fileExists(atPath: item.url.path), passesGuard else { continue }
                do {
                    var outURL: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &outURL)
                    reclaimed += item.sizeBytes
                    removed += 1
                    moves.append(
                        RecordedTrashMove(
                            source: .junk,
                            itemName: item.name,
                            originalPath: item.url.path,
                            trashedPath: outURL?.path,
                            sizeBytes: item.sizeBytes
                        )
                    )
                } catch {
                    // Skip locked or in-use caches safely.
                }
            }
            return (reclaimed, removed, moves)
        }.value

        historyService?.recordBatch(result.2)
        lastCleanedBytes = result.0
        lastCleanedCount = result.1
        isCleaning = false
        scan()
        return (result.0, result.1)
    }

    nonisolated static func performScan(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        installedBundleIDs: Set<String>? = nil
    ) -> [JunkCategoryGroup] {
        let fm = FileManager.default
        let resolvedHomePath = home.standardizedFileURL.resolvingSymlinksInPath().path

        var result: [JunkCategoryGroup] = []

        // 1. User Caches (skip com.apple.* for safety, and skip scoped developer caches handled in opt-in section)
        let devCacheNamesInLibrary: Set<String> = ["homebrew", "pip", "yarn", "pnpm"]
        let cachesURL = home.appendingPathComponent("Library/Caches")
        let cacheItems = scanDirectory(
            cachesURL,
            category: .userCaches,
            defaultSelected: false,
            homePath: resolvedHomePath,
            skipPredicate: { name in
                name.hasPrefix("com.apple.")
                    || name.hasPrefix("CloudKit")
                    || name == "com.brimless.mac"
                    || devCacheNamesInLibrary.contains(name.lowercased())
            }
        )
        if !cacheItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .userCaches, items: cacheItems))
        }

        // 2. User Logs
        let logsURL = home.appendingPathComponent("Library/Logs")
        let logItems = scanDirectory(logsURL, category: .userLogs, defaultSelected: false, homePath: resolvedHomePath)
        if !logItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .userLogs, items: logItems))
        }

        // 3. Orphaned App Leftovers ("Ghost Files" from already-deleted apps — conservative opt-in)
        let existingPaths = Set(cacheItems.map(\.id) + logItems.map(\.id))
        let orphanItems = scanOrphanedLeftovers(
            home: home,
            homePath: resolvedHomePath,
            excludingPaths: existingPaths,
            installedBundleIDs: installedBundleIDs
        )
        if !orphanItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .orphanedLeftovers, items: orphanItems))
        }

        // 4. Xcode DerivedData (if present)
        let derivedURL = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        if fm.fileExists(atPath: derivedURL.path) {
            let derivedItems = scanDirectory(derivedURL, category: .xcodeDerived, defaultSelected: false, homePath: resolvedHomePath)
            if !derivedItems.isEmpty {
                result.append(JunkCategoryGroup(kind: .xcodeDerived, items: derivedItems))
            }
        }

        // 5. Scoped Developer Caches (opt-in only, never auto-selected, excluded from Quick Scan, Trash-only)
        let devCacheItems = scanScopedDeveloperCaches(home: home, homePath: resolvedHomePath)
        if !devCacheItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .developerCaches, items: devCacheItems))
        }

        return result
    }

    private nonisolated static func scanScopedDeveloperCaches(
        home: URL,
        homePath: String
    ) -> [JunkItem] {
        let targets: [(label: String, relativePath: String)] = [
            ("Homebrew", "Library/Caches/Homebrew"),
            ("pip", "Library/Caches/pip"),
            ("Yarn", "Library/Caches/Yarn"),
            ("pnpm", "Library/Caches/pnpm"),
            ("npm", ".npm/_cacache"),
            ("Gradle", ".gradle/caches"),
            ("Cargo Cache", ".cargo/registry/cache"),
            ("Cargo Sources", ".cargo/registry/src")
        ]

        let fm = FileManager.default
        var items: [JunkItem] = []

        for target in targets {
            let dir = home.appendingPathComponent(target.relativePath, isDirectory: true)
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: []
                  ) else { continue }

            for entry in entries {
                let rawName = entry.lastPathComponent
                guard rawName != ".", rawName != "..", rawName != ".DS_Store" else { continue }
                guard SystemSafetyGuard.isSafeDevCacheItem(entry, homePath: homePath) else { continue }
                let size = FileSizing.sizeOfItem(at: entry)
                guard size > 0 else { continue }
                items.append(
                    JunkItem(
                        id: entry.standardizedFileURL.path,
                        url: entry,
                        name: "\(target.label) · \(rawName)",
                        sizeBytes: size,
                        category: .developerCaches,
                        isSelected: false
                    )
                )
            }
        }

        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private nonisolated static func measureTrashSafely() -> (bytes: UInt64, count: Int, readable: Bool) {
        let fm = FileManager.default
        let trashDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        guard let entries = try? fm.contentsOfDirectory(
            at: trashDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return (0, 0, false)
        }
        var total: UInt64 = 0
        var count = 0
        for entry in entries where !entry.lastPathComponent.hasPrefix(".") {
            count += 1
            total += FileSizing.sizeOfItem(at: entry)
        }
        return (total, count, true)
    }

    /// Conservatively detects reverse-DNS support folders, saved states, and preferences left behind
    /// by third-party apps that are no longer installed in /Applications, ~/Applications, or /System/Applications.
    private nonisolated static func scanOrphanedLeftovers(
        home: URL,
        homePath: String,
        excludingPaths: Set<String>,
        installedBundleIDs: Set<String>? = nil
    ) -> [JunkItem] {
        let fm = FileManager.default
        let installedIDs = installedBundleIDs ?? collectAllInstalledBundleIDs()
        guard !installedIDs.isEmpty else { return [] }

        // Conservative vendor/runtime prefixes that host shared non-app tools or helpers
        let sharedSafePrefixes: [String] = [
            "com.apple.", "group.com.apple.", "com.brimless.",
            "com.google.", "com.microsoft.", "com.adobe.", "com.jetbrains.",
            "org.mozilla.", "com.1password.", "com.agilebits.", "com.docker.",
            "com.dropbox.", "com.spotify.", "com.tinyspeck.", "us.zoom.",
            "com.valvesoftware.", "com.github.", "com.electron.", "com.openai.",
            "com.anthropic.", "org.python.", "org.homebrew."
        ]

        let reverseDNSPrefixes = ["com.", "org.", "io.", "net.", "app.", "dev.", "co.", "me."]

        let candidateDirs: [URL] = [
            home.appendingPathComponent("Library/Saved Application State"),
            home.appendingPathComponent("Library/Application Support"),
            home.appendingPathComponent("Library/Preferences")
        ]

        var items: [JunkItem] = []
        var seen = excludingPaths

        for dir in candidateDirs {
            guard fm.fileExists(atPath: dir.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: [.skipsHiddenFiles]
                  ) else { continue }

            for entry in entries {
                let stdPath = entry.standardizedFileURL.path
                guard !seen.contains(stdPath), SystemSafetyGuard.isSafeToTrash(entry, homePath: homePath) else { continue }

                let fileName = entry.lastPathComponent
                let lower = fileName.lowercased()

                // Strip known extensions to extract canonical reverse-DNS bundle ID
                var candidateID = lower
                if candidateID.hasSuffix(".savedstate") {
                    candidateID = String(candidateID.dropLast(".savedstate".count))
                } else if candidateID.hasSuffix(".plist") {
                    candidateID = String(candidateID.dropLast(".plist".count))
                }

                // Require strict reverse-DNS format with at least 3 dot segments (e.g. com.vendor.app)
                guard reverseDNSPrefixes.contains(where: { candidateID.hasPrefix($0) }),
                      candidateID.split(separator: ".").count >= 3 else {
                    continue
                }

                if sharedSafePrefixes.contains(where: { candidateID.hasPrefix($0) }) {
                    continue
                }

                // Skip if any installed app shares this bundle ID or same vendor+app root
                let parts = candidateID.split(separator: ".")
                let twoSegPrefix = parts.count >= 2 ? "\(parts[0]).\(parts[1])." : candidateID
                let isInstalled = installedIDs.contains { id in
                    id == candidateID || id.hasPrefix(candidateID + ".") || candidateID.hasPrefix(id + ".") || id.hasPrefix(twoSegPrefix)
                }
                guard !isInstalled else { continue }

                let size = FileSizing.sizeOfItem(at: entry)
                guard size >= 4_096 else { continue } // Skip trivial < 4 KB stubs

                seen.insert(stdPath)
                items.append(
                    JunkItem(
                        id: stdPath,
                        url: entry,
                        name: fileName,
                        sizeBytes: size,
                        category: .orphanedLeftovers,
                        isSelected: false
                    )
                )
            }
        }

        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private nonisolated static func collectAllInstalledBundleIDs() -> Set<String> {
        let fm = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true)
        ]

        var ids = Set<String>()
        func inspectApp(_ appURL: URL) {
            let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
            if let data = try? Data(contentsOf: plistURL),
               let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
               let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                ids.insert(bid.lowercased())
            }
        }

        for root in roots {
            guard let contents = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for entry in contents {
                if entry.pathExtension.lowercased() == "app" {
                    inspectApp(entry)
                } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    if let subItems = try? fm.contentsOfDirectory(
                        at: entry,
                        includingPropertiesForKeys: nil,
                        options: [.skipsHiddenFiles]
                    ) {
                        for sub in subItems where sub.pathExtension.lowercased() == "app" {
                            inspectApp(sub)
                        }
                    }
                }
            }
        }
        return ids
    }

    private nonisolated static func scanDirectory(
        _ dir: URL,
        category: JunkCategoryKind,
        defaultSelected: Bool,
        homePath: String,
        skipPredicate: ((String) -> Bool)? = nil
    ) -> [JunkItem] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [JunkItem] = []
        for entry in entries {
            let name = entry.lastPathComponent
            if let skipPredicate, skipPredicate(name) { continue }
            guard SystemSafetyGuard.isSafeToTrash(entry, homePath: homePath) else { continue }
            let size = FileSizing.sizeOfItem(at: entry)
            guard size > 0 else { continue }
            items.append(
                JunkItem(
                    id: entry.standardizedFileURL.path,
                    url: entry,
                    name: name,
                    sizeBytes: size,
                    category: category,
                    isSelected: defaultSelected
                )
            )
        }
        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }
}
