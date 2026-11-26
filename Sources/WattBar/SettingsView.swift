import SwiftUI
import WattBarCore

struct SettingsView: View {
    @Bindable var monitor: PowerMonitor
    @Bindable var uiState: PopoverUIState
    let onCopyJSON: () -> Void
    let onDone: () -> Void
    let onQuit: () -> Void

    private let intervals: [(String, TimeInterval)] = [
        ("1s", 1.0),
        ("2s", 2.0),
        ("5s", 5.0),
        ("10s", 10.0)
    ]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                SectionCard(title: "MENU BAR DISPLAY", icon: "menubar.rectangle", tint: .blue) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(MenuBarStyle.allCases) { style in
                            Button {
                                monitor.menuBarStyle = style
                            } label: {
                                HStack {
                                    Image(systemName: monitor.menuBarStyle == style ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(monitor.menuBarStyle == style ? .blue : .secondary)
                                    Text(style.displayName)
                                        .font(.system(size: 12))
                                    Spacer()
                                    Text(style.exampleText)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider().opacity(0.4)

                        Toggle("Show icon in menu bar", isOn: $monitor.showMenuBarIcon)
                            .font(.system(size: 12))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                SectionCard(title: "UNITS & POLLING", icon: "slider.horizontal.3", tint: .purple) {
                    VStack(spacing: 10) {
                        HStack {
                            Text("Temperature")
                                .font(.system(size: 12))
                            Spacer()
                            Picker("Temp Unit", selection: $monitor.temperatureUnit) {
                                ForEach(TemperatureUnit.allCases) { unit in
                                    Text(unit.symbol).tag(unit)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 100)
                        }

                        HStack {
                            Text("Refresh Interval")
                                .font(.system(size: 12))
                            Spacer()
                            Picker("Interval", selection: $monitor.refreshInterval) {
                                ForEach(intervals, id: \.1) { item in
                                    Text(item.0).tag(item.1)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 165)
                        }
                    }
                }

                SectionCard(title: "GENERAL", icon: "gear", tint: .teal) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Launch at Login", isOn: Binding(
                            get: { uiState.launchAtLogin },
                            set: { newValue in
                                if let err = LaunchAtLoginHelper.setEnabled(newValue) {
                                    uiState.launchError = err
                                    uiState.launchAtLogin = LaunchAtLoginHelper.isEnabled
                                } else {
                                    uiState.launchError = nil
                                    uiState.launchAtLogin = newValue
                                }
                            }
                        ))
                        .font(.system(size: 12))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .disabled(!LaunchAtLoginHelper.isSupported)

                        if let launchError = uiState.launchError {
                            Text(launchError)
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                        } else if !LaunchAtLoginHelper.isSupported {
                            Text("Launch WattBar.app bundle to toggle Launch at Login.")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Divider().opacity(0.4)

                        Toggle("Simulated Demo Telemetry", isOn: $monitor.useSimulatedData)
                            .font(.system(size: 12))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                HStack(spacing: 8) {
                    Button(action: onCopyJSON) {
                        Label(uiState.copiedFeedback ? "Copied JSON!" : "Copy JSON", systemImage: uiState.copiedFeedback ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)

                    Button("Done", action: onDone)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                }

                Button(role: .destructive, action: onQuit) {
                    Text("Quit WattBar")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .frame(width: 340, alignment: .topLeading)
            .padding(14)
        }
        .frame(width: 368)
    }
}
