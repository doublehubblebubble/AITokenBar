import Foundation

public enum AntigravityParser {
    public static func accounts(from data: Data, now: Date = Date()) -> [AccountUsage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["status"] as? String) == "SUCCESS",
              let command = root["command"] as? [String: Any],
              let payload = command["data"] as? [String: Any],
              let groups = payload["groups"] as? [[String: Any]] else {
            return []
        }

        var rows: [AccountUsage] = []
        for group in groups {
            let groupName = (group["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let buckets = group["buckets"] as? [[String: Any]] ?? []
            for bucket in buckets {
                guard let remaining = QuotaJSON.doubleValue(bucket["remaining_fraction"]) else { continue }
                let used = QuotaJSON.percentUsed(remainingFraction: remaining)
                let window = (bucket["window"] as? String) ?? (bucket["name"] as? String) ?? "quota"
                let title = [groupName, window].compactMap { value in
                    guard let value, !value.isEmpty else { return nil }
                    return value
                }.joined(separator: " · ")
                let bucketID = (bucket["id"] as? String) ?? title
                rows.append(
                    AccountUsage(
                        id: "antigravity:\(bucketID)",
                        name: "Antigravity",
                        tier: .local,
                        percentUsed: used,
                        detail: "\(title) · \(UsageFormat.percent(used)) used",
                        resetAt: ISO8601.parse(bucket["reset_time"] as? String),
                        status: .ok,
                        updatedAt: now
                    )
                )
            }
        }
        return rows
    }

    public static func looksLikeUnknownCommand(_ result: CLICommandResult) -> Bool {
        let text = result.combinedText.lowercased()
        return result.exitCode != 0 && (
            text.contains("unknown command")
                || text.contains("unknown subcommand")
                || text.contains("unrecognized")
                || text.contains("usage:")
        )
    }
}
