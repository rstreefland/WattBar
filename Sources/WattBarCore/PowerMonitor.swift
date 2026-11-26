import Foundation
import IOKit.ps
import Observation

@MainActor
@Observable
public final class PowerMonitor {
    public private(set) var snapshot: PowerSnapshot
    public private(set) var history: [PowerSample] = []

    public var menuBarStyle: MenuBarStyle {
        didSet {
            defaults.set(menuBarStyle.rawValue, forKey: Keys.menuBarStyle)
            onStatusChange?()
        }
    }

    public var showMenuBarIcon: Bool {
        didSet {
            defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
            onStatusChange?()
        }
    }

    public var temperatureUnit: TemperatureUnit {
        didSet {
            defaults.set(temperatureUnit.rawValue, forKey: Keys.temperatureUnit)
        }
    }

    public var refreshInterval: TimeInterval {
        didSet {
            defaults.set(refreshInterval, forKey: Keys.refreshInterval)
            restartTimer()
        }
    }

    public var useSimulatedData: Bool {
        didSet {
            defaults.set(useSimulatedData, forKey: Keys.useSimulatedData)
            history.removeAll()
            refreshNow()
        }
    }

    /// Invoked whenever menu-bar-relevant state updates.
    public var onStatusChange: (() -> Void)?

    private let liveProvider: any PowerDataProvider
    private let simulatedProvider: any PowerDataProvider
    private let defaults: UserDefaults
    private let maxHistoryCount: Int
    private var timer: Timer?
    private var runLoopSource: CFRunLoopSource?
    private var powerStateObserver: NSObjectProtocol?
    private var thermalStateObserver: NSObjectProtocol?

    private enum Keys {
        static let menuBarStyle = "wattbar.menuBarStyle"
        static let showMenuBarIcon = "wattbar.showMenuBarIcon"
        static let temperatureUnit = "wattbar.temperatureUnit"
        static let refreshInterval = "wattbar.refreshInterval"
        static let useSimulatedData = "wattbar.useSimulatedData"
    }

    public init(
        liveProvider: any PowerDataProvider = IOKitPowerProvider(),
        simulatedProvider: any PowerDataProvider = SimulatedPowerProvider(),
        defaults: UserDefaults = .standard,
        maxHistoryCount: Int = 90
    ) {
        self.liveProvider = liveProvider
        self.simulatedProvider = simulatedProvider
        self.defaults = defaults
        self.maxHistoryCount = maxHistoryCount

        if let rawStyle = defaults.string(forKey: Keys.menuBarStyle),
           let parsed = MenuBarStyle(rawValue: rawStyle) {
            self.menuBarStyle = parsed
        } else {
            // Default: compact wattage only (+42.1W / -14.3W)
            self.menuBarStyle = .compactWattage
        }

        if defaults.object(forKey: Keys.showMenuBarIcon) != nil {
            self.showMenuBarIcon = defaults.bool(forKey: Keys.showMenuBarIcon)
        } else {
            self.showMenuBarIcon = true
        }

        if let rawUnit = defaults.string(forKey: Keys.temperatureUnit),
           let parsed = TemperatureUnit(rawValue: rawUnit) {
            self.temperatureUnit = parsed
        } else {
            self.temperatureUnit = .celsius
        }

        let storedInterval = defaults.double(forKey: Keys.refreshInterval)
        self.refreshInterval = storedInterval > 0 ? storedInterval : 2.0

        let initialSimulated = defaults.bool(forKey: Keys.useSimulatedData)
        self.useSimulatedData = initialSimulated

        let initialProvider = initialSimulated ? simulatedProvider : liveProvider
        let initial = initialProvider.readSnapshot()
        self.snapshot = initial
        self.appendSample(from: initial)
    }

    public func start() {
        restartTimer()
        installIOKitPowerCallback()
        installSystemObservers()
        refreshNow()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = nil
        }
        if let obs = powerStateObserver {
            NotificationCenter.default.removeObserver(obs)
            powerStateObserver = nil
        }
        if let obs = thermalStateObserver {
            NotificationCenter.default.removeObserver(obs)
            thermalStateObserver = nil
        }
    }

    public func refreshNow() {
        let provider = useSimulatedData ? simulatedProvider : liveProvider
        let next = provider.readSnapshot()
        snapshot = next
        appendSample(from: next)
        onStatusChange?()
    }

    public var menuBarTitle: String {
        WattBarFormatters.menuBarText(for: snapshot, style: menuBarStyle)
    }

    public var menuBarSymbolName: String {
        if snapshot.isDrainingWhilePluggedIn {
            return "exclamationmark.triangle.fill"
        }
        switch snapshot.direction {
        case .charging:
            return "bolt.fill"
        case .charged, .holdingOnAC, .desktopAC:
            return "powerplug.fill"
        case .discharging:
            return "bolt.batteryblock"
        }
    }

    public var sessionMinBatteryWatts: Double? {
        history.map(\.batteryWatts).min()
    }

    public var sessionMaxBatteryWatts: Double? {
        history.map(\.batteryWatts).max()
    }

    public var sessionAvgBatteryWatts: Double? {
        guard !history.isEmpty else { return nil }
        return history.map(\.batteryWatts).reduce(0, +) / Double(history.count)
    }

    public var sessionAvgSystemLoad: Double? {
        let values = history.compactMap(\.systemLoadWatts)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private func appendSample(from snap: PowerSnapshot) {
        let sample = PowerSample(
            timestamp: snap.timestamp,
            batteryWatts: snap.batteryWatts,
            systemLoadWatts: snap.systemLoadWatts,
            adapterInputWatts: snap.effectiveAdapterInputWatts
        )
        history.append(sample)
        if history.count > maxHistoryCount {
            history.removeFirst(history.count - maxHistoryCount)
        }
    }

    private func restartTimer() {
        timer?.invalidate()
        let interval = max(0.5, refreshInterval)
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
        newTimer.tolerance = min(0.3, interval * 0.15)
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func installIOKitPowerCallback() {
        guard runLoopSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                monitor.refreshNow()
            }
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }
    }

    private func installSystemObservers() {
        if powerStateObserver == nil {
            powerStateObserver = NotificationCenter.default.addObserver(
                forName: Notification.Name.NSProcessInfoPowerStateDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshNow()
                }
            }
        }
        if thermalStateObserver == nil {
            thermalStateObserver = NotificationCenter.default.addObserver(
                forName: ProcessInfo.thermalStateDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshNow()
                }
            }
        }
    }
}
