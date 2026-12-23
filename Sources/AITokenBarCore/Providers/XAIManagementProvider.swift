import Foundation

public struct XAIManagementProvider: UsageProvider {
    public let id: String
    public let displayName: String
    public let tier = ProviderTier.api

    private let inner: PresetBalanceProvider

    public init(
        vendor: ConnectedVendor,
        credentials: any CredentialProviding,
        transport: any HTTPTransport
    ) {
        var copy = vendor
        copy.kind = .xaiBalance
        self.id = vendor.id
        self.displayName = vendor.name.isEmpty ? "xAI / Grok (API Prepaid Balance)" : vendor.name
        self.inner = PresetBalanceProvider(vendor: copy, credentials: credentials, transport: transport)
    }

    public func fetch() async -> AccountUsage {
        var row = await inner.fetch()
        row.id = id
        row.name = displayName
        return row
    }
}
