import Foundation

// MARK: - Subtitles (SRT / WebVTT)

public struct TranscriptWord: Equatable, Sendable {
    public var text: String
    public var start: TimeInterval
    public var duration: TimeInterval
    public init(text: String, start: TimeInterval, duration: TimeInterval) {
        self.text = text
        self.start = start
        self.duration = duration
    }
}

public struct SubtitleCue: Equatable, Sendable, Identifiable {
    public var id: Int
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String
    public init(id: Int, start: TimeInterval, end: TimeInterval, text: String) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
    }
}

public enum SubtitleBuilder {
    /// Groups recognised words into readable cues (max characters / duration, split at pauses).
    public static func cues(from words: [TranscriptWord], maxCharacters: Int = 42, maxDuration: TimeInterval = 5,
                            pauseThreshold: TimeInterval = 0.8) -> [SubtitleCue] {
        var cues: [SubtitleCue] = []
        var current: [TranscriptWord] = []

        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            if !text.isEmpty {
                cues.append(SubtitleCue(id: cues.count + 1, start: first.start, end: max(last.start + last.duration, first.start + 0.3), text: text))
            }
            current.removeAll()
        }

        for word in words.sorted(by: { $0.start < $1.start }) where !word.text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let first = current.first, let last = current.last {
                let length = current.map(\.text).joined(separator: " ").count + 1 + word.text.count
                let pause = word.start - (last.start + last.duration)
                if length > maxCharacters || word.start + word.duration - first.start > maxDuration || pause > pauseThreshold {
                    flush()
                }
            }
            current.append(word)
            if let last = current.last, last.text.last.map({ ".!?".contains($0) }) == true { flush() }
        }
        flush()
        return cues
    }

    public static func timestamp(_ seconds: TimeInterval, separator: Character) -> String {
        let totalMillis = Int((max(0, seconds) * 1000).rounded())
        let h = totalMillis / 3_600_000, m = (totalMillis / 60_000) % 60, s = (totalMillis / 1000) % 60, ms = totalMillis % 1000
        return String(format: "%02d:%02d:%02d\(separator)%03d", h, m, s, ms)
    }

    public static func srt(_ cues: [SubtitleCue]) -> String {
        cues.enumerated().map { index, cue in
            "\(index + 1)\n\(timestamp(cue.start, separator: ",")) --> \(timestamp(cue.end, separator: ","))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }

    public static func vtt(_ cues: [SubtitleCue]) -> String {
        "WEBVTT\n\n" + cues.map { cue in
            "\(timestamp(cue.start, separator: ".")) --> \(timestamp(cue.end, separator: "."))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }

    public static func plainText(_ cues: [SubtitleCue]) -> String {
        cues.map(\.text).joined(separator: " ")
    }

    /// Parses SRT back into cues (used when the user edits an exported file).
    public static func parseSRT(_ text: String) -> [SubtitleCue] {
        let blocks = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        var result: [SubtitleCue] = []
        for block in blocks {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard lines.count >= 2, let timeLine = lines.first(where: { $0.contains("-->") }) else { continue }
            let parts = timeLine.components(separatedBy: "-->").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let start = parseTime(parts[0]), let end = parseTime(parts[1]) else { continue }
            let textLines = lines.drop(while: { !$0.contains("-->") }).dropFirst()
            result.append(SubtitleCue(id: result.count + 1, start: start, end: end, text: textLines.joined(separator: "\n")))
        }
        return result
    }

    static func parseTime(_ text: String) -> TimeInterval? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".")
        let pieces = cleaned.split(separator: ":")
        guard pieces.count == 3, let h = Double(pieces[0]), let m = Double(pieces[1]), let s = Double(pieces[2]) else { return nil }
        return h * 3600 + m * 60 + s
    }
}

// MARK: - Video stabilisation math (camera path smoothing)

public struct MotionVector: Equatable, Sendable {
    public var dx: Double
    public var dy: Double
    public init(dx: Double, dy: Double) {
        self.dx = dx
        self.dy = dy
    }
}

public enum StabilizationMath {
    /// Cumulative camera path from frame-to-frame translations (first frame = origin).
    public static func path(from deltas: [MotionVector]) -> [MotionVector] {
        var x = 0.0, y = 0.0
        var result = [MotionVector(dx: 0, dy: 0)]
        for delta in deltas {
            x += delta.dx
            y += delta.dy
            result.append(MotionVector(dx: x, dy: y))
        }
        return result
    }

    /// Moving-average smoothing of the camera path; `radius` frames on each side.
    public static func smooth(_ path: [MotionVector], radius: Int) -> [MotionVector] {
        guard radius > 0, path.count > 2 else { return path }
        return path.indices.map { index in
            let lower = max(0, index - radius), upper = min(path.count - 1, index + radius)
            let window = path[lower...upper]
            let n = Double(window.count)
            return MotionVector(dx: window.map(\.dx).reduce(0, +) / n, dy: window.map(\.dy).reduce(0, +) / n)
        }
    }

    /// Per-frame correction (smoothed − actual), clamped to the allowed crop margin.
    public static func corrections(path: [MotionVector], smoothed: [MotionVector], maxShift: MotionVector) -> [MotionVector] {
        zip(path, smoothed).map { actual, target in
            MotionVector(dx: min(max(target.dx - actual.dx, -maxShift.dx), maxShift.dx),
                         dy: min(max(target.dy - actual.dy, -maxShift.dy), maxShift.dy))
        }
    }

    /// Zoom needed so shifted frames still cover the output (1 = no crop).
    public static func cropScale(maxShift: MotionVector, width: Double, height: Double) -> Double {
        guard width > 0, height > 0 else { return 1 }
        return max(1 + 2 * maxShift.dx / width, 1 + 2 * maxShift.dy / height)
    }

    /// Strength 0…1 → smoothing radius and crop margin (fraction of the frame).
    public static func parameters(strength: Double, fps: Double, width: Double, height: Double) -> (radius: Int, maxShift: MotionVector) {
        let s = min(max(strength, 0), 1)
        let radius = max(2, Int((Double(max(fps, 1)) * (0.25 + 1.25 * s)).rounded()))
        let margin = 0.03 + 0.07 * s
        return (radius, MotionVector(dx: width * margin, dy: height * margin))
    }

    /// Mean absolute frame-to-frame jitter (for before/after comparison).
    public static func jitter(_ deltas: [MotionVector]) -> Double {
        guard !deltas.isEmpty else { return 0 }
        return deltas.map { ($0.dx * $0.dx + $0.dy * $0.dy).squareRoot() }.reduce(0, +) / Double(deltas.count)
    }
}

// MARK: - Upload time advice (age-normalised, sample-size aware)

public struct PerformanceSample: Equatable, Sendable {
    public var publishedAt: Date
    /// Views at a fixed age (e.g. 7 days) – nil if the post is younger or no snapshot exists.
    public var normalizedViews: Double?
    public var isPaid: Bool
    public init(publishedAt: Date, normalizedViews: Double?, isPaid: Bool = false) {
        self.publishedAt = publishedAt
        self.normalizedViews = normalizedViews
        self.isPaid = isPaid
    }
}

public struct UploadTimeRecommendation: Equatable, Sendable, Identifiable {
    public var id: String { label }
    public var label: String
    public var medianViews: Double
    public var sampleCount: Int
    /// Ratio to the account's overall median (1.0 = average).
    public var relativeToMedian: Double
    public var confidence: Confidence

    public enum Confidence: String, Sendable {
        case low, medium, high
        public var displayName: String {
            switch self {
            case .low: return "geringe Datenbasis"
            case .medium: return "mittlere Datenbasis"
            case .high: return "gute Datenbasis"
            }
        }
    }
}

public enum PostingTimeAdvisor {
    public enum Grouping: String, CaseIterable, Sendable {
        case timeWindow, weekday
        public var displayName: String { self == .timeWindow ? "Uhrzeit" : "Wochentag" }
    }

    static func windowLabel(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let hour = calendar.component(.hour, from: date)
        let start = (hour / 3) * 3
        return String(format: "%02d–%02d Uhr", start, start + 3)
    }

    static func weekdayLabel(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let names = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
        return names[calendar.component(.weekday, from: date) - 1]
    }

    /// Only organic posts with an age-normalised value are used. Groups with fewer than
    /// `minSamples` posts are dropped instead of extrapolated.
    public static func recommend(_ samples: [PerformanceSample], grouping: Grouping, timeZone: TimeZone,
                                 minSamples: Int = 3) -> [UploadTimeRecommendation] {
        let usable = samples.filter { !$0.isPaid && $0.normalizedViews != nil }
        guard !usable.isEmpty else { return [] }
        let overall = AnalyticsMath.median(usable.compactMap(\.normalizedViews))
        let groups = Dictionary(grouping: usable) { sample in
            grouping == .timeWindow ? windowLabel(sample.publishedAt, timeZone: timeZone) : weekdayLabel(sample.publishedAt, timeZone: timeZone)
        }
        return groups.compactMap { label, items -> UploadTimeRecommendation? in
            guard items.count >= minSamples else { return nil }
            let median = AnalyticsMath.median(items.compactMap(\.normalizedViews))
            let confidence: UploadTimeRecommendation.Confidence = items.count >= 10 ? .high : (items.count >= 5 ? .medium : .low)
            return UploadTimeRecommendation(label: label, medianViews: median, sampleCount: items.count,
                                            relativeToMedian: overall > 0 ? median / overall : 0, confidence: confidence)
        }.sorted { $0.medianViews > $1.medianViews }
    }
}

// MARK: - Ad campaigns

public struct CampaignFigures: Equatable, Sendable {
    public var budget: Double?
    public var spend: Double?
    public var views: Int?
    public var newFollowers: Int?

    public init(budget: Double?, spend: Double?, views: Int?, newFollowers: Int?) {
        self.budget = budget
        self.spend = spend
        self.views = views
        self.newFollowers = newFollowers
    }

    public var costPerView: Double? {
        guard let spend, let views, views > 0 else { return nil }
        return spend / Double(views)
    }

    public var costPerThousandViews: Double? { costPerView.map { $0 * 1000 } }

    public var costPerFollower: Double? {
        guard let spend, let newFollowers, newFollowers > 0 else { return nil }
        return spend / Double(newFollowers)
    }

    public var budgetUsed: Double? {
        guard let budget, budget > 0, let spend else { return nil }
        return spend / budget
    }
}

// MARK: - Download provider routing

public enum MediaProviderRoute: String, CaseIterable, Codable, Sendable {
    case cloudService
    case macService
    case native

    public var displayName: String {
        switch self {
        case .cloudService: return "Cloud-Media-Service"
        case .macService: return "Mac-Media-Service"
        case .native: return "Direkt auf dem iPhone"
        }
    }
}

public enum ProviderRouting {
    /// Order of providers to try for a link. Platform links need a service (cloud first,
    /// the Mac only as fallback); direct media files are always loaded natively.
    public static func routes(for analysis: LinkAnalysis, cloudConfigured: Bool, macConfigured: Bool) -> [MediaProviderRoute] {
        switch analysis.kind {
        case .directMedia, .possiblyDirect: return [.native]
        case .unsupported: return []
        default:
            var result: [MediaProviderRoute] = []
            if cloudConfigured { result.append(.cloudService) }
            if macConfigured { result.append(.macService) }
            return result
        }
    }
}
