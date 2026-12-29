import Foundation
import Testing
@testable import BrimlessCore

@Suite("Idle Performance & Seasonal Defaults")
struct PerformanceTests {
    @Test("Seasonal snowfall defaults to off on a fresh UserDefaults store")
    @MainActor
    func holidaySnowDefaultsOff() {
        let suiteName = "com.brimless.test.holiday.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let controller = HolidayController(defaults: defaults)
        #expect(!controller.isSnowEnabled, "Snowfall must default to off so idle CPU stays minimal")
        #expect(!controller.shouldShowSnow)

        controller.toggleSnow()
        #expect(controller.isSnowEnabled)
    }

    @Test("MemoryService adaptive polling intervals strictly relax when hidden or idle")
    func memoryAdaptivePollingIntervals() {
        let memVisible = MemoryService.pollingInterval(for: .memoryVisible)
        let winVisible = MemoryService.pollingInterval(for: .windowVisible)
        let menuOnly = MemoryService.pollingInterval(for: .menuBarOnly)
        let minimal = MemoryService.pollingInterval(for: .minimal)

        #expect(memVisible == .seconds(3))
        #expect(winVisible > memVisible)
        #expect(menuOnly > winVisible)
        #expect(minimal > menuOnly)
    }

    @Test("SystemHealthService polling relaxes significantly when main window is closed")
    func systemHealthAdaptivePollingIntervals() {
        let visible = SystemHealthService.pollingInterval(windowVisible: true)
        let hidden = SystemHealthService.pollingInterval(windowVisible: false)

        #expect(visible == .seconds(30))
        #expect(hidden == .seconds(120))
        #expect(hidden > visible)
    }
}
