import Foundation
import Testing
@testable import BrimlessCore

@Suite("Battery & Thermal Thresholds")
struct HealthThresholdTests {
    private func snapshot(
        hasBattery: Bool = true,
        chargePercent: Int = 50,
        isCharging: Bool = false,
        isPluggedIn: Bool = false,
        adapterWatts: Int? = nil,
        temperatureC: Double? = 42.0,
        thermal: ThermalLevel = .nominal
    ) -> BatteryThermalSnapshot {
        BatteryThermalSnapshot(
            hasBattery: hasBattery,
            chargePercent: chargePercent,
            healthPercent: 96,
            cycleCount: 110,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            adapterWatts: adapterWatts,
            temperatureC: temperatureC,
            thermal: thermal
        )
    }

    @Test("Battery turns amber only when unplugged and strictly below 20%, never while charging")
    func batteryLowThresholdRules() {
        #expect(snapshot(chargePercent: 19, isCharging: false, isPluggedIn: false).isBatteryLow == true)
        #expect(snapshot(chargePercent: 20, isCharging: false, isPluggedIn: false).isBatteryLow == false)
        #expect(snapshot(chargePercent: 15, isCharging: true, isPluggedIn: true).isBatteryLow == false)
        #expect(snapshot(chargePercent: 15, isCharging: false, isPluggedIn: true).isBatteryLow == false)
        #expect(snapshot(hasBattery: false, chargePercent: 0, isCharging: false, isPluggedIn: false).isBatteryLow == false)
    }

    @Test("Charging battery readout formats percentage and wattage, falling back to Charging without a guessed number")
    func chargingWattageFormatting() {
        #expect(snapshot(chargePercent: 85, isCharging: true, isPluggedIn: true, adapterWatts: 35).batteryReadoutLabel == "85% · 35W")
        #expect(snapshot(chargePercent: 85, isCharging: true, isPluggedIn: true, adapterWatts: nil).batteryReadoutLabel == "85% · Charging")
        #expect(snapshot(chargePercent: 85, isCharging: true, isPluggedIn: true, adapterWatts: 0).batteryReadoutLabel == "85% · Charging")
        #expect(snapshot(chargePercent: 85, isCharging: false, isPluggedIn: false, adapterWatts: 35).batteryReadoutLabel == "85%")
    }

    @Test("CPU temperature turns amber strictly above 70C or when macOS thermal state is elevated")
    func thermalTemperatureThresholds() {
        #expect(snapshot(temperatureC: 70.0, thermal: .nominal).isTemperatureHigh == false)
        #expect(snapshot(temperatureC: 70.0, thermal: .nominal).isThermalAlert == false)
        #expect(snapshot(temperatureC: 70.1, thermal: .nominal).isTemperatureHigh == true)
        #expect(snapshot(temperatureC: 70.1, thermal: .nominal).isThermalAlert == true)
        #expect(snapshot(temperatureC: nil, thermal: .serious).isTemperatureHigh == false)
        #expect(snapshot(temperatureC: nil, thermal: .serious).isThermalAlert == true)
        #expect(snapshot(temperatureC: 48.0, thermal: .fair).isThermalAlert == false)
    }
}
