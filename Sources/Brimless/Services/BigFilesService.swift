import Foundation
import Observation

/// Folders that Big Files can scan.
/// Library roots are scanned by default with zero macOS permission prompts.
/// Personal roots (`Downloads`, `Documents`, `Desktop`) are strictly opt-in behind the
/// "Scan More Folders" bar so macOS only prompts when the user explicitly requests them.
enum BigFilesScanRoot: String, CaseIterable, Identifiable, Sendable, Hashable {
    case libraryCaches = "App Caches"
    case libraryLogs = "App Logs"
    case xcodeDerivedData = "Xcode DerivedData"
    case downloads = "Downloads"
    case documents = "Documents"
    case desktop = "Desktop"

    var id: String { rawValue }

    var isPersonal: Bool {
        switch self {
        case .libraryCaches, .libraryLogs, .xcodeDerivedData:
            return false
        case .downloads, .documents, .desktop:
            return true
        }
    }

    var relativePath: String {
        switch self {
        case .libraryCaches: return "Library/Caches"
        case .libraryLogs: return "Library/Logs"
        case .xcodeDerivedData: return "Library/Developer/Xcode/DerivedData"
        case .downloads: return "Downloads"
        case .documents: return "Documents"
        case .desktop: return "Desktop"
        }
    }

    var systemImage: String {
        switch self {
        case .libraryCaches: return "internaldrive"
        case .libraryLogs: return "doc.text"
        case .xcodeDerivedData: return "hammer"
        case .downloads: return "arrow.down.circle"
        case .documents: return "folder"
        case .desktop: return "menubar.dock.rectangle"
        }
    }

    func url(homePath: String = SystemSafetyGuard.defaultHomePath) -> URL {
        URL(fileURLWithPath: homePath, isDirectory: true)
            .appendingPathComponent(relativePath, isDirectory: true)
    }

    static var defaultLibraryRoots: [BigFilesScanRoot] {
        [.libraryCaches, .libraryLogs, .xcodeDerivedData]
    }

    static var personalRoots: [BigFilesScanRoot] {
        [.downloads, .documents, .desktop]
    }
}

enum BigFilesThreshold: UInt64, CaseIterable, Identifiable, Sendable {
    case mb50 = 52_428_800       // 50 MiB
    case mb100 = 104_857_600     // 100 MiB (default)
    case mb250 = 262_144_000     // 250 MiB
    case mb500 = 524_288_000     // 500 MiB
    case gb1 = 1_073_741_824     // 1 GiB

    var id: UInt64 { rawValue }

    var label: String {
        switch self {
        case .mb50: return "50 MB+"
        case .mb100: return "100 MB+"
        case .mb250: return "250 MB+"
        case .mb500: return "500 MB+"
        case .gb1: return "1 GB+"
        }
    }
}

enum BigFilesSortOrder: String, CaseIterable, Identifiable, Sendable {
    case largest = "Largest"
    case newest = "Newest"
    case oldest = "Oldest"
    case name = "Name"

    var id: String { rawValue }
}

struct BigFileItem: Identifiable, Sendable, Equatable {
    let id: String
    let url: URL
    let name: String
    let root: BigFilesScanRoot
    /// Allocated disk space in bytes (APFS blocks), matching real disk footprint.
    let allocatedBytes: UInt64
    /// Logical file size in bytes (what Finder may report for sparse/compressed files).
    let logicalBytes: UInt64
    let modifiedDate: Date?
    /// Personal and big files are NEVER auto-selected.
    var isSelected: Bool = false

    func displayPath(homePath: String = SystemSafetyGuard.defaultHomePath) -> String {
        if url.path.hasPrefix(homePath) {
            return "~" + url.path.dropFirst(homePath.count)
        }
        return url.path
    }
}

struct BigFilesScanResult: Sendable, Equatable {
    let items: [BigFileItem]
    let deniedRoots: Set<BigFilesScanRoot>
    let scannedFileCount: Int
    let wasCancelled: Bool
}

struct BigFilesTrashResult: Sendable, Equatable {
    let trashedCount: Int
    let reclaimedBytes: UInt64
    let failedPaths: [String]
}

@MainActor
@Observable
final class BigFilesService {
    /// Opaque macOS package/bundle extensions that Big Files never descends into.
    private nonisolated static let opaqueBundleExtensions: Set<String> = [
        "app", "framework", "bundle", "xcframework", "kext", "plugin",
        "xpc", "appex", "photoslibrary", "photolibrary", "musiclibrary",
        "tvlibrary", "xcodeproj", "xcworkspace", "playground",
        "rtfd", "pages", "numbers", "keynote"
    ]

    private(set) var items: [BigFileItem] = []
    private(set) var isScanning: Bool = false
    private(set) var isTrashing: Bool = false
    private(set) var hasScanned: Bool = false
    private(set) var scannedFileCount: Int = 0
    private(set) var currentScanningRoot: BigFilesScanRoot?

    /// Personal roots the user has explicitly opted into for the current session.
    /// Empty by default so opening Big Files triggers zero TCC permission prompts.
    private(set) var enabledPersonalRoots: Set<BigFilesScanRoot> = []
    /// Personal roots where macOS reported permission denied (TCC "Don't Allow").
    private(set) var deniedRoots: Set<BigFilesScanRoot> = []

    private(set) var lastTrashResult: BigFilesTrashResult?
    weak var historyService: CleanupHistoryService?
    var threshold: BigFilesThreshold = .mb100
    var sortOrder: BigFilesSortOrder = .largest
    var filterRoot: BigFilesScanRoot? = nil

    private var scanTask: Task<Void, Never>?
    private let homePath: String

    init(homePath: String = SystemSafetyGuard.defaultHomePath) {
        self.homePath = homePath
    }

    var activeRoots: [BigFilesScanRoot] {
        BigFilesScanRoot.defaultLibraryRoots + BigFilesScanRoot.personalRoots.filter { enabledPersonalRoots.contains($0) }
    }

    var displayedItems: [BigFileItem] {
        let filtered: [BigFileItem]
        if let filterRoot {
            filtered = items.filter { $0.root == filterRoot }
        } else {
            filtered = items
        }

        switch sortOrder {
        case .largest:
            return filtered.sorted {
                if $0.allocatedBytes != $1.allocatedBytes { return $0.allocatedBytes > $1.allocatedBytes }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .newest:
            return filtered.sorted {
                let d0 = $0.modifiedDate ?? .distantPast
                let d1 = $1.modifiedDate ?? .distantPast
                if d0 != d1 { return d0 > d1 }
                return $0.allocatedBytes > $1.allocatedBytes
            }
        case .oldest:
            return filtered.sorted {
                let d0 = $0.modifiedDate ?? .distantFuture
                let d1 = $1.modifiedDate ?? .distantFuture
                if d0 != d1 { return d0 < d1 }
                return $0.allocatedBytes > $1.allocatedBytes
            }
        case .name:
            return filtered.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
    }

    var totalFoundBytes: UInt64 {
        items.reduce(0) { $0 + $1.allocatedBytes }
    }

    var selectedItems: [BigFileItem] {
        items.filter(\.isSelected)
    }

    var selectedCount: Int {
        selectedItems.count
    }

    var selectedBytes: UInt64 {
        selectedItems.reduce(0) { $0 + $1.allocatedBytes }
    }

    func scan() {
        scanTask?.cancel()
        scanTask = Task {
            await scanAndWait()
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        currentScanningRoot = nil
    }

    func setThreshold(_ newThreshold: BigFilesThreshold) {
        guard threshold != newThreshold else { return }
        threshold = newThreshold
        scan()
    }

    /// Explicitly adds or removes a personal folder (`Downloads`, `Documents`, or `Desktop`).
    /// Only calling this with a personal root triggers macOS's per-folder permission prompt.
    func togglePersonalRoot(_ root: BigFilesScanRoot) {
        guard root.isPersonal else { return }
        lastTrashResult = nil
        if enabledPersonalRoots.contains(root) {
            enabledPersonalRoots.remove(root)
            deniedRoots.remove(root)
            if filterRoot == root { filterRoot = nil }
            items.removeAll { $0.root == root }
        } else {
            enabledPersonalRoots.insert(root)
            deniedRoots.remove(root)
            scan()
        }
    }

    func toggleSelection(id: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isSelected.toggle()
    }

    func clearSelection() {
        for idx in items.indices {
            items[idx].isSelected = false
        }
    }

    func scanAndWait() async {
        isScanning = true
        lastTrashResult = nil
        scannedFileCount = 0

        let rootsToScan = activeRoots
        let minBytes = threshold.rawValue
        let targetHome = homePath

        let onProgress: @Sendable (Int, BigFilesScanRoot) -> Void = { [weak self] count, root in
            Task { @MainActor in
                guard let self, self.isScanning else { return }
                self.scannedFileCount = count
                self.currentScanningRoot = root
            }
        }

        let result = await Task.detached(priority: .userInitiated) {
            Self.scanRoots(
                rootsToScan,
                thresholdBytes: minBytes,
                homePath: targetHome,
                onProgress: onProgress
            )
        }.value

        guard !Task.isCancelled && !result.wasCancelled else {
            isScanning = false
            currentScanningRoot = nil
            return
        }

        // Preserve any existing explicit selections for items still present; new items are always unchecked.
        let previouslySelected = Set(items.filter(\.isSelected).map(\.id))
        var nextItems = result.items
        for idx in nextItems.indices {
            if previouslySelected.contains(nextItems[idx].id) {
                nextItems[idx].isSelected = true
            }
        }

        items = nextItems
        deniedRoots = result.deniedRoots
        for denied in result.deniedRoots {
            enabledPersonalRoots.remove(denied)
            if filterRoot == denied { filterRoot = nil }
        }
        scannedFileCount = result.scannedFileCount
        hasScanned = true
        isScanning = false
        currentScanningRoot = nil
    }

    /// Moves explicitly selected Big Files to Trash via `FileManager.trashItem`.
    /// Never performs permanent deletion; every item is re-validated by `SystemSafetyGuard`.
    @discardableResult
    func trashSelectedItems() async -> BigFilesTrashResult? {
        guard !isTrashing else { return nil }
        let targets = selectedItems
        guard !targets.isEmpty else { return nil }

        isTrashing = true
        lastTrashResult = nil
        let targetHome = homePath

        let outcome = await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var trashedIDs = Set<String>()
            var reclaimedBytes: UInt64 = 0
            var failedPaths: [String] = []
            var recordedMoves: [RecordedTrashMove] = []

            for item in targets {
                let isSafe: Bool
                if item.root.isPersonal {
                    isSafe = SystemSafetyGuard.isSafeUserSelectedPersonalFile(item.url, homePath: targetHome)
                } else {
                    isSafe = SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(item.url, homePath: targetHome)
                }

                guard isSafe else {
                    failedPaths.append(item.displayPath(homePath: targetHome))
                    continue
                }

                guard fm.fileExists(atPath: item.url.path) else {
                    trashedIDs.insert(item.id)
                    continue
                }

                do {
                    var resultingURL: NSURL?
                    try fm.trashItem(at: item.url, resultingItemURL: &resultingURL)
                    trashedIDs.insert(item.id)
                    reclaimedBytes += item.allocatedBytes
                    recordedMoves.append(
                        RecordedTrashMove(
                            source: .bigFiles,
                            itemName: item.name,
                            originalPath: item.url.path,
                            trashedPath: resultingURL?.path,
                            sizeBytes: item.allocatedBytes > 0 ? item.allocatedBytes : item.logicalBytes
                        )
                    )
                } catch {
                    failedPaths.append(item.displayPath(homePath: targetHome))
                }
            }

            return (
                trashedIDs: trashedIDs,
                moves: recordedMoves,
                result: BigFilesTrashResult(
                    trashedCount: trashedIDs.count,
                    reclaimedBytes: reclaimedBytes,
                    failedPaths: failedPaths
                )
            )
        }.value

        historyService?.recordBatch(outcome.moves)
        items.removeAll { outcome.trashedIDs.contains($0.id) }
        lastTrashResult = outcome.result
        isTrashing = false
        return outcome.result
    }

    // MARK: - Pure, Testable File Scanner

    /// Scans the requested roots for files whose allocated disk size meets `thresholdBytes`.
    /// Deduplicates hardlinks/APFS file identifiers, skips opaque bundles and protected Apple
    /// top-level Library directories, and checks `Task.isCancelled` continuously so cancelling
    /// the enclosing task stops filesystem traversal immediately.
    nonisolated static func scanRoots(
        _ roots: [BigFilesScanRoot],
        thresholdBytes: UInt64,
        homePath: String = SystemSafetyGuard.defaultHomePath,
        onProgress: (@Sendable (Int, BigFilesScanRoot) -> Void)? = nil,
        onFileVisited: (@Sendable (Int) -> Void)? = nil
    ) -> BigFilesScanResult {
        let fm = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .isHiddenKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .fileResourceIdentifierKey
        ]

        var found: [BigFileItem] = []
        var denied = Set<BigFilesScanRoot>()
        var seenFileIDs = Set<AnyHashable>()
        var scannedCount = 0
        var lastReportedCount = 0

        for root in roots {
            if Task.isCancelled {
                return BigFilesScanResult(
                    items: found,
                    deniedRoots: denied,
                    scannedFileCount: scannedCount,
                    wasCancelled: true
                )
            }

            let rootURL = root.url(homePath: homePath)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }

            onProgress?(scannedCount, root)

            // Probe readability first so TCC denial ("Don't Allow") is surfaced cleanly
            // instead of silently producing an empty folder.
            do {
                _ = try fm.contentsOfDirectory(atPath: rootURL.path)
            } catch let error as NSError {
                if isPermissionDeniedError(error) {
                    denied.insert(root)
                }
                continue
            }

            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else {
                continue
            }

            let rootStdPath = rootURL.standardizedFileURL.path

            while let entry = enumerator.nextObject() as? URL {
                if Task.isCancelled {
                    return BigFilesScanResult(
                        items: found,
                        deniedRoots: denied,
                        scannedFileCount: scannedCount,
                        wasCancelled: true
                    )
                }

                guard let values = try? entry.resourceValues(forKeys: resourceKeys) else {
                    continue
                }

                // Never follow or report symlinks
                if values.isSymbolicLink == true {
                    if values.isDirectory == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                // Skip hidden items defensively
                if values.isHidden == true || entry.lastPathComponent.hasPrefix(".") {
                    if values.isDirectory == true {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if values.isDirectory == true {
                    let ext = entry.pathExtension.lowercased()
                    if values.isPackage == true || opaqueBundleExtensions.contains(ext) {
                        enumerator.skipDescendants()
                        continue
                    }

                    // For Library roots, skip protected Apple/Brimless top-level directories
                    // immediately without descending into their subtrees.
                    if !root.isPersonal {
                        let parentStdPath = entry.deletingLastPathComponent().standardizedFileURL.path
                        if parentStdPath == rootStdPath,
                           SystemSafetyGuard.isProtectedItemName(entry.lastPathComponent.lowercased()) {
                            enumerator.skipDescendants()
                            continue
                        }
                    }
                    continue
                }

                guard values.isRegularFile == true else { continue }

                scannedCount += 1
                onFileVisited?(scannedCount)
                if scannedCount - lastReportedCount >= 200 {
                    lastReportedCount = scannedCount
                    onProgress?(scannedCount, root)
                }

                // Re-check cancellation right after visitor hook so mid-scan cancellations
                // stop immediately without reading another entry.
                if Task.isCancelled {
                    return BigFilesScanResult(
                        items: found,
                        deniedRoots: denied,
                        scannedFileCount: scannedCount,
                        wasCancelled: true
                    )
                }

                let allocated = UInt64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
                let logical = UInt64(values.fileSize ?? 0)
                // Use allocated disk size (or logical fallback when filesystem reports 0 allocated on sparse test files)
                let effectiveSize = allocated > 0 ? allocated : logical
                guard effectiveSize >= thresholdBytes else { continue }

                // Deduplicate hardlinks / identical file identifiers
                if let fileID = values.fileResourceIdentifier as? AnyHashable {
                    if !seenFileIDs.insert(fileID).inserted {
                        continue
                    }
                }

                // Final guard check before surfacing any item in the UI
                let passesGuard: Bool
                if root.isPersonal {
                    passesGuard = SystemSafetyGuard.isSafeUserSelectedPersonalFile(entry, homePath: homePath)
                } else {
                    passesGuard = SystemSafetyGuard.isSafeUserSelectedBigLibraryFile(entry, homePath: homePath)
                }
                guard passesGuard else { continue }

                let stdURL = entry.standardizedFileURL
                found.append(
                    BigFileItem(
                        id: stdURL.path,
                        url: stdURL,
                        name: stdURL.lastPathComponent,
                        root: root,
                        allocatedBytes: allocated,
                        logicalBytes: logical,
                        modifiedDate: values.contentModificationDate,
                        isSelected: false
                    )
                )
            }
        }

        found.sort {
            if $0.allocatedBytes != $1.allocatedBytes { return $0.allocatedBytes > $1.allocatedBytes }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        return BigFilesScanResult(
            items: found,
            deniedRoots: denied,
            scannedFileCount: scannedCount,
            wasCancelled: false
        )
    }

    private nonisolated static func isPermissionDeniedError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
            return true
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) {
            return true
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isPermissionDeniedError(underlying)
        }
        return false
    }
}
