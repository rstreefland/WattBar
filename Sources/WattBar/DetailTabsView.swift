import SwiftUI
import WattBarCore

// MARK: - Overview Tab

struct OverviewTabView: View {
    let monitor: PowerMonitor
    let uiState: PopoverUIState
    private var snap: PowerSnapshot { monitor.snapshot }

    var body: some View {
        VStack(spacing: 10) {
            PowerChartView(monitor: monitor, uiState: uiState)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                MetricTile(
                    icon: "battery.100percent",
                    tint: .green,
                    title: "Charge Level",
                    value: snap.battery.chargePercent.map { "\($0)%" } ?? "—",
                    subtitle: snap.battery.rawStateOfChargePercent.map { "Raw hardware: \($0)%" } ?? (snap.battery.isFullyCharged ? "Fully charged" : nil)
                )

                MetricTile(
                    icon: "bolt.horizontal.fill",
                    tint: .blue,
                    title: "Stored Energy",
                    value: energySummary,
                    subtitle: snap.battery.designEnergyWh.map { String(format: "Design: %.1f Wh", $0) }
                )

                MetricTile(
                    icon: "thermometer.medium",
                    tint: tempTint,
                    title: "Battery Temp",
                    value: snap.battery.temperatureCelsius.map {
                        WattBarFormatters.temperature($0, unit: monitor.temperatureUnit)
                    } ?? "—",
                    subtitle: "Thermal: \(snap.thermalLevel.label)"
                )

                MetricTile(
                    icon: "gauge.with.needle",
                    tint: .purple,
                    title: "C-Rate",
                    value: snap.electrical.cRate.map { WattBarFormatters.cRate($0) } ?? "—",
                    subtitle: cRateHint
                )
            }
        }
    }

    private var energySummary: String {
        if let rem = snap.battery.remainingEnergyWh, let full = snap.battery.fullChargeEnergyWh {
            return String(format: "%.1f / %.1f Wh", rem, full)
        }
        if let rem = snap.battery.remainingEnergyWh {
            return String(format: "%.1f Wh", rem)
        }
        return "—"
    }

    private var tempTint: Color {
        guard let t = snap.battery.temperatureCelsius else { return .secondary }
        if t >= 42 { return .red }
        if t >= 36 { return .orange }
        return .teal
    }

    private var cRateHint: String? {
        guard let c = snap.electrical.cRate else { return nil }
        let mag = abs(c)
        if mag < 0.05 { return "Idle / trickling" }
        if mag < 0.35 { return "Gentle rate" }
        if mag < 0.75 { return "Moderate rate" }
        return "Fast / high load"
    }
}

// MARK: - Adapter & Electrical Tab

struct AdapterElectricalTabView: View {
    let monitor: PowerMonitor
    private var snap: PowerSnapshot { monitor.snapshot }

    var body: some View {
        VStack(spacing: 10) {
            // Adapter card
            SectionCard(title: "POWER ADAPTER", icon: "powerplug.fill", tint: .blue) {
                if snap.adapter.isConnected {
                    VStack(spacing: 6) {
                        KeyValueRow(
                            label: "Max Rated Power",
                            value: snap.adapter.maxWatts.map { WattBarFormatters.wholeWatts($0, spaceBeforeUnit: true) } ?? "Unknown",
                            emphasize: true
                        )
                        if let maxV = snap.adapter.maxVoltageVolts, let maxA = snap.adapter.maxCurrentAmps {
                            KeyValueRow(
                                label: "Negotiated Max Spec",
                                value: "\(WattBarFormatters.volts(maxV, decimals: 1)) × \(WattBarFormatters.amps(maxA))"
                            )
                        }
                        if let liveW = snap.effectiveAdapterInputWatts {
                            KeyValueRow(
                                label: "Live Wall Draw",
                                value: WattBarFormatters.unsignedWatts(liveW)
                            )
                        }
                        if let inV = snap.adapter.liveInputVoltageVolts, let inA = snap.adapter.liveInputCurrentAmps {
                            KeyValueRow(
                                label: "Live Input V × A",
                                value: "\(WattBarFormatters.volts(inV, decimals: 2)) × \(WattBarFormatters.amps(inA))"
                            )
                        }
                        if let headroom = snap.effectiveAdapterHeadroomWatts, let util = snap.effectiveAdapterUtilization {
                            KeyValueRow(
                                label: "Headroom",
                                value: "\(WattBarFormatters.unsignedWatts(headroom)) (\(Int(((1 - min(1, util)) * 100).rounded()))% free)"
                            )
                        }
                        if let loss = snap.electrical.adapterLossWatts, loss > 0.05 {
                            KeyValueRow(
                                label: "Conversion Loss",
                                value: WattBarFormatters.unsignedWatts(loss)
                            )
                        }
                        if let proto = snap.adapter.familyDescription {
                            KeyValueRow(label: "Protocol", value: proto)
                        }
                        if let name = snap.adapter.name {
                            KeyValueRow(label: "Adapter Name", value: name)
                        }
                        if let mfg = snap.adapter.manufacturer {
                            KeyValueRow(label: "Manufacturer", value: mfg)
                        }
                    }
                } else {
                    Text("No external power adapter connected.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            // Battery electrical card
            SectionCard(title: "BATTERY ELECTRICAL", icon: "waveform.path.ecg", tint: .orange) {
                VStack(spacing: 6) {
                    KeyValueRow(
                        label: "Pack Voltage",
                        value: snap.electrical.voltageVolts.map { WattBarFormatters.volts($0, decimals: 3) } ?? "—"
                    )
                    KeyValueRow(
                        label: "Instant Current",
                        value: snap.electrical.instantCurrentAmps.map { WattBarFormatters.amps($0, signed: true) } ?? "—"
                    )
                    if let avgA = snap.electrical.averageCurrentAmps {
                        KeyValueRow(
                            label: "Average Current",
                            value: WattBarFormatters.amps(avgA, signed: true)
                        )
                    }
                    KeyValueRow(
                        label: "C-Rate",
                        value: snap.electrical.cRate.map { WattBarFormatters.cRate($0) } ?? "—"
                    )
                }
            }

            // Per-cell voltages card (Apple Silicon & smart packs)
            if !snap.electrical.cellVoltagesVolts.isEmpty {
                SectionCard(title: "INDIVIDUAL CELL VOLTAGES", icon: "rectangle.split.3x1.fill", tint: .teal) {
                    VStack(spacing: 7) {
                        ForEach(Array(snap.electrical.cellVoltagesVolts.enumerated()), id: \.offset) { idx, volts in
                            HStack(spacing: 8) {
                                Text("Cell \(idx + 1)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, alignment: .leading)

                                // Typical Li-ion cell range: 3.0V – 4.35V
                                let normalized = min(1.0, max(0.0, (volts - 3.0) / 1.35))
                                ProgressView(value: normalized)
                                    .tint(.teal)

                                Text(WattBarFormatters.volts(volts, decimals: 3))
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .frame(width: 56, alignment: .trailing)
                            }
                        }

                        if let imbalance = snap.electrical.cellImbalanceMillivolts {
                            Divider().opacity(0.4)
                            KeyValueRow(
                                label: "Cell Imbalance (Δ)",
                                value: String(format: "%.0f mV (%@)", imbalance, imbalance < 25 ? "Balanced" : "Check")
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Battery Health Tab

struct BatteryHealthTabView: View {
    let monitor: PowerMonitor
    private var snap: PowerSnapshot { monitor.snapshot }

    var body: some View {
        VStack(spacing: 10) {
            // Health Hero Ring
            HStack(spacing: 14) {
                ZStack {
                    let ratio = min(1.0, max(0.0, (snap.battery.healthPercent ?? 0) / 100.0))
                    Circle()
                        .stroke(Color.primary.opacity(0.1), lineWidth: 7)
                    Circle()
                        .trim(from: 0, to: ratio)
                        .stroke(healthColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 1) {
                        Text(snap.battery.healthPercent.map { String(format: "%.1f%%", $0) } ?? "—")
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("Health")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 68, height: 68)

                VStack(alignment: .leading, spacing: 5) {
                    Text(snap.battery.condition ?? "Battery Status")
                        .font(.system(size: 13.5, weight: .semibold))

                    if let cycles = snap.battery.cycleCount {
                        let designCycles = snap.battery.designCycleCount ?? 1000
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("Cycle Count")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(cycles) / \(designCycles)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                            }
                            ProgressView(value: min(1.0, Double(cycles) / Double(max(1, designCycles))))
                                .tint(cycles > 800 ? .orange : .green)
                        }
                    }

                    if let mfg = snap.battery.manufactureDate {
                        Text("Manufactured \(mfg.formatted(date: .abbreviated, time: .omitted))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            // Capacities
            SectionCard(title: "CAPACITY", icon: "battery.100percent.bolt", tint: .green) {
                VStack(spacing: 6) {
                    if let cur = snap.battery.currentCapacityMAh {
                        KeyValueRow(
                            label: "Current Charge",
                            value: formatCapacity(mAh: cur, wh: snap.battery.remainingEnergyWh)
                        )
                    }
                    if let maxCap = snap.battery.maxCapacityMAh {
                        KeyValueRow(
                            label: "Full Charge Capacity",
                            value: formatCapacity(mAh: maxCap, wh: snap.battery.fullChargeEnergyWh)
                        )
                    }
                    if let design = snap.battery.designCapacityMAh {
                        KeyValueRow(
                            label: "Original Design",
                            value: formatCapacity(mAh: design, wh: snap.battery.designEnergyWh)
                        )
                    }
                }
            }

            // Thermals & Lifetime
            SectionCard(title: "THERMALS & LIFETIME", icon: "thermometer.sun.fill", tint: .orange) {
                VStack(spacing: 6) {
                    KeyValueRow(
                        label: "Battery Temperature",
                        value: snap.battery.temperatureCelsius.map {
                            WattBarFormatters.temperature($0, unit: monitor.temperatureUnit)
                        } ?? "—"
                    )
                    if let minT = snap.battery.lifetimeMinTempCelsius, let maxT = snap.battery.lifetimeMaxTempCelsius {
                        KeyValueRow(
                            label: "Lifetime Temp Range",
                            value: "\(WattBarFormatters.temperature(minT, unit: monitor.temperatureUnit)) – \(WattBarFormatters.temperature(maxT, unit: monitor.temperatureUnit))"
                        )
                    }
                    if let hours = snap.battery.totalOperatingHours {
                        let days = hours / 24
                        KeyValueRow(
                            label: "Operating Time",
                            value: "\(hours.formatted()) hrs (\(days)d)"
                        )
                    }
                    KeyValueRow(
                        label: "Low Power Mode",
                        value: snap.isLowPowerMode ? "Enabled" : "Off"
                    )
                    KeyValueRow(
                        label: "System Thermal State",
                        value: snap.thermalLevel.label
                    )
                }
            }
        }
    }

    private var healthColor: Color {
        guard let h = snap.battery.healthPercent else { return .secondary }
        if h >= 85 { return .green }
        if h >= 80 { return .yellow }
        return .orange
    }

    private func formatCapacity(mAh: Int, wh: Double?) -> String {
        if let wh {
            return String(format: "%d mAh (%.1f Wh)", mAh, wh)
        }
        return "\(mAh) mAh"
    }
}

// MARK: - Shared UI Components

struct MetricTile: View {
    let icon: String
    let tint: Color
    let title: String
    let value: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    let icon: String
    let tint: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct KeyValueRow: View {
    let label: String
    let value: String
    var emphasize: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11.5, weight: emphasize ? .bold : .medium))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
