import Foundation
import Testing
@testable import WattBarCore

@Suite("SmartBatteryParser & Telemetry Tests")
struct SmartBatteryParserTests {

    @Test("Parses Apple Silicon charging with 140W USB-C PD adapter and PowerTelemetryData")
    func appleSiliconCharging140W() {
        let smartBattery: [String: Any] = [
            "BatteryInstalled": true,
            "ExternalConnected": true,
            "IsCharging": true,
            "FullyCharged": false,
            "Voltage": 12480,
            "InstantAmperage": 3500,
            "Amperage": 3300,
            "CurrentCapacity": 76,
            "MaxCapacity": 100,
            "AppleRawCurrentCapacity": 4560,
            "AppleRawMaxCapacity": 6000,
            "DesignCapacity": 6250,
            "CycleCount": 112,
            "DesignCycleCount9C": 1000,
            "Temperature": 3140,
            "AvgTimeToFull": 38,
            "AdapterDetails": [
                "Watts": 140,
                "AdapterVoltage": 28000,
                "Current": 5000,
                "Name": "140W USB-C Power Adapter",
                "Manufacturer": "Apple Inc.",
                "Description": "pd charger",
                "FamilyCode": 0xe000400a
            ],
            "PowerTelemetryData": [
                "SystemPowerIn": 64200,
                "SystemLoad": 20500,
                "SystemVoltageIn": 28000,
                "SystemCurrentIn": 2293,
                "AdapterEfficiencyLoss": 2800
            ],
            "BatteryData": [
                "StateOfCharge": 74,
                "CellVoltage": [4162, 4159, 4160],
                "ManufactureDate": ((2024 - 1980) << 9) | (9 << 5) | 18,
                "LifetimeData": [
                    "MinimumTemperature": 14,
                    "MaximumTemperature": 41,
                    "TotalOperatingTime": 4200
                ]
            ]
        ]

        let snap = SmartBatteryParser.parse(smartBatteryProps: smartBattery)

        #expect(snap.direction == .charging)
        #expect(snap.isDrainingWhilePluggedIn == false)
        #expect(abs(snap.batteryWatts - 43.68) < 0.05)
        #expect(abs((snap.systemLoadWatts ?? 0) - 20.5) < 0.05)
        #expect(snap.isSystemLoadEstimated == false)

        // Adapter metrics
        #expect(snap.adapter.isConnected == true)
        #expect(snap.adapter.maxWatts == 140.0)
        #expect(snap.adapter.maxVoltageVolts == 28.0)
        #expect(snap.adapter.maxCurrentAmps == 5.0)
        #expect(abs((snap.effectiveAdapterInputWatts ?? 0) - 64.2) < 0.05)
        #expect(abs((snap.effectiveAdapterHeadroomWatts ?? 0) - 75.8) < 0.05)
        #expect(snap.adapter.familyDescription == "USB-C PD")

        // Electrical & Cell metrics
        #expect(snap.electrical.cellVoltagesVolts.count == 3)
        #expect(abs((snap.electrical.cellImbalanceMillivolts ?? 0) - 3.0) < 0.1)
        #expect(abs((snap.electrical.cRate ?? 0) - (3500.0 / 6000.0)) < 0.01)

        // Battery Health & Thermals
        #expect(snap.battery.chargePercent == 76)
        #expect(snap.battery.rawStateOfChargePercent == 74)
        #expect(abs((snap.battery.healthPercent ?? 0) - 96.0) < 0.1)
        #expect(abs((snap.battery.temperatureCelsius ?? 0) - 31.4) < 0.05)
        #expect(snap.battery.cycleCount == 112)
        #expect(snap.battery.timeToFullMinutes == 38)
        #expect(snap.battery.manufactureDate != nil)
    }

    @Test("Handles IOKit unsigned 64-bit two's complement negative amperage while discharging")
    func unsigned64BitNegativeAmperageDischarge() {
        // -1250 mA represented as UInt64 bit pattern (common IOKit quirk on macOS)
        let negativeAsUInt64 = UInt64(bitPattern: Int64(-1250))

        let smartBattery: [String: Any] = [
            "BatteryInstalled": true,
            "ExternalConnected": false,
            "IsCharging": false,
            "Voltage": 11800,
            "InstantAmperage": NSNumber(value: negativeAsUInt64),
            "CurrentCapacity": 62,
            "MaxCapacity": 100,
            "AppleRawCurrentCapacity": 3720,
            "AppleRawMaxCapacity": 6000,
            "DesignCapacity": 6200,
            "AvgTimeToEmpty": 285
        ]

        let snap = SmartBatteryParser.parse(smartBatteryProps: smartBattery)

        #expect(snap.direction == .discharging)
        #expect(snap.isDrainingWhilePluggedIn == false)
        #expect(abs(snap.batteryWatts - (-14.75)) < 0.05)
        #expect(abs((snap.systemLoadWatts ?? 0) - 14.75) < 0.05)
        #expect(snap.isSystemLoadEstimated == true)
        #expect(snap.adapter.isConnected == false)
        #expect(snap.adapter.maxWatts == nil)
        #expect(snap.battery.timeToEmptyMinutes == 285)
    }

    @Test("Detects net battery drain when plugged into an underpowered adapter")
    func netDrainOnUnderpoweredAdapter() {
        let smartBattery: [String: Any] = [
            "BatteryInstalled": true,
            "ExternalConnected": true,
            "IsCharging": false,
            "Voltage": 11500,
            "InstantAmperage": -1000,
            "CurrentCapacity": 55,
            "MaxCapacity": 100,
            "AdapterDetails": [
                "Watts": 30,
                "AdapterVoltage": 20000,
                "Current": 1500
            ],
            "PowerTelemetryData": [
                "SystemPowerIn": 29500,
                "SystemLoad": 41000
            ]
        ]

        let snap = SmartBatteryParser.parse(smartBatteryProps: smartBattery)

        #expect(snap.isDrainingWhilePluggedIn == true)
        #expect(snap.direction == .discharging)
        #expect(snap.adapter.maxWatts == 30.0)
        #expect(abs(snap.batteryWatts - (-11.5)) < 0.05)
    }

    @Test("Handles Intel Mac legacy mAh CurrentCapacity/MaxCapacity without PowerTelemetryData")
    func intelLegacyCapacityFallback() {
        let smartBattery: [String: Any] = [
            "BatteryInstalled": true,
            "ExternalConnected": true,
            "IsCharging": false,
            "FullyCharged": true,
            "Voltage": 12600,
            "Amperage": 0,
            "CurrentCapacity": 5100,
            "MaxCapacity": 5100,
            "DesignCapacity": 6000,
            "CycleCount": 410,
            "Temperature": 2950
        ]
        let externalAdapter: [String: Any] = [
            "Watts": 96,
            "Current": 4700,
            "AdapterVoltage": 20400,
            "Name": "96W USB-C Power Adapter"
        ]

        let snap = SmartBatteryParser.parse(
            smartBatteryProps: smartBattery,
            externalAdapterDetails: externalAdapter
        )

        #expect(snap.direction == .charged)
        #expect(snap.battery.chargePercent == 100)
        #expect(snap.battery.maxCapacityMAh == 5100)
        #expect(abs((snap.battery.healthPercent ?? 0) - 85.0) < 0.1)
        #expect(snap.adapter.maxWatts == 96.0)
    }

    @Test("Formats menu bar styles accurately")
    func menuBarFormatters() {
        let snap = PowerSnapshot(
            batteryWatts: 42.14,
            systemLoadWatts: 18.4,
            direction: .charging,
            isDrainingWhilePluggedIn: false,
            adapter: AdapterInfo(isConnected: true, maxWatts: 140),
            electrical: ElectricalInfo(),
            battery: BatteryHealthInfo(isInstalled: true, chargePercent: 84),
            thermalLevel: .nominal,
            isLowPowerMode: false
        )

        #expect(WattBarFormatters.menuBarText(for: snap, style: .compactWattage) == "+42.1W")
        #expect(WattBarFormatters.menuBarText(for: snap, style: .wattageAndAdapter) == "+42.1W / 140W")
        #expect(WattBarFormatters.menuBarText(for: snap, style: .percentAndWattage) == "84% · +42.1W")
        #expect(WattBarFormatters.menuBarText(for: snap, style: .systemLoad) == "18.4W")

        let dischargeSnap = PowerSnapshot(
            batteryWatts: -14.32,
            systemLoadWatts: 14.32,
            direction: .discharging,
            isDrainingWhilePluggedIn: false,
            adapter: AdapterInfo(isConnected: false),
            electrical: ElectricalInfo(),
            battery: BatteryHealthInfo(isInstalled: true, chargePercent: 62),
            thermalLevel: .nominal,
            isLowPowerMode: false
        )
        #expect(WattBarFormatters.menuBarText(for: dischargeSnap, style: .compactWattage) == "-14.3W")
    }
}
