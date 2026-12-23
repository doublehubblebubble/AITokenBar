import Foundation

public struct IncrementalRead: Sendable, Equatable {
    public var lines: [String]
    public var bytesRead: Int
    public var skippedUnchanged: Bool
    public var cursor: FileCursor

    public init(lines: [String], bytesRead: Int, skippedUnchanged: Bool, cursor: FileCursor) {
        self.lines = lines
        self.bytesRead = bytesRead
        self.skippedUnchanged = skippedUnchanged
        self.cursor = cursor
    }
}

public enum JSONLIncrementalReader {
    public static let chunkSize = 64 * 1024

    public static func fingerprint(of url: URL) throws -> (size: UInt64, mtime: TimeInterval) {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return (size, mtime)
    }

    /// Reads only newly appended complete lines. Unchanged files are not opened.
    public static func readNewLines(at url: URL, cursor: FileCursor?) throws -> IncrementalRead {
        let mark = try fingerprint(of: url)
        if let cursor, cursor.size == mark.size, cursor.mtime == mark.mtime, cursor.offset == mark.size {
            return IncrementalRead(
                lines: [],
                bytesRead: 0,
                skippedUnchanged: true,
                cursor: cursor
            )
        }

        var offset = cursor?.offset ?? 0
        if mark.size < offset {
            offset = 0
        }
        if mark.size == offset {
            let next = FileCursor(size: mark.size, mtime: mark.mtime, offset: offset)
            return IncrementalRead(lines: [], bytesRead: 0, skippedUnchanged: false, cursor: next)
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)

        var pending = Data()
        var lines: [String] = []
        var consumed = offset
        var bytesRead = 0

        while true {
            let chunk = handle.readData(ofLength: chunkSize)
            if chunk.isEmpty { break }
            bytesRead += chunk.count
            pending.append(chunk)
            while let newline = pending.firstIndex(of: 0x0A) {
                let lineData = pending.subdata(in: pending.startIndex..<newline)
                pending.removeSubrange(pending.startIndex...newline)
                consumed += UInt64(lineData.count + 1)
                if let text = decodeLine(lineData) {
                    lines.append(text)
                }
            }
        }

        let next = FileCursor(size: mark.size, mtime: mark.mtime, offset: consumed)
        return IncrementalRead(lines: lines, bytesRead: bytesRead, skippedUnchanged: false, cursor: next)
    }

    private static func decodeLine(_ data: Data) -> String? {
        var slice = data
        if slice.last == 0x0D {
            slice.removeLast()
        }
        guard !slice.isEmpty, let text = String(data: slice, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public enum LogDiscovery {
    public static func jsonlFiles(under root: URL) -> [URL] {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue else {
            return []
        }
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var files: [URL] = []
        for case let url as URL in enumerator {
            if url.pathExtension == "jsonl" {
                files.append(url)
            }
        }
        return files
    }
}
