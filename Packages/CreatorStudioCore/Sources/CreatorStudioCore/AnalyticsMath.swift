import Foundation

public struct MetricPoint: Equatable, Sendable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

public struct GrowthResult: Equatable, Sendable {
    public var startValue: Double
    public var endValue: Double
    public var absolute: Double
    public var percent: Double?
    public var startDate: Date
    public var endDate: Date
}

public struct BucketStatistic: Equatable, Sendable, Identifiable {
    public var id: String { key }
    public var key: String
    public var count: Int
    public var mean: Double
    public var median: Double
    public var total: Double
}

public enum ComparisonPeriod: String, CaseIterable, Sendable, Codable {
    case day, week, month

    public var displayName: String {
        switch self {
        case .day: return "Tag"
        case .week: return "Woche"
        case .month: return "Monat"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        }
    }
}

public struct PeriodValue: Equatable, Sendable, Identifiable {
    public var id: Date { start }
    public var start: Date
    /// Last known value at the end of the period.
    public var value: Double
    /// Change versus the previous period (nil for the first period).
    public var change: Double?
}

public enum AnalyticsMath {
    /// Growth between the first and last point inside the interval. Uses only measured
    /// values – nothing is interpolated beyond the data.
    public static func growth(_ points: [MetricPoint], in interval: DateInterval? = nil) -> GrowthResult? {
        let filtered = points.filter { interval?.contains($0.date) ?? true }.sorted { $0.date < $1.date }
        guard let first = filtered.first, let last = filtered.last, filtered.count >= 2 else { return nil }
        let absolute = last.value - first.value
        let percent = first.value != 0 ? absolute / first.value * 100 : nil
        return GrowthResult(startValue: first.value, endValue: last.value, absolute: absolute, percent: percent,
                            startDate: first.date, endDate: last.date)
    }

    /// (likes + comments + shares + saves) / views in percent.
    public static func engagementRate(views: Int?, likes: Int?, comments: Int?, shares: Int?, saves: Int? = nil) -> Double? {
        guard let views, views > 0 else { return nil }
        let interactions = (likes ?? 0) + (comments ?? 0) + (shares ?? 0) + (saves ?? 0)
        return Double(interactions) / Double(views) * 100
    }

    public static func costPerFollower(spend: Double, followerGain: Double) -> Double? {
        guard spend > 0, followerGain > 0 else { return nil }
        return spend / followerGain
    }

    /// Value of a cumulative metric exactly `ageDays` after publishing, linearly
    /// interpolated between the two surrounding snapshots. Returns nil when no snapshot
    /// exists at or after that age – this keeps young posts out of age-normalised comparisons.
    public static func value(atAgeDays ageDays: Double, publishedAt: Date, snapshots: [MetricPoint]) -> Double? {
        let target = publishedAt.addingTimeInterval(ageDays * 86_400)
        let sorted = snapshots.sorted { $0.date < $1.date }
        guard let after = sorted.first(where: { $0.date >= target }) else { return nil }
        if after.date == target { return after.value }
        let before = sorted.last(where: { $0.date < target }) ?? MetricPoint(date: publishedAt, value: 0)
        let span = after.date.timeIntervalSince(before.date)
        guard span > 0 else { return after.value }
        let fraction = target.timeIntervalSince(before.date) / span
        return before.value + (after.value - before.value) * fraction
    }

    public static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    public static func buckets(_ samples: [(key: String, value: Double)]) -> [BucketStatistic] {
        let grouped = Dictionary(grouping: samples, by: { $0.key })
        return grouped.map { key, items in
            let values = items.map(\.value)
            let total = values.reduce(0, +)
            return BucketStatistic(key: key, count: values.count, mean: total / Double(values.count),
                                   median: median(values), total: total)
        }
        .sorted { $0.median > $1.median }
    }

    /// Last value per period plus change versus previous period.
    public static func periodValues(_ points: [MetricPoint], period: ComparisonPeriod, calendar: Calendar = .current) -> [PeriodValue] {
        let sorted = points.sorted { $0.date < $1.date }
        var lastPerPeriod: [Date: MetricPoint] = [:]
        for point in sorted {
            guard let start = calendar.dateInterval(of: period.component, for: point.date)?.start else { continue }
            lastPerPeriod[start] = point
        }
        var result: [PeriodValue] = []
        var previous: Double?
        for start in lastPerPeriod.keys.sorted() {
            let value = lastPerPeriod[start]!.value
            result.append(PeriodValue(start: start, value: value, change: previous.map { value - $0 }))
            previous = value
        }
        return result
    }

    /// Hour-of-day label in the given time zone ("18 Uhr").
    public static func hourBucket(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let hour = calendar.component(.hour, from: date)
        return String(format: "%02d Uhr", hour)
    }

    public static func weekdayBucket(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        return names[calendar.component(.weekday, from: date) - 1]
    }
}
