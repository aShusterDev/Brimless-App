import Foundation
import Observation

enum HolidaySeason {
    private static let cutoffDate: Date? = {
        var comps = DateComponents()
        comps.year = 2027
        comps.month = 1
        comps.day = 16
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        return Calendar(identifier: .gregorian).date(from: comps)
    }()

    /// Active through January 15, 2027 (automatically turns off completely on January 16, 2027).
    static var isHolidayActive: Bool {
        guard let cutoff = cutoffDate else { return false }
        return Date() < cutoff
    }
}

@MainActor
@Observable
final class HolidayController {
    private static let snowDefaultsKey = "brimless.holidaySnowEnabled"
    private let defaults: UserDefaults

    var isSnowEnabled: Bool {
        didSet {
            defaults.set(isSnowEnabled, forKey: Self.snowDefaultsKey)
        }
    }

    var isHolidayActive: Bool {
        HolidaySeason.isHolidayActive
    }

    var shouldShowSnow: Bool {
        HolidaySeason.isHolidayActive && isSnowEnabled
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Seasonal snowfall is strictly opt-in (off by default to keep idle CPU near zero).
        if defaults.object(forKey: Self.snowDefaultsKey) == nil {
            self.isSnowEnabled = false
        } else {
            self.isSnowEnabled = defaults.bool(forKey: Self.snowDefaultsKey)
        }
    }

    func toggleSnow() {
        isSnowEnabled.toggle()
    }
}
