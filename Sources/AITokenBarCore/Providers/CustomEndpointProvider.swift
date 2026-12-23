import Foundation

public enum EndpointURL {
    public static func isAllowed(_ raw: String) -> Bool {
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else {
            return false
        }
        if scheme == "https" { return true }
        return scheme == "http" && (host == "localhost" || host == "127.0.0.1")
    }
}

public struct CustomEndpointProvider: UsageProvider {
    public let id: String
    public let displayName: String
    public let tier = ProviderTier.api

    private let inner: PresetBalanceProvider

    public init(vendor: ConnectedVendor, credentials: any CredentialProviding, transport: any HTTPTransport) {
        var copy = vendor
        copy.kind = .customEndpoint
        self.id = vendor.id
        self.displayName = vendor.name.isEmpty ? "Custom" : vendor.name
        self.inner = PresetBalanceProvider(vendor: copy, credentials: credentials, transport: transport)
    }

    public func fetch() async -> AccountUsage {
        var row = await inner.fetch()
        row.id = id
        row.name = displayName
        return row
    }
}
