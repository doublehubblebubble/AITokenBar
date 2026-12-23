import Foundation

public struct PrepaidLedgerProvider: UsageProvider {
    public let id = ProviderID.prepaid
    public let displayName: String
    public let tier = ProviderTier.api
    private let ledger: PrepaidLedger

    public init(ledger: PrepaidLedger) {
        self.ledger = ledger
        self.displayName = ledger.label.isEmpty ? "Prepaid" : ledger.label
    }

    public func fetch() async -> AccountUsage {
        let currency = ledger.currency.isEmpty ? "USD" : ledger.currency
        let detail = String(format: "%.2f %@ left", ledger.balance, currency)
        return AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            costUSD: currency.uppercased() == "USD" ? ledger.balance : nil,
            detail: detail,
            status: .ok,
            dashboardURL: ledger.link.isEmpty ? nil : ledger.link
        )
    }
}

public struct ManualSnapshotProvider: UsageProvider {
    public let id: String
    public let displayName: String
    public let tier = ProviderTier.manual
    private let account: ManualAccount

    public init(account: ManualAccount) {
        self.account = account
        self.id = account.id
        self.displayName = account.name
    }

    public func fetch() async -> AccountUsage {
        AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            percentUsed: account.percent,
            detail: UsageFormat.percent(account.percent),
            resetAt: account.resetAt,
            status: .ok,
            dashboardURL: account.dashboardURL
        )
    }
}
