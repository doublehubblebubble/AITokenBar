import Foundation

public enum MenuBarLabel {
    public static func text(snapshot: UsageSnapshot, format: MenuBarFormat) -> String {
        let enabled = snapshot.accounts.filter { $0.status != .disabled }
        let figures = labelAccounts(enabled)
        let percent = tightestPercent(figures)
        let cost = totalCost(figures)

        switch format {
        case .percentAndCost:
            switch (percent, cost) {
            case let (p?, c?):
                return labeled("\(UsageFormat.percent(p)) · \(UsageFormat.usd(c))")
            case let (p?, nil):
                return labeled(UsageFormat.percent(p))
            case let (nil, c?):
                return labeled(UsageFormat.usd(c))
            default:
                return "AI"
            }
        case .percentOnly:
            if let percent { return labeled(UsageFormat.percent(percent)) }
            return "AI"
        case .costOnly:
            if let cost { return labeled(UsageFormat.usd(cost)) }
            return "AI"
        case .notchCompact:
            switch (percent, cost) {
            case let (p?, c?):
                return labeled("\(UsageFormat.percent(p)) \(UsageFormat.usdWhole(c))")
            case let (p?, nil):
                return labeled(UsageFormat.percent(p))
            case let (nil, c?):
                return labeled(UsageFormat.usdWhole(c))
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

    /// Prefix once so the bar reads as AI usage. Empty figures stay `"AI"`.
    private static func labeled(_ figures: String) -> String {
        "AI \(figures)"
    }

    /// Prefer local CLI percent and cost so Orca quota rows do not widen the bar.
    public static func labelAccounts(_ accounts: [AccountUsage]) -> [AccountUsage] {
        let cli = accounts.filter { $0.id == ProviderID.claudeCode || $0.id == ProviderID.codexCLI }
        if cli.contains(where: { $0.percentUsed != nil || $0.costUSD != nil }) {
            return cli
        }
        let withoutOrca = accounts.filter { !$0.id.hasPrefix("orca:") }
        if withoutOrca.contains(where: { $0.percentUsed != nil || $0.costUSD != nil }) {
            return withoutOrca
        }
        return accounts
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
