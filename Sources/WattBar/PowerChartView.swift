import Charts
import SwiftUI
import WattBarCore

struct PowerChartView: View {
    let monitor: PowerMonitor
    @Bindable var uiState: PopoverUIState

    private var samples: [PowerSample] { monitor.history }
    private var hasSystemData: Bool { samples.contains { $0.systemLoadWatts != nil } }
    private var hasAdapterData: Bool { samples.contains { $0.adapterInputWatts != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LIVE POWER HISTORY")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 6) {
                    if hasSystemData {
                        seriesToggle(label: "Sys", color: .purple, isOn: $uiState.showSystemLoad)
                    }
                    if hasAdapterData {
                        seriesToggle(label: "In", color: .blue, isOn: $uiState.showAdapterIn)
                    }
                }
            }

            if samples.count < 2 {
                HStack {
                    Spacer()
                    Text("Collecting live power samples…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(height: 112)
            } else {
                Chart {
                    RuleMark(y: .value("Zero", 0))
                        .foregroundStyle(Color.secondary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                    ForEach(samples) { sample in
                        AreaMark(
                            x: .value("Time", sample.timestamp),
                            yStart: .value("Baseline", 0),
                            yEnd: .value("Battery W", sample.batteryWatts)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(batteryGradient)

                        LineMark(
                            x: .value("Time", sample.timestamp),
                            y: .value("Battery W", sample.batteryWatts),
                            series: .value("Series", "Battery")
                        )
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .foregroundStyle(batteryLineColor)

                        if uiState.showSystemLoad, let sys = sample.systemLoadWatts {
                            LineMark(
                                x: .value("Time", sample.timestamp),
                                y: .value("System W", sys),
                                series: .value("Series", "System")
                            )
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
                            .foregroundStyle(.purple.opacity(0.85))
                        }

                        if uiState.showAdapterIn, let input = sample.adapterInputWatts {
                            LineMark(
                                x: .value("Time", sample.timestamp),
                                y: .value("Adapter W", input),
                                series: .value("Series", "Adapter")
                            )
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                            .foregroundStyle(.blue.opacity(0.8))
                        }
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel {
                            if let watts = value.as(Double.self) {
                                Text("\(Int(watts.rounded()))W")
                                    .font(.system(size: 9.5))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, alignment: .trailing)
                            }
                        }
                    }
                }
                .chartLegend(.hidden)
                .frame(height: 112)
            }

            // Session Min / Avg / Peak strip
            HStack(spacing: 8) {
                statPill(
                    label: "Min",
                    value: monitor.sessionMinBatteryWatts.map { WattBarFormatters.signedWatts($0) } ?? "—"
                )
                statPill(
                    label: "Avg",
                    value: monitor.sessionAvgBatteryWatts.map { WattBarFormatters.signedWatts($0) } ?? "—"
                )
                statPill(
                    label: "Peak",
                    value: monitor.sessionMaxBatteryWatts.map { WattBarFormatters.signedWatts($0) } ?? "—"
                )
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var batteryLineColor: Color {
        monitor.snapshot.batteryWatts >= 0 ? .green : .orange
    }

    private var batteryGradient: LinearGradient {
        LinearGradient(
            colors: [batteryLineColor.opacity(0.28), batteryLineColor.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func seriesToggle(label: String, color: Color, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(isOn.wrappedValue ? color : color.opacity(0.25))
                    .frame(width: 6, height: 6)
                Text(label)
                    .font(.system(size: 10, weight: .medium))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(isOn.wrappedValue ? color.opacity(0.14) : Color.primary.opacity(0.04))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isOn.wrappedValue ? .primary : .secondary)
    }

    private func statPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
