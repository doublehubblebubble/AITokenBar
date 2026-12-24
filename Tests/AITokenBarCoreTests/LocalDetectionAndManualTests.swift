import XCTest
@testable import AITokenBarCore

final class LocalDetectionAndManualTests: XCTestCase {
    func testDefaultProvidersDropRemovedIDsAndDisableOllama() {
        let ids = AppSettings.defaultProviders.map(\.id)
        XCTAssertFalse(ids.contains("runpod"))
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.ollama })?.enabled, false)
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.antigravity })?.enabled, true)
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.grokCLI })?.enabled, true)
        XCTAssertTrue(AppSettings.default.manuals.isEmpty)
        XCTAssertTrue(AppSettings.default.vendors.isEmpty)

        let settings = AppSettings.default
        XCTAssertFalse(settings.isEnabled(ProviderID.ollama))
        let providers = ProviderCatalog.makeEnabled(
            settings: settings,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory)
        )
        XCTAssertFalse(providers.contains(where: { $0.id == ProviderID.ollama }))
        XCTAssertTrue(providers.contains(where: { $0.id == ProviderID.claudeCode }))
        XCTAssertTrue(providers.contains(where: { $0.id == ProviderID.codexCLI }))
        XCTAssertTrue(providers.contains(where: { $0.id == ProviderID.antigravity }))
        XCTAssertTrue(providers.contains(where: { $0.id == ProviderID.grokCLI }))
    }

    func testLegacySettingsIgnoreUnknownProviderIDsAndManualRows() throws {
        let json = """
        {
          "menuBarFormat": "percentAndCost",
          "refreshIntervalSeconds": 300,
          "budgetNotificationsEnabled": false,
          "launchAtLogin": false,
          "ollamaBaseURL": "http://localhost:11434",
          "providers": [
            { "id": "claude-code", "enabled": true },
            { "id": "codex-cli", "enabled": true },
            { "id": "ollama", "enabled": true },
            { "id": "openai-org", "enabled": true },
            { "id": "anthropic-org", "enabled": false },
            { "id": "runpod", "enabled": true },
            { "id": "legacy-unknown", "enabled": true },
            { "id": "prepaid", "enabled": false }
          ],
          "prepaid": { "label": "Prepaid", "balance": 0, "currency": "USD", "link": "" },
          "manuals": [
            { "id": "manual-cursor", "name": "Cursor", "percent": 42, "dashboardURL": "https://example.com", "enabled": true }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.menuBarFormat, .percentAndCost)
        XCTAssertFalse(decoded.providers.contains(where: { $0.id == "runpod" }))
        XCTAssertFalse(decoded.providers.contains(where: { $0.id == "legacy-unknown" }))
        XCTAssertEqual(decoded.providers.first(where: { $0.id == ProviderID.ollama })?.enabled, true)
        XCTAssertTrue(decoded.manuals.isEmpty)
        XCTAssertTrue(decoded.vendors.contains(where: { $0.kind == .openAIOrg }))

        let catalog = ProviderCatalog.makeEnabled(
            settings: decoded,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory)
        )
        XCTAssertFalse(catalog.contains(where: { $0.id == "runpod" || $0.id == "legacy-unknown" }))
        XCTAssertTrue(catalog.contains(where: { $0.id == ProviderID.ollama }))
        XCTAssertTrue(catalog.contains(where: { $0.id == ProviderID.openAIOrg }))
        XCTAssertFalse(catalog.contains(where: { $0.tier == .manual }))
    }

    func testVendorPresetCRUD() {
        var settings = AppSettings.default
        let vendor = ConnectedVendor(kind: .deepseek, name: "DeepSeek")
        settings.upsertVendor(vendor)
        XCTAssertEqual(settings.vendors.count, 1)
        var edited = vendor
        edited.name = "DeepSeek API"
        settings.upsertVendor(edited)
        XCTAssertEqual(settings.vendors.first?.name, "DeepSeek API")
        settings.removeVendor(id: vendor.id)
        XCTAssertTrue(settings.vendors.isEmpty)
    }

    func testSettingsViewHasNoManualPercentSliders() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let settings = try String(contentsOf: root.appendingPathComponent("Sources/AITokenBarApp/SettingsView.swift"), encoding: .utf8)
        XCTAssertFalse(settings.contains("Slider"))
        XCTAssertFalse(settings.contains("Manual Web Subscriptions"))
        XCTAssertFalse(settings.contains("% used"))
        XCTAssertTrue(settings.contains("+ Add AI Vendor"))
        XCTAssertTrue(settings.contains("VendorPresets.presets"))
    }

    func testLocalDetectionHelpers() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("aitokenbar-detect-\(UUID().uuidString)", isDirectory: true)
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertEqual(LocalDetector.directoryBadge(claude), .found)
        XCTAssertEqual(LocalDetector.directoryBadge(codex), .notInstalled)

        let transport = MockTransport()
        await transport.enqueue(status: 200, json: #"{"models":[]}"#)
        let detected = await LocalDetector.probeOllama(
            baseURL: URL(string: "http://localhost:11434")!,
            transport: transport
        )
        XCTAssertEqual(detected, .detected)

        let down = await LocalDetector.probeOllama(
            baseURL: URL(string: "http://localhost:11434")!,
            transport: MockTransport()
        )
        XCTAssertEqual(down, .notRunning)

        let snapshot = await LocalDetector.detect(
            claudeRoot: claude,
            codexRoot: codex,
            ollamaBaseURL: URL(string: "http://localhost:11434")!,
            transport: MockTransport(),
            runner: MockCLIRunner(),
            agyCandidates: [],
            grokBinaries: []
        )
        XCTAssertEqual(snapshot.claude, .found)
        XCTAssertEqual(snapshot.codex, .notInstalled)
        XCTAssertEqual(snapshot.ollama, .notRunning)
        XCTAssertEqual(snapshot.antigravity, .notFound)
        XCTAssertEqual(snapshot.grok, .notFound)
    }
}

actor MockCLIRunner: CLICommandRunning {
    private var results: [String: CLICommandResult] = [:]

    func set(_ path: String, result: CLICommandResult) {
        results[path] = result
    }

    func run(binary: URL, arguments: [String], timeout: TimeInterval, maxBytes: Int) async -> CLICommandResult? {
        results[binary.path]
    }
}
