#if os(macOS)
import Foundation
import Observation
import AppKit
import AITokenBarCore

@MainActor
@Observable
final class UsageStore {
    var snapshot: UsageSnapshot = .empty
    var settings: AppSettings = .default
    var isRefreshing = false
    var isDetecting = false
    var lastError: String?
    var statusLine: String = "Not updated yet"
    var detection = LocalDetectionSnapshot()

    private let storage = AppStoragePaths()
    private let transport = URLSessionTransport(timeout: 8)
    private let probeTransport = URLSessionTransport(timeout: 0.8)
    private let credentials = CredentialStore()
    private var refreshTask: Task<Void, Never>?
    private var detectTask: Task<Void, Never>?

    func loadCachedState() {
        if var saved = JSONFileStore.load(AppSettings.self, from: storage.settings) {
            saved.normalizeProviders()
            settings = saved
        }
        if let cached = JSONFileStore.load(UsageSnapshot.self, from: storage.snapshot) {
            snapshot = cached
            statusLine = Self.updatedLine(cached.updatedAt, stale: false)
        }
    }

    func saveSettings() {
        try? JSONFileStore.save(settings, to: storage.settings)
    }

    func refresh() {
        if isRefreshing { return }
        isRefreshing = true
        refreshTask?.cancel()
        let settings = self.settings
        let storage = self.storage
        let transport = self.transport
        let credentials = self.credentials
        let previous = self.snapshot
        refreshTask = Task { [weak self] in
            let next = await Task.detached(priority: .utility) {
                let providers = ProviderCatalog.makeEnabled(
                    settings: settings,
                    credentials: credentials,
                    transport: transport,
                    storage: storage
                )
                let snapshot = await RefreshEngine().refresh(providers: providers, previous: previous)
                try? JSONFileStore.save(snapshot, to: storage.snapshot)
                return snapshot
            }.value
            guard let self, !Task.isCancelled else { return }
            self.snapshot = next
            self.isRefreshing = false
            let failed = next.accounts.contains { $0.status == .error }
            self.lastError = failed ? "Some accounts failed to refresh." : nil
            let stale = RefreshPolicy.isStale(
                updatedAt: next.updatedAt,
                interval: RefreshPolicy.intervalSeconds(settings.refreshIntervalSeconds)
            )
            self.statusLine = Self.updatedLine(next.updatedAt, stale: stale)
            BudgetNotifier.notifyIfNeeded(snapshot: next, settings: settings)
            NSAppDelegate.shared?.updateStatusTitle()
            NSAppDelegate.shared?.syncPopoverSize()
            self.redetect()
        }
    }

    func redetect() {
        if isDetecting { return }
        isDetecting = true
        detectTask?.cancel()
        let ollamaURL = URL(string: settings.ollamaBaseURL) ?? URL(string: "http://localhost:11434")!
        let transport = probeTransport
        detectTask = Task { [weak self] in
            let snapshot = await Task.detached(priority: .utility) {
                await LocalDetector.detect(ollamaBaseURL: ollamaURL, transport: transport)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.detection = snapshot
            self.isDetecting = false
        }
    }

    func credentialStore() -> CredentialStore { credentials }

    private static func updatedLine(_ date: Date, stale: Bool) -> String {
        if date.timeIntervalSince1970 == 0 { return "Not updated yet" }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        let zone = TimeZone.current.abbreviation(for: date) ?? TimeZone.current.identifier
        let stamp = "\(formatter.string(from: date)) \(zone)"
        return stale ? "Stale · \(stamp)" : "Updated \(stamp)"
    }
}

@MainActor
enum NSAppDelegate {
    static var shared: AppDelegate? {
        NSApp.delegate as? AppDelegate
    }
}

#endif
