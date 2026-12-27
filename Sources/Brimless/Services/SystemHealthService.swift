import AppKit
import Foundation
import IOKit
import IOKit.ps
import Observation
import UserNotifications

enum ThermalLevel: String, Sendable, Equatable {
    case nominal = "Cool"
    case fair = "Warm"
    case serious = "Hot"
    case critical = "Throttling"

    init(state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }

    var isElevated: Bool {
        self == .serious || self == .critical
    }
}

struct BatteryThermalSnapshot: Sendable, Equatable {
    let hasBattery: Bool
    let chargePercent: Int
    let healthPercent: Int?
    let cycleCount: Int?
    let isCharging: Bool
    let isPluggedIn: Bool
    let adapterWatts: Int?
    let temperatureC: Double?
    let thermal: ThermalLevel

    var conditionLabel: String {
        guard let health = healthPercent else { return "Normal" }
        return health >= 80 ? "Normal" : "Service"
    }

    var isBatteryDegraded: Bool {
        if let health = healthPercent { return health < 80 }
        return false
    }

    var batteryIconName: String {
        if isCharging { return "battery.100.bolt" }
        return Self.batteryLevelIcon(for: chargePercent)
    }

    var batteryHealthIconName: String {
        Self.batteryLevelIcon(for: healthPercent ?? 100)
    }

    static func batteryLevelIcon(for percent: Int) -> String {
        switch percent {
        case 88...: return "battery.100"
        case 63..<88: return "battery.75"
        case 38..<63: return "battery.50"
        case 13..<38: return "battery.25"
        default: return "battery.0"
        }
    }

    static let empty = BatteryThermalSnapshot(
        hasBattery: false,
        chargePercent: 100,
        healthPercent: nil,
        cycleCount: nil,
        isCharging: false,
        isPluggedIn: true,
        adapterWatts: nil,
        temperatureC: nil,
        thermal: ThermalLevel(state: ProcessInfo.processInfo.thermalState)
    )
}

/// Zero-permission hardware telemetry (IOKit Battery Health + Thermal State)
/// and optional Smart High-RAM Pressure Notification watcher.
/// Polls battery only once every 60 seconds and reacts to thermal changes via system notifications (~0% CPU).
@MainActor
@Observable
final class SystemHealthService: NSObject, UNUserNotificationCenterDelegate {
    private(set) var snapshot: BatteryThermalSnapshot = .empty
    private(set) var notificationPermissionDenied: Bool = false

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var highPressureSince: Date?
    @ObservationIgnored private var lastAlertSentAt: Date?
    @ObservationIgnored private var onNotificationFlushAction: (() -> Void)?
    @ObservationIgnored private var thermalObserverRegistered = false

    private nonisolated static let alertCategoryID = "BRIMLESS_HIGH_RAM_ALERT"
    private nonisolated static let flushActionID = "BRIMLESS_FLUSH_MEMORY_ACTION"

    override init() {
        super.init()
        refresh()
        startMonitoring()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func configureHighRAMAction(onFlush: @escaping () -> Void) {
        self.onNotificationFlushAction = onFlush
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let flushAction = UNNotificationAction(
            identifier: Self.flushActionID,
            title: "Flush Memory",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.alertCategoryID,
            actions: [flushAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestNotificationPermissionIfNeeded() async {
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else { return }
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            notificationPermissionDenied = !granted
        } catch {
            notificationPermissionDenied = true
        }
    }

    /// Evaluates sustained High RAM pressure (> 90% for 60s continuous) and sends a gentle,
    /// cooldown-throttled macOS notification when enabled in Settings.
    func evaluateMemoryPressure(_ mem: MemorySnapshot, alertsEnabled: Bool) {
        guard alertsEnabled else {
            highPressureSince = nil
            return
        }

        let now = Date()
        if mem.pressure == .critical {
            if highPressureSince == nil {
                highPressureSince = now
            }
            guard let start = highPressureSince, now.timeIntervalSince(start) >= 60 else {
                return
            }
            // Enforce 15-minute cooldown so we never spam notifications
            if let last = lastAlertSentAt, now.timeIntervalSince(last) < 15 * 60 {
                return
            }
            lastAlertSentAt = now
            sendHighMemoryNotification(usagePercent: mem.usagePercent, available: mem.availableBytes)
        } else {
            highPressureSince = nil
        }
    }

    private func sendHighMemoryNotification(usagePercent: Int, available: UInt64) {
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else { return }
        let content = UNMutableNotificationContent()
        content.title = "High Memory Pressure (\(usagePercent)% RAM)"
        content.body = "Only \(ByteFormat.memoryString(available)) free. Click Flush Memory to release inactive caches."
        content.sound = .default
        content.categoryIdentifier = Self.alertCategoryID

        let request = UNNotificationRequest(
            identifier: "brimless.highram.\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == Self.flushActionID || response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor [weak self] in
                self?.onNotificationFlushAction?()
            }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func startMonitoring() {
        if !thermalObserverRegistered {
            thermalObserverRegistered = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleThermalChange),
                name: ProcessInfo.thermalStateDidChangeNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleThermalChange),
                name: NSApplication.didBecomeActiveNotification,
                object: nil
            )
        }

        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { break }
                self?.refresh()
            }
        }
    }

    @objc private func handleThermalChange() {
        refresh()
    }

    func refresh() {
        Task.detached(priority: .utility) { [weak self] in
            let next = Self.readHardwareSnapshot()
            await MainActor.run { [weak self] in
                guard let self, next != self.snapshot else { return }
                self.snapshot = next
            }
        }
    }

    // MARK: - Public Zero-Permission IOKit Battery + Thermal Reader

    private nonisolated static func readHardwareSnapshot() -> BatteryThermalSnapshot {
        let thermal = ThermalLevel(state: ProcessInfo.processInfo.thermalState)

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else {
            return BatteryThermalSnapshot(
                hasBattery: false,
                chargePercent: 100,
                healthPercent: nil,
                cycleCount: nil,
                isCharging: false,
                isPluggedIn: true,
                adapterWatts: nil,
                temperatureC: nil,
                thermal: thermal
            )
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let props = propsRef?.takeRetainedValue() as? [String: Any] else {
            return BatteryThermalSnapshot(
                hasBattery: false,
                chargePercent: 100,
                healthPercent: nil,
                cycleCount: nil,
                isCharging: false,
                isPluggedIn: true,
                adapterWatts: nil,
                temperatureC: nil,
                thermal: thermal
            )
        }

        let currentCap = (props["CurrentCapacity"] as? Int) ?? 0
        let maxCap = max(1, (props["MaxCapacity"] as? Int) ?? 100)
        let chargePct = min(100, max(0, Int((Double(currentCap) / Double(maxCap) * 100.0).rounded())))

        let designCap = props["DesignCapacity"] as? Int
        // Prefer NominalChargeCapacity first to match macOS System Settings -> Battery Health -> Maximum Capacity.
        let nominalCap = props["NominalChargeCapacity"] as? Int
        let rawMaxCap = props["AppleRawMaxCapacity"] as? Int
        let legacyMaxCap = (props["MaxCapacity"] as? Int).flatMap { $0 > 100 ? $0 : nil }
        let effectiveMaxCap = nominalCap ?? rawMaxCap ?? legacyMaxCap
        var healthPct: Int?
        if let design = designCap, design > 0, let maxCapacity = effectiveMaxCap, maxCapacity > 0 {
            healthPct = min(100, max(1, Int((Double(maxCapacity) / Double(design) * 100.0).rounded())))
        }

        let cycles = props["CycleCount"] as? Int
        let isCharging = (props["IsCharging"] as? Bool) ?? false
        let isPluggedIn = (props["ExternalConnected"] as? Bool) ?? isCharging

        var tempC: Double?
        if let rawTemp = props["Temperature"] as? Int, rawTemp > 0 {
            let c = Double(rawTemp) / 100.0
            if c > 5 && c < 95 {
                tempC = c
            }
        }

        var watts: Int?
        if let adapter = props["AdapterDetails"] as? [String: Any],
           let w = adapter["Watts"] as? Int, w > 0 {
            watts = w
        }

        return BatteryThermalSnapshot(
            hasBattery: true,
            chargePercent: chargePct,
            healthPercent: healthPct,
            cycleCount: cycles,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            adapterWatts: watts,
            temperatureC: tempC,
            thermal: thermal
        )
    }
}
