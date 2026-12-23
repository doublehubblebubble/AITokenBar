import XCTest
@testable import AITokenBarCore

final class CodexParserTests: XCTestCase {
    func testReadsRateLimitWindowsAndIgnoresEmptyTrailingSnapshot() {
        var state = CodexFileState()
        CodexParser.apply(lines: [
            tokenLine(primary: 62, secondary: 81, input: 100, cached: 40, output: 10),
            #"{"timestamp":"2026-01-02T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"primary":null,"secondary":null}}}"#
        ], state: &state)

        XCTAssertEqual(state.primaryPercent, 62)
        XCTAssertEqual(state.secondaryPercent, 81)
        XCTAssertEqual(state.tokens.input, 60)
        XCTAssertEqual(state.tokens.cacheRead, 40)
        XCTAssertEqual(state.tokens.output, 10)
        let window = CodexParser.tightestWindow(state)
        XCTAssertEqual(window?.percent, 81)
    }

    func testIncrementalCodexResume() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("rollout-synth.jsonl")
        try (tokenLine(primary: 10, secondary: 20, input: 50, cached: 10, output: 5) + "\n")
            .write(to: file, atomically: true, encoding: .utf8)

        let cursor = root.appendingPathComponent("cursors-codex.json")
        let provider = CodexCLIProvider(root: root, cursorURL: cursor)
        let first = await provider.fetch()
        XCTAssertEqual(first.percentUsed, 20)

        let again = await provider.fetch()
        XCTAssertEqual(again.percentUsed, 20)
        let saved = JSONFileStore.load(CursorState.self, from: cursor)
        XCTAssertEqual(saved?.files[file.path]?.offset, saved?.files[file.path]?.size)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((tokenLine(primary: 33, secondary: 44, input: 80, cached: 10, output: 9) + "\n").utf8))
        try handle.close()

        let third = await provider.fetch()
        XCTAssertEqual(third.percentUsed, 44)
        XCTAssertEqual(third.tokens?.output, 9)
    }

    private func tokenLine(primary: Double, secondary: Double, input: Int, cached: Int, output: Int) -> String {
        """
        {"timestamp":"2026-01-02T03:04:05.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\(input),"cached_input_tokens":\(cached),"output_tokens":\(output),"reasoning_output_tokens":0,"total_tokens":\(input + output)},"last_token_usage":{"input_tokens":1,"cached_input_tokens":0,"output_tokens":1,"reasoning_output_tokens":0,"total_tokens":2},"model_context_window":1000},"rate_limits":{"limit_id":"codex","plan_type":"synth","primary":{"used_percent":\(primary),"window_minutes":300,"resets_at":1790000000},"secondary":{"used_percent":\(secondary),"window_minutes":10080,"resets_at":1790500000}}}}
        """
    }
}
