import Foundation

/// Recurring upload time of one account ("Standard-Uploadzeit").
public struct PostingSlotTemplate: Equatable, Sendable, Codable {
    public var id: UUID
    public var accountID: UUID
    /// Calendar weekday, 1 = Sunday … 7 = Saturday (Foundation convention).
    public var weekday: Int
    public var minuteOfDay: Int
    public var timeZoneID: String
    public var label: String

    public init(id: UUID = UUID(), accountID: UUID, weekday: Int, minuteOfDay: Int, timeZoneID: String, label: String = "") {
        self.id = id
        self.accountID = accountID
        self.weekday = weekday
        self.minuteOfDay = minuteOfDay
        self.timeZoneID = timeZoneID
        self.label = label
    }
}

public struct PlannedItem: Equatable, Sendable {
    public var id: UUID
    public var accountID: UUID?
    public var date: Date
    public var isReady: Bool
    public var isPublished: Bool

    public init(id: UUID, accountID: UUID?, date: Date, isReady: Bool, isPublished: Bool) {
        self.id = id
        self.accountID = accountID
        self.date = date
        self.isReady = isReady
        self.isPublished = isPublished
    }
}

public enum SlotState: String, Sendable, Equatable {
    case free
    case filledNotReady
    case filledReady
    case published
    case missed
}

public struct PlanningSlot: Equatable, Sendable, Identifiable {
    public var id: String { "\(templateID.uuidString)-\(Int(date.timeIntervalSince1970))" }
    public var templateID: UUID
    public var accountID: UUID
    public var date: Date
    public var label: String
    public var itemIDs: [UUID]
    public var state: SlotState
}

public struct SlotPlanResult: Sendable {
    public var slots: [PlanningSlot]
    /// Items not matched to any slot (scheduled at individual times).
    public var unmatchedItemIDs: [UUID]
}

public enum SlotPlanner {
    /// Expands slot templates into concrete slots in `interval` and assigns scheduled items
    /// (same account, within `matchWindowMinutes`). Each item fills at most one slot.
    public static func plan(interval: DateInterval, templates: [PostingSlotTemplate], items: [PlannedItem],
                            matchWindowMinutes: Int = 45, now: Date = Date()) -> SlotPlanResult {
        var slots: [PlanningSlot] = []
        for template in templates {
            guard let tz = TimeZone(identifier: template.timeZoneID) else { continue }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = tz
            var day = calendar.startOfDay(for: interval.start)
            while day < interval.end {
                if calendar.component(.weekday, from: day) == template.weekday,
                   let date = calendar.date(byAdding: .minute, value: template.minuteOfDay, to: day),
                   date >= interval.start, date < interval.end {
                    slots.append(PlanningSlot(templateID: template.id, accountID: template.accountID, date: date,
                                              label: template.label, itemIDs: [], state: .free))
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        slots.sort { $0.date < $1.date }
        var used = Set<UUID>()
        let window = TimeInterval(matchWindowMinutes * 60)
        let sortedItems = items.sorted { $0.date < $1.date }
        for index in slots.indices {
            let slot = slots[index]
            let candidates = sortedItems.filter { item in
                !used.contains(item.id) && item.accountID == slot.accountID && abs(item.date.timeIntervalSince(slot.date)) <= window
            }
            guard let best = candidates.min(by: { abs($0.date.timeIntervalSince(slot.date)) < abs($1.date.timeIntervalSince(slot.date)) }) else {
                slots[index].state = slot.date < now ? .missed : .free
                continue
            }
            used.insert(best.id)
            slots[index].itemIDs = [best.id]
            slots[index].state = best.isPublished ? .published : (best.isReady ? .filledReady : .filledNotReady)
        }
        let unmatched = items.filter { !used.contains($0.id) && interval.contains($0.date) }.map(\.id)
        return SlotPlanResult(slots: slots, unmatchedItemIDs: unmatched)
    }

    /// Next free slot for an account after `date` (looks ahead up to `days`).
    public static func nextFreeSlot(after date: Date, accountID: UUID, templates: [PostingSlotTemplate], items: [PlannedItem],
                                    days: Int = 60) -> PlanningSlot? {
        let interval = DateInterval(start: date, duration: TimeInterval(days * 86_400))
        let result = plan(interval: interval, templates: templates.filter { $0.accountID == accountID }, items: items, now: date)
        return result.slots.first { $0.state == .free }
    }
}
