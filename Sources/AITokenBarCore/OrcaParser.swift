import Foundation

public enum OrcaParser {
    public static func accounts(from data: Data, now: Date = Date()) -> [AccountUsage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              boolValue(root["ok"]) == true,
              let result = root["result"] as? [String: Any],
              let limits = result["rateLimits"] as? [String: Any] else {
            return []
        }

        var rows: [AccountUsage] = []
        for (_, value) in limits {
            guard let object = value as? [String: Any] else { continue }
            guard stringValue(object["status"]) == "ok" else { continue }
            guard let provider = stringValue(object["provider"]), !provider.isEmpty else { continue }
            rows.append(account(from: object, provider: provider, now: now))
        }
        return rows.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func displayName(for provider: String) -> String {
        switch provider.lowercased() {
        case "antigravity": return "Antigravity"
        case "grok": return "Grok"
        case "cursor": return "Cursor"
        case "claude": return "Claude (Orca)"
        case "codex": return "Codex (Orca)"
        default:
            return provider.prefix(1).uppercased() + provider.dropFirst()
        }
    }

    private static func account(from object: [String: Any], provider: String, now: Date) -> AccountUsage {
        let plan = stringValue(object["planType"])
        let session = window(object["session"])
        let weekly = window(object["weekly"])
        let monthly = window(object["monthly"])
        let buckets = bucketList(object["buckets"])
        let picked = pick(session: session, weekly: weekly, monthly: monthly, buckets: buckets, plan: plan)
        let updated = dateFromEpochMillis(object["updatedAt"]) ?? now
        return AccountUsage(
            id: "orca:\(provider.lowercased())",
            name: displayName(for: provider),
            tier: .local,
            percentUsed: picked.percent,
            detail: picked.detail,
            resetAt: picked.resetAt,
            status: .ok,
            updatedAt: updated
        )
    }

    private static func pick(
        session: Window?,
        weekly: Window?,
        monthly: Window?,
        buckets: [Bucket],
        plan: String?
    ) -> (percent: Double?, resetAt: Date?, detail: String) {
        if let session, let weekly {
            let planSuffix = plan.map { " · \($0)" } ?? ""
            let tighter = session.usedPercent >= weekly.usedPercent ? session : weekly
            return (
                max(session.usedPercent, weekly.usedPercent),
                tighter.resetAt,
                "\(UsageFormat.percent(session.usedPercent)) / \(UsageFormat.percent(weekly.usedPercent))\(planSuffix)"
            )
        }
        if let top = buckets.max(by: { $0.usedPercent < $1.usedPercent }) {
            let label = top.name ?? top.windowName ?? top.group ?? "Quota"
            return (top.usedPercent, top.resetAt, "\(UsageFormat.percent(top.usedPercent)) · \(label)")
        }
        if let weekly {
            return (weekly.usedPercent, weekly.resetAt, "\(UsageFormat.percent(weekly.usedPercent)) · Weekly")
        }
        if let monthly {
            return (monthly.usedPercent, monthly.resetAt, "\(UsageFormat.percent(monthly.usedPercent)) · Monthly")
        }
        if let session {
            return (session.usedPercent, session.resetAt, "\(UsageFormat.percent(session.usedPercent)) · Session")
        }
        if let plan, !plan.isEmpty {
            return (nil, nil, plan)
        }
        return (nil, nil, "Quota")
    }

    private struct Window {
        var usedPercent: Double
        var resetAt: Date?
    }

    private struct Bucket {
        var name: String?
        var group: String?
        var windowName: String?
        var usedPercent: Double
        var resetAt: Date?
    }

    private static func window(_ raw: Any?) -> Window? {
        guard let object = raw as? [String: Any], let used = doubleValue(object["usedPercent"]) else { return nil }
        return Window(usedPercent: used, resetAt: dateFromEpochMillis(object["resetsAt"]))
    }

    private static func bucketList(_ raw: Any?) -> [Bucket] {
        guard let items = raw as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard let used = doubleValue(item["usedPercent"]) else { return nil }
            return Bucket(
                name: stringValue(item["name"]),
                group: stringValue(item["group"]),
                windowName: stringValue(item["windowName"]),
                usedPercent: used,
                resetAt: dateFromEpochMillis(item["resetsAt"])
            )
        }
    }

    private static func dateFromEpochMillis(_ raw: Any?) -> Date? {
        guard let value = doubleValue(raw), value > 0 else { return nil }
        return Date(timeIntervalSince1970: value / 1000)
    }

    private static func stringValue(_ raw: Any?) -> String? {
        raw as? String
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let value = raw as? Bool { return value }
        return nil
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let value = raw as? Double { return value }
        if let value = raw as? Int { return Double(value) }
        if let value = raw as? NSNumber { return value.doubleValue }
        return nil
    }
}
