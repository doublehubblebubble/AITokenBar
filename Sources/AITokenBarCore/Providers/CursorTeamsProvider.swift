import Foundation

public enum CursorTeamsParser {
    public static let maxPages = 5

    public struct Page: Sendable, Equatable {
        public var spendUSD: Double
        public var requests: Int
        public var memberCount: Int
        public var totalPages: Int
        public var cycleStart: Date?

        public init(
            spendUSD: Double = 0,
            requests: Int = 0,
            memberCount: Int = 0,
            totalPages: Int = 1,
            cycleStart: Date? = nil
        ) {
            self.spendUSD = spendUSD
            self.requests = requests
            self.memberCount = memberCount
            self.totalPages = totalPages
            self.cycleStart = cycleStart
        }
    }

    public static func parse(data: Data) throws -> Page {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        let members = root["teamMemberSpend"] as? [[String: Any]] ?? []
        var cents = 0.0
        var requests = 0
        for member in members {
            cents += memberSpendCents(member)
            requests += intValue(member["fastPremiumRequests"])
        }
        let totalPages = max(1, intValue(root["totalPages"]))
        return Page(
            spendUSD: cents / 100.0,
            requests: requests,
            memberCount: members.count,
            totalPages: totalPages,
            cycleStart: cycleDate(root["subscriptionCycleStart"])
        )
    }

    public static func memberSpendCents(_ member: [String: Any]) -> Double {
        if member["overallSpendCents"] != nil, !(member["overallSpendCents"] is NSNull),
           let overall = QuotaJSON.doubleValue(member["overallSpendCents"]) {
            return overall
        }
        return (QuotaJSON.doubleValue(member["includedSpendCents"]) ?? 0)
            + (QuotaJSON.doubleValue(member["spendCents"]) ?? 0)
    }

    public static func detail(spendUSD: Double, requests: Int, cycleStart: Date?) -> String {
        var parts = [UsageFormat.usd(spendUSD)]
        if requests > 0 {
            parts.append("\(formattedCount(requests)) req")
        }
        if let cycleStart {
            parts.append("cycle \(UsageFormat.shortDate(cycleStart))")
        }
        return parts.joined(separator: " · ")
    }

    public static func basicAuthorization(adminKey: String) -> String {
        let token = Data((adminKey + ":").utf8).base64EncodedString()
        return "Basic \(token)"
    }

    public static func requestBody(page: Int, searchTerm: String) throws -> Data {
        var payload: [String: Any] = [
            "page": page,
            "pageSize": 100
        ]
        let trimmed = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            payload["searchTerm"] = trimmed
        }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private static func cycleDate(_ raw: Any?) -> Date? {
        guard let value = QuotaJSON.doubleValue(raw), value > 0 else { return nil }
        let seconds = value > 10_000_000_000 ? value / 1000.0 : value
        return Date(timeIntervalSince1970: seconds)
    }

    private static func intValue(_ raw: Any?) -> Int {
        if let value = raw as? Int { return value }
        if let value = QuotaJSON.doubleValue(raw) { return Int(value) }
        return 0
    }

    private static func formattedCount(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

public struct CursorTeamsProvider: UsageProvider {
    public let id: String
    public let displayName: String
    public let tier = ProviderTier.api

    public static let adminKeyNote =
        "Teams / Enterprise Admin API only (personal accounts have no official usage API)."

    private let vendor: ConnectedVendor
    private let credentials: any CredentialProviding
    private let transport: any HTTPTransport

    public init(vendor: ConnectedVendor, credentials: any CredentialProviding, transport: any HTTPTransport) {
        self.id = vendor.id
        self.displayName = vendor.name.isEmpty ? "Cursor Teams / Enterprise" : vendor.name
        self.vendor = vendor
        self.credentials = credentials
        self.transport = transport
    }

    public func fetch() async -> AccountUsage {
        guard let key = credentials.secret(for: vendor.keychainAccount) ?? credentials.secret(for: vendor.id),
              !key.isEmpty else {
            return setup(Self.adminKeyNote)
        }
        guard let url = URL(string: "https://api.cursor.com/teams/spend") else {
            return failure("Spend request failed")
        }
        do {
            var spend = 0.0
            var requests = 0
            var cycleStart: Date?
            var page = 1
            var totalPages = 1
            repeat {
                let body = try CursorTeamsParser.requestBody(page: page, searchTerm: vendor.searchTerm)
                let response = try await transport.send(
                    HTTPRequest(
                        url: url,
                        method: "POST",
                        headers: [
                            "Authorization": CursorTeamsParser.basicAuthorization(adminKey: key),
                            "Content-Type": "application/json"
                        ],
                        body: body
                    )
                )
                if response.statusCode == 401 || response.statusCode == 403 {
                    return AccountUsage(
                        id: id,
                        name: displayName,
                        tier: tier,
                        detail: "Admin key required",
                        status: .error,
                        errorMessage: Self.adminKeyNote
                    )
                }
                guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
                if response.data.isEmpty {
                    throw HTTPTransportError.invalidResponse
                }
                let parsed = try CursorTeamsParser.parse(data: response.data)
                spend += parsed.spendUSD
                requests += parsed.requests
                if cycleStart == nil { cycleStart = parsed.cycleStart }
                totalPages = parsed.totalPages
                page += 1
            } while page <= totalPages && page <= CursorTeamsParser.maxPages

            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                costUSD: spend,
                detail: CursorTeamsParser.detail(spendUSD: spend, requests: requests, cycleStart: cycleStart),
                status: .ok
            )
        } catch {
            return failure("Spend request failed")
        }
    }

    private func setup(_ message: String) -> AccountUsage {
        AccountUsage(id: id, name: displayName, tier: tier, detail: "Needs setup", status: .needsSetup, errorMessage: message)
    }

    private func failure(_ message: String) -> AccountUsage {
        AccountUsage(id: id, name: displayName, tier: tier, detail: "Refresh failed", status: .error, errorMessage: message)
    }
}
