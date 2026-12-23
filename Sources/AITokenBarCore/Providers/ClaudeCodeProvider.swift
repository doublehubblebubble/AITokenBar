import Foundation

public struct ClaudeCodeProvider: UsageProvider {
    public let id = ProviderID.claudeCode
    public let displayName = "Claude Code"
    public let tier = ProviderTier.local

    private let root: URL
    private let cursorURL: URL

    public init(root: URL = LocalPaths.claudeProjects, cursorURL: URL) {
        self.root = root
        self.cursorURL = cursorURL
    }

    public func fetch() async -> AccountUsage {
        scan()
    }

    private func scan() -> AccountUsage {
        var state = JSONFileStore.load(CursorState.self, from: cursorURL) ?? CursorState()
        let monthKey = MonthClock.key()
        if state.claudeMonthKey != monthKey {
            state.claudeMonthKey = monthKey
            state.claudeMessages = [:]
            state.claudeMessageModels = [:]
            state.claudeMonthTokens = TokenCounts()
            state.claudeMonthCost = 0
            state.files = [:]
        }

        let files = LogDiscovery.jsonlFiles(under: root)
        if files.isEmpty && state.claudeMonthTokens.total == 0 {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "No local logs",
                resetAt: MonthClock.startOfNextMonth(),
                status: .needsSetup,
                errorMessage: "Claude Code logs were not found."
            )
        }

        var parsedBytes = 0
        for file in files {
            do {
                let read = try JSONLIncrementalReader.readNewLines(at: file, cursor: state.files[file.path])
                state.files[file.path] = read.cursor
                parsedBytes += read.bytesRead
                if read.lines.isEmpty { continue }
                _ = ClaudeCodeParser.apply(
                    lines: read.lines,
                    monthKey: monthKey,
                    messages: &state.claudeMessages,
                    models: &state.claudeMessageModels,
                    monthTokens: &state.claudeMonthTokens,
                    monthCost: &state.claudeMonthCost
                )
            } catch {
                continue
            }
        }

        try? JSONFileStore.save(state, to: cursorURL)
        _ = parsedBytes

        let tokens = state.claudeMonthTokens
        let cost = state.claudeMonthCost
        return AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            costUSD: cost,
            tokens: tokens,
            detail: "\(UsageFormat.usd(cost)) · \(UsageFormat.tokens(tokens))",
            resetAt: MonthClock.startOfNextMonth(),
            status: .ok
        )
    }
}
