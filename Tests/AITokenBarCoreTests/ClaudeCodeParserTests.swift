import XCTest
@testable import AITokenBarCore

final class ClaudeCodeParserTests: XCTestCase {
    func testDedupesSplitAssistantLinesByMessageID() {
        let lineA = assistantLine(id: "msg_synth_1", output: 10)
        let lineB = assistantLine(id: "msg_synth_1", output: 40)
        var messages: [String: TokenCounts] = [:]
        var models: [String: String] = [:]
        var tokens = TokenCounts()
        var cost = 0.0
        _ = ClaudeCodeParser.apply(
            lines: [lineA, lineB],
            monthKey: MonthClock.key(),
            messages: &messages,
            models: &models,
            monthTokens: &tokens,
            monthCost: &cost
        )
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(tokens.output, 40)
        XCTAssertEqual(tokens.input, 5)
        XCTAssertEqual(tokens.cacheRead, 7)
        XCTAssertEqual(tokens.cacheWrite, 3)
    }

    func testIncrementalProviderResume() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("session.jsonl")
        try (assistantLine(id: "msg_synth_a", output: 11) + "\n").write(to: file, atomically: true, encoding: .utf8)

        let cursor = root.appendingPathComponent("cursors-claude.json")
        let provider = ClaudeCodeProvider(root: root, cursorURL: cursor)
        let first = await provider.fetch()
        XCTAssertEqual(first.tokens?.output, 11)

        let firstCursor = JSONFileStore.load(CursorState.self, from: cursor)
        XCTAssertEqual(firstCursor?.files[file.path]?.offset, firstCursor?.files[file.path]?.size)

        let second = await provider.fetch()
        XCTAssertEqual(second.tokens?.output, 11)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((assistantLine(id: "msg_synth_b", output: 9) + "\n").utf8))
        try handle.close()

        let third = await provider.fetch()
        XCTAssertEqual(third.tokens?.output, 20)
    }

    private func assistantLine(id: String, output: Int) -> String {
        """
        {"type":"assistant","timestamp":"\(ISO8601.string(from: Date()))","uuid":"evt-\(id)-\(output)","message":{"id":"\(id)","model":"claude-sonnet-synth","role":"assistant","usage":{"input_tokens":5,"output_tokens":\(output),"cache_read_input_tokens":7,"cache_creation_input_tokens":3}}}
        """
    }
}
