import Foundation

public enum WattBarFormatters {
    /// Formats the menu bar status string according to the user's selected style.
    public static func menuBarText(for snapshot: PowerSnapshot, style: MenuBarStyle) -> String {
        switch style {
        case .compactWattage:
            if !snapshot.battery.isInstalled {
                if let sys = snapshot.systemLoadWatts {
                    return String(format: "%.1fW", sys)
                }
                if let maxW = snapshot.adapter.maxWatts {
                    return String(format: "%.0fW", maxW)
                }
                return "AC"
            }
            return signedWatts(snapshot.batteryWatts, decimals: 1, spaceBeforeUnit: false)

        case .wattageAndAdapter:
            let wStr = signedWatts(snapshot.batteryWatts, decimals: 1, spaceBeforeUnit: false)
            if snapshot.adapter.isConnected, let maxW = snapshot.adapter.maxWatts, maxW > 0 {
                return "\(wStr) / \(Int(maxW.rounded()))W"
            }
            return wStr

        case .percentAndWattage:
            let wStr = signedWatts(snapshot.batteryWatts, decimals: 1, spaceBeforeUnit: false)
            if let pct = snapshot.battery.chargePercent {
                return "\(pct)% · \(wStr)"
            }
            return wStr

        case .systemLoad:
            if let sys = snapshot.systemLoadWatts {
                return String(format: "%.1fW", sys)
            }
            return signedWatts(snapshot.batteryWatts, decimals: 1, spaceBeforeUnit: false)
        }
    }

    public static func signedWatts(_ watts: Double, decimals: Int = 1, spaceBeforeUnit: Bool = true) -> String {
        let unit = spaceBeforeUnit ? " W" : "W"
        if abs(watts) < 0.05 {
            return String(format: "%.\(decimals)f%@", 0.0, unit)
        }
        let sign = watts > 0 ? "+" : "-"
        return String(format: "%@%.\(decimals)f%@", sign, abs(watts), unit)
    }

    public static func unsignedWatts(_ watts: Double, decimals: Int = 1, spaceBeforeUnit: Bool = true) -> String {
        let unit = spaceBeforeUnit ? " W" : "W"
        return String(format: "%.\(decimals)f%@", max(0, watts), unit)
    }

    public static func wholeWatts(_ watts: Double, spaceBeforeUnit: Bool = false) -> String {
        let unit = spaceBeforeUnit ? " W" : "W"
        return "\(Int(watts.rounded()))\(unit)"
    }

    public static func volts(_ v: Double, decimals: Int = 2) -> String {
        String(format: "%.\(decimals)f V", v)
    }

    public static func amps(_ a: Double, signed: Bool = false) -> String {
        if signed {
            if abs(a) < 0.005 { return "0.00 A" }
            let sign = a > 0 ? "+" : "-"
            return String(format: "%@%.2f A", sign, abs(a))
        }
        return String(format: "%.2f A", abs(a))
    }

    public static func temperature(_ celsius: Double, unit: TemperatureUnit) -> String {
        switch unit {
        case .celsius:
            return String(format: "%.1f °C", celsius)
        case .fahrenheit:
            let f = celsius * 9.0 / 5.0 + 32.0
            return String(format: "%.1f °F", f)
        }
    }

    public static func duration(minutes: Int) -> String {
        guard minutes > 0 else { return "—" }
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        }
        return "\(mins)m"
    }

    public static func cRate(_ rate: Double) -> String {
        if abs(rate) < 0.005 { return "0.00 C" }
        let sign = rate > 0 ? "+" : "-"
        return String(format: "%@%.2f C", sign, abs(rate))
    }

    public static func exportJSON(snapshot: PowerSnapshot) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return string
    }
}
