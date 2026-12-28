import Foundation
import Observation

enum CleanupSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case junk = "System Junk"
    case applications = "Applications"
    case bigFiles = "Big Files"
    case startup = "Startup Items"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .junk: return "sparkles"
        case .applications: return "square.grid.2x2"
        case .bigFiles: return "doc.text.magnifyingglass"
        case .startup: return "bolt.circle"
        }
    }
}

struct CleanupHistoryEntry: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let timestamp: Date
    let source: CleanupSource
    let itemName: String
    let originalPath: String
    let trashedPath: String?
    let sizeBytes: UInt64
    var restoredAt: Date?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        source: CleanupSource,
        itemName: String,
        originalPath: String,
        trashedPath: String?,
        sizeBytes: UInt64,
        restoredAt: Date? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.itemName = itemName
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.sizeBytes = sizeBytes
        self.restoredAt = restoredAt
    }

    func displayOriginalPath(homePath: String = SystemSafetyGuard.defaultHomePath) -> String {
        if originalPath.hasPrefix(homePath) {
            return "~" + originalPath.dropFirst(homePath.count)
        }
        return originalPath
    }
}

struct RecordedTrashMove: Sendable, Equatable {
    let source: CleanupSource
    let itemName: String
    let originalPath: String
    let trashedPath: String?
    let sizeBytes: UInt64
}

enum PutBackOutcome: Equatable, Sendable {
    case restored(toPath: String)
    case alreadyRestored
    case missingFromTrash(reason: String)
    case destinationExists(path: String)
    case blockedByGuard(reason: String)
    case failed(reason: String)
}

/// Local-only JSON history of items Brimless has moved to Trash, with one-click Put Back.
/// Retention is capped at 90 days or 500 entries (whichever comes first) and auto-pruned.
@MainActor
@Observable
final class CleanupHistoryService {
    nonisolated static let maxAgeDays: Int = 90
    nonisolated static let maxEntries: Int = 500

    private(set) var entries: [CleanupHistoryEntry] = []
    private(set) var statusBanner: String?
    private(set) var errorBanner: String?
    var filterSource: CleanupSource? = nil

    let storageURL: URL
    private let homePath: String
    private let nowProvider: () -> Date

    init(
        storageURL: URL? = nil,
        homePath: String = SystemSafetyGuard.defaultHomePath,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.homePath = homePath
        self.nowProvider = nowProvider
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Brimless", isDirectory: true)
            self.storageURL = appSupport.appendingPathComponent("cleanup-history.json")
        }
        load()
    }

    var displayedEntries: [CleanupHistoryEntry] {
        guard let filterSource else { return entries }
        return entries.filter { $0.source == filterSource }
    }

    /// Running local total of bytes moved to Trash (excluding items that were Put Back).
    var totalReclaimedBytes: UInt64 {
        entries.filter { $0.restoredAt == nil }.reduce(0) { $0 + $1.sizeBytes }
    }

    var restorableCount: Int {
        entries.filter { canPutBack($0) }.count
    }

    func canPutBack(_ entry: CleanupHistoryEntry) -> Bool {
        guard entry.restoredAt == nil, let trashedPath = entry.trashedPath, !trashedPath.isEmpty else {
            return false
        }
        return FileManager.default.fileExists(atPath: trashedPath)
    }

    func record(
        source: CleanupSource,
        itemName: String,
        originalURL: URL,
        trashedURL: URL?,
        sizeBytes: UInt64
    ) {
        let entry = CleanupHistoryEntry(
            timestamp: nowProvider(),
            source: source,
            itemName: itemName,
            originalPath: originalURL.standardizedFileURL.path,
            trashedPath: trashedURL?.standardizedFileURL.path,
            sizeBytes: sizeBytes
        )
        record(entries: [entry])
    }

    func recordBatch(_ moves: [RecordedTrashMove]) {
        guard !moves.isEmpty else { return }
        let stamp = nowProvider()
        let newEntries = moves.map { move in
            CleanupHistoryEntry(
                timestamp: stamp,
                source: move.source,
                itemName: move.itemName,
                originalPath: URL(fileURLWithPath: move.originalPath).standardizedFileURL.path,
                trashedPath: move.trashedPath.map { URL(fileURLWithPath: $0).standardizedFileURL.path },
                sizeBytes: move.sizeBytes
            )
        }
        record(entries: newEntries)
    }

    func record(entries newEntries: [CleanupHistoryEntry]) {
        guard !newEntries.isEmpty else { return }
        entries = Self.prune(newEntries + entries, now: nowProvider())
        persist()
    }

    /// Restores a previously-trashed item from Trash back to its original location.
    /// Recreates the original parent folder if it was deleted and passes `SystemSafetyGuard`,
    /// never overwrites an existing file at the destination, and honestly reports missing items.
    @discardableResult
    func putBack(_ entry: CleanupHistoryEntry) -> PutBackOutcome {
        statusBanner = nil
        errorBanner = nil

        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else {
            let msg = "History entry could not be found."
            errorBanner = msg
            return .failed(reason: msg)
        }

        if entries[index].restoredAt != nil {
            return .alreadyRestored
        }

        let fm = FileManager.default
        guard let trashedPath = entries[index].trashedPath,
              !trashedPath.isEmpty,
              fm.fileExists(atPath: trashedPath) else {
            let msg = "\(entry.itemName) is no longer in Trash (Trash may have been emptied)."
            errorBanner = msg
            return .missingFromTrash(reason: msg)
        }

        let originalURL = URL(fileURLWithPath: entries[index].originalPath).standardizedFileURL
        guard SystemSafetyGuard.isSafeRestoreDestination(originalURL, homePath: homePath) else {
            let msg = "Restore destination is outside Brimless's allowed safety scope."
            errorBanner = msg
            return .blockedByGuard(reason: msg)
        }

        if fm.fileExists(atPath: originalURL.path) {
            let msg = "An item already exists at \(entries[index].displayOriginalPath(homePath: homePath)). Move or rename it first."
            errorBanner = msg
            return .destinationExists(path: originalURL.path)
        }

        let parentURL = originalURL.deletingLastPathComponent()
        var isParentDir: ObjCBool = false
        if !fm.fileExists(atPath: parentURL.path, isDirectory: &isParentDir) {
            guard SystemSafetyGuard.isSafeRestoreParentDirectory(parentURL, homePath: homePath) else {
                let msg = "Original folder cannot be recreated safely because it is outside allowed paths."
                errorBanner = msg
                return .blockedByGuard(reason: msg)
            }
            do {
                try fm.createDirectory(at: parentURL, withIntermediateDirectories: true)
            } catch {
                let msg = "Couldn't recreate original folder: \(error.localizedDescription)"
                errorBanner = msg
                return .failed(reason: msg)
            }
        } else if !isParentDir.boolValue {
            let msg = "A file now exists where the original parent folder used to be."
            errorBanner = msg
            return .destinationExists(path: parentURL.path)
        }

        let trashedURL = URL(fileURLWithPath: trashedPath)
        do {
            try fm.moveItem(at: trashedURL, to: originalURL)
            entries[index].restoredAt = nowProvider()
            persist()
            statusBanner = "Restored \(entry.itemName) back to \(entries[index].displayOriginalPath(homePath: homePath))."
            return .restored(toPath: originalURL.path)
        } catch let error as NSError {
            let isPermError = (error.domain == NSCocoaErrorDomain && error.code == NSFileWriteNoPermissionError)
                || (error.domain == NSPOSIXErrorDomain && (error.code == Int(EACCES) || error.code == Int(EPERM)))
            let msg: String
            if isPermError && originalURL.path.hasPrefix("/Applications/") {
                msg = "macOS requires Finder permission to restore \(entry.itemName) to /Applications. Click the folder icon to reveal it in Trash and drag it back."
            } else {
                msg = "Couldn't restore \(entry.itemName): \(error.localizedDescription)"
            }
            errorBanner = msg
            return .failed(reason: msg)
        }
    }

    func clearHistory() {
        entries = []
        statusBanner = nil
        errorBanner = nil
        try? FileManager.default.removeItem(at: storageURL)
    }

    func clearBanners() {
        statusBanner = nil
        errorBanner = nil
    }

    func reload() {
        load()
    }

    // MARK: - Pruning & Persistence

    nonisolated static func prune(
        _ rawEntries: [CleanupHistoryEntry],
        now: Date = Date(),
        maxAgeDays: Int = CleanupHistoryService.maxAgeDays,
        maxEntries: Int = CleanupHistoryService.maxEntries
    ) -> [CleanupHistoryEntry] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -maxAgeDays, to: now)
            ?? now.addingTimeInterval(-Double(maxAgeDays) * 86_400)

        let recent = rawEntries
            .filter { $0.timestamp >= cutoff }
            .sorted { $0.timestamp > $1.timestamp }

        if recent.count > maxEntries {
            return Array(recent.prefix(maxEntries))
        }
        return recent
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL) else {
            entries = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([CleanupHistoryEntry].self, from: data) else {
            entries = []
            return
        }
        let pruned = Self.prune(decoded, now: nowProvider())
        entries = pruned
        if pruned.count != decoded.count {
            persist()
        }
    }

    private func persist() {
        let fm = FileManager.default
        let dir = storageURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }

        do {
            try data.write(to: storageURL, options: .atomic)
            // Keep file path log owner-readable/writable only
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storageURL.path)
        } catch {
            // Non-fatal: history stays in memory for this session
        }
    }
}
