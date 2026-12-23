import Foundation

public struct VendorPreset: Sendable, Equatable, Identifiable {
    public var kind: VendorKind
    public var name: String
    public var endpoint: String
    public var needsTeamID: Bool
    public var keyPrompt: String
    public var note: String

    public var id: String { kind.rawValue }

    public init(
        kind: VendorKind,
        name: String,
        endpoint: String,
        needsTeamID: Bool = false,
        keyPrompt: String,
        note: String = ""
    ) {
        self.kind = kind
        self.name = name
        self.endpoint = endpoint
        self.needsTeamID = needsTeamID
        self.keyPrompt = keyPrompt
        self.note = note
    }
}

public enum VendorPresets {
    public static let presets: [VendorPreset] = [
        VendorPreset(
            kind: .openAIOrg,
            name: "OpenAI (Org Usage)",
            endpoint: "https://api.openai.com/v1/organization/usage/completions",
            keyPrompt: "Organization Admin Key",
            note: "Read-only org usage and costs."
        ),
        VendorPreset(
            kind: .anthropicOrg,
            name: "Anthropic (Org Usage)",
            endpoint: "https://api.anthropic.com/v1/organizations/usage_report/messages",
            keyPrompt: "Organization Admin Key",
            note: "Read-only org usage and costs."
        ),
        VendorPreset(
            kind: .xaiBalance,
            name: "xAI / Grok (API Prepaid Balance)",
            endpoint: "https://management-api.x.ai/v1/billing/teams/{team_id}/prepaid/balance",
            needsTeamID: true,
            keyPrompt: "Management API Key",
            note: "API prepaid balance only (not X Subscription weekly pool)."
        ),
        VendorPreset(
            kind: .deepseek,
            name: "DeepSeek",
            endpoint: "https://api.deepseek.com/user/balance",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .moonshotGlobal,
            name: "Kimi / Moonshot (Global, USD)",
            endpoint: "https://api.moonshot.ai/v1/users/me/balance",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .moonshotChina,
            name: "Kimi / Moonshot (China, CNY)",
            endpoint: "https://api.moonshot.cn/v1/users/me/balance",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .openRouterKey,
            name: "OpenRouter (API Key Usage)",
            endpoint: "https://openrouter.ai/api/v1/key",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .openRouterCredits,
            name: "OpenRouter (Account Credits)",
            endpoint: "https://openrouter.ai/api/v1/credits",
            keyPrompt: "Management Key"
        ),
        VendorPreset(
            kind: .siliconFlowGlobal,
            name: "SiliconFlow (Global)",
            endpoint: "https://api.siliconflow.com/v1/user/info",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .siliconFlowChina,
            name: "SiliconFlow (China)",
            endpoint: "https://api.siliconflow.cn/v1/user/info",
            keyPrompt: "API Key"
        ),
        VendorPreset(
            kind: .cursorTeams,
            name: "Cursor Teams / Enterprise",
            endpoint: "https://api.cursor.com/teams/spend",
            keyPrompt: "Admin API Key",
            note: "Teams / Enterprise Admin API only (personal accounts have no official usage API)."
        ),
        VendorPreset(
            kind: .customEndpoint,
            name: "Custom (HTTPS API)",
            endpoint: "",
            keyPrompt: "API Key (optional)",
            note: "Any read-only HTTPS balance or usage JSON endpoint."
        )
    ]

    public static func preset(for kind: VendorKind) -> VendorPreset? {
        presets.first(where: { $0.kind == kind })
    }

    public static func resolvedURL(for vendor: ConnectedVendor) -> URL? {
        switch vendor.kind {
        case .customEndpoint:
            return URL(string: vendor.endpointURL)
        case .xaiBalance:
            let team = vendor.teamID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !team.isEmpty, !team.contains("/"), !team.contains(" ") else { return nil }
            return URL(string: "https://management-api.x.ai/v1/billing/teams/\(team)/prepaid/balance")
        case .openAIOrg, .anthropicOrg, .cursorTeams:
            return vendor.kind == .cursorTeams ? URL(string: "https://api.cursor.com/teams/spend") : nil
        default:
            guard let endpoint = preset(for: vendor.kind)?.endpoint, !endpoint.isEmpty else { return nil }
            return URL(string: endpoint)
        }
    }
}

public struct VendorBalance: Sendable, Equatable {
    public var detail: String
    public var costUSD: Double?

    public init(detail: String, costUSD: Double? = nil) {
        self.detail = detail
        self.costUSD = costUSD
    }
}

public enum VendorResponseParser {
    public static func parse(kind: VendorKind, data: Data, vendor: ConnectedVendor = ConnectedVendor(kind: .customEndpoint, name: "")) throws -> VendorBalance {
        let object = try JSONSerialization.jsonObject(with: data)
        switch kind {
        case .xaiBalance:
            return try xai(object)
        case .deepseek:
            return try deepseek(object)
        case .moonshotGlobal:
            return try moonshot(object, currency: "USD")
        case .moonshotChina:
            return try moonshot(object, currency: "CNY")
        case .openRouterKey:
            return try openRouterKey(object)
        case .openRouterCredits:
            return try openRouterCredits(object)
        case .siliconFlowGlobal, .siliconFlowChina:
            return try siliconFlow(object)
        case .customEndpoint:
            return try custom(object, vendor: vendor)
        case .openAIOrg, .anthropicOrg, .cursorTeams:
            throw HTTPTransportError.invalidResponse
        }
    }

    public static func xaiRemainingUSD(centsValue: String) -> Double? {
        guard let cents = Double(centsValue) else { return nil }
        return -cents / 100.0
    }

    private static func xai(_ object: Any) throws -> VendorBalance {
        guard let dict = object as? [String: Any],
              let total = dict["total"] as? [String: Any] else {
            throw HTTPTransportError.invalidResponse
        }
        let raw: String
        if let text = total["val"] as? String {
            raw = text
        } else if let number = QuotaJSON.doubleValue(total["val"]) {
            raw = String(number)
        } else {
            throw HTTPTransportError.invalidResponse
        }
        guard let remaining = xaiRemainingUSD(centsValue: raw) else {
            throw HTTPTransportError.invalidResponse
        }
        if remaining >= 0 {
            return VendorBalance(detail: "\(UsageFormat.usd(remaining)) prepaid credit", costUSD: remaining)
        }
        return VendorBalance(detail: "\(UsageFormat.usd(-remaining)) owed", costUSD: remaining)
    }

    private static func deepseek(_ object: Any) throws -> VendorBalance {
        guard let dict = object as? [String: Any],
              let infos = dict["balance_infos"] as? [[String: Any]],
              !infos.isEmpty else {
            throw HTTPTransportError.invalidResponse
        }
        var parts: [String] = []
        var usd: Double?
        for info in infos {
            guard let amount = QuotaJSON.doubleValue(info["total_balance"]) else { continue }
            let currency = (info["currency"] as? String)?.uppercased() ?? ""
            if currency == "USD" { usd = amount }
            if currency.isEmpty {
                parts.append(String(format: "%.2f", amount))
            } else {
                parts.append(String(format: "%.2f %@", amount, currency))
            }
        }
        guard !parts.isEmpty else { throw HTTPTransportError.invalidResponse }
        return VendorBalance(detail: parts.joined(separator: " · "), costUSD: usd)
    }

    private static func moonshot(_ object: Any, currency: String) throws -> VendorBalance {
        guard let dict = object as? [String: Any] else { throw HTTPTransportError.invalidResponse }
        let data = (dict["data"] as? [String: Any]) ?? dict
        guard let amount = QuotaJSON.doubleValue(data["available_balance"]) else {
            throw HTTPTransportError.invalidResponse
        }
        let detail = String(format: "%.2f %@", amount, currency)
        return VendorBalance(detail: detail, costUSD: currency == "USD" ? amount : nil)
    }

    private static func openRouterKey(_ object: Any) throws -> VendorBalance {
        guard let dict = object as? [String: Any] else { throw HTTPTransportError.invalidResponse }
        let data = (dict["data"] as? [String: Any]) ?? dict
        if data["limit_remaining"] != nil, !(data["limit_remaining"] is NSNull),
           let remaining = QuotaJSON.doubleValue(data["limit_remaining"]) {
            return VendorBalance(detail: String(format: "%.2f remaining", remaining), costUSD: remaining)
        }
        if let monthly = QuotaJSON.doubleValue(data["usage_monthly"]) {
            return VendorBalance(detail: String(format: "%.2f used this month", monthly), costUSD: monthly)
        }
        if let usage = QuotaJSON.doubleValue(data["usage"]) {
            return VendorBalance(detail: String(format: "%.2f used", usage), costUSD: usage)
        }
        throw HTTPTransportError.invalidResponse
    }

    private static func openRouterCredits(_ object: Any) throws -> VendorBalance {
        guard let dict = object as? [String: Any] else { throw HTTPTransportError.invalidResponse }
        let data = (dict["data"] as? [String: Any]) ?? dict
        guard let credits = QuotaJSON.doubleValue(data["total_credits"]),
              let usage = QuotaJSON.doubleValue(data["total_usage"]) else {
            throw HTTPTransportError.invalidResponse
        }
        let remaining = credits - usage
        return VendorBalance(detail: String(format: "%.2f remaining", remaining), costUSD: remaining)
    }

    private static func siliconFlow(_ object: Any) throws -> VendorBalance {
        guard let dict = object as? [String: Any] else { throw HTTPTransportError.invalidResponse }
        let data = (dict["data"] as? [String: Any]) ?? dict
        guard let amount = QuotaJSON.doubleValue(data["totalBalance"]) else {
            throw HTTPTransportError.invalidResponse
        }
        return VendorBalance(detail: String(format: "%.2f", amount))
    }

    private static func custom(_ object: Any, vendor: ConnectedVendor) throws -> VendorBalance {
        guard let value = QuotaJSON.firstNumber(in: object, path: vendor.balancePath) else {
            throw HTTPTransportError.invalidResponse
        }
        let label = vendor.currencyLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = label.isEmpty ? String(format: "%.2f", value) : String(format: "%.2f %@", value, label)
        let usd = label.uppercased() == "USD" || label == "$" ? value : nil
        return VendorBalance(detail: detail, costUSD: usd)
    }
}
