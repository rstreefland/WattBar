import Foundation

public enum PowerDirection: String, Codable, Sendable, Equatable {
    case charging
    case discharging
    case holdingOnAC
    case charged
    case desktopAC
}

public enum ThermalLevel: String, Codable, Sendable, Equatable {
    case nominal
    case fair
    case serious
    case critical

    public var label: String {
        switch self {
        case .nominal: "Nominal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Throttling"
        }
    }
}

public enum MenuBarStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case compactWattage
    case wattageAndAdapter
    case percentAndWattage
    case systemLoad

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compactWattage: "Compact Wattage"
        case .wattageAndAdapter: "Wattage / Adapter Max"
        case .percentAndWattage: "Battery % · Wattage"
        case .systemLoad: "System Draw"
        }
    }

    public var exampleText: String {
        switch self {
        case .compactWattage: "+42.1W"
        case .wattageAndAdapter: "+42.1W / 140W"
        case .percentAndWattage: "84% · +42.1W"
        case .systemLoad: "18.4W"
        }
    }
}

public enum TemperatureUnit: String, CaseIterable, Identifiable, Codable, Sendable {
    case celsius
    case fahrenheit

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .celsius: "°C"
        case .fahrenheit: "°F"
        }
    }
}

public struct AdapterInfo: Codable, Sendable, Equatable {
    public let isConnected: Bool
    /// Maximum rated power the connected adapter advertises (Watts).
    public let maxWatts: Double?
    /// Negotiated max adapter voltage (Volts).
    public let maxVoltageVolts: Double?
    /// Negotiated max adapter current (Amps).
    public let maxCurrentAmps: Double?
    /// Real-time input power entering the Mac from the adapter (Watts), if exposed by Apple Silicon telemetry.
    public let liveInputWatts: Double?
    /// Real-time input voltage from the adapter (Volts).
    public let liveInputVoltageVolts: Double?
    /// Real-time input current from the adapter (Amps).
    public let liveInputCurrentAmps: Double?
    public let name: String?
    public let manufacturer: String?
    public let descriptionText: String?
    public let familyDescription: String?
    public let adapterID: Int?
    public let isWireless: Bool

    public init(
        isConnected: Bool,
        maxWatts: Double? = nil,
        maxVoltageVolts: Double? = nil,
        maxCurrentAmps: Double? = nil,
        liveInputWatts: Double? = nil,
        liveInputVoltageVolts: Double? = nil,
        liveInputCurrentAmps: Double? = nil,
        name: String? = nil,
        manufacturer: String? = nil,
        descriptionText: String? = nil,
        familyDescription: String? = nil,
        adapterID: Int? = nil,
        isWireless: Bool = false
    ) {
        self.isConnected = isConnected
        self.maxWatts = maxWatts
        self.maxVoltageVolts = maxVoltageVolts
        self.maxCurrentAmps = maxCurrentAmps
        self.liveInputWatts = liveInputWatts
        self.liveInputVoltageVolts = liveInputVoltageVolts
        self.liveInputCurrentAmps = liveInputCurrentAmps
        self.name = name
        self.manufacturer = manufacturer
        self.descriptionText = descriptionText
        self.familyDescription = familyDescription
        self.adapterID = adapterID
        self.isWireless = isWireless
    }

    /// Fraction (0...1+) of adapter rated power currently being drawn.
    public var utilizationRatio: Double? {
        guard let maxW = maxWatts, maxW > 0, let liveW = liveInputWatts else { return nil }
        return max(0, liveW / maxW)
    }

    /// Unused power headroom remaining on the connected adapter (Watts).
    public var headroomWatts: Double? {
        guard let maxW = maxWatts, let liveW = liveInputWatts else { return nil }
        return max(0, maxW - liveW)
    }
}

public struct ElectricalInfo: Codable, Sendable, Equatable {
    /// Pack voltage in Volts.
    public let voltageVolts: Double?
    /// Instantaneous signed current in Amps (+ charging, - discharging).
    public let instantCurrentAmps: Double?
    /// Smoothed/average signed current in Amps, if distinct from instant.
    public let averageCurrentAmps: Double?
    /// Individual cell voltages in Volts (e.g. 3 or 4 cells in series).
    public let cellVoltagesVolts: [Double]
    /// C-rate (charge/discharge current divided by full capacity).
    public let cRate: Double?
    /// Adapter efficiency loss in Watts, if reported.
    public let adapterLossWatts: Double?

    public init(
        voltageVolts: Double? = nil,
        instantCurrentAmps: Double? = nil,
        averageCurrentAmps: Double? = nil,
        cellVoltagesVolts: [Double] = [],
        cRate: Double? = nil,
        adapterLossWatts: Double? = nil
    ) {
        self.voltageVolts = voltageVolts
        self.instantCurrentAmps = instantCurrentAmps
        self.averageCurrentAmps = averageCurrentAmps
        self.cellVoltagesVolts = cellVoltagesVolts
        self.cRate = cRate
        self.adapterLossWatts = adapterLossWatts
    }

    /// Max minus min cell voltage in millivolts.
    public var cellImbalanceMillivolts: Double? {
        guard cellVoltagesVolts.count >= 2,
              let minV = cellVoltagesVolts.min(),
              let maxV = cellVoltagesVolts.max() else {
            return nil
        }
        return (maxV - minV) * 1000.0
    }
}

public struct BatteryHealthInfo: Codable, Sendable, Equatable {
    public let isInstalled: Bool
    /// Displayed macOS charge percentage (0-100).
    public let chargePercent: Int?
    /// Raw hardware State of Charge percentage (0-100), if exposed.
    public let rawStateOfChargePercent: Int?
    public let currentCapacityMAh: Int?
    public let maxCapacityMAh: Int?
    public let designCapacityMAh: Int?
    public let remainingEnergyWh: Double?
    public let fullChargeEnergyWh: Double?
    public let designEnergyWh: Double?
    /// Max capacity / design capacity as percentage (e.g. 94.2).
    public let healthPercent: Double?
    public let cycleCount: Int?
    public let designCycleCount: Int?
    /// Battery pack temperature in Celsius.
    public let temperatureCelsius: Double?
    public let lifetimeMinTempCelsius: Double?
    public let lifetimeMaxTempCelsius: Double?
    public let totalOperatingHours: Int?
    public let manufactureDate: Date?
    public let condition: String?
    public let isCharging: Bool
    public let isFullyCharged: Bool
    public let timeToEmptyMinutes: Int?
    public let timeToFullMinutes: Int?

    public init(
        isInstalled: Bool,
        chargePercent: Int? = nil,
        rawStateOfChargePercent: Int? = nil,
        currentCapacityMAh: Int? = nil,
        maxCapacityMAh: Int? = nil,
        designCapacityMAh: Int? = nil,
        remainingEnergyWh: Double? = nil,
        fullChargeEnergyWh: Double? = nil,
        designEnergyWh: Double? = nil,
        healthPercent: Double? = nil,
        cycleCount: Int? = nil,
        designCycleCount: Int? = nil,
        temperatureCelsius: Double? = nil,
        lifetimeMinTempCelsius: Double? = nil,
        lifetimeMaxTempCelsius: Double? = nil,
        totalOperatingHours: Int? = nil,
        manufactureDate: Date? = nil,
        condition: String? = nil,
        isCharging: Bool = false,
        isFullyCharged: Bool = false,
        timeToEmptyMinutes: Int? = nil,
        timeToFullMinutes: Int? = nil
    ) {
        self.isInstalled = isInstalled
        self.chargePercent = chargePercent
        self.rawStateOfChargePercent = rawStateOfChargePercent
        self.currentCapacityMAh = currentCapacityMAh
        self.maxCapacityMAh = maxCapacityMAh
        self.designCapacityMAh = designCapacityMAh
        self.remainingEnergyWh = remainingEnergyWh
        self.fullChargeEnergyWh = fullChargeEnergyWh
        self.designEnergyWh = designEnergyWh
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.temperatureCelsius = temperatureCelsius
        self.lifetimeMinTempCelsius = lifetimeMinTempCelsius
        self.lifetimeMaxTempCelsius = lifetimeMaxTempCelsius
        self.totalOperatingHours = totalOperatingHours
        self.manufactureDate = manufactureDate
        self.condition = condition
        self.isCharging = isCharging
        self.isFullyCharged = isFullyCharged
        self.timeToEmptyMinutes = timeToEmptyMinutes
        self.timeToFullMinutes = timeToFullMinutes
    }
}

public struct PowerSnapshot: Codable, Sendable, Equatable {
    public let timestamp: Date
    /// Signed battery power in Watts: positive (+) = charging, negative (-) = discharging, ~0 = holding.
    public let batteryWatts: Double
    /// Total Mac system power draw in Watts (CPU/GPU/Display/Peripherals).
    public let systemLoadWatts: Double?
    /// Whether system load came directly from hardware telemetry or was derived.
    public let isSystemLoadEstimated: Bool
    public let direction: PowerDirection
    /// True when plugged into an AC adapter, yet system load exceeds adapter delivery so the battery is draining.
    public let isDrainingWhilePluggedIn: Bool
    public let adapter: AdapterInfo
    public let electrical: ElectricalInfo
    public let battery: BatteryHealthInfo
    public let thermalLevel: ThermalLevel
    public let isLowPowerMode: Bool
    public let isSimulated: Bool

    public init(
        timestamp: Date = Date(),
        batteryWatts: Double,
        systemLoadWatts: Double?,
        isSystemLoadEstimated: Bool = false,
        direction: PowerDirection,
        isDrainingWhilePluggedIn: Bool,
        adapter: AdapterInfo,
        electrical: ElectricalInfo,
        battery: BatteryHealthInfo,
        thermalLevel: ThermalLevel,
        isLowPowerMode: Bool,
        isSimulated: Bool = false
    ) {
        self.timestamp = timestamp
        self.batteryWatts = batteryWatts
        self.systemLoadWatts = systemLoadWatts
        self.isSystemLoadEstimated = isSystemLoadEstimated
        self.direction = direction
        self.isDrainingWhilePluggedIn = isDrainingWhilePluggedIn
        self.adapter = adapter
        self.electrical = electrical
        self.battery = battery
        self.thermalLevel = thermalLevel
        self.isLowPowerMode = isLowPowerMode
        self.isSimulated = isSimulated
    }

    /// Best-available estimate of power entering the Mac from the wall/adapter.
    public var effectiveAdapterInputWatts: Double? {
        guard adapter.isConnected else { return nil }
        if let live = adapter.liveInputWatts {
            return live
        }
        if let sys = systemLoadWatts {
            return max(0, sys + batteryWatts)
        }
        return nil
    }

    public var effectiveAdapterUtilization: Double? {
        guard let maxW = adapter.maxWatts, maxW > 0, let inputW = effectiveAdapterInputWatts else {
            return nil
        }
        return max(0, inputW / maxW)
    }

    public var effectiveAdapterHeadroomWatts: Double? {
        guard let maxW = adapter.maxWatts, let inputW = effectiveAdapterInputWatts else {
            return nil
        }
        return max(0, maxW - inputW)
    }
}

public struct PowerSample: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let batteryWatts: Double
    public let systemLoadWatts: Double?
    public let adapterInputWatts: Double?

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        batteryWatts: Double,
        systemLoadWatts: Double?,
        adapterInputWatts: Double?
    ) {
        self.id = id
        self.timestamp = timestamp
        self.batteryWatts = batteryWatts
        self.systemLoadWatts = systemLoadWatts
        self.adapterInputWatts = adapterInputWatts
    }
}
