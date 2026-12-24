import Foundation

/// Example provider for contributors. Copy this type, give it a stable `id`,
/// and register it in `ProviderCatalog`. Do not put API keys in source.
///
/// Read secrets through `CredentialProviding`. Perform HTTP through
/// `HTTPTransport` so unit tests can inject a mock. Return a compact
/// `AccountUsage` row; never retain raw response bodies after parsing.
public struct ExampleUsageProvider: UsageProvider {
    public let id = "example"
    public let displayName = "Example"
    public let tier = ProviderTier.api

    private let credentials: any CredentialProviding
    private let transport: any HTTPTransport

    public init(credentials: any CredentialProviding, transport: any HTTPTransport) {
        self.credentials = credentials
        self.transport = transport
    }

    public func fetch() async -> AccountUsage {
        guard credentials.secret(for: id) != nil else {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Add API key",
                status: .needsSetup,
                errorMessage: "Save a read-only key in Settings."
            )
        }

        // Replace with a real read-only endpoint. Keep timeouts short.
        guard let url = URL(string: "https://example.invalid/usage") else {
            return failure("Bad URL")
        }

        do {
            let response = try await transport.send(HTTPRequest(url: url, timeout: 8))
            guard response.statusCode == 200 else {
                return failure("HTTP \(response.statusCode)")
            }
            // Parse only the fields you need, then drop `response.data`.
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                percentUsed: 0,
                detail: "0%",
                status: .ok
            )
        } catch {
            return failure("Request failed")
        }
    }

    private func failure(_ message: String) -> AccountUsage {
        AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            detail: "Error",
            status: .error,
            errorMessage: message
        )
    }
}
