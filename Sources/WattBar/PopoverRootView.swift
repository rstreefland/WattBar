import Observation
import SwiftUI
import WattBarCore

enum PopoverTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case electrical = "Adapter & Cells"
    case health = "Health"

    var id: String { rawValue }
}

@MainActor
@Observable
final class PopoverUIState {
    var selectedTab: PopoverTab = .overview
    var showingSettings = false
    var copiedFeedback = false
    var showSystemLoad = true
    var showAdapterIn = false
    var launchAtLogin = LaunchAtLoginHelper.isEnabled
    var launchError: String?
}

struct PopoverRootView: View {
    let monitor: PowerMonitor
    @Bindable var uiState: PopoverUIState
    let onCopyJSON: () -> Void
    let onQuit: () -> Void

    private var snap: PowerSnapshot { monitor.snapshot }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.5)

            if uiState.showingSettings {
                SettingsView(
                    monitor: monitor,
                    uiState: uiState,
                    onCopyJSON: triggerCopyJSON,
                    onDone: { uiState.showingSettings = false },
                    onQuit: onQuit
                )
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        heroPowerCard
                        if snap.isDrainingWhilePluggedIn {
                            netDrainWarningBanner
                        }
                        powerFlowBar

                        SegmentedControl(
                            items: PopoverTab.allCases,
                            selection: $uiState.selectedTab,
                            title: { $0.rawValue }
                        )

                        switch uiState.selectedTab {
                        case .overview:
                            OverviewTabView(monitor: monitor, uiState: uiState)
                        case .electrical:
                            AdapterElectricalTabView(monitor: monitor)
                        case .health:
                            BatteryHealthTabView(monitor: monitor)
                        }
                    }
                    .padding(14)
                    .frame(width: 368, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 368, height: 530, alignment: .topLeading)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(accentColor)

            Text("WattBar")
                .font(.system(size: 13.5, weight: .semibold))

            if snap.isSimulated {
                Text("DEMO")
                    .font(.system(size: 9.5, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.purple.opacity(0.2))
                    .foregroundStyle(.purple)
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                monitor.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Refresh now")

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    uiState.showingSettings.toggle()
                }
            } label: {
                Image(systemName: uiState.showingSettings ? "xmark.circle.fill" : "gearshape.fill")
                    .font(.system(size: 12.5, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(uiState.showingSettings ? .primary : .secondary)
            .help(uiState.showingSettings ? "Back to dashboard" : "Settings")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Quit WattBar")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Hero Card

    private var heroPowerCard: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 7, height: 7)
                    Text(directionLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accentColor)
                }

                Text(WattBarFormatters.signedWatts(snap.batteryWatts, decimals: 1, spaceBeforeUnit: true))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(heroSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if snap.adapter.isConnected {
                adapterMaxBadge
            } else {
                batteryBadge
            }
        }
        .padding(12)
        .background(cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accentColor.opacity(0.22), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var adapterMaxBadge: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("ADAPTER MAX")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)

            if let maxW = snap.adapter.maxWatts, maxW > 0 {
                Text(WattBarFormatters.wholeWatts(maxW, spaceBeforeUnit: false))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            } else {
                Text("AC")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
            }

            if let maxV = snap.adapter.maxVoltageVolts, let maxA = snap.adapter.maxCurrentAmps {
                Text(String(format: "%.0fV · %.1fA", maxV, maxA))
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else if let proto = snap.adapter.familyDescription {
                Text(proto)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            if let util = snap.effectiveAdapterUtilization {
                VStack(alignment: .trailing, spacing: 2) {
                    ProgressView(value: min(1.0, util))
                        .tint(util > 0.9 ? .orange : .blue)
                        .frame(width: 82)
                    Text("\(Int((util * 100).rounded()))% load")
                        .font(.system(size: 9.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var batteryBadge: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("ON BATTERY")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)

            if let pct = snap.battery.chargePercent {
                Text("\(pct)%")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
            } else {
                Text("—")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
            }

            if let mins = snap.battery.timeToEmptyMinutes {
                Text("\(WattBarFormatters.duration(minutes: mins)) left")
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text("Calculating…")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var netDrainWarningBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("System load exceeds adapter output — battery is draining while plugged in.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(9)
        .background(Color.orange.opacity(0.14))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: - Power Flow Bar (Adapter -> System + Battery)

    private var powerFlowBar: some View {
        HStack(spacing: 6) {
            if snap.adapter.isConnected {
                flowNode(
                    icon: "powerplug.fill",
                    title: "Wall In",
                    value: snap.effectiveAdapterInputWatts.map { WattBarFormatters.unsignedWatts($0) } ?? "—",
                    subtext: snap.adapter.maxWatts.map { "of \(WattBarFormatters.wholeWatts($0))" },
                    tint: .blue
                )
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.tertiary)
            }

            flowNode(
                icon: "cpu",
                title: snap.isSystemLoadEstimated ? "System ~" : "System",
                value: snap.systemLoadWatts.map { WattBarFormatters.unsignedWatts($0) } ?? "—",
                subtext: snap.isLowPowerMode ? "Low Power" : snap.thermalLevel.label,
                tint: .purple
            )

            Image(systemName: snap.batteryWatts >= 0 ? "plus" : "arrow.left")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)

            flowNode(
                icon: snap.batteryWatts >= 0 ? "battery.75percent" : "bolt.batteryblock",
                title: "Battery",
                value: WattBarFormatters.signedWatts(snap.batteryWatts),
                subtext: snap.battery.chargePercent.map { "\($0)%" },
                tint: accentColor
            )
        }
    }

    private func flowNode(icon: String, title: String, value: String, subtext: String?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let subtext {
                Text(subtext)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    // MARK: - Helpers

    private var accentColor: Color {
        if snap.isDrainingWhilePluggedIn { return .orange }
        switch snap.direction {
        case .charging: return .green
        case .discharging: return .orange
        case .charged, .holdingOnAC, .desktopAC: return .blue
        }
    }

    private var directionLabel: String {
        if snap.isDrainingWhilePluggedIn { return "NET DRAIN ON AC" }
        switch snap.direction {
        case .charging: return "CHARGING"
        case .discharging: return "DISCHARGING"
        case .charged: return "FULLY CHARGED"
        case .holdingOnAC: return "HOLDING ON AC"
        case .desktopAC: return "AC POWER"
        }
    }

    private var heroSubtitle: String {
        if let mins = snap.battery.timeToFullMinutes, snap.direction == .charging {
            return "Full in ~\(WattBarFormatters.duration(minutes: mins))"
        }
        if let mins = snap.battery.timeToEmptyMinutes, snap.direction == .discharging {
            return "Est. \(WattBarFormatters.duration(minutes: mins)) remaining"
        }
        if let headroom = snap.effectiveAdapterHeadroomWatts, snap.adapter.isConnected {
            return "\(WattBarFormatters.unsignedWatts(headroom)) adapter headroom"
        }
        if let v = snap.electrical.voltageVolts, let a = snap.electrical.instantCurrentAmps {
            return "\(WattBarFormatters.volts(v)) · \(WattBarFormatters.amps(a, signed: true))"
        }
        return "Live IOKit power telemetry"
    }

    private var cardBackground: Color {
        Color.primary.opacity(0.05)
    }

    private func triggerCopyJSON() {
        onCopyJSON()
        uiState.copiedFeedback = true
        let state = uiState
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            state.copiedFeedback = false
        }
    }
}

/// Pure SwiftUI segmented control that lays out immediately at full width without NSSegmentedControl wiggle.
struct SegmentedControl<Item: Hashable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { item in
                let isSelected = item == selection
                Button {
                    selection = item
                } label: {
                    Text(title(item))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.primary.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }
}
