import Foundation

public protocol CredentialProviding: Sendable {
    func secret(for account: String) -> String?
}

public struct EmptyCredentials: CredentialProviding {
    public init() {}
    public func secret(for account: String) -> String? { nil }
}

public protocol UsageProvider: Sendable, Identifiable {
    var id: String { get }
    var displayName: String { get }
    var tier: ProviderTier { get }
    func fetch() async -> AccountUsage
}

/// Providers that can emit several popover rows from one refresh.
public protocol MultiAccountProvider: UsageProvider {
    func fetchAccounts() async -> [AccountUsage]
}

public enum UsageFormat {
    public static func tokens(_ counts: TokenCounts) -> String {
        let total = counts.total
        if total >= 1_000_000 {
            return String(format: "%.1fM tok", Double(total) / 1_000_000)
        }
        if total >= 1_000 {
            return String(format: "%.1fk tok", Double(total) / 1_000)
        }
        return "\(total) tok"
    }

    public static func usd(_ value: Double) -> String {
        String(format: "$%.2f", value)
    }

    public static func usdWhole(_ value: Double) -> String {
        String(format: "$%.0f", value.rounded())
    }

    public static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value)
    }

    public static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}
