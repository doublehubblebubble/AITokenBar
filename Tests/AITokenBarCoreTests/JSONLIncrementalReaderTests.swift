import XCTest
@testable import AITokenBarCore

final class JSONLIncrementalReaderTests: XCTestCase {
    func testUnchangedFileIsNotReparsed() throws {
        let url = try writeTempJSONL("""
        {"n":1}
        {"n":2}

        """)
        let first = try JSONLIncrementalReader.readNewLines(at: url, cursor: nil)
        XCTAssertEqual(first.lines.count, 2)
        XCTAssertGreaterThan(first.bytesRead, 0)

        let second = try JSONLIncrementalReader.readNewLines(at: url, cursor: first.cursor)
        XCTAssertTrue(second.skippedUnchanged)
        XCTAssertEqual(second.bytesRead, 0)
        XCTAssertTrue(second.lines.isEmpty)
    }

    func testAppendedLineReadsOnlyNewBytes() throws {
        let url = try writeTempJSONL("{\"n\":1}\n")
        let first = try JSONLIncrementalReader.readNewLines(at: url, cursor: nil)
        XCTAssertEqual(first.lines, ["{\"n\":1}"])

        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"n\":2}\n".utf8))
        try handle.close()

        let second = try JSONLIncrementalReader.readNewLines(at: url, cursor: first.cursor)
        XCTAssertFalse(second.skippedUnchanged)
        XCTAssertEqual(second.lines, ["{\"n\":2}"])
        XCTAssertEqual(second.bytesRead, "{\"n\":2}\n".utf8.count)
    }

    func testTruncatedFileResetsOffset() throws {
        let url = try writeTempJSONL("{\"n\":1}\n{\"n\":2}\n")
        let first = try JSONLIncrementalReader.readNewLines(at: url, cursor: nil)
        try "{\"n\":9}\n".write(to: url, atomically: true, encoding: .utf8)
        let second = try JSONLIncrementalReader.readNewLines(at: url, cursor: first.cursor)
        XCTAssertEqual(second.lines, ["{\"n\":9}"])
    }

    func testIncompleteTrailingLineIsHeldUntilNewline() throws {
        let url = try writeTempJSONL("{\"n\":1}")
        let first = try JSONLIncrementalReader.readNewLines(at: url, cursor: nil)
        XCTAssertTrue(first.lines.isEmpty)
        XCTAssertEqual(first.cursor.offset, 0)

        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n".utf8))
        try handle.close()

        let second = try JSONLIncrementalReader.readNewLines(at: url, cursor: first.cursor)
        XCTAssertEqual(second.lines, ["{\"n\":1}"])
    }
}

func writeTempJSONL(_ contents: String) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("sample.jsonl")
    try contents.write(to: url, atomically: true, encoding: .utf8)
    return url
}
