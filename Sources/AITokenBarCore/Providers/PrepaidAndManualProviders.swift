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

