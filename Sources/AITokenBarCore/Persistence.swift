import Foundation

public enum JSONFileStore {
    public static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    public static func save<T: Encodable>(_ value: T, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: url, options: .atomic)
    }
}

public struct AppStoragePaths: Sendable {
    public var directory: URL
    public var snapshot: URL
    public var settings: URL
    public var claudeCursors: URL
    public var codexCursors: URL

    public init(directory: URL = LocalPaths.supportDirectory()) {
        self.directory = directory
        self.snapshot = directory.appendingPathComponent("snapshot.json")
        self.settings = directory.appendingPathComponent("settings.json")
        self.claudeCursors = directory.appendingPathComponent("cursors-claude.json")
        self.codexCursors = directory.appendingPathComponent("cursors-codex.json")
    }
}

public enum SettingsIO {
    /// Non-sensitive settings only. Keychain secrets are never part of `AppSettings`.
    public static func exportData(_ settings: AppSettings) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(settings)
    }

    public static func importSettings(_ data: Data) throws -> AppSettings {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppSettings.self, from: data)
    }
}
