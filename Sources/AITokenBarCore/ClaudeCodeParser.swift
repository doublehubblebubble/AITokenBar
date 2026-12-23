import Foundation

public struct ClaudeParseDelta: Sendable, Equatable {
    public var tokens: TokenCounts
    public var estimatedCostUSD: Double
    public var messagesUpdated: Int

    public init(tokens: TokenCounts = TokenCounts(), estimatedCostUSD: Double = 0, messagesUpdated: Int = 0) {
        self.tokens = tokens
        self.estimatedCostUSD = estimatedCostUSD
        self.messagesUpdated = messagesUpdated
    }
}

public enum ClaudeCodeParser {
    /// Applies newly read JSONL lines onto month-to-date totals.
    /// One API reply can span several lines that share `message.id`; keep the max `output_tokens`.
    public static func apply(
        lines: [String],
        monthKey: String,
        messages: inout [String: TokenCounts],
        models: inout [String: String],
        monthTokens: inout TokenCounts,
        monthCost: inout Double
    ) -> ClaudeParseDelta {
        var delta = ClaudeParseDelta()
        for line in lines {
            guard let parsed = parseAssistant(line) else { continue }
            if let stamp = parsed.timestamp, MonthClock.key(for: stamp) != monthKey {
                continue
            }
            let previous = messages[parsed.id]
            if let previous {
                if parsed.tokens.output < previous.output,
                   parsed.tokens.input == previous.input,
                   parsed.tokens.cacheRead == previous.cacheRead,
                   parsed.tokens.cacheWrite == previous.cacheWrite {
                    continue
                }
                monthTokens = monthTokens - previous
                monthCost -= CostEstimator.usd(model: models[parsed.id] ?? parsed.model, tokens: previous)
            }
            messages[parsed.id] = parsed.tokens
            models[parsed.id] = parsed.model
            monthTokens = monthTokens + parsed.tokens
            let cost = CostEstimator.usd(model: parsed.model, tokens: parsed.tokens)
            monthCost += cost
            delta.tokens = delta.tokens + parsed.tokens - (previous ?? TokenCounts())
            delta.estimatedCostUSD += cost
            delta.messagesUpdated += 1
        }
        return delta
    }

    public static func parseAssistant(_ line: String) -> (id: String, model: String, tokens: TokenCounts, timestamp: Date?)? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let type = object["type"] as? String
        guard type == "assistant" || type == nil else { return nil }
        guard let message = object["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any] else {
            return nil
        }
        let id = (message["id"] as? String)
            ?? (object["requestId"] as? String)
            ?? (object["uuid"] as? String)
        guard let id, !id.isEmpty else { return nil }
        let model = (message["model"] as? String) ?? "unknown"
        let tokens = TokenCounts(
            input: intValue(usage["input_tokens"]),
            output: intValue(usage["output_tokens"]),
            cacheRead: intValue(usage["cache_read_input_tokens"]),
            cacheWrite: intValue(usage["cache_creation_input_tokens"])
        )
        let timestamp = ISO8601.parse(object["timestamp"] as? String)
        return (id, model, tokens, timestamp)
    }

    private static func intValue(_ any: Any?) -> Int {
        if let n = any as? Int { return n }
        if let n = any as? Double { return Int(n) }
        if let n = any as? NSNumber { return n.intValue }
        return 0
    }
}

public enum CostEstimator {
    /// Approximate public list prices in USD per million tokens. Local estimate only.
    public static func usd(model: String, tokens: TokenCounts) -> Double {
        let price = price(for: model)
        let input = Double(tokens.input) * price.input
        let output = Double(tokens.output) * price.output
        let cacheRead = Double(tokens.cacheRead) * price.cacheRead
        let cacheWrite = Double(tokens.cacheWrite) * price.cacheWrite
        return (input + output + cacheRead + cacheWrite) / 1_000_000
    }

    private static func price(for model: String) -> (input: Double, output: Double, cacheRead: Double, cacheWrite: Double) {
        let name = model.lowercased()
        if name.contains("opus") {
            return (15, 75, 1.5, 18.75)
        }
        if name.contains("haiku") {
            return (0.80, 4, 0.08, 1)
        }
        if name.contains("sonnet") || name.contains("claude") {
            return (3, 15, 0.30, 3.75)
        }
        return (3, 15, 0.30, 3.75)
    }
}
