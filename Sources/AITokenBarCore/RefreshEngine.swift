import Foundation

public struct RefreshEngine: Sendable {
    public init() {}

    public func refresh(providers: [any UsageProvider], previous: UsageSnapshot) async -> UsageSnapshot {
        if providers.isEmpty {
            return UsageSnapshot(accounts: [], updatedAt: Date())
        }
        var rows: [AccountUsage] = []
        rows.reserveCapacity(providers.count)
        await withTaskGroup(of: [AccountUsage].self) { group in
            for provider in providers {
                group.addTask {
                    let batch: [AccountUsage]
                    if let multi = provider as? any MultiAccountProvider {
                        batch = await multi.fetchAccounts()
                    } else {
                        batch = [await provider.fetch()]
                    }
                    return batch.filter { $0.status != .disabled }
                }
            }
            for await batch in group {
                rows.append(contentsOf: batch)
            }
        }
        rows.sort { lhs, rhs in
            if lhs.tier != rhs.tier {
                return tierOrder(lhs.tier) < tierOrder(rhs.tier)
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        _ = previous
        return UsageSnapshot(accounts: rows, updatedAt: Date())
    }

    private func tierOrder(_ tier: ProviderTier) -> Int {
        switch tier {
        case .local: return 0
        case .api: return 1
        case .manual: return 2
        }
    }
}

public enum RefreshPolicy {
    public static let defaultInterval: TimeInterval = 300
    public static let minimumInterval: TimeInterval = 60

    public static func intervalSeconds(_ raw: Int) -> TimeInterval {
        max(minimumInterval, TimeInterval(raw))
    }

    public static func tolerance(for interval: TimeInterval) -> TimeInterval {
        max(15, interval * 0.2)
    }

    public static func isStale(updatedAt: Date, interval: TimeInterval, now: Date = Date()) -> Bool {
        now.timeIntervalSince(updatedAt) > interval * 2
    }
}
