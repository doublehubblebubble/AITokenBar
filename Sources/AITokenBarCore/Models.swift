import Foundation

public struct TokenCounts: Codable, Sendable, Equatable {
    public var input: Int
    public var output: Int
    public var cacheRead: Int
    public var cacheWrite: Int

    public init(input: Int = 0, output: Int = 0, cacheRead: Int = 0, cacheWrite: Int = 0) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
    }

    public var total: Int { input + output + cacheRead + cacheWrite }

    public static func + (lhs: TokenCounts, rhs: TokenCounts) -> TokenCounts {
        TokenCounts(
            input: lhs.input + rhs.input,
            output: lhs.output + rhs.output,
            cacheRead: lhs.cacheRead + rhs.cacheRead,
            cacheWrite: lhs.cacheWrite + rhs.cacheWrite
        )
    }

    public static func - (lhs: TokenCounts, rhs: TokenCounts) -> TokenCounts {
        TokenCounts(
            input: lhs.input - rhs.input,
            output: lhs.output - rhs.output,
            cacheRead: lhs.cacheRead - rhs.cacheRead,
            cacheWrite: lhs.cacheWrite - rhs.cacheWrite
        )
    }
}

public enum ProviderTier: String, Codable, Sendable, CaseIterable {
    case local
    case api
    case manual
}

public enum AccountStatus: String, Codable, Sendable {
    case ok
    case stale
    case error
    case needsSetup
    case disabled
}

public struct AccountUsage: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var tier: ProviderTier
    public var percentUsed: Double?
    public var costUSD: Double?
    public var tokens: TokenCounts?
    public var detail: String
    public var resetAt: Date?
    public var status: AccountStatus
    public var errorMessage: String?
    public var dashboardURL: String?
    public var updatedAt: Date

    public init(
        id: String,
        name: String,
        tier: ProviderTier,
        percentUsed: Double? = nil,
        costUSD: Double? = nil,
        tokens: TokenCounts? = nil,
        detail: String,
        resetAt: Date? = nil,
        status: AccountStatus = .ok,
        errorMessage: String? = nil,
        dashboardURL: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.tier = tier
        self.percentUsed = percentUsed
        self.costUSD = costUSD
        self.tokens = tokens
        self.detail = detail
        self.resetAt = resetAt
        self.status = status
        self.errorMessage = errorMessage
        self.dashboardURL = dashboardURL
        self.updatedAt = updatedAt
    }
}

public struct UsageSnapshot: Codable, Sendable, Equatable {
    public var accounts: [AccountUsage]
    public var updatedAt: Date

    public init(accounts: [AccountUsage] = [], updatedAt: Date = Date()) {
        self.accounts = accounts
        self.updatedAt = updatedAt
    }

    public static let empty = UsageSnapshot(accounts: [], updatedAt: Date(timeIntervalSince1970: 0))
}

public enum MenuBarFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case percentAndCost
    case percentOnly
    case costOnly
    case notchCompact
    case icon

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .percentAndCost: return "Percent + cost"
        case .percentOnly: return "Percent only"
        case .costOnly: return "Cost only"
        case .notchCompact: return "Notch compact"
        case .icon: return "Icon only"
        }
    }

    public var usesTemplateIcon: Bool { self == .icon }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = MenuBarFormat(rawValue: raw) ?? .notchCompact
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct FileCursor: Codable, Sendable, Equatable {
    public var size: UInt64
    public var mtime: TimeInterval
    public var offset: UInt64

    public init(size: UInt64 = 0, mtime: TimeInterval = 0, offset: UInt64 = 0) {
        self.size = size
        self.mtime = mtime
        self.offset = offset
    }
}

public struct CodexFileState: Codable, Sendable, Equatable {
    public var tokens: TokenCounts
    public var primaryPercent: Double?
    public var primaryReset: Date?
    public var secondaryPercent: Double?
    public var secondaryReset: Date?
    public var lastEventAt: Date?

    public init(
        tokens: TokenCounts = TokenCounts(),
        primaryPercent: Double? = nil,
        primaryReset: Date? = nil,
        secondaryPercent: Double? = nil,
        secondaryReset: Date? = nil,
        lastEventAt: Date? = nil
    ) {
        self.tokens = tokens
        self.primaryPercent = primaryPercent
        self.primaryReset = primaryReset
        self.secondaryPercent = secondaryPercent
        self.secondaryReset = secondaryReset
        self.lastEventAt = lastEventAt
    }
}

public struct CursorState: Codable, Sendable, Equatable {
    public var files: [String: FileCursor]
    public var claudeMonthKey: String
    public var claudeMessages: [String: TokenCounts]
    public var claudeMessageModels: [String: String]
    public var claudeMonthTokens: TokenCounts
    public var claudeMonthCost: Double
    public var codexFiles: [String: CodexFileState]

    public init(
        files: [String: FileCursor] = [:],
        claudeMonthKey: String = "",
        claudeMessages: [String: TokenCounts] = [:],
        claudeMessageModels: [String: String] = [:],
        claudeMonthTokens: TokenCounts = TokenCounts(),
        claudeMonthCost: Double = 0,
        codexFiles: [String: CodexFileState] = [:]
    ) {
        self.files = files
        self.claudeMonthKey = claudeMonthKey
        self.claudeMessages = claudeMessages
        self.claudeMessageModels = claudeMessageModels
        self.claudeMonthTokens = claudeMonthTokens
        self.claudeMonthCost = claudeMonthCost
        self.codexFiles = codexFiles
    }
}

public struct ProviderToggle: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var enabled: Bool

    public init(id: String, enabled: Bool) {
        self.id = id
        self.enabled = enabled
    }
}

public struct PrepaidLedger: Codable, Sendable, Equatable {
    public var label: String
    public var balance: Double
    public var currency: String
    public var link: String

    public init(label: String = "Prepaid", balance: Double = 0, currency: String = "USD", link: String = "") {
        self.label = label
        self.balance = balance
        self.currency = currency
        self.link = link
    }
}

public enum VendorKind: String, Codable, Sendable, CaseIterable {
    case openAIOrg
    case anthropicOrg
    case xaiBalance
    case deepseek
    case moonshotGlobal
    case moonshotChina
    case openRouterKey
    case openRouterCredits
    case siliconFlowGlobal
    case siliconFlowChina
    case cursorTeams
    case customEndpoint
}

public struct ConnectedVendor: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var kind: VendorKind
    public var name: String
    public var teamID: String
    public var endpointURL: String
    public var balancePath: String
    public var currencyLabel: String
    public var searchTerm: String
    public var enabled: Bool

    public init(
        id: String = "vendor-\(UUID().uuidString.lowercased())",
        kind: VendorKind,
        name: String,
        teamID: String = "",
        endpointURL: String = "",
        balancePath: String = "",
        currencyLabel: String = "",
        searchTerm: String = "",
        enabled: Bool = true
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.teamID = teamID
        self.endpointURL = endpointURL
        self.balancePath = balancePath
        self.currencyLabel = currencyLabel
        self.searchTerm = searchTerm
        self.enabled = enabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        kind = try container.decode(VendorKind.self, forKey: .kind)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        teamID = try container.decodeIfPresent(String.self, forKey: .teamID) ?? ""
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        balancePath = try container.decodeIfPresent(String.self, forKey: .balancePath) ?? ""
        currencyLabel = try container.decodeIfPresent(String.self, forKey: .currencyLabel) ?? ""
        searchTerm = try container.decodeIfPresent(String.self, forKey: .searchTerm) ?? ""
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(name, forKey: .name)
        try container.encode(teamID, forKey: .teamID)
        try container.encode(endpointURL, forKey: .endpointURL)
        try container.encode(balancePath, forKey: .balancePath)
        try container.encode(currencyLabel, forKey: .currencyLabel)
        try container.encode(searchTerm, forKey: .searchTerm)
        try container.encode(enabled, forKey: .enabled)
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, name, teamID, endpointURL, balancePath, currencyLabel, searchTerm, enabled
    }

    public var keychainAccount: String {
        switch kind {
        case .openAIOrg: return ProviderID.openAIOrg
        case .anthropicOrg: return ProviderID.anthropicOrg
        case .xaiBalance, .deepseek, .moonshotGlobal, .moonshotChina,
             .openRouterKey, .openRouterCredits, .siliconFlowGlobal,
             .siliconFlowChina, .cursorTeams, .customEndpoint:
            return id
        }
    }
}

public struct ManualAccount: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var percent: Double
    public var resetAt: Date?
    public var dashboardURL: String
    public var enabled: Bool

    public init(
        id: String,
        name: String,
        percent: Double = 0,
        resetAt: Date? = nil,
        dashboardURL: String,
        enabled: Bool = false
    ) {
        self.id = id
        self.name = name
        self.percent = percent
        self.resetAt = resetAt
        self.dashboardURL = dashboardURL
        self.enabled = enabled
    }
}

public struct AppSettings: Codable, Sendable, Equatable {
    public var menuBarFormat: MenuBarFormat
    public var refreshIntervalSeconds: Int
    public var monthlyBudgetUSD: Double?
    public var budgetNotificationsEnabled: Bool
    public var launchAtLogin: Bool
    public var ollamaBaseURL: String
    public var providers: [ProviderToggle]
    public var prepaid: PrepaidLedger
    public var manuals: [ManualAccount]
    public var vendors: [ConnectedVendor]

    public init(
        menuBarFormat: MenuBarFormat = .notchCompact,
        refreshIntervalSeconds: Int = 300,
        monthlyBudgetUSD: Double? = nil,
        budgetNotificationsEnabled: Bool = false,
        launchAtLogin: Bool = false,
        ollamaBaseURL: String = "http://localhost:11434",
        providers: [ProviderToggle] = AppSettings.defaultProviders,
        prepaid: PrepaidLedger = PrepaidLedger(),
        manuals: [ManualAccount] = [],
        vendors: [ConnectedVendor] = []
    ) {
        self.menuBarFormat = menuBarFormat
        self.refreshIntervalSeconds = refreshIntervalSeconds
        self.monthlyBudgetUSD = monthlyBudgetUSD
        self.budgetNotificationsEnabled = budgetNotificationsEnabled
        self.launchAtLogin = launchAtLogin
        self.ollamaBaseURL = ollamaBaseURL
        self.providers = providers
        self.prepaid = prepaid
        self.manuals = manuals
        self.vendors = vendors
    }

    public static let `default` = AppSettings()

    public static let defaultProviders: [ProviderToggle] = [
        ProviderToggle(id: ProviderID.claudeCode, enabled: true),
        ProviderToggle(id: ProviderID.codexCLI, enabled: true),
        ProviderToggle(id: ProviderID.antigravity, enabled: true),
        ProviderToggle(id: ProviderID.grokCLI, enabled: true),
        ProviderToggle(id: ProviderID.ollama, enabled: false),
        ProviderToggle(id: ProviderID.openAIOrg, enabled: false),
        ProviderToggle(id: ProviderID.anthropicOrg, enabled: false),
        ProviderToggle(id: ProviderID.prepaid, enabled: false)
    ]

    public func isEnabled(_ id: String) -> Bool {
        providers.first(where: { $0.id == id })?.enabled ?? false
    }

    /// Drop unknown provider IDs and fill in providers added after an older settings file was saved.
    public mutating func normalizeProviders() {
        let known = Set(AppSettings.defaultProviders.map(\.id))
        providers.removeAll { !known.contains($0.id) }
        var seen = Set(providers.map(\.id))
        for toggle in AppSettings.defaultProviders where !seen.contains(toggle.id) {
            providers.append(toggle)
            seen.insert(toggle.id)
        }
        manuals = []
        migrateLegacyOrgVendors()
    }

    public mutating func migrateLegacyOrgVendors() {
        if isEnabled(ProviderID.openAIOrg), !vendors.contains(where: { $0.kind == .openAIOrg }) {
            vendors.append(ConnectedVendor(id: ProviderID.openAIOrg, kind: .openAIOrg, name: "OpenAI Org"))
        }
        if isEnabled(ProviderID.anthropicOrg), !vendors.contains(where: { $0.kind == .anthropicOrg }) {
            vendors.append(ConnectedVendor(id: ProviderID.anthropicOrg, kind: .anthropicOrg, name: "Anthropic Org"))
        }
    }

    public mutating func upsertVendor(_ vendor: ConnectedVendor) {
        if let index = vendors.firstIndex(where: { $0.id == vendor.id }) {
            vendors[index] = vendor
        } else {
            vendors.append(vendor)
        }
        syncOrgToggles()
    }

    public mutating func removeVendor(id: String) {
        vendors.removeAll { $0.id == id }
        syncOrgToggles()
    }

    public mutating func syncOrgToggles() {
        setEnabled(ProviderID.openAIOrg, vendors.contains(where: { $0.kind == .openAIOrg && $0.enabled }))
        setEnabled(ProviderID.anthropicOrg, vendors.contains(where: { $0.kind == .anthropicOrg && $0.enabled }))
    }

    public mutating func setEnabled(_ id: String, _ enabled: Bool) {
        if let index = providers.firstIndex(where: { $0.id == id }) {
            providers[index].enabled = enabled
        } else {
            providers.append(ProviderToggle(id: id, enabled: enabled))
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        menuBarFormat = try container.decodeIfPresent(MenuBarFormat.self, forKey: .menuBarFormat) ?? .notchCompact
        refreshIntervalSeconds = try container.decodeIfPresent(Int.self, forKey: .refreshIntervalSeconds) ?? 300
        monthlyBudgetUSD = try container.decodeIfPresent(Double.self, forKey: .monthlyBudgetUSD)
        budgetNotificationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .budgetNotificationsEnabled) ?? false
        launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        ollamaBaseURL = try container.decodeIfPresent(String.self, forKey: .ollamaBaseURL) ?? "http://localhost:11434"
        providers = try container.decodeIfPresent([ProviderToggle].self, forKey: .providers) ?? AppSettings.defaultProviders
        prepaid = try container.decodeIfPresent(PrepaidLedger.self, forKey: .prepaid) ?? PrepaidLedger()
        manuals = try container.decodeIfPresent([ManualAccount].self, forKey: .manuals) ?? []
        vendors = try container.decodeIfPresent([ConnectedVendor].self, forKey: .vendors) ?? []
        normalizeProviders()
    }
}

public enum ProviderID {
    public static let claudeCode = "claude-code"
    public static let codexCLI = "codex-cli"
    public static let antigravity = "antigravity"
    public static let grokCLI = "grok-cli"
    public static let ollama = "ollama"
    public static let openAIOrg = "openai-org"
    public static let anthropicOrg = "anthropic-org"
    public static let prepaid = "prepaid"
    public static let xaiBalance = "xai-balance"
}

public enum LocalPaths {
    public static var home: URL {
        if let home = ProcessInfo.processInfo.environment["HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    public static var claudeProjects: URL {
        home.appendingPathComponent(".claude/projects", isDirectory: true)
    }

    public static var codexSessions: URL {
        if let custom = ProcessInfo.processInfo.environment["CODEX_HOME"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true).appendingPathComponent("sessions", isDirectory: true)
        }
        return home.appendingPathComponent(".codex/sessions", isDirectory: true)
    }

    public static func supportDirectory(appName: String = "AITokenBar") -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent(".local/share", isDirectory: true)
        return base.appendingPathComponent(appName, isDirectory: true)
    }
}

public enum MonthClock {
    public static func key(for date: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        var cal = calendar
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let c = cal.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    public static func startOfMonth(for date: Date = Date()) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let c = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: c) ?? date
    }

    public static func startOfNextMonth(for date: Date = Date()) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let start = startOfMonth(for: date)
        return cal.date(byAdding: .month, value: 1, to: start) ?? date
    }
}

public enum ISO8601 {
    public static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: raw) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    public static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }
}

public enum ProgressTint {
    case normal
    case warning
    case danger

    public static func from(percent: Double?) -> ProgressTint {
        guard let percent else { return .normal }
        if percent >= 85 { return .danger }
        if percent >= 65 { return .warning }
        return .normal
    }
}
