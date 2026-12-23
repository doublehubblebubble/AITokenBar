#if os(macOS)
import AppKit
import SwiftUI
import AITokenBarCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private let store = UsageStore()
    private var refreshTimer: Timer?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.loadCachedState()
        installStatusItem()
        updateStatusTitle()
        scheduleTimer()
        observeSleepWake()
        store.refresh()
        LaunchAtLogin.apply(store.settings.launchAtLogin)
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
        closePopover()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover?.isShown == true {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem?.button else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.contentSize = NSSize(width: 312, height: 360)
        let root = PopoverView(
            store: store,
            onRefresh: { [weak self] in self?.store.refresh() },
            onSettings: { [weak self] in self?.openSettings() },
            onQuit: { NSApp.terminate(nil) }
        )
        popover.contentViewController = NSHostingController(rootView: root)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        self.popover = popover
    }

    private func closePopover() {
        popover?.performClose(nil)
        popover?.contentViewController = nil
        popover = nil
    }

    func openSettings() {
        closePopover()
        if let settingsWindow {
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = SettingsView(store: store) { [weak self] in
            self?.store.saveSettings()
            self?.scheduleTimer()
            LaunchAtLogin.apply(self?.store.settings.launchAtLogin ?? false)
            self?.updateStatusTitle()
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 520),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AITokenBar Settings"
        window.contentViewController = NSHostingController(rootView: view)
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    func updateStatusTitle() {
        let stale = RefreshPolicy.isStale(
            updatedAt: store.snapshot.updatedAt,
            interval: RefreshPolicy.intervalSeconds(store.settings.refreshIntervalSeconds)
        )
        var title = MenuBarLabel.text(snapshot: store.snapshot, format: store.settings.menuBarFormat)
        if stale && store.snapshot.updatedAt.timeIntervalSince1970 > 0 {
            title += " ·"
        }
        statusItem?.button?.title = title
        statusItem?.button?.toolTip = store.statusLine
    }

    private func scheduleTimer() {
        refreshTimer?.invalidate()
        let interval = RefreshPolicy.intervalSeconds(store.settings.refreshIntervalSeconds)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.store.refresh()
                self?.updateStatusTitle()
            }
        }
        timer.tolerance = RefreshPolicy.tolerance(for: interval)
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func observeSleepWake() {
        let center = NSWorkspace.shared.notificationCenter
        sleepObserver = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshTimer?.invalidate()
                self?.refreshTimer = nil
            }
        }
        wakeObserver = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleTimer()
                self?.store.refresh()
            }
        }
    }
}

#endif
