# WattBar

A lightweight native macOS menu bar app written in Swift & SwiftUI that monitors real-time charging/discharging wattage, connected power adapter max wattage, power flow breakdown, and deep battery & electrical telemetry directly via IOKit.

## Download & Install

No build tools required — download the latest pre-built release from [GitHub Releases](https://github.com/rstreefland/WattBar/releases/latest):

1. Download **`WattBar-1.0.0-arm64.dmg`** (or **`WattBar-1.0.0-arm64.zip`**) from the [latest release](https://github.com/rstreefland/WattBar/releases/latest).
2. Open the `.dmg` and drag **WattBar.app** into **Applications**.
3. Launch **WattBar** from Applications.

> **Note on Gatekeeper (first launch):** Because WattBar is ad-hoc signed rather than notarized with a paid Apple Developer account, macOS may block the first launch. Either go to **System Settings → Privacy & Security → Open Anyway**, or run once in Terminal:
> ```bash
> xattr -dr com.apple.quarantine /Applications/WattBar.app
> open /Applications/WattBar.app
> ```

**Requirements:** macOS 14 (Sonoma) or later on Apple Silicon (`arm64`). Intel Macs can build locally from source below.

---

## Features

- **Compact Menu Bar Readout**: Live charging/discharging wattage in tabular monospaced digits (e.g. `+42.1W` or `-14.3W`) with customizable display styles (`+42.1W / 140W`, `84% · +42.1W`, or System Load) and right-click quick actions.
- **Adapter Max Power & Headroom**: Shows the connected charger's rated max wattage (e.g. `140W`), negotiated voltage/current (`28V · 5A`), live wall input draw, utilization progress bar, unused headroom, and protocol (`USB-C PD`, `MagSafe`, etc.).
- **Live Power Flow Breakdown**: Visualizes **Wall In → System Load + Battery** and alerts you if system load exceeds an underpowered adapter (**Net Drain on AC**).
- **Live Power History Chart**: Rolling Swift Charts graph tracking Battery ±W, System Load W, and Adapter In W with session Min / Avg / Peak stats.
- **Electrical & Cell-Level Telemetry**: Pack voltage, instantaneous & average current, **C-Rate**, adapter conversion loss, and individual **per-cell voltages** with cell imbalance delta (mV).
- **Battery Health & Thermals**: Max capacity health ring, cycle count, `mAh` & `Wh` capacities, battery temperature (°C / °F), lifetime min/max temperature, operating hours, decoded manufacture date, thermal state, and Low Power Mode indicator.
- **macOS Native**: Instant IOKit power-source callbacks, zero Dock icon (`LSUIElement`), Launch at Login (`SMAppService`), and one-click JSON telemetry export.

---

## Build from Source

Requires macOS 14+ and Swift 6 (Xcode or Apple Command Line Tools).

```bash
# Run unit tests
swift test

# Build WattBar.app bundle
./Scripts/build_app.sh

# Launch the built app
open dist/WattBar.app

# Package .dmg and .zip release artifacts
./Scripts/package_release.sh 1.0.0
```

## License

Released under the [MIT License](LICENSE).
