import Foundation

/// Where a post stands on its way to the platform – deliberately independent of the
/// production status (a post can be scheduled before it is produced).
/// A hand-off to TikTok is never counted as a publication.
public enum UploadState: String, CaseIterable, Codable, Sendable {
    case draft
    case planned
    case ready
    case handedOff
    case draftConfirmed
    case published
    case failed

    public var displayName: String {
        switch self {
        case .draft: return "Entwurf"
        case .planned: return "Geplant"
        case .ready: return "Uploadbereit"
        case .handedOff: return "An TikTok übergeben"
        case .draftConfirmed: return "Entwurf bestätigt"
        case .published: return "Veröffentlicht"
        case .failed: return "Übergabe fehlgeschlagen"
        }
    }

    public var symbolName: String {
        switch self {
        case .draft: return "pencil.line"
        case .planned: return "calendar"
        case .ready: return "checkmark.seal"
        case .handedOff: return "arrow.up.forward.app"
        case .draftConfirmed: return "tray.full"
        case .published: return "paperplane.fill"
        case .failed: return "exclamationmark.triangle"
        }
    }

    /// States the user or a reliable platform answer set explicitly; others are derived.
    public var isExplicit: Bool { self == .handedOff || self == .draftConfirmed || self == .failed || self == .published }
}

public enum UploadStateResolver {
    /// Effective state: a publication (manual confirmation or platform status) always wins,
    /// explicit hand-off states stay until changed, everything else follows the post's data.
    public static func effective(stored: UploadState?, isPublished: Bool, isProductionReady: Bool, isScheduled: Bool) -> UploadState {
        if isPublished { return .published }
        if let stored, stored.isExplicit, stored != .published { return stored }
        if isProductionReady { return .ready }
        if isScheduled { return .planned }
        return .draft
    }
}

/// AI disclosure per post with defaults per series → format → account.
public enum AIDisclosure: String, CaseIterable, Codable, Sendable {
    case unset = ""
    case aiGenerated = "ai"
    case partlyAI = "partly"
    case notAI = "none"

    public var displayName: String {
        switch self {
        case .unset: return "Noch nicht festgelegt"
        case .aiGenerated: return "KI-generiert"
        case .partlyAI: return "Teilweise KI-generiert"
        case .notAI: return "Nicht KI-generiert"
        }
    }

    public var shortName: String {
        switch self {
        case .unset: return "Offen"
        case .aiGenerated: return "KI"
        case .partlyAI: return "Teilweise KI"
        case .notAI: return "Ohne KI"
        }
    }

    public var symbolName: String {
        switch self {
        case .unset: return "questionmark.circle"
        case .aiGenerated: return "sparkles"
        case .partlyAI: return "wand.and.sparkles"
        case .notAI: return "person.crop.circle.badge.checkmark"
        }
    }

    /// TikTok asks creators to label AI-generated content; the label must be set inside TikTok.
    public var requiresPlatformLabel: Bool { self == .aiGenerated || self == .partlyAI }

    /// First explicit value wins: post, then series, then format, then account.
    public static func resolve(post: AIDisclosure, series: AIDisclosure?, format: AIDisclosure?, account: AIDisclosure?) -> AIDisclosure {
        for value in [post, series ?? .unset, format ?? .unset, account ?? .unset] where value != .unset { return value }
        return .unset
    }
}

/// Upload preferences stored locally with the post. They are *wishes* – Creator Studio
/// never claims TikTok applied them unless a platform response proves it.
public struct PublishPreferences: Codable, Equatable, Sendable {
    public enum Visibility: String, Codable, CaseIterable, Sendable {
        case everyone, friends, followers, onlyMe
        public var displayName: String {
            switch self {
            case .everyone: return "Alle"
            case .friends: return "Freunde"
            case .followers: return "Follower"
            case .onlyMe: return "Nur ich"
            }
        }
    }

    public var allowComments: Bool?
    public var allowDuet: Bool?
    public var allowStitch: Bool?
    public var visibility: Visibility?
    public var sound: String
    public var notes: String

    public init(allowComments: Bool? = nil, allowDuet: Bool? = nil, allowStitch: Bool? = nil, visibility: Visibility? = nil,
                sound: String = "", notes: String = "") {
        self.allowComments = allowComments
        self.allowDuet = allowDuet
        self.allowStitch = allowStitch
        self.visibility = visibility
        self.sound = sound
        self.notes = notes
    }

    public var isEmpty: Bool {
        allowComments == nil && allowDuet == nil && allowStitch == nil && visibility == nil
            && sound.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Human readable checklist lines for the upload assistant.
    public var summaryLines: [String] {
        var lines: [String] = []
        if let visibility { lines.append("Sichtbarkeit: \(visibility.displayName)") }
        if let allowComments { lines.append("Kommentare: \(allowComments ? "erlaubt" : "aus")") }
        if let allowDuet { lines.append("Duett: \(allowDuet ? "erlaubt" : "aus")") }
        if let allowStitch { lines.append("Stitch: \(allowStitch ? "erlaubt" : "aus")") }
        if !sound.trimmingCharacters(in: .whitespaces).isEmpty { lines.append("Sound: \(sound)") }
        return lines
    }

    public static func decode(_ data: Data) -> PublishPreferences {
        (try? JSONDecoder().decode(PublishPreferences.self, from: data)) ?? PublishPreferences()
    }

    public func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }
}

/// Which parts of a post exist – shown as chips and used for the "upload ready" hint.
public struct PostCompleteness: Equatable, Sendable {
    public var hasPrompt: Bool
    public var mediaCount: Int
    public var hasCaption: Bool
    public var isScheduled: Bool
    public var isProductionReady: Bool
    public var aiDisclosure: AIDisclosure

    public init(hasPrompt: Bool, mediaCount: Int, hasCaption: Bool, isScheduled: Bool, isProductionReady: Bool, aiDisclosure: AIDisclosure) {
        self.hasPrompt = hasPrompt
        self.mediaCount = mediaCount
        self.hasCaption = hasCaption
        self.isScheduled = isScheduled
        self.isProductionReady = isProductionReady
        self.aiDisclosure = aiDisclosure
    }

    public var hasMedia: Bool { mediaCount > 0 }

    /// What is still missing before a hand-off makes sense (media + caption + AI decision).
    public var missingForUpload: [String] {
        var missing: [String] = []
        if !hasMedia { missing.append("Medien") }
        if !hasCaption { missing.append("Caption") }
        if aiDisclosure == .unset { missing.append("KI-Kennzeichnung") }
        return missing
    }

    public var isUploadReady: Bool { missingForUpload.isEmpty }

    /// 0…1 over the five building blocks prompt, media, caption, schedule, AI label.
    public var progress: Double {
        let parts = [hasPrompt, hasMedia, hasCaption, isScheduled, aiDisclosure != .unset]
        return Double(parts.filter { $0 }.count) / Double(parts.count)
    }
}

public enum DraftTitle {
    /// Neutral placeholder title for posts saved without one, e.g. "Slideshow-Entwurf 29.11. 14:32".
    public static func make(formatName: String?, date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = timeZone
        formatter.dateFormat = "dd.MM. HH:mm"
        let prefix = (formatName?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : "\($0)-Entwurf" } ?? "Entwurf"
        return "\(prefix) \(formatter.string(from: date))"
    }

    public static func isBlank(_ title: String) -> Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Caption sizes: the internal text capacity (never truncated) vs. the platform/planning limit.
public enum CaptionBudget {
    /// Creator Studio stores at least this many characters per text field.
    public static let internalCapacity = 40_000
    /// Default TikTok planning limit; editable per account and in the settings.
    public static let defaultTikTokPlanningLimit = 4_000

    public struct Evaluation: Equatable, Sendable {
        public var characters: Int
        public var limit: Int
        public var state: CaptionLimitState
        public var fraction: Double
        public var exceedsInternalCapacity: Bool
    }

    /// Cheap enough for every keystroke (single grapheme pass, no regex).
    public static func evaluate(_ text: String, limit: Int) -> Evaluation {
        let count = text.count
        let state = CaptionAnalyzer.limitState(characters: count, limit: limit)
        let fraction = limit > 0 ? min(Double(count) / Double(limit), 1.5) : 0
        return Evaluation(characters: count, limit: limit, state: state, fraction: fraction, exceedsInternalCapacity: count > internalCapacity)
    }
}

/// Order helpers for slideshow images (persisted as an index per media asset).
public enum SlideOrder {
    public static func move<T>(_ items: [T], fromOffsets source: IndexSet, toOffset destination: Int) -> [T] {
        var result = items
        let moving = source.sorted().map { items[$0] }
        for index in source.sorted(by: >) { result.remove(at: index) }
        let removedBefore = source.filter { $0 < destination }.count
        let insertAt = max(0, min(result.count, destination - removedBefore))
        result.insert(contentsOf: moving, at: insertAt)
        return result
    }

    public static func move<T>(_ items: [T], from: Int, to: Int) -> [T] {
        guard items.indices.contains(from), to >= 0, to < items.count, from != to else { return items }
        var result = items
        let element = result.remove(at: from)
        result.insert(element, at: to)
        return result
    }

    /// Sort key for items with an explicit position; items without one keep their import order.
    public static func sorted<T>(_ items: [T], position: (T) -> Int, fallback: (T) -> Date) -> [T] {
        items.sorted { a, b in
            let pa = position(a), pb = position(b)
            if pa != pb { return pa < pb }
            return fallback(a) < fallback(b)
        }
    }
}
