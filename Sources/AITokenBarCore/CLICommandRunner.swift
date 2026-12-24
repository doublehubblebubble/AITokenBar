import Foundation

public struct CLICommandResult: Sendable, Equatable {
    public var exitCode: Int32
    public var stdout: Data
    public var stderr: Data

    public init(exitCode: Int32, stdout: Data, stderr: Data = Data()) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }

    public var combinedText: String {
        let out = String(data: stdout, encoding: .utf8) ?? ""
        let err = String(data: stderr, encoding: .utf8) ?? ""
        return out + "\n" + err
    }
}

public protocol CLICommandRunning: Sendable {
    func run(binary: URL, arguments: [String], timeout: TimeInterval, maxBytes: Int) async -> CLICommandResult?
}

public enum CLIBinaryLocator {
    public static func candidates(
        homeRelative: String,
        command: String,
        home: URL = LocalPaths.home,
        pathEnvironment: String? = ProcessInfo.processInfo.environment["PATH"],
        extraPaths: [String] = []
    ) -> [URL] {
        var urls: [URL] = []
        var seen = Set<String>()
        func append(_ path: String) {
            let url = URL(fileURLWithPath: path)
            if seen.insert(url.path).inserted {
                urls.append(url)
            }
        }
        append(home.appendingPathComponent(homeRelative).path)
        for part in (pathEnvironment ?? "").split(separator: ":") where !part.isEmpty {
            append(URL(fileURLWithPath: String(part), isDirectory: true).appendingPathComponent(command).path)
        }
        for path in extraPaths {
            append(path)
        }
        return urls
    }

    public static func existing(
        _ candidates: [URL],
        fileManager: FileManager = .default
    ) -> [URL] {
        candidates.filter { fileManager.isExecutableFile(atPath: $0.path) }
    }
}

public struct ProcessCLIRunner: CLICommandRunning {
    public init() {}

    public func run(binary: URL, arguments: [String], timeout: TimeInterval, maxBytes: Int) async -> CLICommandResult? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Self.runSync(binary: binary, arguments: arguments, timeout: timeout, maxBytes: maxBytes))
            }
        }
    }

    private static func runSync(binary: URL, arguments: [String], timeout: TimeInterval, maxBytes: Int) -> CLICommandResult? {
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            return CLICommandResult(exitCode: 124, stdout: Data(), stderr: Data())
        }
        let out = stdout.fileHandleForReading.readDataToEndOfFile()
        let err = stderr.fileHandleForReading.readDataToEndOfFile()
        return CLICommandResult(
            exitCode: process.terminationStatus,
            stdout: Data(out.prefix(maxBytes)),
            stderr: Data(err.prefix(maxBytes))
        )
    }
}

public enum QuotaJSON {
    public static func percentUsed(remainingFraction: Double) -> Double {
        min(100, max(0, (1.0 - remainingFraction) * 100.0))
    }

    public static func doubleValue(_ raw: Any?) -> Double? {
        if let value = raw as? Double { return value }
        if let value = raw as? Int { return Double(value) }
        if let value = raw as? NSNumber { return value.doubleValue }
        if let value = raw as? String { return Double(value) }
        return nil
    }

    public static func firstNumber(in object: Any, path: String) -> Double? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            var current: Any? = object
            for part in trimmed.split(separator: ".") {
                current = (current as? [String: Any])?[String(part)]
            }
            return doubleValue(current)
        }
        return commonBalance(in: object)
    }

    public static func commonBalance(in object: Any) -> Double? {
        let keys = [
            "balance", "remaining", "available_balance", "total_credits",
            "prepaid_balance", "amount", "total_balance", "totalBalance"
        ]
        if let dict = object as? [String: Any] {
            for key in keys {
                if let value = doubleValue(dict[key]) { return value }
            }
            if let data = dict["data"] {
                return commonBalance(in: data)
            }
        }
        return doubleValue(object)
    }
}
