import Foundation

public enum CodexParser {
    /// Updates per-file Codex state from newly appended JSONL lines.
    /// `total_token_usage` is cumulative per session file. The last rate-limit
    /// snapshot that still has a window wins; trailing empty snapshots are ignored.
    public static func apply(lines: [String], state: inout CodexFileState) {
        for line in lines {
            apply(line: line, state: &state)
        }
    }

    public static func apply(line: String, state: inout CodexFileState) {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        let payload = object["payload"] as? [String: Any]
        let payloadType = payload?["type"] as? String
        guard payloadType == "token_count" else { return }

        if let info = payload?["info"] as? [String: Any],
           let total = info["total_token_usage"] as? [String: Any] {
            let input = intValue(total["input_tokens"])
            let cached = intValue(total["cached_input_tokens"])
            state.tokens = TokenCounts(
                input: max(0, input - cached),
                output: intValue(total["output_tokens"]) + intValue(total["reasoning_output_tokens"]),
                cacheRead: cached,
                cacheWrite: intValue(total["cache_write_input_tokens"])
            )
        }

        if let stamp = ISO8601.parse(object["timestamp"] as? String) {
            state.lastEventAt = stamp
        }

        guard let limits = payload?["rate_limits"] as? [String: Any] else { return }
        if let primary = window(limits["primary"]) {
            state.primaryPercent = primary.percent
            state.primaryReset = primary.reset
        }
        if let secondary = window(limits["secondary"]) {
            state.secondaryPercent = secondary.percent
            state.secondaryReset = secondary.reset
        }
    }

    public static func tightestWindow(_ state: CodexFileState) -> (percent: Double, reset: Date?)? {
        var best: (Double, Date?)?
        if let p = state.primaryPercent {
            best = (p, state.primaryReset)
        }
        if let s = state.secondaryPercent {
            if best == nil || s > best!.0 {
                best = (s, state.secondaryReset)
            }
        }
        return best
    }

    private static func window(_ any: Any?) -> (percent: Double, reset: Date?)? {
        guard let object = any as? [String: Any] else { return nil }
        guard let percent = doubleValue(object["used_percent"]) else { return nil }
        var reset: Date?
        if let seconds = intOptional(object["resets_at"]) {
            reset = Date(timeIntervalSince1970: TimeInterval(seconds))
        }
        return (percent, reset)
    }

    private static func intValue(_ any: Any?) -> Int {
        intOptional(any) ?? 0
    }

    private static func intOptional(_ any: Any?) -> Int? {
        if let n = any as? Int { return n }
        if let n = any as? Double { return Int(n) }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let n = any as? Double { return n }
        if let n = any as? Int { return Double(n) }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }
}
