import Foundation
import Observation
import SwiftUI

enum QuickScanStep: String, CaseIterable, Identifiable, Sendable {
    case memory = "Memory"
    case junk = "System Junk"
    case updates = "Software Updates"
    case unusedApps = "Unused Applications"

    var id: String { rawValue }

    var scanningLabel: String {
        switch self {
        case .memory: return "Checking memory pressure & caches"
        case .junk: return "Scanning safe app caches & logs"
        case .updates: return "Checking installed apps for updates"
        case .unusedApps: return "Finding rarely used applications"
        }
    }

    var systemImage: String {
        switch self {
        case .memory: return "memorychip"
        case .junk: return "sparkles"
        case .updates: return "arrow.down.app"
        case .unusedApps: return "clock.arrow.circlepath"
        }
    }
}

@MainActor
@Observable
final class QuickScanService {
    /// Threshold above which cleanable cache is highlighted in warm orange (never red).
    static let elevatedCacheBytes: UInt64 = 2 * 1024 * 1024 * 1024 // 2 GB

    private(set) var hasScanned: Bool = false
    private(set) var isScanning: Bool = false
    private(set) var isCleaning: Bool = false
    private(set) var activeStep: QuickScanStep?
    private(set) var completedSteps: Set<QuickScanStep> = []
    private(set) var lastScanDate: Date?
    private(set) var lastCleanupBanner: String?

    var includeMemoryFlush: Bool = true
    var selectedUnusedAppIDs: Set<String> = []
    var expandedSections: Set<QuickScanStep> = []

    func toggleSection(_ step: QuickScanStep) {
        if expandedSections.contains(step) {
            expandedSections.remove(step)
        } else {
            expandedSections.insert(step)
        }
    }

    func toggleUnusedApp(id: String) {
        if selectedUnusedAppIDs.contains(id) {
            selectedUnusedAppIDs.remove(id)
        } else {
            selectedUnusedAppIDs.insert(id)
        }
    }

    func setAllUnusedApps(_ apps: [InstalledApp], selected: Bool) {
        if selected {
            selectedUnusedAppIDs = Set(apps.map(\.id))
        } else {
            selectedUnusedAppIDs.removeAll()
        }
    }

    func runScan(
        memoryService: MemoryService,
        appScanner: AppScannerService,
        softwareUpdater: SoftwareUpdaterService,
        junkCleaner: JunkCleanerService
    ) async {
        guard !isScanning else { return }
        isScanning = true
        lastCleanupBanner = nil
        completedSteps = []
        activeStep = .memory

        // Kick off heavy I/O work concurrently for speed, while advancing visible progress
        // strictly top-to-bottom (Memory -> System Junk -> Software Updates -> Unused Apps).
        let junkTask = Task { @MainActor in
            await junkCleaner.scanAndWait()
        }
        let updatesTask = Task { @MainActor in
            await softwareUpdater.checkForAppUpdatesAndWait()
        }
        let appsTask = Task { @MainActor in
            await appScanner.scanInstalledAppsAndWait()
        }

        // Step 1: Memory
        activeStep = .memory
        memoryService.refresh()
        try? await Task.sleep(for: .milliseconds(260))
        completedSteps.insert(.memory)

        // Step 2: System Junk
        activeStep = .junk
        await junkTask.value
        try? await Task.sleep(for: .milliseconds(200))
        completedSteps.insert(.junk)

        // Step 3: Software Updates
        activeStep = .updates
        await updatesTask.value
        try? await Task.sleep(for: .milliseconds(200))
        completedSteps.insert(.updates)

        // Step 4: Unused Applications
        activeStep = .unusedApps
        await appsTask.value
        try? await Task.sleep(for: .milliseconds(180))
        completedSteps.insert(.unusedApps)
        activeStep = nil

        // Pre-configure safe defaults:
        // - Include Memory Flush if pressure is elevated/high or purgeable cache >= 500 MB
        // - Keep Unused Apps UNCHECKED by default so nothing is uninstalled without explicit opt-in
        includeMemoryFlush = memoryService.snapshot.pressure != .normal
            || memoryService.snapshot.cachedFilesBytes >= 500 * 1024 * 1024
        selectedUnusedAppIDs = []

        // Open cards that have notable findings so results are immediately scannable
        var defaultOpen: Set<QuickScanStep> = []
        if memoryService.snapshot.pressure != .normal {
            defaultOpen.insert(.memory)
        }
        if junkCleaner.quickScanSelectedBytes >= Self.elevatedCacheBytes {
            defaultOpen.insert(.junk)
        }
        if !softwareUpdater.updates.isEmpty {
            defaultOpen.insert(.updates)
        }
        expandedSections = defaultOpen

        lastScanDate = Date()
        hasScanned = true
        isScanning = false
    }

    func runCleanup(
        memoryService: MemoryService,
        appScanner: AppScannerService,
        junkCleaner: JunkCleanerService,
        actionHUD: ActionHUDService,
        unusedAppDays: Int = 30
    ) async {
        guard !isCleaning else { return }
        let appsToRemove = appScanner.unusedApps(olderThanDays: unusedAppDays).filter { selectedUnusedAppIDs.contains($0.id) }
        let hasJunk = junkCleaner.quickScanSelectedCount > 0
        guard includeMemoryFlush || hasJunk || !appsToRemove.isEmpty else { return }

        isCleaning = true
        lastCleanupBanner = nil

        var parts: [String] = []
        var totalDiskBytes: UInt64 = 0

        if includeMemoryFlush {
            actionHUD.begin(
                title: "Running Quick Cleanup…",
                subtitle: "Flushing inactive & purgeable memory caches",
                icon: "arrow.up.to.line.compact",
                task: .flush
            )
            if let flushRes = await memoryService.flushMemory() {
                if flushRes.bestReclaimedBytes >= 5_242_880 {
                    parts.append("flushed \(ByteFormat.memoryString(flushRes.bestReclaimedBytes)) RAM")
                } else {
                    parts.append("refreshed memory caches")
                }
            }
        }

        if hasJunk {
            actionHUD.begin(
                title: "Running Quick Cleanup…",
                subtitle: "Moving safe caches & logs to Trash",
                icon: "sparkles",
                task: .clean
            )
            if let junkRes = await junkCleaner.cleanSelected(excludingCategories: [.developerCaches]), junkRes.removedCount > 0 {
                totalDiskBytes += junkRes.reclaimedBytes
                parts.append("moved \(ByteFormat.string(junkRes.reclaimedBytes)) junk to Trash")
            }
        }

        if !appsToRemove.isEmpty {
            var removedAppsCount = 0
            for app in appsToRemove {
                actionHUD.begin(
                    title: "Removing \(app.name)…",
                    subtitle: "Moving unused app and leftovers safely to Trash",
                    icon: "trash",
                    task: .uninstall
                )
                if let summary = await appScanner.quickUninstall(
                    appURL: app.url,
                    appName: app.name,
                    bundleIdentifier: app.bundleIdentifier
                ) {
                    removedAppsCount += 1
                    totalDiskBytes += summary.reclaimedBytes
                    selectedUnusedAppIDs.remove(app.id)
                }
            }
            if removedAppsCount > 0 {
                parts.append("uninstalled \(removedAppsCount) unused app\(removedAppsCount == 1 ? "" : "s")")
            }
        }

        isCleaning = false
        includeMemoryFlush = false

        if parts.isEmpty {
            actionHUD.dismissImmediately()
        } else {
            let detail: String
            if totalDiskBytes > 0 {
                detail = "Reclaimed \(ByteFormat.string(totalDiskBytes)) on disk"
            } else {
                detail = parts.joined(separator: " · ")
            }
            let summarySentence = parts.enumerated().map { idx, text in
                idx == 0 ? text.prefix(1).uppercased() + text.dropFirst() : text
            }.joined(separator: ", ") + "."
            lastCleanupBanner = summarySentence
            actionHUD.succeed(title: "Quick Cleanup Complete", detail: detail)
        }
    }
}
