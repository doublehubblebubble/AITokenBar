import Foundation

public struct GrokCLIProvider: MultiAccountProvider {
    public let id = ProviderID.grokCLI
    public let displayName = "Grok"
    public let tier = ProviderTier.local

    private let runner: any CLICommandRunning
    private let candidates: @Sendable () -> [URL]
    private let timeout: TimeInterval

    public init(
        runner: any CLICommandRunning = ProcessCLIRunner(),
        candidates: @escaping @Sendable () -> [URL] = {
            CLIBinaryLocator.existing(
                CLIBinaryLocator.candidates(
                    homeRelative: ".grok/bin/grok",
                    command: "grok",
                    extraPaths: ["/opt/homebrew/bin/grok", "/usr/local/bin/grok"]
                )
            )
        },
        timeout: TimeInterval = 5
    ) {
        self.runner = runner
        self.candidates = candidates
        self.timeout = timeout
    }

    public func fetch() async -> AccountUsage {
        let rows = await fetchAccounts()
        return rows.first ?? AccountUsage(id: id, name: displayName, tier: tier, detail: "", status: .disabled)
    }

    public func fetchAccounts() async -> [AccountUsage] {
        let binaries = candidates()
        guard !binaries.isEmpty else { return [] }
        for binary in binaries {
            guard let result = await runner.run(
                binary: binary,
                arguments: ["usage", "--json"],
                timeout: timeout,
                maxBytes: 256 * 1024
            ) else { continue }
            if result.exitCode == 0 {
                let rows = GrokUsageParser.accounts(from: result.stdout)
                if !rows.isEmpty { return rows }
            }
            if GrokUsageParser.isUnsupported(result) {
                return []
            }
        }
        // Current CLI builds cannot show plan usage. Stay silent in the popover.
        return []
    }
}
