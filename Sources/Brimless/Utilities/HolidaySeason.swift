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

    var isSnowEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSnowEnabled, forKey: Self.snowDefaultsKey)
        }
    }

    var isHolidayActive: Bool {
        HolidaySeason.isHolidayActive
    }

    var shouldShowSnow: Bool {
        HolidaySeason.isHolidayActive && isSnowEnabled
    }

    init() {
        if UserDefaults.standard.object(forKey: Self.snowDefaultsKey) == nil {
            self.isSnowEnabled = true
        } else {
            self.isSnowEnabled = UserDefaults.standard.bool(forKey: Self.snowDefaultsKey)
        }
    }

    func toggleSnow() {
        isSnowEnabled.toggle()
    }
}
