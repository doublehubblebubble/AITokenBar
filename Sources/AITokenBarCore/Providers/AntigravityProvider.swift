import Foundation

public struct AntigravityProvider: MultiAccountProvider {
    public let id = ProviderID.antigravity
    public let displayName = "Antigravity"
    public let tier = ProviderTier.local

    private let runner: any CLICommandRunning
    private let candidates: @Sendable () -> [URL]
    private let timeout: TimeInterval

    public init(
        runner: any CLICommandRunning = ProcessCLIRunner(),
        candidates: @escaping @Sendable () -> [URL] = {
            CLIBinaryLocator.existing(
                CLIBinaryLocator.candidates(
                    homeRelative: ".gemini/bin/agy",
                    command: "agy",
                    extraPaths: ["/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
                )
            )
        },
        timeout: TimeInterval = 8
    ) {
        self.runner = runner
        self.candidates = candidates
        self.timeout = timeout
    }

    public func fetch() async -> AccountUsage {
        let rows = await fetchAccounts()
        return rows.first ?? hidden()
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
                let rows = AntigravityParser.accounts(from: result.stdout)
                if !rows.isEmpty { return rows }
            }
            // Unknown subcommand or any non-zero exit: try the next candidate binary.
            continue
        }
        return []
    }

    private func hidden() -> AccountUsage {
        AccountUsage(id: id, name: displayName, tier: tier, detail: "", status: .disabled)
    }
}
