import AppKit
import ServiceManagement
import SwiftUI
import WattBarCore

@main
struct WattBarMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var monitor: PowerMonitor!
    private var uiState: PopoverUIState!
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor = PowerMonitor()
        uiState = PopoverUIState()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusButtonClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }

        let popoverSize = NSSize(width: 368, height: 530)
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = popoverSize

        let rootView = PopoverRootView(
            monitor: monitor,
            uiState: uiState,
            onCopyJSON: { [weak self] in self?.copySnapshotJSON() },
            onQuit: { NSApplication.shared.terminate(nil) }
        )
        popover.contentViewController = PopoverContainerViewController(
            rootView: rootView,
            fixedSize: popoverSize
        )

        monitor.onStatusChange = { [weak self] in
            self?.updateStatusBarButton()
        }
        monitor.start()
        updateStatusBarButton()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
    }

    private func updateStatusBarButton() {
        guard let button = statusItem.button else { return }

        let title = monitor.menuBarTitle
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font
        ]
        button.attributedTitle = NSAttributedString(string: title, attributes: attributes)

        if monitor.showMenuBarIcon {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            let image = NSImage(
                systemSymbolName: monitor.menuBarSymbolName,
                accessibilityDescription: "WattBar Power"
            )?.withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
        } else {
            button.image = nil
        }

        // Concise hover tooltip with live wattage + adapter max
        let snap = monitor.snapshot
        var tooltipParts = ["WattBar: \(WattBarFormatters.signedWatts(snap.batteryWatts))"]
        if snap.adapter.isConnected, let maxW = snap.adapter.maxWatts {
            tooltipParts.append("Adapter max \(WattBarFormatters.wholeWatts(maxW))")
        }
        if let pct = snap.battery.chargePercent {
            tooltipParts.append("\(pct)%")
        }
        button.toolTip = tooltipParts.joined(separator: " · ")
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu(from: sender)
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.contentSize = NSSize(width: 368, height: 530)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            if let vc = popover.contentViewController {
                vc.view.needsLayout = true
                vc.view.layoutSubtreeIfNeeded()
                vc.view.window?.makeKey()
            }
            monitor.refreshNow()
        }
    }

    private func showContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let snap = monitor.snapshot

        let summaryItem = NSMenuItem(
            title: "Battery: \(WattBarFormatters.signedWatts(snap.batteryWatts))" +
                (snap.adapter.maxWatts.map { "  •  Adapter Max: \(WattBarFormatters.wholeWatts($0))" } ?? ""),
            action: nil,
            keyEquivalent: ""
        )
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(menuRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let copyItem = NSMenuItem(title: "Copy Telemetry JSON", action: #selector(menuCopyJSON), keyEquivalent: "c")
        copyItem.target = self
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit WattBar", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuRefresh() {
        monitor.refreshNow()
    }

    @objc private func menuCopyJSON() {
        copySnapshotJSON()
    }

    @objc private func menuQuit() {
        NSApplication.shared.terminate(nil)
    }

    private func copySnapshotJSON() {
        let json = WattBarFormatters.exportJSON(snapshot: monitor.snapshot)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(json, forType: .string)
    }
}

@MainActor
final class PopoverContainerViewController<Content: View>: NSViewController {
    private let hostingView: NSHostingView<Content>
    private let fixedSize: NSSize

    init(rootView: Content, fixedSize: NSSize) {
        self.hostingView = NSHostingView(rootView: rootView)
        self.fixedSize = fixedSize
        super.init(nibName: nil, bundle: nil)
        self.preferredContentSize = fixedSize
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: fixedSize))
        container.translatesAutoresizingMaskIntoConstraints = true
        container.autoresizingMask = [.width, .height]

        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        self.view = container
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        preferredContentSize = fixedSize
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
    }
}

enum LaunchAtLoginHelper {
    static var isSupported: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isEnabled: Bool {
        guard isSupported else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) -> String? {
        guard isSupported else {
            return "Run WattBar.app to enable Launch at Login."
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
