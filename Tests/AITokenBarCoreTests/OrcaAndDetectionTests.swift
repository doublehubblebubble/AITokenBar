import XCTest
@testable import AITokenBarCore

private struct MockOrcaRunner: OrcaRunning {
    var result: OrcaCommandResult?

    func runAccountList(binary: URL, timeout: TimeInterval, maxBytes: Int) async -> OrcaCommandResult? {
        result
    }
}

final class OrcaAndDetectionTests: XCTestCase {
    func testOrcaParserReadsQuotaFieldsAndIgnoresPII() throws {
        let json = """
        {
          "ok": true,
          "result": {
            "rateLimits": {
              "grokAuthConfigured": true,
              "cursorAuthConfigured": false,
              "claudeTarget": { "provider": "claude" },
              "antigravity": {
                "provider": "antigravity",
                "status": "ok",
                "planType": "plus",
                "updatedAt": 1770000000000,
                "email": "ignored",
                "providerAccountId": "acct-ignored",
                "workspaceLabel": "ignored-workspace",
                "authProvenance": "ignored",
                "buckets": [
                  { "name": "Gemini Models", "usedPercent": 100, "resetsAt": 1770003600000 }
                ]
              },
              "grok": {
                "provider": "grok",
                "status": "ok",
                "weekly": { "usedPercent": 38, "windowMinutes": 10080, "resetsAt": 1770003600000 }
              },
              "cursor": {
                "provider": "cursor",
                "status": "ok",
                "monthly": { "usedPercent": 39, "resetsAt": 1770003600000 }
              },
              "claude": {
                "provider": "claude",
                "status": "ok",
                "planType": "plus",
                "session": { "usedPercent": 20, "resetsAt": 1770001800000 },
                "weekly": { "usedPercent": 66, "resetsAt": 1770003600000 }
              },
              "codex": {
                "provider": "codex",
                "status": "unavailable",
                "error": "ignored",
                "session": { "usedPercent": 10 }
              }
            }
          }
        }
        """
        let rows = OrcaParser.accounts(from: Data(json.utf8))
        XCTAssertEqual(rows.map(\.name), ["Antigravity", "Claude (Orca)", "Cursor", "Grok"])
        XCTAssertFalse(rows.contains(where: { $0.name.contains("Codex") }))

        let antigravity = try XCTUnwrap(rows.first(where: { $0.id == "orca:antigravity" }))
        XCTAssertEqual(antigravity.percentUsed, 100)
        XCTAssertEqual(antigravity.detail, "100% · Gemini Models")
        XCTAssertEqual(antigravity.resetAt, Date(timeIntervalSince1970: 1_770_003_600))
        XCTAssertEqual(antigravity.updatedAt, Date(timeIntervalSince1970: 1_770_000_000))
        XCTAssertFalse(antigravity.detail.contains("ignored"))

        let grok = try XCTUnwrap(rows.first(where: { $0.id == "orca:grok" }))
        XCTAssertEqual(grok.detail, "38% · Weekly")

        let cursor = try XCTUnwrap(rows.first(where: { $0.id == "orca:cursor" }))
        XCTAssertEqual(cursor.detail, "39% · Monthly")

        let claude = try XCTUnwrap(rows.first(where: { $0.id == "orca:claude" }))
        XCTAssertEqual(claude.detail, "20% / 66% · plus")
        XCTAssertEqual(claude.percentUsed, 66)
    }

    func testOrcaAbsentNonZeroAndMalformedStayEmpty() async {
        let missing = OrcaProvider(
            runner: MockOrcaRunner(result: OrcaCommandResult(exitCode: 0, stdout: Data("{}".utf8))),
            locate: { nil }
        )
        let missingRows = await missing.fetchAccounts()
        XCTAssertTrue(missingRows.isEmpty)

        let failed = OrcaProvider(
            runner: MockOrcaRunner(result: OrcaCommandResult(exitCode: 2, stdout: Data("nope".utf8))),
            locate: { URL(fileURLWithPath: "/usr/bin/true") }
        )
        let failedRows = await failed.fetchAccounts()
        XCTAssertTrue(failedRows.isEmpty)

        let malformed = OrcaProvider(
            runner: MockOrcaRunner(result: OrcaCommandResult(exitCode: 0, stdout: Data("{".utf8))),
            locate: { URL(fileURLWithPath: "/usr/bin/true") }
        )
        let malformedRows = await malformed.fetchAccounts()
        XCTAssertTrue(malformedRows.isEmpty)

        XCTAssertTrue(OrcaParser.accounts(from: Data("not-json".utf8)).isEmpty)
        XCTAssertTrue(OrcaParser.accounts(from: Data(#"{"ok":false}"#.utf8)).isEmpty)
    }

    func testDefaultProvidersDropRunPodDisableOllamaAndIncludeOrca() {
        let ids = AppSettings.defaultProviders.map(\.id)
        XCTAssertFalse(ids.contains("runpod"))
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.ollama })?.enabled, false)
        XCTAssertEqual(AppSettings.defaultProviders.first(where: { $0.id == ProviderID.orca })?.enabled, true)

        var settings = AppSettings.default
        settings.providers = settings.providers.map { ProviderToggle(id: $0.id, enabled: $0.id != ProviderID.ollama && $0.enabled) }
        XCTAssertFalse(settings.isEnabled(ProviderID.ollama))
        let providers = ProviderCatalog.makeEnabled(
            settings: settings,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory),
            orca: OrcaProvider(runner: MockOrcaRunner(result: nil), locate: { nil })
        )
        XCTAssertFalse(providers.contains(where: { $0.id == ProviderID.ollama }))
        XCTAssertTrue(providers.contains(where: { $0.id == ProviderID.orca }))
    }

    func testLegacySettingsWithRunPodAndMissingOrcaDecode() throws {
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
            { "id": "runpod", "enabled": false },
            { "id": "prepaid", "enabled": false }
          ],
          "prepaid": { "label": "Prepaid", "balance": 0, "currency": "USD", "link": "" },
          "manuals": []
        }
        """
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.menuBarFormat, .percentAndCost)
        XCTAssertTrue(decoded.providers.contains(where: { $0.id == "runpod" }))
        XCTAssertEqual(decoded.providers.first(where: { $0.id == ProviderID.orca })?.enabled, true)
        XCTAssertEqual(decoded.providers.first(where: { $0.id == ProviderID.ollama })?.enabled, true)

        let catalog = ProviderCatalog.makeEnabled(
            settings: decoded,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory),
            orca: OrcaProvider(runner: MockOrcaRunner(result: nil), locate: { nil })
        )
        XCTAssertFalse(catalog.contains(where: { $0.displayName == "RunPod" }))
    }

    func testLocalDetectionHelpers() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("aitokenbar-detect-\(UUID().uuidString)", isDirectory: true)
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertEqual(LocalDetector.directoryBadge(claude), .found)
        XCTAssertEqual(LocalDetector.directoryBadge(codex), .notInstalled)
        XCTAssertEqual(LocalDetector.orcaBadge(locate: { nil }), .notInstalled)
        XCTAssertEqual(LocalDetector.orcaBadge(locate: { URL(fileURLWithPath: "/usr/bin/true") }), .found)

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
            locateOrca: { nil }
        )
        XCTAssertEqual(snapshot.claude, .found)
        XCTAssertEqual(snapshot.codex, .notInstalled)
        XCTAssertEqual(snapshot.orca, .notInstalled)
        XCTAssertEqual(snapshot.ollama, .notRunning)
    }
}
