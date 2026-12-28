import AppKit
import Darwin
import Foundation
import Observation

enum MemoryPressureLevel: String, Sendable {
    case normal = "Normal"
    case warning = "Elevated"
    case critical = "High"
}

struct MemorySnapshot: Sendable, Equatable {
    let totalBytes: UInt64
    let appBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64
    let cachedFilesBytes: UInt64
    let swapUsedBytes: UInt64
    let pressure: MemoryPressureLevel

    var usedBytes: UInt64 {
        min(totalBytes, appBytes + wiredBytes + compressedBytes)
    }

    var availableBytes: UInt64 {
        totalBytes > usedBytes ? totalBytes - usedBytes : 0
    }

    var usageFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    var usagePercent: Int {
        Int((usageFraction * 100.0).rounded())
    }

    /// True if the change from `other` is visible to the user (avoids churning SwiftUI views on tiny KB jitter).
    func differsVisibly(from other: MemorySnapshot) -> Bool {
        if pressure != other.pressure || usagePercent != other.usagePercent {
            return true
        }
        let threshold: UInt64 = 4 * 1024 * 1024 // 4 MB
        func changed(_ a: UInt64, _ b: UInt64) -> Bool {
            (a > b ? a - b : b - a) >= threshold
        }
        return changed(appBytes, other.appBytes)
            || changed(wiredBytes, other.wiredBytes)
            || changed(compressedBytes, other.compressedBytes)
            || changed(cachedFilesBytes, other.cachedFilesBytes)
            || changed(swapUsedBytes, other.swapUsedBytes)
    }

    static let empty = MemorySnapshot(
        totalBytes: ProcessInfo.processInfo.physicalMemory,
        appBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        cachedFilesBytes: 0,
        swapUsedBytes: 0,
        pressure: .normal
    )
}

struct RunningAppMemory: Identifiable, Sendable, Equatable {
    let id: pid_t
    let name: String
    let bundleIdentifier: String?
    let bundlePath: String?
    let memoryBytes: UInt64
}

struct FlushResult: Equatable, Sendable {
    let reclaimedCacheBytes: UInt64
    let reclaimedUsedBytes: UInt64
    let timestamp: Date

    var bestReclaimedBytes: UInt64 {
        max(reclaimedCacheBytes, reclaimedUsedBytes)
    }

    var headline: String {
        if bestReclaimedBytes >= 5_242_880 {
            return "Released \(ByteFormat.memoryString(bestReclaimedBytes)) of purgeable file caches"
        }
        return "Purgeable file caches refreshed"
    }

    var shortDetail: String {
        if bestReclaimedBytes >= 5_242_880 {
            return "Released \(ByteFormat.memoryString(bestReclaimedBytes)) of file caches"
        }
        return "Purgeable caches refreshed"
    }
}

enum MemoryPollingMode: Equatable, Sendable {
    /// Memory tab is actively visible or the menu bar popover is open.
    case memoryVisible
    /// Main window is open on another tab (Quick Scan, Junk, Settings, etc.).
    case windowVisible
    /// Window closed/hidden; menu bar displays a live readout or RAM alerts are active.
    case menuBarOnly
    /// Window closed/hidden, menu bar is icon-only, and alerts are off.
    case minimal
}

@MainActor
@Observable
final class MemoryService {
    private(set) var snapshot: MemorySnapshot = .empty
    private(set) var topApps: [RunningAppMemory] = []
    private(set) var isFlushing: Bool = false
    private(set) var lastFlush: FlushResult?
    private(set) var errorMessage: String?

    private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var isPopoverVisible: Bool = false
    @ObservationIgnored private var activeTabNeedsTopApps: Bool = false
    @ObservationIgnored private var needsLiveMenuBarStats: Bool = true
    @ObservationIgnored var onSnapshotUpdated: ((MemorySnapshot) -> Void)?

    init() {
        refresh(includeTopApps: false)
        startMonitoring()
    }

    nonisolated static func pollingInterval(for mode: MemoryPollingMode) -> Duration {
        switch mode {
        case .memoryVisible: return .seconds(3)
        case .windowVisible: return .seconds(6)
        case .menuBarOnly: return .seconds(12)
        case .minimal: return .seconds(30)
        }
    }

    /// Adaptive visibility hint from MenuBarController so per-process RAM is only queried when shown.
    func setPopoverVisible(_ visible: Bool, showTopApps: Bool = true) {
        isPopoverVisible = visible
        if visible {
            refresh(includeTopApps: showTopApps)
        }
    }

    /// Adaptive tab hint from ContentView so per-process `proc_pid_rusage` only runs on the Memory tab.
    func setMemoryTabVisible(_ visible: Bool) {
        activeTabNeedsTopApps = visible
        if visible {
            refresh(includeTopApps: true)
        }
    }

    func setNeedsLiveMenuBarStats(_ needed: Bool) {
        needsLiveMenuBarStats = needed
    }

    private var hasVisibleMainWindow: Bool {
        guard !NSApp.isHidden else { return false }
        return NSApp.windows.contains { win in
            win.canBecomeMain
                && win.isVisible
                && !win.isMiniaturized
                && win.occlusionState.contains(.visible)
        }
    }

    var currentPollingMode: MemoryPollingMode {
        if isPopoverVisible {
            return .memoryVisible
        }
        if hasVisibleMainWindow {
            return activeTabNeedsTopApps ? .memoryVisible : .windowVisible
        }
        return needsLiveMenuBarStats ? .menuBarOnly : .minimal
    }

    func startMonitoring() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                let mode = self.currentPollingMode
                let queryTopApps = (mode == .memoryVisible)
                self.refresh(includeTopApps: queryTopApps)
                try? await Task.sleep(for: Self.pollingInterval(for: mode))
            }
        }
    }

    func stopMonitoring() {
        timerTask?.cancel()
        timerTask = nil
    }

    func refresh(includeTopApps: Bool = true) {
        let next = Self.readSystemMemory()
        if snapshot == .empty || next.differsVisibly(from: snapshot) {
            snapshot = next
        }
        onSnapshotUpdated?(next)
        if includeTopApps {
            let nextApps = Self.readTopRunningApps()
            if nextApps != topApps {
                topApps = nextApps
            }
        }
    }

    @discardableResult
    func flushMemory() async -> FlushResult? {
        guard !isFlushing else { return nil }
        isFlushing = true
        errorMessage = nil

        let before = Self.readSystemMemory()

        // Zero-password native macOS VM cache reclamation:
        // Gently requests purgeable pages in bounded chunks (halting immediately if memory pressure
        // rises) so macOS releases inactive & cached file pages cleanly without any admin prompt.
        await Task.detached(priority: .userInitiated) {
            Self.performSafeUserSpaceReclaim(availableBytes: before.availableBytes, totalBytes: before.totalBytes)
        }.value

        try? await Task.sleep(for: .milliseconds(550))
        let after = Self.readSystemMemory()
        snapshot = after
        topApps = Self.readTopRunningApps()

        let cacheDiff = before.cachedFilesBytes > after.cachedFilesBytes
            ? before.cachedFilesBytes - after.cachedFilesBytes
            : 0
        let usedDiff = before.usedBytes > after.usedBytes
            ? before.usedBytes - after.usedBytes
            : 0

        let result = FlushResult(
            reclaimedCacheBytes: cacheDiff,
            reclaimedUsedBytes: usedDiff,
            timestamp: Date()
        )
        lastFlush = result
        isFlushing = false
        return result
    }

    private nonisolated static func performSafeUserSpaceReclaim(availableBytes: UInt64, totalBytes: UInt64) {
        // Cap allocation strictly so we gently nudge macOS to drop purgeable file caches
        // without causing swap spikes or UI stutter.
        let chunkBytes = 64 * 1024 * 1024 // 64 MB
        let maxCap = min(totalBytes / 4, 3 * 1024 * 1024 * 1024) // at most 25% RAM or 3 GB
        let targetBytes = min(maxCap, max(UInt64(chunkBytes * 4), (availableBytes * 65) / 100))
        let chunkCount = Int(targetBytes / UInt64(chunkBytes))
        guard chunkCount > 0 else { return }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let strideStep = max(4096, Int(pageSize))

        var buffers: [UnsafeMutableRawPointer] = []
        buffers.reserveCapacity(chunkCount)

        for _ in 0..<chunkCount {
            // Stop immediately if macOS signals elevated memory pressure
            if readPressureLevel() != .normal {
                break
            }
            // Use mmap/munmap instead of malloc/free so the macOS kernel immediately returns
            // 100% of temporary reclaim pages out of Brimless's own RSS (zero libmalloc retention).
            guard let ptr = mmap(
                nil,
                chunkBytes,
                PROT_READ | PROT_WRITE,
                MAP_PRIVATE | MAP_ANON,
                -1,
                0
            ), ptr != MAP_FAILED else { break }

            let bytePtr = ptr.assumingMemoryBound(to: UInt8.self)
            var offset = 0
            while offset < chunkBytes {
                bytePtr[offset] = 1
                offset += strideStep
            }
            buffers.append(ptr)
        }

        // Brief hold so VM statistics settle, then immediately unmap every single page cleanly
        usleep(180_000)
        for ptr in buffers {
            munmap(ptr, chunkBytes)
        }
    }

    func terminateApp(pid: pid_t) {
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.terminate()
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                self?.refresh()
            }
        }
    }

    // MARK: - Low-level Mach & Sysctl Telemetry

    private nonisolated static func readSystemMemory() -> MemorySnapshot {
        let total = ProcessInfo.processInfo.physicalMemory

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let pageBytes = UInt64(pageSize > 0 ? pageSize : vm_size_t(sysconf(_SC_PAGESIZE)))

        var vmStats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let kr = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard kr == KERN_SUCCESS else {
            return MemorySnapshot(
                totalBytes: total,
                appBytes: 0,
                wiredBytes: 0,
                compressedBytes: 0,
                cachedFilesBytes: 0,
                swapUsedBytes: readSwapUsed(),
                pressure: readPressureLevel()
            )
        }

        // Matches Activity Monitor's memory accounting:
        // App Memory = internal - purgeable
        // Wired = wire_count
        // Compressed = compressor_page_count
        // Cached Files = external + purgeable
        let internalPages = UInt64(vmStats.internal_page_count)
        let purgeablePages = UInt64(vmStats.purgeable_count)
        let appPages = internalPages > purgeablePages ? (internalPages - purgeablePages) : 0
        let wiredPages = UInt64(vmStats.wire_count)
        let compressedPages = UInt64(vmStats.compressor_page_count)
        let cachedPages = UInt64(vmStats.external_page_count) + purgeablePages

        let appBytes = appPages * pageBytes
        let wiredBytes = wiredPages * pageBytes
        let compressedBytes = compressedPages * pageBytes
        let usedBytes = min(total, appBytes + wiredBytes + compressedBytes)
        let usageFraction = total > 0 ? min(1.0, max(0.0, Double(usedBytes) / Double(total))) : 0
        let kernelPressure = readPressureLevel()
        let effectivePressure = combinePressure(kernel: kernelPressure, usageFraction: usageFraction)

        return MemorySnapshot(
            totalBytes: total,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedFilesBytes: cachedPages * pageBytes,
            swapUsedBytes: readSwapUsed(),
            pressure: effectivePressure
        )
    }

    /// Combines macOS kernel pressure with explicit RAM thresholds:
    /// - High (Red): > 90% used or kernel critical
    /// - Elevated (Orange): > 80% used or kernel warning
    /// - Normal (Mint): <= 80% used and kernel normal
    private nonisolated static func combinePressure(
        kernel: MemoryPressureLevel,
        usageFraction: Double
    ) -> MemoryPressureLevel {
        if kernel == .critical || usageFraction > 0.90 {
            return .critical
        }
        if kernel == .warning || usageFraction > 0.80 {
            return .warning
        }
        return .normal
    }

    private nonisolated static func readSwapUsed() -> UInt64 {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        let res = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        return res == 0 ? swap.xsu_used : 0
    }

    private nonisolated static func readPressureLevel() -> MemoryPressureLevel {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.stride
        let res = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        guard res == 0 else { return .normal }
        switch level {
        case 4...: return .critical
        case 2...3: return .warning
        default: return .normal
        }
    }

    private static func readTopRunningApps() -> [RunningAppMemory] {
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let protectedBundleIDs: Set<String> = [
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.systemuiserver",
            "com.apple.WindowManager",
            "com.apple.loginwindow"
        ]
        let apps = NSWorkspace.shared.runningApplications
            .filter {
                $0.activationPolicy == .regular
                && $0.processIdentifier != currentPID
                && !protectedBundleIDs.contains($0.bundleIdentifier ?? "")
            }

        var results: [RunningAppMemory] = []
        results.reserveCapacity(apps.count)

        for app in apps {
            let pid = app.processIdentifier
            let footprint = readPhysicalFootprint(pid: pid)
            guard footprint > 0 else { continue }
            results.append(
                RunningAppMemory(
                    id: pid,
                    name: app.localizedName ?? "Unknown App",
                    bundleIdentifier: app.bundleIdentifier,
                    bundlePath: app.bundleURL?.path,
                    memoryBytes: footprint
                )
            )
        }

        return results
            .sorted { $0.memoryBytes > $1.memoryBytes }
            .prefix(8)
            .map { $0 }
    }

    private nonisolated static func readPhysicalFootprint(pid: pid_t) -> UInt64 {
        var info = rusage_info_v4()
        let result: Int32 = withUnsafeMutablePointer(to: &info) { infoPtr in
            infoPtr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rusagePtr in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rusagePtr)
            }
        }
        guard result == 0 else { return 0 }
        return info.ri_phys_footprint
    }
}
