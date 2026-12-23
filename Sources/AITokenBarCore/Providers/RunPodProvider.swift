import Foundation

public struct RunPodProvider: UsageProvider {
    public let id = ProviderID.runpod
    public let displayName = "RunPod"
    public let tier = ProviderTier.api

    /// Read-only billing query. Never requests email, pods, or mutations.
    public static let billingQuery = """
    query { myself { clientBalance currentSpendPerHr spendLimit } }
    """

    private let credentials: any CredentialProviding
    private let transport: any HTTPTransport

    public init(credentials: any CredentialProviding, transport: any HTTPTransport) {
        self.credentials = credentials
        self.transport = transport
    }

    public func fetch() async -> AccountUsage {
        guard let key = credentials.secret(for: id), !key.isEmpty else {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Add read-only key",
                status: .needsSetup,
                errorMessage: "Store a RunPod read-only API key in Settings.",
                dashboardURL: "https://www.runpod.io/console/user/billing"
            )
        }
        do {
            let body = try JSONSerialization.data(withJSONObject: ["query": Self.billingQuery])
            let response = try await transport.send(
                HTTPRequest(
                    url: URL(string: "https://api.runpod.io/graphql")!,
                    method: "POST",
                    headers: [
                        "Authorization": "Bearer \(key)",
                        "Content-Type": "application/json"
                    ],
                    body: body
                )
            )
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try RunPodParser.billing(from: response.data)
            var detail = "\(UsageFormat.usd(parsed.balance)) left"
            if parsed.spendPerHour > 0 {
                detail += " · \(UsageFormat.usd(parsed.spendPerHour))/hr"
            }
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                costUSD: parsed.spendPerHour > 0 ? parsed.spendPerHour : nil,
                detail: detail,
                status: parsed.balance <= 0 ? .error : .ok,
                errorMessage: parsed.balance <= 0 ? "RunPod balance is empty." : nil,
                dashboardURL: "https://www.runpod.io/console/user/billing"
            )
        } catch {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Refresh failed",
                status: .error,
                errorMessage: "RunPod billing request failed.",
                dashboardURL: "https://www.runpod.io/console/user/billing"
            )
        }
    }
}

public enum RunPodParser {
    public static func billing(from data: Data) throws -> (balance: Double, spendPerHour: Double) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        if object["errors"] != nil { throw HTTPTransportError.invalidResponse }
        let myself = ((object["data"] as? [String: Any])?["myself"] as? [String: Any]) ?? [:]
        return (
            OpenAIParser.doubleValue(myself["clientBalance"]),
            OpenAIParser.doubleValue(myself["currentSpendPerHr"])
        )
    }
}
