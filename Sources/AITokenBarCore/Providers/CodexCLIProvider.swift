import Foundation

public struct CodexCLIProvider: UsageProvider {
    public let id = ProviderID.codexCLI
    public let displayName = "Codex CLI"
    public let tier = ProviderTier.local

    private let root: URL
    private let cursorURL: URL

    public init(root: URL = LocalPaths.codexSessions, cursorURL: URL) {
        self.root = root
        self.cursorURL = cursorURL
    }

    public func fetch() async -> AccountUsage {
        scan()
    }

    private func scan() -> AccountUsage {
        var state = JSONFileStore.load(CursorState.self, from: cursorURL) ?? CursorState()
        let files = LogDiscovery.jsonlFiles(under: root)
        if files.isEmpty && state.codexFiles.isEmpty {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "No local logs",
                status: .needsSetup,
                errorMessage: "Codex CLI session logs were not found."
            )
        }

        var livePaths = Set<String>()
        for file in files {
            livePaths.insert(file.path)
            do {
                let previous = state.files[file.path]
                let read = try JSONLIncrementalReader.readNewLines(at: file, cursor: previous)
                state.files[file.path] = read.cursor
                if read.skippedUnchanged { continue }
                var fileState = state.codexFiles[file.path] ?? CodexFileState()
                if let previous, read.cursor.offset < previous.offset {
                    fileState = CodexFileState()
                }
                if !read.lines.isEmpty {
                    CodexParser.apply(lines: read.lines, state: &fileState)
                    state.codexFiles[file.path] = fileState
                } else if state.codexFiles[file.path] == nil {
                    state.codexFiles[file.path] = fileState
                }
            } catch {
                continue
            }
        }

        try? JSONFileStore.save(state, to: cursorURL)

        var tokens = TokenCounts()
        var latest: CodexFileState?
        for (path, fileState) in state.codexFiles where livePaths.contains(path) || files.isEmpty {
            tokens = tokens + fileState.tokens
            if let last = fileState.lastEventAt {
                if latest?.lastEventAt == nil || last > (latest?.lastEventAt ?? .distantPast) {
                    latest = fileState
                }
            } else if latest == nil {
                latest = fileState
            }
        }

        let window = latest.flatMap(CodexParser.tightestWindow)
        let percent = window?.percent
        var detail = UsageFormat.tokens(tokens)
        if let percent {
            detail = "\(UsageFormat.percent(percent)) · \(detail)"
        }
        return AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            percentUsed: percent,
            tokens: tokens,
            detail: detail,
            resetAt: window?.reset,
            status: .ok
        )
    }
}
