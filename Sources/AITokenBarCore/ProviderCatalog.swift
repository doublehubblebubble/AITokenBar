import Foundation

public enum ProviderCatalog {
    public static func makeEnabled(
        settings: AppSettings,
        credentials: any CredentialProviding,
        transport: any HTTPTransport,
        storage: AppStoragePaths,
        claudeRoot: URL = LocalPaths.claudeProjects,
        codexRoot: URL = LocalPaths.codexSessions,
        orca: (any UsageProvider)? = nil
    ) -> [any UsageProvider] {
        var providers: [any UsageProvider] = []
        if settings.isEnabled(ProviderID.claudeCode) {
            providers.append(ClaudeCodeProvider(root: claudeRoot, cursorURL: storage.claudeCursors))
        }
        if settings.isEnabled(ProviderID.codexCLI) {
            providers.append(CodexCLIProvider(root: codexRoot, cursorURL: storage.codexCursors))
        }
        if settings.isEnabled(ProviderID.orca) {
            providers.append(orca ?? OrcaProvider())
        }
        if settings.isEnabled(ProviderID.ollama), let url = URL(string: settings.ollamaBaseURL) {
            providers.append(OllamaProvider(baseURL: url, transport: transport))
        }
        if settings.isEnabled(ProviderID.openAIOrg) {
            providers.append(
                OpenAIOrgProvider(
                    credentials: credentials,
                    transport: transport,
                    budgetUSD: settings.monthlyBudgetUSD
                )
            )
        }
        if settings.isEnabled(ProviderID.anthropicOrg) {
            providers.append(
                AnthropicOrgProvider(
                    credentials: credentials,
                    transport: transport,
                    budgetUSD: settings.monthlyBudgetUSD
                )
            )
        }
        if settings.isEnabled(ProviderID.prepaid) {
            providers.append(PrepaidLedgerProvider(ledger: settings.prepaid))
        }
        for manual in settings.manuals where manual.enabled {
            providers.append(ManualSnapshotProvider(account: manual))
        }
        return providers
    }
}
