import Foundation
import Observation
import ServiceManagement

enum MenuBarDisplayStyle: String, CaseIterable, Identifiable, Sendable {
    case percent = "percent"
    case free = "free"
    case dot = "dot"
    case iconOnly = "iconOnly"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .percent: return "Icon + RAM %"
        case .free: return "Icon + Free GB"
        case .dot: return "Icon + Status Dot"
        case .iconOnly: return "Icon Only"
        }
    }

    var systemImage: String {
        switch self {
        case .percent: return "percent"
        case .free: return "memorychip"
        case .dot: return "circle.inset.filled"
        case .iconOnly: return "menubar.rectangle"
        }
    }
}

@MainActor
@Observable
final class AppSettingsService {
    private static let displayStyleKey = "brimless.menubar.displayStyle"
    private static let pressureColorAlertKey = "brimless.menubar.pressureColorAlert"
    private static let showQuickScanButtonKey = "brimless.menubar.showQuickScanButton"
    private static let showTopAppsKey = "brimless.menubar.showTopApps"
    private static let showHealthBadgesKey = "brimless.menubar.showHealthBadges"
    private static let showBatteryHealthKey = "brimless.menubar.showBatteryHealth"
    private static let highRamAlertEnabledKey = "brimless.alerts.highRamEnabled"
    private static let unusedAppDaysKey = "brimless.quickscan.unusedAppDays"

    var displayStyle: MenuBarDisplayStyle {
        didSet {
            UserDefaults.standard.set(displayStyle.rawValue, forKey: Self.displayStyleKey)
        }
    }

    var pressureColorAlert: Bool {
        didSet {
            UserDefaults.standard.set(pressureColorAlert, forKey: Self.pressureColorAlertKey)
        }
    }

    var showQuickScanButton: Bool {
        didSet {
            UserDefaults.standard.set(showQuickScanButton, forKey: Self.showQuickScanButtonKey)
        }
    }

    var showTopApps: Bool {
        didSet {
            UserDefaults.standard.set(showTopApps, forKey: Self.showTopAppsKey)
        }
    }

    var showHealthBadges: Bool {
        didSet {
            UserDefaults.standard.set(showHealthBadges, forKey: Self.showHealthBadgesKey)
        }
    }

    var showBatteryHealth: Bool {
        didSet {
            UserDefaults.standard.set(showBatteryHealth, forKey: Self.showBatteryHealthKey)
        }
    }

    var highRamAlertEnabled: Bool {
        didSet {
            UserDefaults.standard.set(highRamAlertEnabled, forKey: Self.highRamAlertEnabledKey)
        }
    }

    var unusedAppDays: Int {
        didSet {
            UserDefaults.standard.set(unusedAppDays, forKey: Self.unusedAppDaysKey)
        }
    }

    private(set) var launchAtLogin: Bool = false
    private(set) var launchAtLoginError: String?

    init() {
        let defaults = UserDefaults.standard

        if let raw = defaults.string(forKey: Self.displayStyleKey),
           let parsed = MenuBarDisplayStyle(rawValue: raw) {
            self.displayStyle = parsed
        } else {
            self.displayStyle = .percent
        }

        self.pressureColorAlert = defaults.object(forKey: Self.pressureColorAlertKey) == nil
            ? true : defaults.bool(forKey: Self.pressureColorAlertKey)
        self.showQuickScanButton = defaults.object(forKey: Self.showQuickScanButtonKey) == nil
            ? true : defaults.bool(forKey: Self.showQuickScanButtonKey)
        self.showTopApps = defaults.object(forKey: Self.showTopAppsKey) == nil
            ? true : defaults.bool(forKey: Self.showTopAppsKey)
        self.showHealthBadges = defaults.object(forKey: Self.showHealthBadgesKey) == nil
            ? true : defaults.bool(forKey: Self.showHealthBadgesKey)
        self.showBatteryHealth = defaults.object(forKey: Self.showBatteryHealthKey) == nil
            ? true : defaults.bool(forKey: Self.showBatteryHealthKey)
        self.highRamAlertEnabled = defaults.object(forKey: Self.highRamAlertEnabledKey) == nil
            ? false : defaults.bool(forKey: Self.highRamAlertEnabledKey)

        let savedDays = defaults.integer(forKey: Self.unusedAppDaysKey)
        self.unusedAppDays = [30, 60, 90].contains(savedDays) ? savedDays : 30

        refreshLaunchAtLoginStatus()
    }

    func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = (status == .enabled)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginStatus()
        } catch {
            refreshLaunchAtLoginStatus()
            launchAtLoginError = "Move Brimless to /Applications first to toggle Launch at Login."
        }
    }
}
