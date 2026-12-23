import Foundation

public struct PresetBalanceProvider: UsageProvider {
    public let id: String
    public let displayName: String
    public let tier = ProviderTier.api

    private let vendor: ConnectedVendor
    private let credentials: any CredentialProviding
    private let transport: any HTTPTransport

    public init(vendor: ConnectedVendor, credentials: any CredentialProviding, transport: any HTTPTransport) {
        self.id = vendor.id
        self.displayName = vendor.name.isEmpty ? (VendorPresets.preset(for: vendor.kind)?.name ?? "Vendor") : vendor.name
        self.vendor = vendor
        self.credentials = credentials
        self.transport = transport
    }

    public func fetch() async -> AccountUsage {
        if vendor.kind == .xaiBalance {
            let team = vendor.teamID.trimmingCharacters(in: .whitespacesAndNewlines)
            if team.isEmpty {
                return setup("Add a Team ID")
            }
        }
        guard let url = VendorPresets.resolvedURL(for: vendor) else {
            return setup("Check vendor settings")
        }
        if vendor.kind == .customEndpoint, !EndpointURL.isAllowed(vendor.endpointURL) {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "HTTPS required",
                status: .needsSetup,
                errorMessage: "Use an HTTPS URL."
            )
        }
        let key = credentials.secret(for: vendor.keychainAccount) ?? credentials.secret(for: vendor.id)
        if vendor.kind != .customEndpoint {
            guard let key, !key.isEmpty else {
                return setup("Add a read-only API key")
            }
        }
        var headers: [String: String] = [:]
        if let key, !key.isEmpty {
            headers["Authorization"] = "Bearer \(key)"
        }
        do {
            let response = try await transport.send(HTTPRequest(url: url, headers: headers))
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try VendorResponseParser.parse(kind: vendor.kind, data: response.data, vendor: vendor)
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                costUSD: parsed.costUSD,
                detail: parsed.detail,
                status: .ok
            )
        } catch {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Refresh failed",
                status: .error,
                errorMessage: "Vendor balance request failed."
            )
        }
    }

    private func setup(_ message: String) -> AccountUsage {
        AccountUsage(id: id, name: displayName, tier: tier, detail: "Needs setup", status: .needsSetup, errorMessage: message)
    }
}
