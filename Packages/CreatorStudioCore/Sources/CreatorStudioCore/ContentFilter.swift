import Foundation

/// Persisted filter state. Order of filter levels is fixed:
/// 1. accounts, 2. content formats, 3. optional filters (category, status, priority, platform).
/// Empty sets mean "no restriction" on that level.
public struct ContentFilter: Codable, Equatable, Hashable, Sendable {
    public var accountIDs: Set<UUID>
    public var formatIDs: Set<UUID>
    public var categoryIDs: Set<UUID>
    public var statusIDs: Set<UUID>
    public var priorities: Set<Int>
    public var platforms: Set<String>
    /// When true, posts without account assignment are shown even if an account filter is active.
    public var includeUnassigned: Bool

    public init(accountIDs: Set<UUID> = [], formatIDs: Set<UUID> = [], categoryIDs: Set<UUID> = [], statusIDs: Set<UUID> = [],
                priorities: Set<Int> = [], platforms: Set<String> = [], includeUnassigned: Bool = true) {
        self.accountIDs = accountIDs
        self.formatIDs = formatIDs
        self.categoryIDs = categoryIDs
        self.statusIDs = statusIDs
        self.priorities = priorities
        self.platforms = platforms
        self.includeUnassigned = includeUnassigned
    }

    public static let all = ContentFilter()

    public var showsAllAccounts: Bool { accountIDs.isEmpty }
    public var optionalFilterCount: Int { categoryIDs.count + statusIDs.count + priorities.count + platforms.count }
    public var isActive: Bool { !accountIDs.isEmpty || !formatIDs.isEmpty || optionalFilterCount > 0 }

    public func includesAccount(_ id: UUID?) -> Bool {
        guard !accountIDs.isEmpty else { return true }
        guard let id else { return includeUnassigned }
        return accountIDs.contains(id)
    }

    public func matches(accountID: UUID?, formatID: UUID?, categoryID: UUID?, statusID: UUID?, priority: Int, platform: String?) -> Bool {
        guard includesAccount(accountID) else { return false }
        if !formatIDs.isEmpty { guard let formatID, formatIDs.contains(formatID) else { return false } }
        if !categoryIDs.isEmpty { guard let categoryID, categoryIDs.contains(categoryID) else { return false } }
        if !statusIDs.isEmpty { guard let statusID, statusIDs.contains(statusID) else { return false } }
        if !priorities.isEmpty, !priorities.contains(priority) { return false }
        if !platforms.isEmpty { guard let platform, platforms.contains(platform) else { return false } }
        return true
    }

    /// "Nur dieser Account".
    public mutating func showOnly(account id: UUID) { accountIDs = [id] }

    /// Toggles an account. Starting from "all accounts", toggling hides that one account.
    public mutating func toggle(account id: UUID, allAccountIDs: [UUID]) {
        if accountIDs.isEmpty {
            accountIDs = Set(allAccountIDs).subtracting([id])
        } else if accountIDs.contains(id) {
            accountIDs.remove(id)
            if accountIDs.isEmpty { accountIDs = [] }
        } else {
            accountIDs.insert(id)
            if accountIDs.isSuperset(of: allAccountIDs) { accountIDs = [] }
        }
    }

    public func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }

    public static func decoded(_ data: Data?) -> ContentFilter {
        guard let data, !data.isEmpty, let filter = try? JSONDecoder().decode(ContentFilter.self, from: data) else { return .all }
        return filter
    }
}
