import Foundation

public enum ProviderCatalog {
    public static func makeEnabled(
        settings: AppSettings,
        credentials: any CredentialProviding,
        transport: any HTTPTransport,
        storage: AppStoragePaths,
        claudeRoot: URL = LocalPaths.claudeProjects,
        codexRoot: URL = LocalPaths.codexSessions,
        cliRunner: any CLICommandRunning = ProcessCLIRunner()
    ) -> [any UsageProvider] {
        var providers: [any UsageProvider] = []
        if settings.isEnabled(ProviderID.claudeCode) {
            providers.append(ClaudeCodeProvider(root: claudeRoot, cursorURL: storage.claudeCursors))
        }
        if settings.isEnabled(ProviderID.codexCLI) {
            providers.append(CodexCLIProvider(root: codexRoot, cursorURL: storage.codexCursors))
        }
        if settings.isEnabled(ProviderID.antigravity) {
            providers.append(AntigravityProvider(runner: cliRunner))
        }
        if settings.isEnabled(ProviderID.grokCLI) {
            providers.append(GrokCLIProvider(runner: cliRunner))
        }
        if settings.isEnabled(ProviderID.ollama), let url = URL(string: settings.ollamaBaseURL) {
            providers.append(OllamaProvider(baseURL: url, transport: transport))
        }
        for vendor in settings.vendors where vendor.enabled {
            switch vendor.kind {
            case .openAIOrg:
                providers.append(
                    OpenAIOrgProvider(
                        credentials: credentials,
                        transport: transport,
                        budgetUSD: settings.monthlyBudgetUSD
                    )
                )
            case .anthropicOrg:
                providers.append(
                    AnthropicOrgProvider(
                        credentials: credentials,
                        transport: transport,
                        budgetUSD: settings.monthlyBudgetUSD
                    )
                )
            case .xaiBalance:
                providers.append(XAIManagementProvider(vendor: vendor, credentials: credentials, transport: transport))
            case .cursorTeams:
                providers.append(CursorTeamsProvider(vendor: vendor, credentials: credentials, transport: transport))
            case .customEndpoint:
                providers.append(CustomEndpointProvider(vendor: vendor, credentials: credentials, transport: transport))
            default:
                providers.append(PresetBalanceProvider(vendor: vendor, credentials: credentials, transport: transport))
            }
        }
        return providers
    }
}
