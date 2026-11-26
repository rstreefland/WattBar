import Foundation

/// Pure parser that converts raw IOKit dictionaries (`AppleSmartBattery`, `IOPSCopyExternalPowerAdapterDetails`,
/// and `IOPSCopyPowerSourcesInfo`) into a strongly typed `PowerSnapshot`.
public enum SmartBatteryParser {
    public static func parse(
        smartBatteryProps: [String: Any]?,
        externalAdapterDetails: [String: Any]? = nil,
        powerSourceDesc: [String: Any]? = nil,
        thermalLevel: ThermalLevel = .nominal,
        isLowPowerMode: Bool = false,
        timestamp: Date = Date()
    ) -> PowerSnapshot {
        let props = smartBatteryProps ?? [:]
        let telemetry = props["PowerTelemetryData"] as? [String: Any]
        let batteryData = props["BatteryData"] as? [String: Any]
        let lifetimeData = batteryData?["LifetimeData"] as? [String: Any]
        let adapterDict = props["AdapterDetails"] as? [String: Any] ?? externalAdapterDetails

        let isBatteryInstalled = boolValue(props["BatteryInstalled"])
            ?? boolValue(powerSourceDesc?["Is Present"])
            ?? (!props.isEmpty)

        let isExternalConnected = boolValue(props["ExternalConnected"])
            ?? (stringValue(powerSourceDesc?["Power Source State"]) == "AC Power")
            || (adapterDict != nil && (intValue(adapterDict?["Watts"]) ?? 0) > 0)

        let isChargingFlag = boolValue(props["IsCharging"])
            ?? boolValue(powerSourceDesc?["Is Charging"])
            ?? false

        let isFullyCharged = boolValue(props["FullyCharged"])
            ?? (boolValue(powerSourceDesc?["Is Charged"]) ?? false)

        // Voltage in mV -> V
        let voltageMV = intValue(props["Voltage"])
            ?? intValue(batteryData?["Voltage"])
            ?? intValue(powerSourceDesc?["Voltage"])
        let voltageVolts = voltageMV.map { Double($0) / 1000.0 }

        // Signed Amperage in mA -> A.
        // Prefer InstantAmperage when key exists; IOKit often returns negative mA as unsigned 64-bit two's complement.
        let instantAmperageMA = signedInt64Value(props["InstantAmperage"])
            ?? signedInt64Value(props["Amperage"])
            ?? signedInt64Value(powerSourceDesc?["Current"])
        let averageAmperageMA = signedInt64Value(props["Amperage"])

        let instantCurrentAmps = instantAmperageMA.map { Double($0) / 1000.0 }
        let averageCurrentAmps = averageAmperageMA.map { Double($0) / 1000.0 }

        // Battery Wattage: prefer direct V * I, fallback to PowerTelemetryData.BatteryPower (mW).
        let rawBatteryWatts: Double
        if let v = voltageVolts, let a = instantCurrentAmps {
            rawBatteryWatts = v * a
        } else if let battPowerMW = signedInt64Value(telemetry?["BatteryPower"]) {
            rawBatteryWatts = Double(battPowerMW) / 1000.0
        } else {
            rawBatteryWatts = 0.0
        }
        // Clean tiny -0.0 noise
        let batteryWatts = abs(rawBatteryWatts) < 0.05 ? 0.0 : rawBatteryWatts

        // Apple Silicon PowerTelemetryData (in mW / mV / mA)
        let systemPowerInW = intValue(telemetry?["SystemPowerIn"]).map { Double($0) / 1000.0 }
        let systemVoltageInV = intValue(telemetry?["SystemVoltageIn"]).map { Double($0) / 1000.0 }
        let systemCurrentInA = intValue(telemetry?["SystemCurrentIn"]).map { Double($0) / 1000.0 }
        let adapterLossW = intValue(telemetry?["AdapterEfficiencyLoss"]).map { Double($0) / 1000.0 }

        // Derive live adapter input watts from SystemPowerIn, or SystemVoltageIn * SystemCurrentIn if available.
        let liveAdapterInputW: Double?
        if let pin = systemPowerInW, isExternalConnected {
            liveAdapterInputW = max(0, pin)
        } else if isExternalConnected, let vin = systemVoltageInV, let iin = systemCurrentInA, vin > 0 {
            liveAdapterInputW = max(0, vin * iin)
        } else {
            liveAdapterInputW = nil
        }

        // System Load (Watts): prefer PowerTelemetryData.SystemLoad (mW).
        // Fallbacks: on battery -> abs(batteryWatts); on AC with liveInput -> max(0, liveInput - batteryWatts).
        let systemLoadWatts: Double?
        let isSystemLoadEstimated: Bool
        if let rawSysLoadMW = intValue(telemetry?["SystemLoad"]), rawSysLoadMW >= 0 {
            systemLoadWatts = Double(rawSysLoadMW) / 1000.0
            isSystemLoadEstimated = false
        } else if !isExternalConnected && isBatteryInstalled {
            systemLoadWatts = max(0, -batteryWatts)
            isSystemLoadEstimated = true
        } else if let inputW = liveAdapterInputW {
            systemLoadWatts = max(0, inputW - batteryWatts)
            isSystemLoadEstimated = true
        } else {
            systemLoadWatts = nil
            isSystemLoadEstimated = true
        }

        // Adapter rated capabilities
        let adapterVoltageV = intValue(adapterDict?["AdapterVoltage"]).map { Double($0) / 1000.0 }
            ?? intValue(externalAdapterDetails?["AdapterVoltage"]).map { Double($0) / 1000.0 }
        let adapterCurrentA = intValue(adapterDict?["Current"]).map { Double($0) / 1000.0 }
            ?? intValue(externalAdapterDetails?["Current"]).map { Double($0) / 1000.0 }

        var adapterMaxWatts = doubleValue(adapterDict?["Watts"])
            ?? doubleValue(externalAdapterDetails?["Watts"])
        if (adapterMaxWatts == nil || adapterMaxWatts == 0),
           let maxV = adapterVoltageV, let maxA = adapterCurrentA, maxV > 0, maxA > 0 {
            adapterMaxWatts = (maxV * maxA).rounded()
        }

        let familyCode = intValue(adapterDict?["FamilyCode"]) ?? intValue(externalAdapterDetails?["FamilyCode"])
        let adapterName = nonEmptyString(adapterDict?["Name"]) ?? nonEmptyString(externalAdapterDetails?["Name"])
        let adapterManufacturer = nonEmptyString(adapterDict?["Manufacturer"])
            ?? nonEmptyString(externalAdapterDetails?["Manufacturer"])
        let adapterDesc = nonEmptyString(adapterDict?["Description"])
            ?? nonEmptyString(externalAdapterDetails?["Description"])
        let adapterID = intValue(adapterDict?["AdapterID"]) ?? intValue(externalAdapterDetails?["AdapterID"])
        let isWireless = boolValue(adapterDict?["IsWireless"]) ?? false

        let adapterInfo = AdapterInfo(
            isConnected: isExternalConnected,
            maxWatts: isExternalConnected ? adapterMaxWatts : nil,
            maxVoltageVolts: isExternalConnected ? adapterVoltageV : nil,
            maxCurrentAmps: isExternalConnected ? adapterCurrentA : nil,
            liveInputWatts: liveAdapterInputW,
            liveInputVoltageVolts: isExternalConnected ? systemVoltageInV : nil,
            liveInputCurrentAmps: isExternalConnected ? systemCurrentInA : nil,
            name: isExternalConnected ? adapterName : nil,
            manufacturer: isExternalConnected ? adapterManufacturer : nil,
            descriptionText: isExternalConnected ? adapterDesc : nil,
            familyDescription: isExternalConnected ? decodeAdapterFamily(code: familyCode, description: adapterDesc) : nil,
            adapterID: isExternalConnected ? adapterID : nil,
            isWireless: isExternalConnected ? isWireless : false
        )

        // Capacities (handle Apple Silicon raw mAh vs Intel mAh vs percentage CurrentCapacity/MaxCapacity)
        let designCapacityMAh = intValue(props["DesignCapacity"])
            ?? intValue(powerSourceDesc?["DesignCapacity"])

        let rawCurrentCap = intValue(props["AppleRawCurrentCapacity"])
        let rawMaxCap = intValue(props["AppleRawMaxCapacity"])
            ?? intValue(props["NominalChargeCapacity"])

        let legacyCurrentCap = intValue(props["CurrentCapacity"])
        let legacyMaxCap = intValue(props["MaxCapacity"])

        let currentCapacityMAh: Int?
        let maxCapacityMAh: Int?
        if let rc = rawCurrentCap, let rm = rawMaxCap, rm > 100 {
            currentCapacityMAh = rc
            maxCapacityMAh = rm
        } else if let lm = legacyMaxCap, lm > 100 {
            currentCapacityMAh = legacyCurrentCap
            maxCapacityMAh = lm
        } else {
            currentCapacityMAh = rawCurrentCap
            maxCapacityMAh = rawMaxCap
        }

        // Displayed macOS charge percentage
        let chargePercent: Int?
        if let psCur = intValue(powerSourceDesc?["Current Capacity"]),
           let psMax = intValue(powerSourceDesc?["Max Capacity"]),
           psMax > 0 {
            chargePercent = min(100, max(0, Int((Double(psCur) / Double(psMax) * 100.0).rounded())))
        } else if let lc = legacyCurrentCap, let lm = legacyMaxCap, lm == 100 {
            chargePercent = min(100, max(0, lc))
        } else if let cur = currentCapacityMAh, let maxCap = maxCapacityMAh, maxCap > 0 {
            chargePercent = min(100, max(0, Int((Double(cur) / Double(maxCap) * 100.0).rounded())))
        } else {
            chargePercent = nil
        }

        let rawSoC = intValue(batteryData?["StateOfCharge"])

        // Health %
        let healthPercent: Double?
        if let maxCap = maxCapacityMAh, let designCap = designCapacityMAh, designCap > 0 {
            healthPercent = (Double(maxCap) / Double(designCap)) * 100.0
        } else {
            healthPercent = nil
        }

        // Energy in Watt-hours (using pack voltage, or nominal 11.4V if pack voltage absent)
        let refVoltage = voltageVolts ?? 11.4
        let remainingWh = currentCapacityMAh.map { Double($0) * refVoltage / 1000.0 }
        let fullChargeWh = maxCapacityMAh.map { Double($0) * refVoltage / 1000.0 }
        let designWh = designCapacityMAh.map { Double($0) * refVoltage / 1000.0 }

        // Per-cell voltages (mV -> V)
        let cellVoltagesVolts: [Double]
        if let rawCells = batteryData?["CellVoltage"] as? [NSNumber] {
            cellVoltagesVolts = rawCells.compactMap { num in
                let mv = num.intValue
                return mv > 0 ? Double(mv) / 1000.0 : nil
            }
        } else if let rawCells = batteryData?["CellVoltage"] as? [Int] {
            cellVoltagesVolts = rawCells.filter { $0 > 0 }.map { Double($0) / 1000.0 }
        } else {
            cellVoltagesVolts = []
        }

        // C-Rate = |Amperage_mA| / MaxCapacity_mAh (signed to show charge vs discharge)
        let cRate: Double?
        if let instMA = instantAmperageMA, let maxCap = maxCapacityMAh, maxCap > 0 {
            cRate = Double(instMA) / Double(maxCap)
        } else {
            cRate = nil
        }

        let electricalInfo = ElectricalInfo(
            voltageVolts: voltageVolts,
            instantCurrentAmps: instantCurrentAmps,
            averageCurrentAmps: averageCurrentAmps,
            cellVoltagesVolts: cellVoltagesVolts,
            cRate: cRate,
            adapterLossWatts: adapterLossW
        )

        // Temperature: AppleSmartBattery `Temperature` and `VirtualTemperature` are centi-Celsius (raw / 100.0)
        let tempC: Double?
        if let rawTemp = intValue(props["Temperature"]), rawTemp > 0 {
            tempC = Double(rawTemp) / 100.0
        } else if let rawVTemp = intValue(props["VirtualTemperature"]), rawVTemp > 0 {
            tempC = Double(rawVTemp) / 100.0
        } else {
            tempC = nil
        }

        let lifeMinTemp = intValue(lifetimeData?["MinimumTemperature"]).map { Double($0) }
        let lifeMaxTemp = intValue(lifetimeData?["MaximumTemperature"]).map { Double($0) }
        let operatingHours = intValue(lifetimeData?["TotalOperatingTime"])

        let cycleCount = intValue(props["CycleCount"]) ?? intValue(batteryData?["CycleCount"])
        let designCycleCount = intValue(props["DesignCycleCount9C"]) ?? (isBatteryInstalled ? 1000 : nil)

        // Manufacture date bitfield: (year - 1980) << 9 | month << 5 | day
        let mfgDate = decodeManufactureDate(
            intValue(batteryData?["ManufactureDate"]) ?? intValue(props["ManufactureDate"])
        )

        // Time remaining estimates (65535 means calculating / unknown)
        let rawTimeToEmpty = intValue(powerSourceDesc?["Time to Empty"])
            ?? intValue(props["AvgTimeToEmpty"])
            ?? intValue(props["TimeRemaining"])
        let timeToEmpty = sanitizeMinutes(rawTimeToEmpty)

        let rawTimeToFull = intValue(powerSourceDesc?["Time to Full Charge"])
            ?? intValue(props["AvgTimeToFull"])
        let timeToFull = sanitizeMinutes(rawTimeToFull)

        let condition = nonEmptyString(powerSourceDesc?["BatteryHealth"])
            ?? deriveCondition(healthPercent: healthPercent)

        let batteryHealth = BatteryHealthInfo(
            isInstalled: isBatteryInstalled,
            chargePercent: chargePercent,
            rawStateOfChargePercent: rawSoC,
            currentCapacityMAh: currentCapacityMAh,
            maxCapacityMAh: maxCapacityMAh,
            designCapacityMAh: designCapacityMAh,
            remainingEnergyWh: remainingWh,
            fullChargeEnergyWh: fullChargeWh,
            designEnergyWh: designWh,
            healthPercent: healthPercent,
            cycleCount: cycleCount,
            designCycleCount: designCycleCount,
            temperatureCelsius: tempC,
            lifetimeMinTempCelsius: lifeMinTemp,
            lifetimeMaxTempCelsius: lifeMaxTemp,
            totalOperatingHours: operatingHours,
            manufactureDate: mfgDate,
            condition: condition,
            isCharging: isChargingFlag,
            isFullyCharged: isFullyCharged,
            timeToEmptyMinutes: (!isExternalConnected || batteryWatts < -0.5) ? timeToEmpty : nil,
            timeToFullMinutes: (isChargingFlag && batteryWatts > 0.5) ? timeToFull : nil
        )

        // Determine power direction & net-drain-on-AC warning
        let isDrainingWhilePluggedIn = isExternalConnected && isBatteryInstalled && batteryWatts < -0.5

        let direction: PowerDirection
        if !isBatteryInstalled {
            direction = .desktopAC
        } else if batteryWatts > 0.5 || (isChargingFlag && batteryWatts >= 0.1) {
            direction = .charging
        } else if batteryWatts < -0.5 {
            direction = .discharging
        } else if isExternalConnected {
            direction = (isFullyCharged || (chargePercent ?? 0) >= 99) ? .charged : .holdingOnAC
        } else {
            direction = .discharging
        }

        return PowerSnapshot(
            timestamp: timestamp,
            batteryWatts: batteryWatts,
            systemLoadWatts: systemLoadWatts,
            isSystemLoadEstimated: isSystemLoadEstimated,
            direction: direction,
            isDrainingWhilePluggedIn: isDrainingWhilePluggedIn,
            adapter: adapterInfo,
            electrical: electricalInfo,
            battery: batteryHealth,
            thermalLevel: thermalLevel,
            isLowPowerMode: isLowPowerMode,
            isSimulated: false
        )
    }

    // MARK: - Helpers

    public static func decodeManufactureDate(_ raw: Int?) -> Date? {
        guard let raw, raw > 0 else { return nil }
        let day = raw & 0x1F
        let month = (raw >> 5) & 0x0F
        let year = ((raw >> 9) & 0x7F) + 1980
        guard (1...31).contains(day), (1...12).contains(month), (2000...2099).contains(year) else {
            return nil
        }
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        return comps.date
    }

    public static func decodeAdapterFamily(code: Int?, description: String?) -> String? {
        if let desc = description?.lowercased() {
            if desc.contains("pd") { return "USB-C PD" }
            if desc.contains("magsafe") { return "MagSafe" }
            if desc.contains("usb") { return "USB Host" }
            if desc.contains("wireless") { return "Wireless" }
        }
        guard let code else { return nil }
        // Known Apple IOKit FamilyCode masks (e.g. 0xe000400a = USB-C PD, 0xe0004000 = MagSafe/AC)
        let low = code & 0xFFFF
        switch low {
        case 0x400A, 0x400B, 0x400C:
            return "USB-C PD"
        case 0x4000, 0x4001, 0x4002:
            return "AC / MagSafe"
        case 0x4003, 0x4004, 0x4005:
            return "USB Power"
        default:
            return String(format: "0x%X", code)
        }
    }

    private static func deriveCondition(healthPercent: Double?) -> String? {
        guard let healthPercent else { return nil }
        if healthPercent >= 80 { return "Normal" }
        return "Service Recommended"
    }

    private static func sanitizeMinutes(_ raw: Int?) -> Int? {
        guard let raw, raw > 0, raw < 60_000 else { return nil }
        return raw
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let n = value as? Int { return n }
        if let n = value as? NSNumber { return n.intValue }
        return nil
    }

    private static func signedInt64Value(_ value: Any?) -> Int64? {
        if let n = value as? Int64 { return n }
        if let n = value as? Int { return Int64(n) }
        if let n = value as? UInt64 { return Int64(bitPattern: n) }
        if let n = value as? NSNumber {
            return Int64(bitPattern: n.uint64Value)
        }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let n = value as? NSNumber { return n.doubleValue }
        return nil
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        return nil
    }

    private static func stringValue(_ value: Any?) -> String? {
        value as? String
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            return nil
        }
        return s
    }
}
