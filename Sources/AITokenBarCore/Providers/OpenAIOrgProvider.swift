import Foundation

public struct OpenAIOrgProvider: UsageProvider {
    public let id = ProviderID.openAIOrg
    public let displayName = "OpenAI Org"
    public let tier = ProviderTier.api

    public static let adminKeyNote =
        "Needs an Organization Admin Key. Individual accounts without org admin access should use Codex CLI logs or a manual snapshot."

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
        let start = Int(MonthClock.startOfMonth().timeIntervalSince1970)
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
                dashboardURL: "https://platform.openai.com/usage"
            )
        } catch HTTPTransportError.status(let code) where code == 401 || code == 403 {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Admin key required",
                status: .error,
                errorMessage: Self.adminKeyNote,
                dashboardURL: "https://platform.openai.com/usage"
            )
        } catch {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Refresh failed",
                status: .error,
                errorMessage: "OpenAI usage request failed.",
                dashboardURL: "https://platform.openai.com/usage"
            )
        }
    }

    private func fetchUsage(key: String, start: Int) async throws -> TokenCounts {
        var tokens = TokenCounts()
        var page: String?
        repeat {
            var components = URLComponents(string: "https://api.openai.com/v1/organization/usage/completions")!
            var items = [
                URLQueryItem(name: "start_time", value: String(start)),
                URLQueryItem(name: "bucket_width", value: "1d"),
                URLQueryItem(name: "limit", value: "31")
            ]
            if let page { items.append(URLQueryItem(name: "page", value: page)) }
            components.queryItems = items
            let response = try await transport.send(
                HTTPRequest(url: components.url!, headers: [
                    "Authorization": "Bearer \(key)",
                    "Content-Type": "application/json"
                ])
            )
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try OpenAIParser.usage(from: response.data)
            tokens = tokens + parsed.tokens
            page = parsed.nextPage
        } while page != nil
        return tokens
    }

    private func fetchCosts(key: String, start: Int) async throws -> Double {
        var total = 0.0
        var page: String?
        repeat {
            var components = URLComponents(string: "https://api.openai.com/v1/organization/costs")!
            var items = [
                URLQueryItem(name: "start_time", value: String(start)),
                URLQueryItem(name: "bucket_width", value: "1d"),
                URLQueryItem(name: "limit", value: "31")
            ]
            if let page { items.append(URLQueryItem(name: "page", value: page)) }
            components.queryItems = items
            let response = try await transport.send(
                HTTPRequest(url: components.url!, headers: [
                    "Authorization": "Bearer \(key)",
                    "Content-Type": "application/json"
                ])
            )
            guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
            let parsed = try OpenAIParser.costs(from: response.data)
            total += parsed.amount
            page = parsed.nextPage
        } while page != nil
        return total
    }

    private func setupNeeded(_ message: String) -> AccountUsage {
        AccountUsage(
            id: id,
            name: displayName,
            tier: tier,
            detail: "Add Admin Key",
            status: .needsSetup,
            errorMessage: message,
            dashboardURL: "https://platform.openai.com/usage"
        )
    }
}

public enum OpenAIParser {
    public static func usage(from data: Data) throws -> (tokens: TokenCounts, nextPage: String?) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        var tokens = TokenCounts()
        let buckets = object["data"] as? [[String: Any]] ?? []
        for bucket in buckets {
            let results = bucket["results"] as? [[String: Any]] ?? []
            for result in results {
                tokens.input += intValue(result["input_tokens"])
                tokens.output += intValue(result["output_tokens"])
                tokens.cacheRead += intValue(result["input_cached_tokens"])
            }
        }
        return (tokens, nextPage(object))
    }

    public static func costs(from data: Data) throws -> (amount: Double, nextPage: String?) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        var total = 0.0
        let buckets = object["data"] as? [[String: Any]] ?? []
        for bucket in buckets {
            let results = bucket["results"] as? [[String: Any]] ?? []
            for result in results {
                if let amount = result["amount"] as? [String: Any] {
                    total += doubleValue(amount["value"])
                }
            }
        }
        return (total, nextPage(object))
    }

    private static func nextPage(_ object: [String: Any]) -> String? {
        let hasMore = (object["has_more"] as? Bool) ?? false
        guard hasMore else { return nil }
        return object["next_page"] as? String
    }

    static func intValue(_ any: Any?) -> Int {
        if let n = any as? Int { return n }
        if let n = any as? Double { return Int(n) }
        if let n = any as? NSNumber { return n.intValue }
        return 0
    }

    static func doubleValue(_ any: Any?) -> Double {
        if let n = any as? Double { return n }
        if let n = any as? Int { return Double(n) }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) ?? 0 }
        return 0
    }
}

func budgetPercent(cost: Double, budget: Double?) -> Double? {
    guard let budget, budget > 0 else { return nil }
    return min(100, max(0, (cost / budget) * 100))
}
