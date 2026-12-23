#if os(macOS)
import AppKit
import SwiftUI
import AITokenBarCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let statusItemAutosaveName = "AITokenBar.statusItem.v1"

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private let store = UsageStore()
    private var refreshTimer: Timer?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var lastRenderedTitle: String?
    private var lastRenderedIconOnly = false

    var isLikelyOverflowed: Bool {
        statusItem?.button?.window?.frame.isEmpty == true
    }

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
        let positionKey = "NSStatusItem Preferred Position \(Self.statusItemAutosaveName)"
        if UserDefaults.standard.object(forKey: positionKey) == nil {
            UserDefaults.standard.set(Float(1.0), forKey: positionKey)
        }
        item.autosaveName = Self.statusItemAutosaveName
        item.isVisible = true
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
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AITokenBar Settings"
        window.minSize = NSSize(width: 460, height: 440)
        window.contentViewController = NSHostingController(rootView: view)
        let autosaveName = "AITokenBar.settingsWindow.v1"
        let restored = window.setFrameAutosaveName(autosaveName) && window.setFrameUsingName(autosaveName)
        if !restored {
            window.center()
        }
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    func updateStatusTitle() {
        guard let button = statusItem?.button else { return }

        let format = store.settings.menuBarFormat
        let stale = RefreshPolicy.isStale(
            updatedAt: store.snapshot.updatedAt,
            interval: RefreshPolicy.intervalSeconds(store.settings.refreshIntervalSeconds)
        )
        var title = MenuBarLabel.text(snapshot: store.snapshot, format: format)
        if stale && store.snapshot.updatedAt.timeIntervalSince1970 > 0 && format != .icon && format != .notchCompact {
            title += " ·"
        }
        let iconOnly = format.usesTemplateIcon
        let detail = MenuBarLabel.detailText(snapshot: store.snapshot)
        var tooltip = detail == "AI" ? store.statusLine : "\(detail) · \(store.statusLine)"
        if stale && store.snapshot.updatedAt.timeIntervalSince1970 > 0 {
            tooltip = "Stale · \(tooltip)"
        }

        if title == lastRenderedTitle && iconOnly == lastRenderedIconOnly {
            button.toolTip = tooltip
            return
        }

        if iconOnly {
            let image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "AITokenBar")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.title = ""
            button.setAccessibilityTitle("AITokenBar")
        } else {
            let image = Self.framedLabelImage(title: title)
            button.image = image
            button.imagePosition = .imageOnly
            button.title = ""
            button.setAccessibilityTitle(title)
        }
        button.toolTip = tooltip
        lastRenderedTitle = title
        lastRenderedIconOnly = iconOnly
    }

    /// Template image so the `AI` prefix and figures sit in one thin rounded frame.
    /// Regenerated only when the title changes. Template tint follows light/dark menu bars.
    private static func framedLabelImage(title: String) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let textSize = (title as NSString).size(withAttributes: attributes)
        let height: CGFloat = 18
        let horizontalPadding: CGFloat = 5
        let lineWidth: CGFloat = 0.75
        let cornerRadius: CGFloat = 4
        let width = ceil(textSize.width) + horizontalPadding * 2
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            let inset = lineWidth / 2
            let borderRect = rect.insetBy(dx: inset, dy: inset)
            let path = NSBezierPath(roundedRect: borderRect, xRadius: cornerRadius, yRadius: cornerRadius)
            path.lineWidth = lineWidth
            NSColor.black.withAlphaComponent(0.45).setStroke()
            path.stroke()

            let textOrigin = NSPoint(
                x: (rect.width - textSize.width) / 2,
                y: (rect.height - textSize.height) / 2
            )
            (title as NSString).draw(at: textOrigin, withAttributes: attributes)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = title
        return image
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
