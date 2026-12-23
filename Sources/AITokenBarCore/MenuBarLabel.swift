import Foundation

public enum MenuBarLabel {
    public static func text(snapshot: UsageSnapshot, format: MenuBarFormat) -> String {
        let enabled = snapshot.accounts.filter { $0.status != .disabled }
        let percent = tightestPercent(enabled)
        let cost = totalCost(enabled)

        switch format {
        case .percentAndCost:
            switch (percent, cost) {
            case let (p?, c?):
                return "\(UsageFormat.percent(p)) · \(UsageFormat.usd(c))"
            case let (p?, nil):
                return UsageFormat.percent(p)
            case let (nil, c?):
                return UsageFormat.usd(c)
            default:
                return "AI"
            }
        case .percentOnly:
            if let percent { return UsageFormat.percent(percent) }
            return "AI"
        case .costOnly:
            if let cost { return UsageFormat.usd(cost) }
            return "AI"
        case .notchCompact:
            switch (percent, cost) {
            case let (p?, c?):
                return "\(UsageFormat.percent(p)) \(UsageFormat.usdWhole(c))"
            case let (p?, nil):
                return UsageFormat.percent(p)
            case let (nil, c?):
                return UsageFormat.usdWhole(c)
            default:
                return "AI"
            }
        case .icon:
            return ""
        }
    }

    /// Full figures for the tooltip and popover; the bar itself stays short.
    public static func detailText(snapshot: UsageSnapshot) -> String {
        text(snapshot: snapshot, format: .percentAndCost)
    }

    public static func tightestPercent(_ accounts: [AccountUsage]) -> Double? {
        accounts.compactMap(\.percentUsed).max()
    }

    public static func totalCost(_ accounts: [AccountUsage]) -> Double? {
        let values = accounts.compactMap(\.costUSD)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    public static func resetLabel(_ date: Date?, timeZone: TimeZone = .current) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateFormat = "MMM d, HH:mm"
        let zone = timeZone.abbreviation(for: date) ?? timeZone.identifier
        return "\(formatter.string(from: date)) \(zone)"
    }
}
