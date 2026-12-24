import Foundation

public enum GrokUsageParser {
    public static let unsupportedHint = "can't show your plan's usage here yet"

    public static func isUnsupported(_ result: CLICommandResult) -> Bool {
        result.combinedText.lowercased().contains(unsupportedHint)
    }

    public static func accounts(from data: Data, now: Date = Date()) -> [AccountUsage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        if let dict = root as? [String: Any] {
            if let groups = nestedGroups(dict) {
                return rows(from: groups, now: now)
            }
            if let row = row(from: dict, fallbackName: "Grok", now: now) {
                return [row]
            }
        }
        return []
    }

    private static func nestedGroups(_ dict: [String: Any]) -> [[String: Any]]? {
        if let groups = dict["groups"] as? [[String: Any]] { return groups }
        if let command = dict["command"] as? [String: Any],
           let data = command["data"] as? [String: Any],
           let groups = data["groups"] as? [[String: Any]] {
            return groups
        }
        if let data = dict["data"] as? [String: Any],
           let groups = data["groups"] as? [[String: Any]] {
            return groups
        }
        return nil
    }

    private static func rows(from groups: [[String: Any]], now: Date) -> [AccountUsage] {
        var rows: [AccountUsage] = []
        for group in groups {
            let groupName = group["name"] as? String
            let buckets = group["buckets"] as? [[String: Any]] ?? []
            for bucket in buckets {
                guard let used = usedPercent(bucket) else { continue }
                let window = (bucket["window"] as? String) ?? (bucket["name"] as? String) ?? "quota"
                let title = [groupName, window].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                let bucketID = (bucket["id"] as? String) ?? title
                rows.append(
                    AccountUsage(
                        id: "grok:\(bucketID)",
                        name: "Grok",
                        tier: .local,
                        percentUsed: used,
                        detail: "\(title) · \(UsageFormat.percent(used)) used",
                        resetAt: resetDate(bucket),
                        status: .ok,
                        updatedAt: now
                    )
                )
            }
        }
        return rows
    }

    private static func row(from dict: [String: Any], fallbackName: String, now: Date) -> AccountUsage? {
        guard let used = usedPercent(dict) else { return nil }
        return AccountUsage(
            id: ProviderID.grokCLI,
            name: fallbackName,
            tier: .local,
            percentUsed: used,
            detail: "\(UsageFormat.percent(used)) used",
            resetAt: resetDate(dict),
            status: .ok,
            updatedAt: now
        )
    }

    private static func usedPercent(_ dict: [String: Any]) -> Double? {
        if let remaining = QuotaJSON.doubleValue(dict["remaining_fraction"]) {
            return QuotaJSON.percentUsed(remainingFraction: remaining)
        }
        if let used = QuotaJSON.doubleValue(dict["used_fraction"]) {
            return min(100, max(0, used * 100))
        }
        if let percent = QuotaJSON.doubleValue(dict["percent_used"]) ?? QuotaJSON.doubleValue(dict["percentUsed"]) {
            return min(100, max(0, percent))
        }
        return nil
    }

    private static func resetDate(_ dict: [String: Any]) -> Date? {
        if let raw = dict["reset_time"] as? String { return ISO8601.parse(raw) }
        if let raw = dict["resetAt"] as? String { return ISO8601.parse(raw) }
        return nil
    }
}
