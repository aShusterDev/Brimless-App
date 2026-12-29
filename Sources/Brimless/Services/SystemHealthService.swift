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
    static let lowBatteryThresholdPercent: Int = 20
    static let highTemperatureThresholdC: Double = 70.0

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

    /// Battery turns amber only when unplugged (not charging) and strictly below 20%.
    var isBatteryLow: Bool {
        hasBattery && !isPluggedIn && !isCharging && chargePercent < Self.lowBatteryThresholdPercent
    }

    /// CPU / chip temperature turns amber strictly above 70°C.
    var isTemperatureHigh: Bool {
        guard let temp = temperatureC else { return false }
        return temp > Self.highTemperatureThresholdC
    }

    var isThermalAlert: Bool {
        thermal.isElevated || isTemperatureHigh
    }

    /// Battery pill label: when charging, displays percentage, dot, and adapter wattage (e.g. "85% · 35W"),
    /// falling back to "85% · Charging" when system wattage is unavailable (never a guessed value).
    var batteryReadoutLabel: String {
        if isCharging {
            if let watts = adapterWatts, watts > 0 {
                return "\(chargePercent)% · \(watts)W"
            }
            return "\(chargePercent)% · Charging"
        }
        return "\(chargePercent)%"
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
    @ObservationIgnored private var profilerMaxCapacityLoaded = false
    @ObservationIgnored private var profilerMaxCapacity: Int?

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
            title: "Refresh Caches",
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
        content.body = "Only \(ByteFormat.memoryString(available)) available. Quit heavy apps in Brimless or refresh purgeable caches."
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

    nonisolated static func pollingInterval(windowVisible: Bool) -> Duration {
        windowVisible ? .seconds(30) : .seconds(120)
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
                guard let self else { break }
                let visible = self.hasVisibleMainWindow
                try? await Task.sleep(for: Self.pollingInterval(windowVisible: visible))
                guard !Task.isCancelled else { break }
                self.refresh(includeChipTemperature: self.hasVisibleMainWindow)
            }
        }
    }

    @objc private func handleThermalChange() {
        refresh(includeChipTemperature: hasVisibleMainWindow)
    }

    func refresh(includeChipTemperature: Bool = true) {
        let overrideMaxCap = profilerMaxCapacity
        let shouldLoadProfiler = !profilerMaxCapacityLoaded
        if shouldLoadProfiler {
            profilerMaxCapacityLoaded = true
        }
        let existingTemp = snapshot.temperatureC

        Task.detached(priority: .utility) { [weak self] in
            let next = Self.readHardwareSnapshot(
                profilerMaxCapacity: overrideMaxCap,
                includeChipTemperature: includeChipTemperature,
                cachedTemperatureC: existingTemp
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                if next != self.snapshot {
                    self.snapshot = next
                }
            }

            // Read macOS System Settings' exact "Maximum Capacity: XX%" once per launch
            // so the reported health % matches System Settings -> Battery Health 1-to-1.
            if shouldLoadProfiler && next.hasBattery {
                if let exactMax = Self.readSystemProfilerMaxCapacity() {
                    let refined = Self.readHardwareSnapshot(
                        profilerMaxCapacity: exactMax,
                        includeChipTemperature: false,
                        cachedTemperatureC: next.temperatureC
                    )
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.profilerMaxCapacity = exactMax
                        if refined != self.snapshot {
                            self.snapshot = refined
                        }
                    }
                }
            }
        }
    }

    // MARK: - Public Zero-Permission IOKit Battery + Apple Silicon HID Thermal Reader

    private nonisolated static func readSystemProfilerMaxCapacity() -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPPowerDataType"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let text = String(data: data, encoding: .utf8) else { return nil }
            for line in text.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("Maximum Capacity:") {
                    let valuePart = trimmed
                        .replacingOccurrences(of: "Maximum Capacity:", with: "")
                        .replacingOccurrences(of: "%", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    if let pct = Int(valuePart), (1...100).contains(pct) {
                        return pct
                    }
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private struct HIDTemperatureAPI: @unchecked Sendable {
        typealias CreateClientFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        typealias SetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
        typealias CopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
        typealias CopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
        typealias CopyPropFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
        typealias GetFloatFn = @convention(c) (CFTypeRef, Int32) -> Double

        let createClient: CreateClientFn
        let setMatching: SetMatchingFn
        let copyServices: CopyServicesFn
        let copyEvent: CopyEventFn
        let copyProperty: CopyPropFn
        let getFloat: GetFloatFn

        nonisolated static let shared: HIDTemperatureAPI? = {
            guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
                  let createSym = dlsym(handle, "IOHIDEventSystemClientCreate"),
                  let matchSym = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
                  let servicesSym = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
                  let eventSym = dlsym(handle, "IOHIDServiceClientCopyEvent"),
                  let propSym = dlsym(handle, "IOHIDServiceClientCopyProperty"),
                  let floatSym = dlsym(handle, "IOHIDEventGetFloatValue")
            else {
                return nil
            }
            return HIDTemperatureAPI(
                createClient: unsafeBitCast(createSym, to: CreateClientFn.self),
                setMatching: unsafeBitCast(matchSym, to: SetMatchingFn.self),
                copyServices: unsafeBitCast(servicesSym, to: CopyServicesFn.self),
                copyEvent: unsafeBitCast(eventSym, to: CopyEventFn.self),
                copyProperty: unsafeBitCast(propSym, to: CopyPropFn.self),
                getFloat: unsafeBitCast(floatSym, to: GetFloatFn.self)
            )
        }()
    }

    /// Reads Apple Silicon SoC / chip die temperature sensors (`PMU tdie*`, `PMU2 tdie*`, `eACC/pACC/SOC MTR`)
    /// via zero-permission IOKit HID Event System (symbols resolved once per process).
    private nonisolated static func readAppleSiliconChipTemperatureC() -> Double? {
        guard let api = HIDTemperatureAPI.shared,
              let client = api.createClient(kCFAllocatorDefault)?.takeRetainedValue() else {
            return nil
        }

        let matching: [String: Any] = [
            "PrimaryUsagePage": 0xff00,
            "PrimaryUsage": 5
        ]
        api.setMatching(client, matching as CFDictionary)

        guard let services = api.copyServices(client)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }

        let kIOHIDEventTypeTemperature: Int64 = 15
        let kIOHIDEventFieldTemperatureLevel: Int32 = 15 << 16

        var dieTemps: [Double] = []
        var fallbackTemps: [Double] = []

        for service in services {
            guard let event = api.copyEvent(service, kIOHIDEventTypeTemperature, 0, 0)?.takeRetainedValue() else {
                continue
            }
            let celsius = api.getFloat(event, kIOHIDEventFieldTemperatureLevel)
            guard celsius > 10.0 && celsius < 115.0 else { continue }

            let product = (api.copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String) ?? ""
            let lower = product.lowercased()

            if lower.contains("tdie") || lower.contains("mtr temp") || lower.contains("soc") {
                dieTemps.append(celsius)
            } else if lower.contains("battery") || lower.contains("tdev") {
                fallbackTemps.append(celsius)
            }
        }

        if !dieTemps.isEmpty {
            return dieTemps.reduce(0, +) / Double(dieTemps.count)
        }
        if !fallbackTemps.isEmpty {
            return fallbackTemps.reduce(0, +) / Double(fallbackTemps.count)
        }
        return nil
    }

    private nonisolated static func readHardwareSnapshot(
        profilerMaxCapacity: Int?,
        includeChipTemperature: Bool,
        cachedTemperatureC: Double?
    ) -> BatteryThermalSnapshot {
        let thermal = ThermalLevel(state: ProcessInfo.processInfo.thermalState)
        let chipTempC = includeChipTemperature ? readAppleSiliconChipTemperatureC() : cachedTemperatureC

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
                temperatureC: chipTempC,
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
                temperatureC: chipTempC,
                thermal: thermal
            )
        }

        let batteryData = props["BatteryData"] as? [String: Any]

        let currentCap = (props["CurrentCapacity"] as? Int)
            ?? (batteryData?["CurrentCapacity"] as? Int)
            ?? 0
        let maxCap = max(1, (props["MaxCapacity"] as? Int) ?? (batteryData?["MaxCapacity"] as? Int) ?? 100)
        let chargePct = min(100, max(0, Int((Double(currentCap) / Double(maxCap) * 100.0).rounded())))

        // On Apple Silicon (M1–M4 / macOS 14–27), DesignCapacity & NominalChargeCapacity
        // live inside the nested `BatteryData` dictionary rather than top-level properties.
        let designCap = (props["DesignCapacity"] as? Int)
            ?? (batteryData?["DesignCapacity"] as? Int)
        let nominalCap = (props["NominalChargeCapacity"] as? Int)
            ?? (batteryData?["NominalChargeCapacity"] as? Int)
        let rawMaxCap = (props["AppleRawMaxCapacity"] as? Int)
            ?? (batteryData?["AppleRawMaxCapacity"] as? Int)
            ?? (batteryData?["FullChargeCapacity"] as? Int)
        let legacyMaxCap = (props["MaxCapacity"] as? Int).flatMap { $0 > 100 ? $0 : nil }
        let effectiveMaxCap = nominalCap ?? rawMaxCap ?? legacyMaxCap

        var healthPct: Int? = profilerMaxCapacity
        if healthPct == nil,
           let design = designCap, design > 0,
           let maxCapacity = effectiveMaxCap, maxCapacity > 0 {
            healthPct = min(100, max(1, Int((Double(maxCapacity) / Double(design) * 100.0).rounded())))
        }

        let cycles = (props["CycleCount"] as? Int)
            ?? (batteryData?["CycleCount"] as? Int)
        let isCharging = (props["IsCharging"] as? Bool) ?? false
        let isPluggedIn = (props["ExternalConnected"] as? Bool) ?? isCharging

        var tempC: Double? = chipTempC
        if tempC == nil, let rawTemp = props["Temperature"] as? Int, rawTemp > 0 {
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
