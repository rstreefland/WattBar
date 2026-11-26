import Foundation
import IOKit
import IOKit.ps

public protocol PowerDataProvider: Sendable {
    func readSnapshot() -> PowerSnapshot
}

/// Live macOS hardware power reader backed by IOKit (`AppleSmartBattery`, `IOPSCopyExternalPowerAdapterDetails`,
/// and `IOPSCopyPowerSourcesInfo`) plus `ProcessInfo` thermal and Low Power Mode state.
public struct IOKitPowerProvider: PowerDataProvider {
    public init() {}

    public func readSnapshot() -> PowerSnapshot {
        let smartBatteryProps = readSmartBatteryProperties()
        let externalAdapter = readExternalAdapterDetails()
        let powerSourceDesc = readPrimaryPowerSource()

        let thermalLevel = Self.currentThermalLevel()
        let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        return SmartBatteryParser.parse(
            smartBatteryProps: smartBatteryProps,
            externalAdapterDetails: externalAdapter,
            powerSourceDesc: powerSourceDesc,
            thermalLevel: thermalLevel,
            isLowPowerMode: isLowPowerMode,
            timestamp: Date()
        )
    }

    private func readSmartBatteryProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSmartBattery")
        )
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return dict
    }

    private func readExternalAdapterDetails() -> [String: Any]? {
        guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return details
    }

    private func readPrimaryPowerSource() -> [String: Any]? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any] {
                return desc
            }
        }
        return nil
    }

    private static func currentThermalLevel() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }
}

/// Generates realistic, gently fluctuating telemetry for previewing the UI or running on desktop Macs without batteries.
public struct SimulatedPowerProvider: PowerDataProvider {
    public init() {}

    public func readSnapshot() -> PowerSnapshot {
        let now = Date()
        let t = now.timeIntervalSinceReferenceDate
        let wave = sin(t * 0.35)
        let micro = cos(t * 1.1) * 0.8

        let systemLoad = 19.4 + wave * 4.2 + micro
        let batteryWatts = 44.2 - wave * 2.5 + micro * 0.5
        let adapterInput = systemLoad + batteryWatts
        let adapterMax = 140.0
        let inputV = 28.0
        let inputA = adapterInput / inputV

        let packV = 12.48 + wave * 0.03
        let packA = batteryWatts / packV
        let cell1 = packV / 3.0 + 0.002
        let cell2 = packV / 3.0 - 0.001
        let cell3 = packV / 3.0 - 0.001

        return PowerSnapshot(
            timestamp: now,
            batteryWatts: batteryWatts,
            systemLoadWatts: systemLoad,
            isSystemLoadEstimated: false,
            direction: .charging,
            isDrainingWhilePluggedIn: false,
            adapter: AdapterInfo(
                isConnected: true,
                maxWatts: adapterMax,
                maxVoltageVolts: 28.0,
                maxCurrentAmps: 5.0,
                liveInputWatts: adapterInput,
                liveInputVoltageVolts: inputV,
                liveInputCurrentAmps: inputA,
                name: "140W USB-C Power Adapter",
                manufacturer: "Apple Inc.",
                descriptionText: "pd charger",
                familyDescription: "USB-C PD",
                adapterID: 0x1680,
                isWireless: false
            ),
            electrical: ElectricalInfo(
                voltageVolts: packV,
                instantCurrentAmps: packA,
                averageCurrentAmps: packA * 0.96,
                cellVoltagesVolts: [cell1, cell2, cell3],
                cRate: packA / 6.012,
                adapterLossWatts: 3.1
            ),
            battery: BatteryHealthInfo(
                isInstalled: true,
                chargePercent: 76,
                rawStateOfChargePercent: 74,
                currentCapacityMAh: 4570,
                maxCapacityMAh: 6012,
                designCapacityMAh: 6249,
                remainingEnergyWh: 4570.0 * packV / 1000.0,
                fullChargeEnergyWh: 6012.0 * packV / 1000.0,
                designEnergyWh: 6249.0 * packV / 1000.0,
                healthPercent: 96.2,
                cycleCount: 118,
                designCycleCount: 1000,
                temperatureCelsius: 31.4 + wave * 0.3,
                lifetimeMinTempCelsius: 14,
                lifetimeMaxTempCelsius: 41,
                totalOperatingHours: 4820,
                manufactureDate: SmartBatteryParser.decodeManufactureDate(((2024 - 1980) << 9) | (9 << 5) | 18),
                condition: "Normal",
                isCharging: true,
                isFullyCharged: false,
                timeToEmptyMinutes: nil,
                timeToFullMinutes: 34
            ),
            thermalLevel: .nominal,
            isLowPowerMode: false,
            isSimulated: true
        )
    }
}
