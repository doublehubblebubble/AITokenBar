import Foundation

public enum LocalProbeBadge: String, Sendable, Equatable {
    case found = "Found"
    case running = "Running"
    case detected = "Detected"
    case updateNeeded = "Update needed"
    case notInstalled = "Not installed"
    case notFound = "Not found"
    case notRunning = "Not running"
}

public struct LocalDetectionSnapshot: Sendable, Equatable {
    public var claude: LocalProbeBadge
    public var codex: LocalProbeBadge
    public var antigravity: LocalProbeBadge
    public var grok: LocalProbeBadge
    public var ollama: LocalProbeBadge
    public var antigravityNote: String
    public var grokNote: String

    public init(
        claude: LocalProbeBadge = .notInstalled,
        codex: LocalProbeBadge = .notInstalled,
        antigravity: LocalProbeBadge = .notFound,
        grok: LocalProbeBadge = .notFound,
        ollama: LocalProbeBadge = .notRunning,
        antigravityNote: String = "",
        grokNote: String = ""
    ) {
        self.claude = claude
        self.codex = codex
        self.antigravity = antigravity
        self.grok = grok
        self.ollama = ollama
        self.antigravityNote = antigravityNote
        self.grokNote = grokNote
    }
}

public enum LocalDetector {
    public static func directoryBadge(_ url: URL, fileManager: FileManager = .default) -> LocalProbeBadge {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .notInstalled
        }
        return .found
    }

    public static func probeOllama(baseURL: URL, transport: any HTTPTransport) async -> LocalProbeBadge {
        let root = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: root + "/api/tags") else { return .notRunning }
        do {
            let response = try await transport.send(HTTPRequest(url: url, timeout: 0.8))
            return response.statusCode == 200 ? .detected : .notRunning
        } catch {
            return .notRunning
        }
    }

    public static func antigravityCandidates(
        home: URL = LocalPaths.home,
        pathEnvironment: String? = ProcessInfo.processInfo.environment["PATH"],
        fileManager: FileManager = .default
    ) -> [URL] {
        CLIBinaryLocator.existing(
            CLIBinaryLocator.candidates(
                homeRelative: ".gemini/bin/agy",
                command: "agy",
                home: home,
                pathEnvironment: pathEnvironment,
                extraPaths: ["/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
            ),
            fileManager: fileManager
        )
    }

    public static func grokCandidates(
        home: URL = LocalPaths.home,
        pathEnvironment: String? = ProcessInfo.processInfo.environment["PATH"],
        fileManager: FileManager = .default
    ) -> [URL] {
        CLIBinaryLocator.existing(
            CLIBinaryLocator.candidates(
                homeRelative: ".grok/bin/grok",
                command: "grok",
                home: home,
                pathEnvironment: pathEnvironment,
                extraPaths: ["/opt/homebrew/bin/grok", "/usr/local/bin/grok"]
            ),
            fileManager: fileManager
        )
    }

    public static func probeAntigravity(
        candidates: [URL],
        runner: any CLICommandRunning
    ) async -> (LocalProbeBadge, String) {
        guard !candidates.isEmpty else { return (.notFound, "") }
        var sawUnknown = false
        for binary in candidates {
            guard let result = await runner.run(
                binary: binary,
                arguments: ["usage", "--json"],
                timeout: 8,
                maxBytes: 256 * 1024
            ) else { continue }
            if result.exitCode == 0, !AntigravityParser.accounts(from: result.stdout).isEmpty {
                return (.detected, "")
            }
            if AntigravityParser.looksLikeUnknownCommand(result) || result.exitCode != 0 {
                sawUnknown = sawUnknown || AntigravityParser.looksLikeUnknownCommand(result)
                continue
            }
        }
        if sawUnknown {
            return (.updateNeeded, "Found — run agy update for quota")
        }
        return (.detected, "")
    }

    public static func probeGrok(
        candidates: [URL],
        runner: any CLICommandRunning
    ) async -> (LocalProbeBadge, String) {
        guard !candidates.isEmpty else { return (.notFound, "") }
        for binary in candidates {
            guard let result = await runner.run(
                binary: binary,
                arguments: ["usage", "--json"],
                timeout: 5,
                maxBytes: 256 * 1024
            ) else { continue }
            if result.exitCode == 0, !GrokUsageParser.accounts(from: result.stdout).isEmpty {
                return (.detected, "")
            }
            if GrokUsageParser.isUnsupported(result) {
                return (
                    .detected,
                    "Found · CLI plan usage not available yet. Use /usage in grok, or connect an xAI API key for prepaid balance."
                )
            }
        }
        return (
            .detected,
            "Found · CLI plan usage not available yet. Use /usage in grok, or connect an xAI API key for prepaid balance."
        )
    }

    public static func detect(
        claudeRoot: URL = LocalPaths.claudeProjects,
        codexRoot: URL = LocalPaths.codexSessions,
        ollamaBaseURL: URL,
        transport: any HTTPTransport,
        fileManager: FileManager = .default,
        runner: any CLICommandRunning = ProcessCLIRunner(),
        agyCandidates: [URL]? = nil,
        grokBinaries: [URL]? = nil
    ) async -> LocalDetectionSnapshot {
        let agy = agyCandidates ?? antigravityCandidates(fileManager: fileManager)
        let grok = grokBinaries ?? grokCandidates(fileManager: fileManager)
        let agyProbe = await probeAntigravity(candidates: agy, runner: runner)
        let grokProbe = await probeGrok(candidates: grok, runner: runner)
        return LocalDetectionSnapshot(
            claude: directoryBadge(claudeRoot, fileManager: fileManager),
            codex: directoryBadge(codexRoot, fileManager: fileManager),
            antigravity: agyProbe.0,
            grok: grokProbe.0,
            ollama: await probeOllama(baseURL: ollamaBaseURL, transport: transport),
            antigravityNote: agyProbe.1,
            grokNote: grokProbe.1
        )
    }
}
