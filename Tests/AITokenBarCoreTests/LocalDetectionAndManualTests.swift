import XCTest
@testable import AITokenBarCore

final class LocalDetectionAndManualTests: XCTestCase {
    func testDefaultProvidersDropRemovedIDsAndDisableOllama() {
        let ids = AppSettings.defaultProviders.map(\.id)
        XCTAssertFalse(ids.contains("runpod"))
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.ollama })?.enabled, false)
        XCTAssertEqual(AppSettings.defaultManuals.map(\.name), ["Cursor", "ChatGPT", "Claude", "Grok"])
        XCTAssertTrue(AppSettings.defaultManuals.allSatisfy { !$0.enabled })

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
    }

    func testLegacySettingsIgnoreUnknownProviderIDs() throws {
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
            { "id": "openai-org", "enabled": false },
            { "id": "anthropic-org", "enabled": false },
            { "id": "runpod", "enabled": true },
            { "id": "legacy-unknown", "enabled": true },
            { "id": "prepaid", "enabled": false }
          ],
          "prepaid": { "label": "Prepaid", "balance": 0, "currency": "USD", "link": "" },
          "manuals": []
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.menuBarFormat, .percentAndCost)
        XCTAssertFalse(decoded.providers.contains(where: { $0.id == "runpod" }))
        XCTAssertFalse(decoded.providers.contains(where: { $0.id == "legacy-unknown" }))
        XCTAssertEqual(decoded.providers.first(where: { $0.id == ProviderID.ollama })?.enabled, true)
        XCTAssertEqual(Set(decoded.manuals.map(\.id)), ManualAccount.presetIDs)

        let catalog = ProviderCatalog.makeEnabled(
            settings: decoded,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory)
        )
        XCTAssertFalse(catalog.contains(where: { $0.id == "runpod" || $0.id == "legacy-unknown" }))
        XCTAssertTrue(catalog.contains(where: { $0.id == ProviderID.ollama }))
    }

    func testCustomManualSubscriptionCRUD() {
        var settings = AppSettings.default
        settings.addManualSubscription(name: "Kimi")
        XCTAssertEqual(settings.manuals.count, 5)
        let custom = settings.manuals.last
        XCTAssertEqual(custom?.name, "Kimi")
        XCTAssertEqual(custom?.enabled, true)
        XCTAssertTrue(custom?.id.hasPrefix("manual-") == true)
        XCTAssertFalse(custom?.isPreset == true)

        if let index = settings.manuals.firstIndex(where: { $0.id == custom?.id }) {
            settings.manuals[index].percent = 42
            settings.manuals[index].dashboardURL = "https://example.com/usage"
            settings.manuals[index].name = "DeepSeek"
        }
        XCTAssertEqual(settings.manuals.last?.percent, 42)
        XCTAssertEqual(settings.manuals.last?.name, "DeepSeek")

        settings.removeManualSubscription(id: "manual-cursor")
        XCTAssertTrue(settings.manuals.contains(where: { $0.id == "manual-cursor" }))

        if let id = custom?.id {
            settings.removeManualSubscription(id: id)
        }
        XCTAssertEqual(settings.manuals.count, 4)
        XCTAssertFalse(settings.manuals.contains(where: { $0.name == "DeepSeek" }))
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
            transport: MockTransport()
        )
        XCTAssertEqual(snapshot.claude, .found)
        XCTAssertEqual(snapshot.codex, .notInstalled)
        XCTAssertEqual(snapshot.ollama, .notRunning)
    }
}
