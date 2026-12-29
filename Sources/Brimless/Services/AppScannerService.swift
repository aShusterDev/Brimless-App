import AppKit
import CoreServices
import Foundation
import Observation

enum AssociatedFileCategory: String, Sendable, CaseIterable {
    case application = "Application"
    case appSupport = "Application Support"
    case caches = "Caches"
    case preferences = "Preferences"
    case containers = "Containers"
    case savedState = "Saved State"
    case logs = "Logs"
    case webData = "Web & Storage"
    case launchItems = "Launch Agents"
    case other = "Related Data"
}

struct AssociatedFileItem: Identifiable, Sendable, Equatable {
    let id: String
    let url: URL
    let name: String
    let category: AssociatedFileCategory
    let sizeBytes: UInt64
    let isMainBundle: Bool
    let requiresAdmin: Bool
    var isSelected: Bool

    var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if url.path.hasPrefix(home) {
            return "~" + url.path.dropFirst(home.count)
        }
        return url.path
    }
}

struct InstalledApp: Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let bundleIdentifier: String?
    let version: String?
    let url: URL
    var sizeBytes: UInt64
    var isSizeLoaded: Bool
    var lastUsedDate: Date?
}

enum AppSortOrder: String, CaseIterable, Identifiable {
    case size = "Largest"
    case name = "Name"
    case recent = "Last Used"

    var id: String { rawValue }
}

struct UninstallSummary: Equatable, Sendable {
    let appName: String
    let itemsTrashed: Int
    let reclaimedBytes: UInt64
    let failedPaths: [String]
}

enum DroppedAppValidationResult: Equatable, Sendable {
    case accepted(InstalledApp)
    case rejected(reason: String)
}

@MainActor
@Observable
final class AppScannerService {
    private(set) var apps: [InstalledApp] = []
    private(set) var runningBundleIDs: Set<String> = []
    private(set) var runningBundlePaths: Set<String> = []
    private(set) var isScanning: Bool = false
    private(set) var isComputingSizes: Bool = false

    private(set) var selectedAppID: String?
    private(set) var associatedFiles: [AssociatedFileItem] = []
    private(set) var isScanningAssociated: Bool = false

    private(set) var isUninstalling: Bool = false
    private(set) var lastSummary: UninstallSummary?
    private(set) var errorMessage: String?
    private(set) var dropFeedbackMessage: String?
    weak var historyService: CleanupHistoryService?

    var searchQuery: String = ""
    var sortOrder: AppSortOrder = .size

    private var sizeTask: Task<Void, Never>?
    private var associatedTask: Task<Void, Never>?
    private var associatedFilesCache: [String: [AssociatedFileItem]] = [:]

    init() {
        refreshRunningApps()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshRunningApps() }
        }
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshRunningApps() }
        }
    }

    func refreshRunningApps() {
        var ids = Set<String>()
        var paths = Set<String>()
        for proc in NSWorkspace.shared.runningApplications {
            if let bid = proc.bundleIdentifier { ids.insert(bid) }
            if let path = proc.bundleURL?.standardizedFileURL.path { paths.insert(path) }
        }
        runningBundleIDs = ids
        runningBundlePaths = paths
    }

    func isAppRunning(_ app: InstalledApp) -> Bool {
        if let bid = app.bundleIdentifier, runningBundleIDs.contains(bid) {
            return true
        }
        return runningBundlePaths.contains(app.id)
    }

    var selectedApp: InstalledApp? {
        guard let selectedAppID else { return nil }
        return apps.first { $0.id == selectedAppID }
    }

    var filteredApps: [InstalledApp] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let base: [InstalledApp]
        if query.isEmpty {
            base = apps
        } else {
            base = apps.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }

        switch sortOrder {
        case .size:
            return base.sorted {
                if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes > $1.sizeBytes }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .name:
            return base.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        case .recent:
            return base.sorted {
                let d0 = $0.lastUsedDate ?? .distantPast
                let d1 = $1.lastUsedDate ?? .distantPast
                if d0 != d1 { return d0 > d1 }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
    }

    var selectedAssociatedSize: UInt64 {
        associatedFiles.filter(\.isSelected).reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedAssociatedCount: Int {
        associatedFiles.filter(\.isSelected).count
    }

    /// Third-party apps that are not currently running and have not been opened in at least `days` days.
    func unusedApps(olderThanDays days: Int = 30) -> [InstalledApp] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date().addingTimeInterval(-Double(days) * 86_400)
        return apps
            .filter { app in
                guard !isAppRunning(app) else { return false }
                guard let lastUsed = app.lastUsedDate else { return false }
                return lastUsed < cutoff
            }
            .sorted { lhs, rhs in
                let d0 = lhs.lastUsedDate ?? .distantPast
                let d1 = rhs.lastUsedDate ?? .distantPast
                if d0 != d1 { return d0 < d1 }
                return lhs.sizeBytes > rhs.sizeBytes
            }
    }

    func scanInstalledApps() {
        Task {
            await scanInstalledAppsAndWait()
        }
    }

    func scanInstalledAppsAndWait() async {
        sizeTask?.cancel()
        associatedTask?.cancel()
        associatedFilesCache.removeAll()
        isScanning = true
        errorMessage = nil

        let currentBundlePath = Bundle.main.bundleURL.standardizedFileURL.path

        let discovered = await Task.detached(priority: .userInitiated) {
            Self.discoverApps(excludingPath: currentBundlePath)
        }.value

        self.apps = discovered
        self.isScanning = false

        if let currentID = self.selectedAppID, !discovered.contains(where: { $0.id == currentID }) {
            self.selectedAppID = nil
            self.associatedFiles = []
        }

        self.computeSizesInBackground(for: discovered)
    }

    func selectApp(_ app: InstalledApp?, forceRescan: Bool = false) {
        if let previousID = selectedAppID, !isScanningAssociated, !associatedFiles.isEmpty {
            associatedFilesCache[previousID] = associatedFiles
        }

        selectedAppID = app?.id
        associatedTask?.cancel()
        lastSummary = nil
        errorMessage = nil
        dropFeedbackMessage = nil

        guard let app else {
            associatedFiles = []
            isScanningAssociated = false
            return
        }

        if !forceRescan, let cached = associatedFilesCache[app.id] {
            associatedFiles = cached
            isScanningAssociated = false
            return
        }

        isScanningAssociated = true
        associatedFiles = []

        associatedTask = Task {
            let items = await Task.detached(priority: .userInitiated) {
                Self.findAssociatedFiles(for: app)
            }.value

            guard !Task.isCancelled, self.selectedAppID == app.id else { return }
            self.associatedFilesCache[app.id] = items
            self.associatedFiles = items
            self.isScanningAssociated = false
        }
    }

    func stepSelection(by delta: Int) {
        let list = filteredApps
        guard !list.isEmpty else { return }
        guard let currentID = selectedAppID,
              let idx = list.firstIndex(where: { $0.id == currentID }) else {
            selectApp(delta >= 0 ? list.first : list.last)
            return
        }
        let nextIndex = max(0, min(list.count - 1, idx + delta))
        if nextIndex != idx {
            selectApp(list[nextIndex])
        }
    }

    /// Testing helper to populate cached associated files without scanning the host's live `~/Library`.
    func seedAssociatedFilesCache(_ items: [AssociatedFileItem], for appID: String) {
        associatedFilesCache[appID] = items
    }

    /// Testing helper to inspect whether an app has cached leftover selections.
    func cachedAssociatedFiles(for appID: String) -> [AssociatedFileItem]? {
        associatedFilesCache[appID]
    }

    func clearDropFeedback() {
        dropFeedbackMessage = nil
    }

    /// Validates a user-dropped `.app` bundle (window drag-and-drop or Dock icon drop)
    /// against `SystemSafetyGuard`, pre-loading it into the Applications review screen when valid
    /// or surfacing a calm explanation when rejected.
    @discardableResult
    func inspectDroppedApp(
        at url: URL,
        homePath: String = SystemSafetyGuard.defaultHomePath
    ) -> DroppedAppValidationResult {
        let currentBundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        let result = Self.validateDroppedApp(
            at: url,
            homePath: homePath,
            excludingPath: currentBundlePath
        )

        switch result {
        case .accepted(let droppedApp):
            dropFeedbackMessage = nil
            errorMessage = nil
            searchQuery = ""
            if let existing = apps.first(where: { $0.id == droppedApp.id }) {
                selectApp(existing)
            } else {
                apps.append(droppedApp)
                selectApp(droppedApp)
            }
        case .rejected(let reason):
            dropFeedbackMessage = reason
        }

        return result
    }

    nonisolated static func validateDroppedApp(
        at url: URL,
        homePath: String = SystemSafetyGuard.defaultHomePath,
        excludingPath: String = ""
    ) -> DroppedAppValidationResult {
        let fm = FileManager.default
        let stdURL = url.standardizedFileURL
        let stdPath = stdURL.path

        guard stdURL.pathExtension.lowercased() == "app" else {
            return .rejected(reason: "Only macOS applications (.app) can be dropped here to inspect and uninstall.")
        }

        // Check symlink existence too so dangling symlinks don't bypass the safety message
        let isSymlink = (try? fm.destinationOfSymbolicLink(atPath: stdPath)) != nil
        guard fm.fileExists(atPath: stdPath) || isSymlink else {
            return .rejected(reason: "That application could not be found on disk.")
        }

        // Read Info.plist metadata if present
        let plistURL = stdURL.appendingPathComponent("Contents/Info.plist")
        var displayName = stdURL.deletingPathExtension().lastPathComponent
        var bundleID: String?
        var version: String?

        if let data = try? Data(contentsOf: plistURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            if let dn = dict["CFBundleDisplayName"] as? String, !dn.isEmpty {
                displayName = dn
            } else if let bn = dict["CFBundleName"] as? String, !bn.isEmpty {
                displayName = bn
            }
            bundleID = dict["CFBundleIdentifier"] as? String
            version = dict["CFBundleShortVersionString"] as? String ?? dict["CFBundleVersion"] as? String
        }

        if (!excludingPath.isEmpty && stdPath == excludingPath)
            || bundleID?.lowercased() == "com.brimless.mac" {
            return .rejected(reason: "Brimless cannot uninstall itself while running.")
        }

        let resolvedPath = stdURL.resolvingSymlinksInPath().path
        let rawSymlinkDest = try? fm.destinationOfSymbolicLink(atPath: stdPath)
        if bundleID?.lowercased().hasPrefix("com.apple.") == true
            || stdPath.hasPrefix("/System/")
            || resolvedPath.hasPrefix("/System/")
            || (rawSymlinkDest?.hasPrefix("/System/") == true)
            || stdPath.hasPrefix("/Applications/Utilities/")
            || resolvedPath.hasPrefix("/Applications/Utilities/") {
            return .rejected(reason: "Built-in Apple and macOS system apps are protected and cannot be uninstalled.")
        }

        guard SystemSafetyGuard.isSafeThirdPartyAppBundle(
            stdURL,
            bundleIdentifier: bundleID,
            homePath: homePath
        ) else {
            return .rejected(reason: "Only third-party apps installed in /Applications or ~/Applications can be uninstalled here.")
        }

        let sizeBytes = FileSizing.sizeOfItem(at: stdURL)
        let lastUsed = Self.spotlightLastUsedDate(for: stdURL)
            ?? (try? stdURL.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate)

        let app = InstalledApp(
            id: stdPath,
            name: displayName,
            bundleIdentifier: bundleID,
            version: version,
            url: stdURL,
            sizeBytes: sizeBytes,
            isSizeLoaded: true,
            lastUsedDate: lastUsed
        )
        return .accepted(app)
    }

    func toggleAssociatedFile(id: String) {
        guard let index = associatedFiles.firstIndex(where: { $0.id == id }) else { return }
        associatedFiles[index].isSelected.toggle()
        if let selectedAppID {
            associatedFilesCache[selectedAppID] = associatedFiles
        }
    }

    func setAllAssociatedFilesSelected(_ selected: Bool) {
        for idx in associatedFiles.indices {
            associatedFiles[idx].isSelected = selected
        }
        if let selectedAppID {
            associatedFilesCache[selectedAppID] = associatedFiles
        }
    }

    @discardableResult
    func uninstallSelectedItems() async -> UninstallSummary? {
        guard let app = selectedApp, !isUninstalling else { return nil }
        let itemsToDelete = associatedFiles.filter(\.isSelected)
        guard !itemsToDelete.isEmpty else { return nil }

        isUninstalling = true
        errorMessage = nil
        lastSummary = nil

        // Quit the app gracefully first if it is currently running.
        if isAppRunning(app) {
            let running = NSWorkspace.shared.runningApplications.filter {
                if let bid = app.bundleIdentifier, let rbid = $0.bundleIdentifier {
                    return bid == rbid
                }
                return $0.bundleURL?.standardizedFileURL == app.url.standardizedFileURL
            }
            for proc in running {
                proc.terminate()
            }
            try? await Task.sleep(for: .milliseconds(900))
            for proc in running where !proc.isTerminated {
                proc.forceTerminate()
            }
            try? await Task.sleep(for: .milliseconds(300))
        }

        let trashResult = await trashItemsNatively(itemsToDelete, appName: app.name)
        if trashResult.cancelled {
            isUninstalling = false
            if trashResult.trashedCount > 0 {
                associatedFilesCache.removeValue(forKey: app.id)
                selectApp(apps.first { $0.id == app.id }, forceRescan: true)
            }
            return nil
        }

        associatedFilesCache.removeValue(forKey: app.id)
        let fm = FileManager.default
        let mainRemoved = !fm.fileExists(atPath: app.url.path)
        if mainRemoved {
            apps.removeAll { $0.id == app.id }
            selectedAppID = nil
            associatedFiles = []
        } else {
            // Re-scan remaining items if user unchecked the main .app bundle
            selectApp(app, forceRescan: true)
        }

        let summary = UninstallSummary(
            appName: app.name,
            itemsTrashed: trashResult.trashedCount,
            reclaimedBytes: trashResult.reclaimedBytes,
            failedPaths: trashResult.failedPaths
        )
        lastSummary = summary
        isUninstalling = false
        return summary
    }

    /// Safely uninstalls an app and all its associated ~/Library leftovers directly to Trash
    /// (used by the quick trash-bin buttons in Software Updater).
    func quickUninstall(appURL: URL, appName: String, bundleIdentifier: String?) async -> UninstallSummary? {
        guard !isUninstalling else { return nil }
        guard SystemSafetyGuard.isSafeThirdPartyAppBundle(appURL, bundleIdentifier: bundleIdentifier) else {
            return nil
        }

        let targetApp = apps.first { $0.url.standardizedFileURL == appURL.standardizedFileURL } ?? InstalledApp(
            id: appURL.standardizedFileURL.path,
            name: appName,
            bundleIdentifier: bundleIdentifier,
            version: nil,
            url: appURL,
            sizeBytes: 0,
            isSizeLoaded: false,
            lastUsedDate: nil
        )

        isUninstalling = true
        errorMessage = nil

        if isAppRunning(targetApp) {
            let running = NSWorkspace.shared.runningApplications.filter {
                if let bid = targetApp.bundleIdentifier, let rbid = $0.bundleIdentifier {
                    return bid == rbid
                }
                return $0.bundleURL?.standardizedFileURL == targetApp.url.standardizedFileURL
            }
            for proc in running { proc.terminate() }
            try? await Task.sleep(for: .milliseconds(900))
            for proc in running where !proc.isTerminated { proc.forceTerminate() }
            try? await Task.sleep(for: .milliseconds(300))
        }

        let itemsToDelete = await Task.detached(priority: .userInitiated) {
            Self.findAssociatedFiles(for: targetApp)
        }.value

        let trashResult = await trashItemsNatively(itemsToDelete, appName: targetApp.name)
        if trashResult.cancelled {
            isUninstalling = false
            return nil
        }

        associatedFilesCache.removeValue(forKey: targetApp.id)
        let fm = FileManager.default
        if !fm.fileExists(atPath: targetApp.url.path) {
            apps.removeAll { $0.id == targetApp.id }
            if selectedAppID == targetApp.id {
                selectedAppID = nil
                associatedFiles = []
            }
        }

        let summary = UninstallSummary(
            appName: targetApp.name,
            itemsTrashed: trashResult.trashedCount,
            reclaimedBytes: trashResult.reclaimedBytes,
            failedPaths: trashResult.failedPaths
        )
        lastSummary = summary
        isUninstalling = false
        return summary
    }

    // MARK: - Native Finder Trash (No Unnecessary Admin Script Prompts)

    private struct TrashOperationResult {
        let trashedCount: Int
        let reclaimedBytes: UInt64
        let failedPaths: [String]
        let cancelled: Bool
    }

    private func trashItemsNatively(
        _ items: [AssociatedFileItem],
        appName: String
    ) async -> TrashOperationResult {
        let fm = FileManager.default
        let safeExisting = items.filter {
            SystemSafetyGuard.isSafeToTrash($0.url) && fm.fileExists(atPath: $0.url.path)
        }
        guard !safeExisting.isEmpty else {
            return TrashOperationResult(trashedCount: 0, reclaimedBytes: 0, failedPaths: [], cancelled: false)
        }

        var trashedCount = 0
        var reclaimedBytes: UInt64 = 0
        var recordedMoves: [RecordedTrashMove] = []
        var mainBundleEntry: (item: AssociatedFileItem, bytes: UInt64)?
        var leftoverRecycleQueue: [(item: AssociatedFileItem, bytes: UInt64)] = []

        // Pre-measure any item whose size wasn't loaded yet so reclaimed size is always accurate (never "Zero bytes").
        let measuredItems: [(item: AssociatedFileItem, bytes: UInt64)] = await Task.detached(priority: .userInitiated) {
            safeExisting.map { item in
                let bytes = item.sizeBytes > 0 ? item.sizeBytes : FileSizing.sizeOfItem(at: item.url)
                return (item, bytes)
            }
        }.value

        // 1. Move user ~/Library leftovers silently via FileManager.trashItem first.
        //    Keep the main .app bundle STRICTLY separate from any TCC-protected ~/Library leftovers
        //    so Finder's recycle batch never fails with "you don't have permission to access some of the items".
        for entry in measuredItems {
            if entry.item.isMainBundle {
                mainBundleEntry = entry
                continue
            }
            do {
                var trashedURL: NSURL?
                try fm.trashItem(at: entry.item.url, resultingItemURL: &trashedURL)
                trashedCount += 1
                reclaimedBytes += entry.bytes
                recordedMoves.append(
                    RecordedTrashMove(
                        source: .applications,
                        itemName: entry.item.name,
                        originalPath: entry.item.url.path,
                        trashedPath: trashedURL?.path,
                        sizeBytes: entry.bytes
                    )
                )
            } catch {
                leftoverRecycleQueue.append(entry)
            }
        }

        // 2. Trash the main .app bundle cleanly on its own (direct FileManager first for user-writable apps,
        //    then native NSWorkspace.recycle with Touch ID if needed — never batched with locked leftovers).
        var failedPaths: [String] = []
        if let mainEntry = mainBundleEntry {
            var mainTrashed = false
            var mainTrashedPath: String?
            do {
                var outURL: NSURL?
                try fm.trashItem(at: mainEntry.item.url, resultingItemURL: &outURL)
                mainTrashed = true
                mainTrashedPath = outURL?.path
            } catch {
                // App requires Finder Touch ID authentication (e.g. App Store or admin-owned /Applications bundle)
            }

            if mainTrashed || !fm.fileExists(atPath: mainEntry.item.url.path) {
                trashedCount += 1
                reclaimedBytes += mainEntry.bytes
                recordedMoves.append(
                    RecordedTrashMove(
                        source: .applications,
                        itemName: mainEntry.item.name,
                        originalPath: mainEntry.item.url.path,
                        trashedPath: mainTrashedPath,
                        sizeBytes: mainEntry.bytes
                    )
                )
            } else {
                let (recycled, cancelled) = await recycleViaFinder([mainEntry.item.url])
                if cancelled {
                    historyService?.recordBatch(recordedMoves)
                    return TrashOperationResult(
                        trashedCount: trashedCount,
                        reclaimedBytes: reclaimedBytes,
                        failedPaths: [],
                        cancelled: true
                    )
                }
                if let destURL = Self.matchRecycledURL(for: mainEntry.item.url, in: recycled) {
                    trashedCount += 1
                    reclaimedBytes += mainEntry.bytes
                    recordedMoves.append(
                        RecordedTrashMove(
                            source: .applications,
                            itemName: mainEntry.item.name,
                            originalPath: mainEntry.item.url.path,
                            trashedPath: destURL.standardizedFileURL.path,
                            sizeBytes: mainEntry.bytes
                        )
                    )
                } else if !fm.fileExists(atPath: mainEntry.item.url.path) {
                    let fallbackTrashPath = Self.locateInUserTrash(named: mainEntry.item.url.lastPathComponent)
                    trashedCount += 1
                    reclaimedBytes += mainEntry.bytes
                    recordedMoves.append(
                        RecordedTrashMove(
                            source: .applications,
                            itemName: mainEntry.item.name,
                            originalPath: mainEntry.item.url.path,
                            trashedPath: fallbackTrashPath,
                            sizeBytes: mainEntry.bytes
                        )
                    )
                } else {
                    // Try Finder AppleEvent once for Touch ID prompt (never fall back to the scary osascript admin script!)
                    let finderRes = await deleteViaFinderApp([mainEntry.item.url])
                    if finderRes.cancelled {
                        historyService?.recordBatch(recordedMoves)
                        return TrashOperationResult(
                            trashedCount: trashedCount,
                            reclaimedBytes: reclaimedBytes,
                            failedPaths: [],
                            cancelled: true
                        )
                    }
                    if !fm.fileExists(atPath: mainEntry.item.url.path) {
                        let resolvedTrashPath = finderRes.trashedURL?.standardizedFileURL.path
                            ?? Self.locateInUserTrash(named: mainEntry.item.url.lastPathComponent)
                        trashedCount += 1
                        reclaimedBytes += mainEntry.bytes
                        recordedMoves.append(
                            RecordedTrashMove(
                                source: .applications,
                                itemName: mainEntry.item.name,
                                originalPath: mainEntry.item.url.path,
                                trashedPath: resolvedTrashPath,
                                sizeBytes: mainEntry.bytes
                            )
                        )
                    } else {
                        failedPaths.append(mainEntry.item.displayPath)
                        errorMessage = "macOS protected \(appName) from being moved automatically. Click the folder icon to drag it to Trash in Finder."
                    }
                }
            }
        }

        // 3. Best-effort individual cleanup for any remaining non-container ~/Library leftovers.
        //    Skip TCC-protected Containers/Group Containers silently instead of triggering Finder permission errors
        //    or scary administrator script dialogs.
        for entry in leftoverRecycleQueue {
            if entry.item.category == .containers {
                continue
            }
            let (recycled, cancelled) = await recycleViaFinder([entry.item.url])
            if cancelled { break }
            if let destURL = Self.matchRecycledURL(for: entry.item.url, in: recycled) {
                trashedCount += 1
                reclaimedBytes += entry.bytes
                recordedMoves.append(
                    RecordedTrashMove(
                        source: .applications,
                        itemName: entry.item.name,
                        originalPath: entry.item.url.path,
                        trashedPath: destURL.standardizedFileURL.path,
                        sizeBytes: entry.bytes
                    )
                )
            } else if !fm.fileExists(atPath: entry.item.url.path) {
                let fallbackTrashPath = Self.locateInUserTrash(named: entry.item.url.lastPathComponent)
                trashedCount += 1
                reclaimedBytes += entry.bytes
                recordedMoves.append(
                    RecordedTrashMove(
                        source: .applications,
                        itemName: entry.item.name,
                        originalPath: entry.item.url.path,
                        trashedPath: fallbackTrashPath,
                        sizeBytes: entry.bytes
                    )
                )
            }
        }

        historyService?.recordBatch(recordedMoves)
        return TrashOperationResult(
            trashedCount: trashedCount,
            reclaimedBytes: reclaimedBytes,
            failedPaths: failedPaths,
            cancelled: false
        )
    }

    /// Matches the destination URL returned by `NSWorkspace.shared.recycle` even when macOS
    /// normalizes `.app` bundle directory keys with a trailing slash or resolved symlink path.
    nonisolated static func matchRecycledURL(for originalURL: URL, in recycledMap: [URL: URL]) -> URL? {
        if let direct = recycledMap[originalURL] {
            return direct.standardizedFileURL
        }
        let targetStd = originalURL.standardizedFileURL.path
        let targetResolved = originalURL.standardizedFileURL.resolvingSymlinksInPath().path
        for (key, dest) in recycledMap {
            let keyStd = key.standardizedFileURL.path
            if keyStd == targetStd || key.standardizedFileURL.resolvingSymlinksInPath().path == targetResolved {
                return dest.standardizedFileURL
            }
        }
        if recycledMap.count == 1, let onlyDest = recycledMap.values.first {
            return onlyDest.standardizedFileURL
        }
        return nil
    }

    /// Best-effort lookup in `~/.Trash` when Finder moved a bundle without returning a map entry.
    /// Prefers an exact filename match and falls back to the newest matching-base item in `~/.Trash`.
    nonisolated static func locateInUserTrash(
        named fileName: String,
        trashDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
    ) -> String? {
        let fm = FileManager.default
        let exact = trashDirectory.appendingPathComponent(fileName)
        if fm.fileExists(atPath: exact.path) {
            return exact.standardizedFileURL.path
        }

        // Finder appends a timestamp before the extension on name collisions (e.g. "Paper 10.12.34 PM.app")
        guard let entries = try? fm.contentsOfDirectory(
            at: trashDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else { return nil }

        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        let candidates = entries.filter { url in
            let name = url.lastPathComponent
            if name == fileName { return true }
            guard !base.isEmpty else { return false }
            if ext.isEmpty {
                return name.hasPrefix(base + " ")
            }
            return name.hasPrefix(base + " ") && url.pathExtension.lowercased() == ext.lowercased()
        }

        let newest = candidates.max { lhs, rhs in
            let d0 = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let d1 = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return d0 < d1
        }
        return newest?.standardizedFileURL.path
    }

    private func deleteViaFinderApp(_ urls: [URL]) async -> (succeeded: Bool, cancelled: Bool, trashedURL: URL?) {
        let safe = urls.filter { SystemSafetyGuard.isSafeToTrash($0) }
        guard !safe.isEmpty else { return (true, false, nil) }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let fm = FileManager.default
                let trashDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
                let beforeNames = Set((try? fm.contentsOfDirectory(atPath: trashDir.path)) ?? [])

                let script: String
                if safe.count == 1, let single = safe.first {
                    script = """
                    tell application "Finder"
                        set movedItem to delete (POSIX file \(ShellEscape.appleScriptQuoted(single.path)) as alias)
                        try
                            return POSIX path of (movedItem as alias)
                        on error
                            return ""
                        end try
                    end tell
                    """
                } else {
                    let deleteLines = safe.map { url in
                        "delete (POSIX file \(ShellEscape.appleScriptQuoted(url.path)) as alias)"
                    }.joined(separator: "\n")
                    script = """
                    tell application "Finder"
                    \(deleteLines)
                    end tell
                    """
                }

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = ["-e", script]
                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                do {
                    try proc.run()
                    proc.waitUntilExit()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let outStr = (String(data: outData, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let errStr = String(data: errData, encoding: .utf8) ?? ""
                    if proc.terminationStatus == 0 {
                        var captured: URL?
                        if !outStr.isEmpty && fm.fileExists(atPath: outStr) {
                            captured = URL(fileURLWithPath: outStr).standardizedFileURL
                        } else if let single = safe.first {
                            let afterNames = Set((try? fm.contentsOfDirectory(atPath: trashDir.path)) ?? [])
                            let newlyAdded = afterNames.subtracting(beforeNames)
                            if newlyAdded.count == 1, let onlyName = newlyAdded.first {
                                captured = trashDir.appendingPathComponent(onlyName).standardizedFileURL
                            } else if let located = Self.locateInUserTrash(named: single.lastPathComponent, trashDirectory: trashDir) {
                                captured = URL(fileURLWithPath: located).standardizedFileURL
                            }
                        }
                        continuation.resume(returning: (true, false, captured))
                    } else if errStr.contains("-128") || errStr.localizedCaseInsensitiveContains("User canceled") {
                        continuation.resume(returning: (false, true, nil))
                    } else {
                        continuation.resume(returning: (false, false, nil))
                    }
                } catch {
                    continuation.resume(returning: (false, false, nil))
                }
            }
        }
    }

    private func recycleViaFinder(_ urls: [URL]) async -> (recycled: [URL: URL], cancelled: Bool) {
        let safe = urls.filter { SystemSafetyGuard.isSafeToTrash($0) }
        guard !safe.isEmpty else { return ([:], false) }

        return await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle(safe) { newURLs, error in
                if let nsErr = error as NSError?,
                   nsErr.code == NSUserCancelledError || nsErr.code == -128 {
                    continuation.resume(returning: (newURLs, true))
                } else {
                    continuation.resume(returning: (newURLs, false))
                }
            }
        }
    }

    // MARK: - Background Size Calculation

    private func computeSizesInBackground(for initialApps: [InstalledApp]) {
        sizeTask?.cancel()
        isComputingSizes = true

        sizeTask = Task {
            var pendingSizes: [String: UInt64] = [:]

            await withTaskGroup(of: (String, UInt64).self) { group in
                let maxConcurrent = 6
                var iterator = initialApps.makeIterator()

                for _ in 0..<maxConcurrent {
                    if let next = iterator.next() {
                        group.addTask(priority: .utility) {
                            (next.id, FileSizing.sizeOfItem(at: next.url))
                        }
                    }
                }

                while let (appID, bytes) = await group.next() {
                    if Task.isCancelled { break }
                    pendingSizes[appID] = bytes

                    // Flush updates in small batches so scrolling stays 120fps smooth
                    if pendingSizes.count >= 8 {
                        self.applySizeBatch(pendingSizes)
                        pendingSizes.removeAll(keepingCapacity: true)
                    }

                    if let next = iterator.next() {
                        group.addTask(priority: .utility) {
                            (next.id, FileSizing.sizeOfItem(at: next.url))
                        }
                    }
                }
            }

            if !pendingSizes.isEmpty && !Task.isCancelled {
                self.applySizeBatch(pendingSizes)
            }
            self.isComputingSizes = false
        }
    }

    private func applySizeBatch(_ batch: [String: UInt64]) {
        var updated = apps
        var changed = false
        for idx in updated.indices {
            if let bytes = batch[updated[idx].id] {
                updated[idx].sizeBytes = bytes
                updated[idx].isSizeLoaded = true
                changed = true
            }
        }
        if changed {
            apps = updated
        }
    }

    // MARK: - Discovery & Leftover Matching

    private nonisolated static func discoverApps(excludingPath: String) -> [InstalledApp] {
        let fm = FileManager.default
        let searchRoots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]

        var seenPaths = Set<String>()
        var found: [InstalledApp] = []

        for root in searchRoots {
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let contents = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .contentAccessDateKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for entry in contents {
                if entry.pathExtension.lowercased() == "app" {
                    if let app = makeInstalledApp(from: entry, excludingPath: excludingPath, seen: &seenPaths) {
                        found.append(app)
                    }
                } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                          entry.lastPathComponent != "Utilities" {
                    // Check one level deep (e.g. /Applications/Adobe .../)
                    if let subItems = try? fm.contentsOfDirectory(
                        at: entry,
                        includingPropertiesForKeys: [.isDirectoryKey, .contentAccessDateKey, .isSymbolicLinkKey],
                        options: [.skipsHiddenFiles]
                    ) {
                        for sub in subItems where sub.pathExtension.lowercased() == "app" {
                            if let app = makeInstalledApp(from: sub, excludingPath: excludingPath, seen: &seenPaths) {
                                found.append(app)
                            }
                        }
                    }
                }
            }
        }

        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private nonisolated static func makeInstalledApp(
        from url: URL,
        excludingPath: String,
        seen: inout Set<String>
    ) -> InstalledApp? {
        let standardized = url.standardizedFileURL.path
        if standardized == excludingPath || seen.contains(standardized) {
            return nil
        }

        // Skip symlinks pointing into /System
        let resolved = url.resolvingSymlinksInPath().path
        if resolved.hasPrefix("/System/") {
            return nil
        }

        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        var displayName = url.deletingPathExtension().lastPathComponent
        var bundleID: String?
        var version: String?

        if let data = try? Data(contentsOf: plistURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            if let dn = dict["CFBundleDisplayName"] as? String, !dn.isEmpty {
                displayName = dn
            } else if let bn = dict["CFBundleName"] as? String, !bn.isEmpty {
                displayName = bn
            }
            bundleID = dict["CFBundleIdentifier"] as? String
            version = dict["CFBundleShortVersionString"] as? String ?? dict["CFBundleVersion"] as? String
        }

        // Strict safety guard: never list Apple/macOS built-in apps or Brimless itself.
        guard SystemSafetyGuard.isSafeThirdPartyAppBundle(url, bundleIdentifier: bundleID) else {
            return nil
        }

        seen.insert(standardized)

        let lastUsed = Self.spotlightLastUsedDate(for: url)
            ?? (try? url.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate)

        return InstalledApp(
            id: standardized,
            name: displayName,
            bundleIdentifier: bundleID,
            version: version,
            url: url,
            sizeBytes: 0,
            isSizeLoaded: false,
            lastUsedDate: lastUsed
        )
    }

    private nonisolated static func spotlightLastUsedDate(for url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(nil, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    private nonisolated static func findAssociatedFiles(for app: InstalledApp) -> [AssociatedFileItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        var items: [AssociatedFileItem] = []
        var seen = Set<String>()

        let mainSize = app.isSizeLoaded ? app.sizeBytes : FileSizing.sizeOfItem(at: app.url)
        let mainPath = app.url.standardizedFileURL.path
        seen.insert(mainPath)

        items.append(
            AssociatedFileItem(
                id: mainPath,
                url: app.url,
                name: app.url.lastPathComponent,
                category: .application,
                sizeBytes: mainSize,
                isMainBundle: true,
                requiresAdmin: !fm.isWritableFile(atPath: app.url.deletingLastPathComponent().path),
                isSelected: true
            )
        )

        // Strictly scoped to standard user-level ~/Library locations that do NOT require Full Disk Access.
        // System-wide /Library, /System, and TCC-protected folders (like ~/Library/Cookies) are never touched.
        let searchTargets: [(URL, AssociatedFileCategory, Bool)] = [
            (home.appendingPathComponent("Library/Application Support"), .appSupport, true),
            (home.appendingPathComponent("Library/Caches"), .caches, true),
            (home.appendingPathComponent("Library/Preferences"), .preferences, false),
            (home.appendingPathComponent("Library/Preferences/ByHost"), .preferences, false),
            (home.appendingPathComponent("Library/Containers"), .containers, false),
            (home.appendingPathComponent("Library/Group Containers"), .containers, false),
            (home.appendingPathComponent("Library/Saved Application State"), .savedState, false),
            (home.appendingPathComponent("Library/Logs"), .logs, true),
            (home.appendingPathComponent("Library/HTTPStorages"), .webData, false),
            (home.appendingPathComponent("Library/WebKit"), .webData, false),
            (home.appendingPathComponent("Library/Application Scripts"), .other, false),
            (home.appendingPathComponent("Library/LaunchAgents"), .launchItems, false)
        ]

        let bundleID = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        let appNames = candidateNames(for: app)

        for (directory, category, allowNameMatch) in searchTargets {
            guard fm.fileExists(atPath: directory.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: directory,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: [.skipsHiddenFiles]
                  ) else { continue }

            let isGroupContainers = directory.lastPathComponent == "Group Containers"

            for entry in entries {
                let fileName = entry.lastPathComponent
                let stdPath = entry.standardizedFileURL.path
                guard !seen.contains(stdPath),
                      SystemSafetyGuard.isSafeToTrash(entry) else { continue }

                if matchesEntry(
                    fileName: fileName,
                    bundleID: bundleID,
                    appNames: appNames,
                    allowNameMatch: allowNameMatch,
                    isGroupContainers: isGroupContainers
                ) {
                    seen.insert(stdPath)
                    let size = FileSizing.sizeOfItem(at: entry)
                    let needsAdmin = stdPath.hasPrefix("/Library/")
                        || !fm.isWritableFile(atPath: entry.deletingLastPathComponent().path)

                    items.append(
                        AssociatedFileItem(
                            id: stdPath,
                            url: entry,
                            name: fileName,
                            category: category,
                            sizeBytes: size,
                            isMainBundle: false,
                            requiresAdmin: needsAdmin,
                            isSelected: true
                        )
                    )
                }
            }
        }

        return items.sorted { lhs, rhs in
            if lhs.isMainBundle != rhs.isMainBundle { return lhs.isMainBundle }
            if lhs.sizeBytes != rhs.sizeBytes { return lhs.sizeBytes > rhs.sizeBytes }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    nonisolated static func candidateNames(for app: InstalledApp) -> [String] {
        let genericBlocklist: Set<String> = [
            "app", "core", "data", "home", "mail", "maps", "music", "news",
            "notes", "books", "clock", "files", "media", "photo", "photos",
            "store", "system", "tools", "apple", "helper", "update", "agent"
        ]

        var names: [String] = []
        let rawCandidates = [
            app.name,
            app.url.deletingPathExtension().lastPathComponent
        ]

        for raw in rawCandidates {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            if trimmed.count >= 4, !genericBlocklist.contains(lower), !names.contains(lower) {
                names.append(lower)
            }
        }
        return names
    }

    nonisolated static func matchesEntry(
        fileName: String,
        bundleID: String?,
        appNames: [String],
        allowNameMatch: Bool,
        isGroupContainers: Bool
    ) -> Bool {
        let lowerFile = fileName.lowercased()
        let baseName = (fileName as NSString).deletingPathExtension.lowercased()

        // Never match Apple core system identifiers unless the app itself is an Apple bundle ID.
        if let bundleID, !bundleID.isEmpty {
            let lowerID = bundleID.lowercased()
            if isGroupContainers {
                // e.g. "UBF8T346G9.com.microsoft.teams" or "group.com.example.app"
                if lowerFile == lowerID
                    || lowerFile.hasSuffix(".\(lowerID)")
                    || lowerFile.contains(".\(lowerID).") {
                    return true
                }
            } else {
                if lowerFile == lowerID
                    || baseName == lowerID
                    || lowerFile.hasPrefix("\(lowerID).")
                    || lowerFile.hasPrefix("\(lowerID)-") {
                    return true
                }
            }
        }

        if allowNameMatch {
            for name in appNames {
                if lowerFile == name || baseName == name {
                    return true
                }
                let compactFile = lowerFile.replacingOccurrences(of: " ", with: "")
                let compactName = name.replacingOccurrences(of: " ", with: "")
                if compactName.count >= 6 && compactFile == compactName {
                    return true
                }
            }
        }

        return false
    }
}
