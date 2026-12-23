import Foundation

public struct AnthropicOrgProvider: UsageProvider {
    public let id = ProviderID.anthropicOrg
    public let displayName = "Anthropic Org"
    public let tier = ProviderTier.api

    public static let adminKeyNote =
        "Needs an Organization Admin Key. Individual Claude accounts should use Claude Code local logs or a manual snapshot."

    private let credentials: any CredentialProviding
    private let transport: any HTTPTransport
    private let budgetUSD: Double?

    public init(credentials: any CredentialProviding, transport: any HTTPTransport, budgetUSD: Double?) {
        self.credentials = credentials
        self.transport = transport
        self.budgetUSD = budgetUSD
    }

    public func fetch() async -> AccountUsage {
        guard let key = credentials.secret(for: id), !key.isEmpty else {
            return setupNeeded(Self.adminKeyNote)
        }
        let start = ISO8601.string(from: MonthClock.startOfMonth())
        do {
            let tokens = try await fetchUsage(key: key, start: start)
            let cost = try await fetchCosts(key: key, start: start)
            let percent = budgetPercent(cost: cost, budget: budgetUSD)
            var detail = UsageFormat.usd(cost)
            if tokens.total > 0 {
                detail += " · \(UsageFormat.tokens(tokens))"
            }
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                percentUsed: percent,
                costUSD: cost,
                tokens: tokens,
                detail: detail,
                resetAt: MonthClock.startOfNextMonth(),
                status: .ok,
                dashboardURL: "https://platform.claude.com/settings/usage"
            )
        } catch HTTPTransportError.status(let code) where code == 401 || code == 403 {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Admin key required",
                status: .error,
                errorMessage: Self.adminKeyNote,
                dashboardURL: "https://platform.claude.com/settings/usage"
            )
        } catch {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Refresh failed",
                status: .error,
                errorMessage: "Anthropic usage request failed.",
                dashboardURL: "https://platform.claude.com/settings/usage"
            )
        }
    }

    private func fetchUsage(key: String, start: String) async throws -> TokenCounts {
        var tokens = TokenCounts()
        var page: String?
        repeat {
            var components = URLComponents(string: "https://api.anthropic.com/v1/organizations/usage_report/messages")!
            var items = [
                URLQueryItem(name: "starting_at", value: start),
                URLQueryItem(name: "bucket_width", value: "1d"),
                URLQueryItem(name: "limit", value: "31")
            ]
            if let page { items.append(URLQueryItem(name: "page", value: page)) }
            components.queryItems = items
            let response = try await transport.send(
                HTTPRequest(url: components.url!, headers: anthropicHeaders(key))
            )
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try AnthropicParser.usage(from: response.data)
            tokens = tokens + parsed.tokens
            page = parsed.nextPage
        } while page != nil
        return tokens
    }

    private func fetchCosts(key: String, start: String) async throws -> Double {
        var total = 0.0
        var page: String?
        repeat {
            var components = URLComponents(string: "https://api.anthropic.com/v1/organizations/cost_report")!
            var items = [
                URLQueryItem(name: "starting_at", value: start),
                URLQueryItem(name: "bucket_width", value: "1d"),
                URLQueryItem(name: "limit", value: "31")
            ]
            if let page { items.append(URLQueryItem(name: "page", value: page)) }
            components.queryItems = items
            let response = try await transport.send(
                HTTPRequest(url: components.url!, headers: anthropicHeaders(key))
            )
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try AnthropicParser.costs(from: response.data)
            total += parsed.amountUSD
            page = parsed.nextPage
        } while page != nil
        return total
    }

    private func anthropicHeaders(_ key: String) -> [String: String] {
        [
            "x-api-key": key,
            "anthropic-version": "2023-06-01",
            "Content-Type": "application/json"
        ]
    }

    private func setupNeeded(_ message: String) -> AccountUsage {
        AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            detail: "Add Admin Key",
            status: .needsSetup,
            errorMessage: message,
            dashboardURL: "https://platform.claude.com/settings/usage"
        )
    }
}

public enum AnthropicParser {
    public static func usage(from data: Data) throws -> (tokens: TokenCounts, nextPage: String?) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        var tokens = TokenCounts()
        let buckets = object["data"] as? [[String: Any]] ?? []
        for bucket in buckets {
            let results = bucket["results"] as? [[String: Any]] ?? []
            for result in results {
                tokens.input += OpenAIParser.intValue(result["uncached_input_tokens"])
                tokens.output += OpenAIParser.intValue(result["output_tokens"])
                tokens.cacheRead += OpenAIParser.intValue(result["cache_read_input_tokens"])
                if let created = result["cache_creation"] as? [String: Any] {
                    tokens.cacheWrite += OpenAIParser.intValue(created["ephemeral_5m_input_tokens"])
                    tokens.cacheWrite += OpenAIParser.intValue(created["ephemeral_1h_input_tokens"])
                } else {
                    tokens.cacheWrite += OpenAIParser.intValue(result["cache_creation_input_tokens"])
                }
            }
        }
        return (tokens, nextPage(object))
    }

    /// Cost amounts are decimal strings in cents.
    public static func costs(from data: Data) throws -> (amountUSD: Double, nextPage: String?) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        var cents = 0.0
        let buckets = object["data"] as? [[String: Any]] ?? []
        for bucket in buckets {
            let results = bucket["results"] as? [[String: Any]] ?? []
            for result in results {
                cents += OpenAIParser.doubleValue(result["amount"])
            }
        }
        return (cents / 100.0, nextPage(object))
    }

    private static func nextPage(_ object: [String: Any]) -> String? {
        let hasMore = (object["has_more"] as? Bool) ?? false
        guard hasMore else { return nil }
        return object["next_page"] as? String
    }
}
