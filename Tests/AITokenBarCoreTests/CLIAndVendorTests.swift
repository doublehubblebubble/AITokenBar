import XCTest
@testable import AITokenBarCore

final class CLIAndVendorTests: XCTestCase {
    func testAntigravityParserMultipleBucketsAndFractions() throws {
        let json = """
        {
          "conversation_id": "",
          "status": "SUCCESS",
          "response": "ok",
          "duration_seconds": 0,
          "num_turns": 0,
          "usage": { "input_tokens": 0, "output_tokens": 0, "thinking_tokens": 0, "cache_read_tokens": 0, "total_tokens": 0 },
          "command": {
            "name": "usage",
            "data": {
              "description": "quota",
              "groups": [
                {
                  "name": "Gemini Models",
                  "description": "weekly",
                  "buckets": [
                    {
                      "id": "gemini-weekly",
                      "name": "Weekly Limit Remaining",
                      "description": "week",
                      "window": "weekly",
                      "remaining_fraction": 0.42,
                      "reset_time": "2026-12-27T15:22:09Z"
                    },
                    {
                      "id": "gemini-full",
                      "name": "Full",
                      "window": "weekly",
                      "remaining_fraction": 1,
                      "reset_time": "2026-12-27T15:22:09Z"
                    },
                    {
                      "id": "gemini-empty",
                      "name": "Empty",
                      "window": "daily",
                      "remaining_fraction": 0,
                      "reset_time": "2026-12-27T15:22:09Z"
                    }
                  ]
                },
                {
                  "name": "Other Models",
                  "buckets": [
                    {
                      "id": "other-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 0.42,
                      "reset_time": "2026-12-27T15:22:09Z"
                    }
                  ]
                }
              ]
            }
          }
        }
        """
        let rows = AntigravityParser.accounts(from: Data(json.utf8))
        XCTAssertEqual(rows.count, 4)
        XCTAssertEqual(rows[0].percentUsed ?? -1, 58, accuracy: 0.01)
        XCTAssertTrue(rows[0].detail.contains("Gemini Models · weekly · 58% used"))
        XCTAssertEqual(rows[1].percentUsed ?? -1, 0, accuracy: 0.01)
        XCTAssertEqual(rows[2].percentUsed ?? -1, 100, accuracy: 0.01)
        XCTAssertEqual(ISO8601.string(from: rows[0].resetAt!), "2026-12-27T15:22:09Z")
        XCTAssertTrue(rows[3].detail.contains("Other Models"))
    }

    func testAntigravityFallsThroughFailedCandidate() async {
        let first = URL(fileURLWithPath: "/tmp/agy-old")
        let second = URL(fileURLWithPath: "/tmp/agy-new")
        let runner = MockCLIRunner()
        await runner.set(first.path, result: CLICommandResult(
            exitCode: 1,
            stdout: Data(),
            stderr: Data("Error: unknown subcommand usage".utf8)
        ))
        let success = """
        {"status":"SUCCESS","command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.42,"reset_time":"2026-12-27T15:22:09Z"}]}]}}}
        """
        await runner.set(second.path, result: CLICommandResult(exitCode: 0, stdout: Data(success.utf8)))
        let provider = AntigravityProvider(runner: runner, candidates: { [first, second] }, timeout: 1)
        let rows = await provider.fetchAccounts()
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].percentUsed ?? -1, 58, accuracy: 0.01)
    }

    func testAntigravityOldCLINeedsUpdate() async {
        let binary = URL(fileURLWithPath: "/tmp/agy-old")
        let runner = MockCLIRunner()
        await runner.set(binary.path, result: CLICommandResult(
            exitCode: 1,
            stdout: Data(),
            stderr: Data("unknown command usage".utf8)
        ))
        let probe = await LocalDetector.probeAntigravity(candidates: [binary], runner: runner)
        XCTAssertEqual(probe.0, .updateNeeded)
        XCTAssertEqual(probe.1, "Found — run agy update for quota")
        let rows = await AntigravityProvider(runner: runner, candidates: { [binary] }).fetchAccounts()
        XCTAssertTrue(rows.isEmpty)
    }

    func testGrokUnsupportedIsSilent() async {
        let binary = URL(fileURLWithPath: "/tmp/grok")
        let runner = MockCLIRunner()
        await runner.set(binary.path, result: CLICommandResult(
            exitCode: 1,
            stdout: Data(),
            stderr: Data("Error: `grok usage` can't show your plan's usage here yet. Run /usage inside grok instead.".utf8)
        ))
        let provider = GrokCLIProvider(runner: runner, candidates: { [binary] }, timeout: 1)
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .disabled)
        XCTAssertTrue(row.errorMessage == nil)
        let probe = await LocalDetector.probeGrok(candidates: [binary], runner: runner)
        XCTAssertEqual(probe.0, .detected)
        XCTAssertTrue(probe.1.contains("CLI plan usage not available yet"))
    }

    func testGrokForwardCompatibleJSON() async {
        let binary = URL(fileURLWithPath: "/tmp/grok")
        let runner = MockCLIRunner()
        let json = #"{"percentUsed": 25, "resetAt": "2026-12-27T15:22:09Z"}"#
        await runner.set(binary.path, result: CLICommandResult(exitCode: 0, stdout: Data(json.utf8)))
        let row = await GrokCLIProvider(runner: runner, candidates: { [binary] }).fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.percentUsed ?? -1, 25, accuracy: 0.01)
        XCTAssertEqual(ISO8601.string(from: row.resetAt!), "2026-12-27T15:22:09Z")

        let grouped = GrokUsageParser.accounts(from: Data(#"{"groups":[{"name":"Plan","buckets":[{"id":"weekly","window":"weekly","remaining_fraction":0.5,"reset_time":"2026-12-27T15:22:09Z"}]}]}"#.utf8))
        XCTAssertEqual(grouped.first?.percentUsed ?? -1, 50, accuracy: 0.01)
    }

    func testGrokMissingBinary() async {
        let row = await GrokCLIProvider(runner: MockCLIRunner(), candidates: { [] }).fetch()
        XCTAssertEqual(row.status, .disabled)
        let probe = await LocalDetector.probeGrok(candidates: [], runner: MockCLIRunner())
        XCTAssertEqual(probe.0, .notFound)
    }

    func testXAICentsSignConvention() async throws {
        XCTAssertEqual(VendorResponseParser.xaiRemainingUSD(centsValue: "-1000") ?? 0, 10, accuracy: 0.001)
        XCTAssertEqual(VendorResponseParser.xaiRemainingUSD(centsValue: "250") ?? 0, -2.5, accuracy: 0.001)
        let parsed = try VendorResponseParser.parse(
            kind: .xaiBalance,
            data: Data(#"{"total":{"val":"-1000"},"changes":[]}"#.utf8)
        )
        XCTAssertEqual(parsed.costUSD ?? 0, 10, accuracy: 0.001)
        XCTAssertTrue(parsed.detail.contains("$10.00"))

        let transport = MockTransport()
        await transport.enqueue(status: 200, json: #"{"total":{"val":"-1000"},"changes":[]}"#)
        let vendor = ConnectedVendor(id: "vendor-xai", kind: .xaiBalance, name: "xAI", teamID: "team-1")
        let provider = XAIManagementProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-xai": "test-xai-mgmt"]),
            transport: transport
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.costUSD ?? 0, 10, accuracy: 0.001)
        let requests = await transport.requests
        XCTAssertEqual(requests.first?.url.absoluteString, "https://management-api.x.ai/v1/billing/teams/team-1/prepaid/balance")
        XCTAssertFalse(row.errorMessage?.contains("test-xai-mgmt") == true)
        XCTAssertFalse(row.detail.contains("test-xai-mgmt"))
    }

    func testDeepSeekKimiOpenRouterSiliconFlowParsers() throws {
        let deepseek = try VendorResponseParser.parse(
            kind: .deepseek,
            data: Data(#"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"},{"currency":"USD","total_balance":"5.50","granted_balance":"0.50","topped_up_balance":"5.00"}]}"#.utf8)
        )
        XCTAssertTrue(deepseek.detail.contains("110.00 CNY"))
        XCTAssertTrue(deepseek.detail.contains("5.50 USD"))
        XCTAssertEqual(deepseek.costUSD ?? 0, 5.50, accuracy: 0.001)

        let kimiGlobal = try VendorResponseParser.parse(
            kind: .moonshotGlobal,
            data: Data(#"{"code":0,"status":true,"data":{"available_balance":49.59,"voucher_balance":46.59,"cash_balance":3.00}}"#.utf8)
        )
        XCTAssertEqual(kimiGlobal.detail, "49.59 USD")
        XCTAssertEqual(kimiGlobal.costUSD ?? 0, 49.59, accuracy: 0.001)

        let kimiChina = try VendorResponseParser.parse(
            kind: .moonshotChina,
            data: Data(#"{"code":0,"status":true,"data":{"available_balance":49.59,"voucher_balance":46.59,"cash_balance":3.00}}"#.utf8)
        )
        XCTAssertEqual(kimiChina.detail, "49.59 CNY")
        XCTAssertNil(kimiChina.costUSD)

        let openRouterKey = try VendorResponseParser.parse(
            kind: .openRouterKey,
            data: Data(#"{"data":{"limit":50,"limit_remaining":17.5,"usage":25.5,"usage_daily":1.2,"usage_weekly":5.4,"usage_monthly":12.0,"is_free_tier":false}}"#.utf8)
        )
        XCTAssertTrue(openRouterKey.detail.contains("17.50 remaining"))

        let openRouterUsage = try VendorResponseParser.parse(
            kind: .openRouterKey,
            data: Data(#"{"data":{"limit":null,"limit_remaining":null,"usage":25.5,"usage_monthly":12.0,"is_free_tier":false}}"#.utf8)
        )
        XCTAssertTrue(openRouterUsage.detail.contains("12.00 used this month"))

        let credits = try VendorResponseParser.parse(
            kind: .openRouterCredits,
            data: Data(#"{"data":{"total_credits":100.5,"total_usage":25.75}}"#.utf8)
        )
        XCTAssertEqual(credits.costUSD ?? 0, 74.75, accuracy: 0.001)

        let silicon = try VendorResponseParser.parse(
            kind: .siliconFlowGlobal,
            data: Data(#"{"code":20000,"status":true,"data":{"balance":"0.88","chargeBalance":"88.00","totalBalance":"88.88"}}"#.utf8)
        )
        XCTAssertEqual(silicon.detail, "88.88")
        let siliconCN = try VendorResponseParser.parse(
            kind: .siliconFlowChina,
            data: Data(#"{"code":20000,"status":true,"data":{"balance":"0.88","chargeBalance":"88.00","totalBalance":"88.88"}}"#.utf8)
        )
        XCTAssertEqual(siliconCN.detail, "88.88")
    }

    func testCustomEndpointDotPathHTTPSAndMalformedJSON() async throws {
        XCTAssertTrue(EndpointURL.isAllowed("https://example.com/balance"))
        XCTAssertTrue(EndpointURL.isAllowed("http://localhost:8080/balance"))
        XCTAssertTrue(EndpointURL.isAllowed("http://127.0.0.1/balance"))
        XCTAssertFalse(EndpointURL.isAllowed("http://example.com/balance"))

        let parsed = try VendorResponseParser.parse(
            kind: .customEndpoint,
            data: Data(#"{"data":{"wallet":{"left":12.5}}}"#.utf8),
            vendor: ConnectedVendor(kind: .customEndpoint, name: "Wallet", endpointURL: "https://example.com", balancePath: "data.wallet.left", currencyLabel: "USD")
        )
        XCTAssertEqual(parsed.detail, "12.50 USD")

        let auto = try VendorResponseParser.parse(
            kind: .customEndpoint,
            data: Data(#"{"data":{"available_balance":9}}"#.utf8),
            vendor: ConnectedVendor(kind: .customEndpoint, name: "Auto", endpointURL: "https://example.com")
        )
        XCTAssertEqual(auto.detail, "9.00")

        let blocked = CustomEndpointProvider(
            vendor: ConnectedVendor(id: "vendor-custom", kind: .customEndpoint, name: "Bad", endpointURL: "http://example.com"),
            credentials: EmptyCredentials(),
            transport: MockTransport()
        )
        let blockedRow = await blocked.fetch()
        XCTAssertEqual(blockedRow.status, .needsSetup)

        let transport = MockTransport()
        await transport.enqueue(status: 200, json: "not-json")
        let broken = CustomEndpointProvider(
            vendor: ConnectedVendor(id: "vendor-custom", kind: .customEndpoint, name: "Broken", endpointURL: "https://example.com/balance"),
            credentials: StaticCredentials(values: ["vendor-custom": "test-custom-key"]),
            transport: transport
        )
        let brokenRow = await broken.fetch()
        XCTAssertEqual(brokenRow.status, .error)
        XCTAssertFalse(brokenRow.errorMessage?.contains("test-custom-key") == true)
        XCTAssertFalse(brokenRow.detail.contains("test-custom-key"))
    }

    func testPresetCatalogEndpointsAreHTTPS() {
        for preset in VendorPresets.presets where preset.kind != .customEndpoint && preset.kind != .xaiBalance {
            XCTAssertTrue(preset.endpoint.hasPrefix("https://"), preset.name)
        }
        XCTAssertEqual(VendorPresets.presets.last?.kind, .customEndpoint)
        XCTAssertEqual(VendorPresets.presets.count, 12)
        XCTAssertEqual(VendorPresets.preset(for: .cursorTeams)?.note.contains("personal accounts have no official usage API"), true)
    }

    func testCursorTeamsPooledOverallSpend() async throws {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: """
        {"teamMemberSpend":[{"overallSpendCents":2450,"includedSpendCents":100,"spendCents":50,"fastPremiumRequests":1250}],"totalPages":1,"subscriptionCycleStart":1735689600000}
        """)
        let vendor = ConnectedVendor(id: "vendor-cursor", kind: .cursorTeams, name: "Cursor Teams / Enterprise")
        let provider = CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: transport
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.costUSD ?? 0, 24.50, accuracy: 0.001)
        XCTAssertTrue(row.detail.contains("$24.50"))
        XCTAssertTrue(row.detail.contains("1,250 req"))
        XCTAssertTrue(row.detail.contains("cycle"))
        XCTAssertNil(row.resetAt)
        let requests = await transport.requests
        XCTAssertEqual(requests.first?.method, "POST")
        XCTAssertEqual(requests.first?.url.absoluteString, "https://api.cursor.com/teams/spend")
        XCTAssertEqual(requests.first?.headers["Content-Type"], "application/json")
        let expected = CursorTeamsParser.basicAuthorization(adminKey: "test-cursor-admin")
        XCTAssertEqual(requests.first?.headers["Authorization"], expected)
        XCTAssertTrue(expected.hasPrefix("Basic "))
        let decoded = Data(base64Encoded: String(expected.dropFirst(6)))
        XCTAssertEqual(String(data: decoded ?? Data(), encoding: .utf8), "test-cursor-admin:")
        let body = try JSONSerialization.jsonObject(with: requests.first?.body ?? Data()) as? [String: Any]
        XCTAssertEqual(body?["page"] as? Int, 1)
        XCTAssertEqual(body?["pageSize"] as? Int, 100)
        XCTAssertNil(body?["searchTerm"])
    }

    func testCursorTeamsPerMemberSpendAndSearchTerm() async throws {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: """
        {"teamMemberSpend":[{"includedSpendCents":200,"spendCents":50,"fastPremiumRequests":10},{"includedSpendCents":100,"fastPremiumRequests":5}],"totalPages":1}
        """)
        let vendor = ConnectedVendor(
            id: "vendor-cursor",
            kind: .cursorTeams,
            name: "Cursor Teams / Enterprise",
            searchTerm: "seat-1"
        )
        let provider = CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: transport
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.costUSD ?? 0, 3.50, accuracy: 0.001)
        XCTAssertTrue(row.detail.contains("$3.50"))
        XCTAssertTrue(row.detail.contains("15 req"))
        let requests = await transport.requests
        let body = try JSONSerialization.jsonObject(with: requests.first?.body ?? Data()) as? [String: Any]
        XCTAssertEqual(body?["searchTerm"] as? String, "seat-1")
    }

    func testCursorTeamsEmptyAndAuthErrors() async {
        let emptyTransport = MockTransport()
        await emptyTransport.enqueue(status: 200, json: "")
        let vendor = ConnectedVendor(id: "vendor-cursor", kind: .cursorTeams, name: "Cursor Teams / Enterprise")
        let emptyRow = await CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: emptyTransport
        ).fetch()
        XCTAssertEqual(emptyRow.status, .error)

        let unauthorized = MockTransport()
        await unauthorized.enqueue(status: 401, json: "{}")
        let unauthorizedRow = await CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: unauthorized
        ).fetch()
        XCTAssertEqual(unauthorizedRow.status, .error)
        XCTAssertTrue(unauthorizedRow.errorMessage?.contains("personal accounts have no official usage API") == true)
        XCTAssertFalse(unauthorizedRow.errorMessage?.contains("test-cursor-admin") == true)

        let forbidden = MockTransport()
        await forbidden.enqueue(status: 403, json: "{}")
        let forbiddenRow = await CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: forbidden
        ).fetch()
        XCTAssertEqual(forbiddenRow.status, .error)
        XCTAssertFalse(forbiddenRow.detail.contains("test-cursor-admin"))
    }

    func testCursorTeamsSnapshotOmitsMemberIdentity() async throws {
        let identity = ["seat-user", "example.test"].joined(separator: "@")
        let profile = "https://example.test/u/seat-user"
        let payload: [String: Any] = [
            "teamMemberSpend": [[
                "email": identity,
                "name": "Seat User",
                "profileUrl": profile,
                "overallSpendCents": 100
            ]],
            "totalPages": 1
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let json = String(data: data, encoding: .utf8) ?? "{}"
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: json)
        let vendor = ConnectedVendor(id: "vendor-cursor", kind: .cursorTeams, name: "Cursor Teams / Enterprise")
        let row = await CursorTeamsProvider(
            vendor: vendor,
            credentials: StaticCredentials(values: ["vendor-cursor": "test-cursor-admin"]),
            transport: transport
        ).fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.costUSD ?? 0, 1.0, accuracy: 0.001)
        let snapshot = UsageSnapshot(accounts: [row])
        let encoded = try JSONEncoder().encode(snapshot)
        let text = String(data: encoded, encoding: .utf8) ?? ""
        XCTAssertFalse(text.contains(identity))
        XCTAssertFalse(text.contains("Seat User"))
        XCTAssertFalse(text.contains(profile))
        XCTAssertFalse(row.name.contains(identity))
        XCTAssertFalse(row.detail.contains(identity))
        XCTAssertFalse(row.errorMessage?.contains(identity) == true)
    }
}
