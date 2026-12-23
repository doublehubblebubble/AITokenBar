import XCTest
@testable import AITokenBarCore

final class MenuBarAndSettingsTests: XCTestCase {
    func testMenuBarFormats() {
        let snapshot = UsageSnapshot(accounts: [
            AccountUsage(id: "a", name: "A", tier: .local, percentUsed: 68, costUSD: 11.40, detail: "68%"),
            AccountUsage(id: "b", name: "B", tier: .api, percentUsed: 20, costUSD: 1.10, detail: "$1.10")
        ])
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .percentAndCost), "AI 68% · $12.50")
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .percentOnly), "AI 68%")
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .costOnly), "AI $12.50")
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .notchCompact), "AI 68% $13")
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .icon), "")
        XCTAssertEqual(MenuBarLabel.detailText(snapshot: snapshot), "AI 68% · $12.50")
        XCTAssertFalse(MenuBarLabel.detailText(snapshot: snapshot).hasPrefix("AI AI"))
        XCTAssertEqual(AppSettings.default.menuBarFormat, .notchCompact)

        let empty = UsageSnapshot(accounts: [])
        XCTAssertEqual(MenuBarLabel.text(snapshot: empty, format: .percentAndCost), "AI")
        XCTAssertEqual(MenuBarLabel.text(snapshot: empty, format: .percentOnly), "AI")
        XCTAssertEqual(MenuBarLabel.text(snapshot: empty, format: .costOnly), "AI")
        XCTAssertEqual(MenuBarLabel.text(snapshot: empty, format: .notchCompact), "AI")
        XCTAssertEqual(MenuBarLabel.text(snapshot: empty, format: .icon), "")
        XCTAssertEqual(MenuBarLabel.detailText(snapshot: empty), "AI")
    }

    func testNotchCompactWholeDollarsAndDecodeFallback() throws {
        let snapshot = UsageSnapshot(accounts: [
            AccountUsage(id: "a", name: "A", tier: .api, percentUsed: 62, costUSD: 651.62, detail: "62%")
        ])
        XCTAssertEqual(MenuBarLabel.text(snapshot: snapshot, format: .notchCompact), "AI 62% $652")
        XCTAssertEqual(UsageFormat.usdWhole(651.62), "$652")

        let mixed = UsageSnapshot(accounts: [
            AccountUsage(id: ProviderID.claudeCode, name: "Claude Code", tier: .local, percentUsed: 62, costUSD: 651.62, detail: "62%"),
            AccountUsage(id: "orca:antigravity", name: "Antigravity", tier: .local, percentUsed: 100, detail: "100% · Gemini Models")
        ])
        XCTAssertEqual(MenuBarLabel.text(snapshot: mixed, format: .notchCompact), "AI 62% $652")

        let decoded = try JSONDecoder().decode(MenuBarFormat.self, from: Data(#""futureFormat""#.utf8))
        XCTAssertEqual(decoded, .notchCompact)
        let legacy = try JSONDecoder().decode(MenuBarFormat.self, from: Data(#""percentAndCost""#.utf8))
        XCTAssertEqual(legacy, .percentAndCost)
    }

    func testProgressTintThresholds() {
        XCTAssertEqual(ProgressTint.from(percent: 64), .normal)
        XCTAssertEqual(ProgressTint.from(percent: 65), .warning)
        XCTAssertEqual(ProgressTint.from(percent: 85), .danger)
    }

    func testSettingsExportRoundTripHasNoSecretFields() throws {
        var settings = AppSettings.default
        settings.monthlyBudgetUSD = 25
        settings.ollamaBaseURL = "http://localhost:11434"
        let data = try SettingsIO.exportData(settings)
        let json = String(data: data, encoding: .utf8) ?? ""
        XCTAssertFalse(json.lowercased().contains("secret"))
        XCTAssertFalse(json.lowercased().contains("apikey"))
        XCTAssertFalse(json.lowercased().contains("api_key"))
        let imported = try SettingsIO.importSettings(data)
        XCTAssertEqual(imported.monthlyBudgetUSD, 25)
        XCTAssertEqual(imported.refreshIntervalSeconds, 300)
    }

    func testDisabledProvidersAreOmittedFromCatalog() {
        var settings = AppSettings.default
        settings.providers = settings.providers.map { ProviderToggle(id: $0.id, enabled: false) }
        settings.manuals = settings.manuals.map {
            var copy = $0
            copy.enabled = false
            return copy
        }
        let providers = ProviderCatalog.makeEnabled(
            settings: settings,
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            storage: AppStoragePaths(directory: FileManager.default.temporaryDirectory)
        )
        XCTAssertTrue(providers.isEmpty)
    }

    func testRefreshPolicyBounds() {
        XCTAssertEqual(RefreshPolicy.intervalSeconds(10), 60)
        XCTAssertEqual(RefreshPolicy.intervalSeconds(300), 300)
        XCTAssertGreaterThanOrEqual(RefreshPolicy.tolerance(for: 300), 15)
    }
}
