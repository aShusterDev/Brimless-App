import Foundation

enum HolidaySeason {
    /// Active through January 15, 2027 (automatically turns off on January 16, 2027).
    static var isHolidayActive: Bool {
        var comps = DateComponents()
        comps.year = 2027
        comps.month = 1
        comps.day = 16
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        guard let cutoff = Calendar(identifier: .gregorian).date(from: comps) else {
            return false
        }
        return Date() < cutoff
    }
}
