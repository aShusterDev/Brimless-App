import Foundation
import Observation

enum JunkCategoryKind: String, CaseIterable, Identifiable, Sendable {
    case userCaches = "App Caches"
    case userLogs = "Application Logs"
    case xcodeDerived = "Xcode Derived Data"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .userCaches:
            return "Safe temporary cache files in ~/Library/Caches"
        case .userLogs:
            return "Diagnostic and crash logs in ~/Library/Logs"
        case .xcodeDerived:
            return "Re-buildable Xcode build intermediates"
        }
    }

    var systemImage: String {
        switch self {
        case .userCaches: return "archivebox"
        case .userLogs: return "doc.text"
        case .xcodeDerived: return "hammer"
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
    private(set) var lastCleanedBytes: UInt64?
    private(set) var lastCleanedCount: Int = 0
    private(set) var errorMessage: String?

    var totalSelectedBytes: UInt64 {
        groups.reduce(0) { $0 + $1.selectedBytes }
    }

    var totalSelectedCount: Int {
        groups.reduce(0) { $0 + $1.items.filter(\.isSelected).count }
    }

    var allItemsSelected: Bool {
        !groups.isEmpty && groups.allSatisfy(\.allSelected)
    }

    func setAllSelected(_ selected: Bool) {
        for gIdx in groups.indices {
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
            Self.performScan()
        }.value
        self.groups = scanned
        self.isScanning = false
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
    func cleanSelected() async -> (reclaimedBytes: UInt64, removedCount: Int)? {
        guard !isCleaning else { return nil }
        let selectedItems = groups.flatMap { $0.items.filter(\.isSelected) }
        guard !selectedItems.isEmpty else { return nil }

        isCleaning = true
        errorMessage = nil

        let result = await Task.detached(priority: .userInitiated) { () -> (UInt64, Int) in
            let fm = FileManager.default
            var reclaimed: UInt64 = 0
            var removed = 0

            for item in selectedItems {
                guard fm.fileExists(atPath: item.url.path),
                      SystemSafetyGuard.isSafeToTrash(item.url) else { continue }
                do {
                    var outURL: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &outURL)
                    reclaimed += item.sizeBytes
                    removed += 1
                } catch {
                    // Skip locked or in-use caches safely.
                }
            }
            return (reclaimed, removed)
        }.value

        lastCleanedBytes = result.0
        lastCleanedCount = result.1
        isCleaning = false
        scan()
        return (result.0, result.1)
    }

    private nonisolated static func performScan() -> [JunkCategoryGroup] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        var result: [JunkCategoryGroup] = []

        // 1. User Caches (skip com.apple.* for safety)
        let cachesURL = home.appendingPathComponent("Library/Caches")
        let cacheItems = scanDirectory(
            cachesURL,
            category: .userCaches,
            defaultSelected: true,
            skipPredicate: { name in
                name.hasPrefix("com.apple.") || name.hasPrefix("CloudKit") || name == "com.brimless.mac"
            }
        )
        if !cacheItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .userCaches, items: cacheItems))
        }

        // 2. User Logs
        let logsURL = home.appendingPathComponent("Library/Logs")
        let logItems = scanDirectory(logsURL, category: .userLogs, defaultSelected: true)
        if !logItems.isEmpty {
            result.append(JunkCategoryGroup(kind: .userLogs, items: logItems))
        }

        // 3. Xcode DerivedData (if present)
        let derivedURL = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        if fm.fileExists(atPath: derivedURL.path) {
            let derivedItems = scanDirectory(derivedURL, category: .xcodeDerived, defaultSelected: false)
            if !derivedItems.isEmpty {
                result.append(JunkCategoryGroup(kind: .xcodeDerived, items: derivedItems))
            }
        }

        return result
    }

    private nonisolated static func scanDirectory(
        _ dir: URL,
        category: JunkCategoryKind,
        defaultSelected: Bool,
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
            guard SystemSafetyGuard.isSafeToTrash(entry) else { continue }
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
