import Foundation

public enum LocalProbeBadge: String, Sendable, Equatable {
    case found = "Found"
    case running = "Running"
    case detected = "Detected"
    case notInstalled = "Not installed"
    case notRunning = "Not running"
}

public struct LocalDetectionSnapshot: Sendable, Equatable {
    public var claude: LocalProbeBadge
    public var codex: LocalProbeBadge
    public var orca: LocalProbeBadge
    public var ollama: LocalProbeBadge

    public init(
        claude: LocalProbeBadge = .notInstalled,
        codex: LocalProbeBadge = .notInstalled,
        orca: LocalProbeBadge = .notInstalled,
        ollama: LocalProbeBadge = .notRunning
    ) {
        self.claude = claude
        self.codex = codex
        self.orca = orca
        self.ollama = ollama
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

    public static func orcaBadge(locate: () -> URL? = { OrcaLocator.resolve() }) -> LocalProbeBadge {
        locate() == nil ? .notInstalled : .found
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

    public static func detect(
        claudeRoot: URL = LocalPaths.claudeProjects,
        codexRoot: URL = LocalPaths.codexSessions,
        ollamaBaseURL: URL,
        transport: any HTTPTransport,
        fileManager: FileManager = .default,
        locateOrca: () -> URL? = { OrcaLocator.resolve() }
    ) async -> LocalDetectionSnapshot {
        LocalDetectionSnapshot(
            claude: directoryBadge(claudeRoot, fileManager: fileManager),
            codex: directoryBadge(codexRoot, fileManager: fileManager),
            orca: orcaBadge(locate: locateOrca),
            ollama: await probeOllama(baseURL: ollamaBaseURL, transport: transport)
        )
    }
}
