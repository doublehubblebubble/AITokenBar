import Foundation

public struct OrcaCommandResult: Sendable, Equatable {
    public var exitCode: Int32
    public var stdout: Data

    public init(exitCode: Int32, stdout: Data) {
        self.exitCode = exitCode
        self.stdout = stdout
    }
}

public protocol OrcaRunning: Sendable {
    func runAccountList(binary: URL, timeout: TimeInterval, maxBytes: Int) async -> OrcaCommandResult?
}

public enum OrcaLocator {
    public static let bundledBinary = "/Applications/Orca.app/Contents/Resources/bin/orca"

    public static func resolve(
        fileManager: FileManager = .default,
        pathEnvironment: String? = ProcessInfo.processInfo.environment["PATH"],
        bundledPath: String = bundledBinary
    ) -> URL? {
        if fileManager.isExecutableFile(atPath: bundledPath) {
            return URL(fileURLWithPath: bundledPath)
        }
        let parts = (pathEnvironment ?? "").split(separator: ":")
        for part in parts where !part.isEmpty {
            let candidate = URL(fileURLWithPath: String(part), isDirectory: true).appendingPathComponent("orca")
            if fileManager.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }
}

public struct ProcessOrcaRunner: OrcaRunning {
    public init() {}

    public func runAccountList(binary: URL, timeout: TimeInterval, maxBytes: Int) async -> OrcaCommandResult? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Self.runSync(binary: binary, timeout: timeout, maxBytes: maxBytes))
            }
        }
    }

    private static func runSync(binary: URL, timeout: TimeInterval, maxBytes: Int) -> OrcaCommandResult? {
        let process = Process()
        process.executableURL = binary
        process.arguments = ["account", "list", "--json"]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }

        let handle = stdout.fileHandleForReading
        var data = Data()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline && data.count < maxBytes {
            let chunk = handle.availableData
            if chunk.isEmpty {
                Thread.sleep(forTimeInterval: 0.02)
                continue
            }
            let room = maxBytes - data.count
            data.append(chunk.prefix(room))
        }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            return OrcaCommandResult(exitCode: 124, stdout: Data())
        }
        if data.count < maxBytes {
            let rest = handle.readDataToEndOfFile()
            data.append(rest.prefix(maxBytes - data.count))
        }
        return OrcaCommandResult(exitCode: process.terminationStatus, stdout: data)
    }
}

public struct OrcaProvider: MultiAccountProvider {
    public let id = ProviderID.orca
    public let displayName = "Orca"
    public let tier = ProviderTier.local

    private let runner: any OrcaRunning
    private let locate: @Sendable () -> URL?
    private let timeout: TimeInterval
    private let maxBytes: Int

    public init(
        runner: any OrcaRunning = ProcessOrcaRunner(),
        locate: @escaping @Sendable () -> URL? = { OrcaLocator.resolve() },
        timeout: TimeInterval = 5,
        maxBytes: Int = 512 * 1024
    ) {
        self.runner = runner
        self.locate = locate
        self.timeout = timeout
        self.maxBytes = maxBytes
    }

    public func fetch() async -> AccountUsage {
        let rows = await fetchAccounts()
        return rows.first ?? AccountUsage(id: id, name: displayName, tier: tier, detail: "", status: .disabled)
    }

    public func fetchAccounts() async -> [AccountUsage] {
        guard let binary = locate() else { return [] }
        guard let result = await runner.runAccountList(binary: binary, timeout: timeout, maxBytes: maxBytes),
              result.exitCode == 0 else {
            return []
        }
        return OrcaParser.accounts(from: result.stdout)
    }
}
