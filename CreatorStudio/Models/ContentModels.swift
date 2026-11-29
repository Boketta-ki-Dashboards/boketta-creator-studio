import Foundation
import SwiftData
import CreatorStudioCore

@Model
final class ContentFormat {
    var id: UUID = UUID()
    var name: String = ""
    var symbolName: String = "film"
    var colorHex: String = "#3C8C74"
    var defaultPlatformRaw: String = ""
    var sortIndex: Int = 0
    var isArchived: Bool = false
    var defaultAIDisclosureRaw: String = ""

    @Relationship(deleteRule: .nullify, inverse: \ContentPost.format) var posts: [ContentPost]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentSeries.format) var series: [ContentSeries]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentIdea.format) var ideas: [ContentIdea]? = []

    init(name: String, symbolName: String, colorHex: String, sortIndex: Int, defaultPlatform: SocialPlatform? = nil) {
        self.id = UUID()
        self.name = name
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.sortIndex = sortIndex
        self.defaultPlatformRaw = defaultPlatform?.rawValue ?? ""
    }

    var defaultAIDisclosure: AIDisclosure {
        get { AIDisclosure(rawValue: defaultAIDisclosureRaw) ?? .unset }
        set { defaultAIDisclosureRaw = newValue.rawValue }
    }
}

@Model
final class ContentCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbolName: String = "tag"
    var colorHex: String = "#6F7FB0"
    var sortIndex: Int = 0
    var isArchived: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \ContentPost.category) var posts: [ContentPost]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentIdea.category) var ideas: [ContentIdea]? = []

    init(name: String, symbolName: String, colorHex: String, sortIndex: Int) {
        self.id = UUID()
        self.name = name
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.sortIndex = sortIndex
    }
}

@Model
final class ProductionStatus {
    var id: UUID = UUID()
    var name: String = ""
    var symbolName: String = "circle"
    var colorHex: String = "#8A9A91"
    var roleRaw: String = StatusRole.other.rawValue
    var sortIndex: Int = 0
    var isArchived: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \ContentPost.status) var posts: [ContentPost]? = []

    init(name: String, symbolName: String, colorHex: String, role: StatusRole, sortIndex: Int) {
        self.id = UUID()
        self.name = name
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.roleRaw = role.rawValue
        self.sortIndex = sortIndex
    }

    var role: StatusRole {
        get { StatusRole(rawValue: roleRaw) ?? .other }
        set { roleRaw = newValue.rawValue }
    }
}

@Model
final class ContentPost {
    var id: UUID = UUID()
    var title: String = ""
    var topic: String = ""
    var platformRaw: String = ""
    var summary: String = ""
    var research: String = ""
    var sourcesText: String = ""
    var masterPrompt: String = ""
    var voiceoverText: String = ""
    var caption: String = ""
    var hashtags: String = ""
    var checklistData: Data = Data()
    var priorityRaw: Int = Priority.normal.rawValue
    var scheduledAt: Date?
    var timeZoneID: String = TimeZone.current.identifier
    /// Minutes before `scheduledAt` for the local reminder; nil = no reminder.
    var reminderMinutesBefore: Int?
    var publishedAt: Date?
    var publishedURLString: String = ""
    var notes: String = ""
    var episodeNumber: Int?
    var thumbnailAssetID: UUID?
    var originIdeaID: UUID?
    var boardSortIndex: Double = 0
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    // Schema V2 (0.3): AI label, upload hand-off state and stored upload wishes.
    var aiDisclosureRaw: String = ""
    var uploadStateRaw: String = ""
    var publishPreferencesData: Data = Data()
    var handoffAt: Date?
    var handoffChannel: String = ""
    var handoffMessage: String = ""
    var tiktokPublishID: String = ""
    var externalVideoID: String = ""
    var masterPromptUpdatedAt: Date?

    var account: SocialAccount?
    var format: ContentFormat?
    var category: ContentCategory?
    var status: ProductionStatus?
    var series: ContentSeries?

    @Relationship(deleteRule: .nullify, inverse: \MediaAsset.post) var media: [MediaAsset]? = []
    @Relationship(deleteRule: .cascade, inverse: \PostPromptSnapshot.post) var promptSnapshots: [PostPromptSnapshot]? = []
    @Relationship(deleteRule: .cascade, inverse: \PostMetricSnapshot.post) var metricSnapshots: [PostMetricSnapshot]? = []
    @Relationship(deleteRule: .cascade, inverse: \ActivityEntry.post) var history: [ActivityEntry]? = []

    init(title: String, account: SocialAccount? = nil) {
        self.id = UUID()
        self.title = title
        self.account = account
        self.platformRaw = account?.platformRaw ?? ""
        self.timeZoneID = account?.timeZoneID ?? TimeZone.current.identifier
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var platform: SocialPlatform? {
        get { platformRaw.isEmpty ? account?.platform : SocialPlatform(storedValue: platformRaw) }
        set { platformRaw = newValue?.rawValue ?? "" }
    }

    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var checklist: [ChecklistItem] {
        get { JSONCoding.decode([ChecklistItem].self, from: checklistData, default: []) }
        set { checklistData = JSONCoding.encode(newValue) }
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    var role: StatusRole { status?.role ?? .idea }
    var isPublished: Bool { role == .published || publishedAt != nil }
    var isReady: Bool { role.isReadyForUpload || isPublished }

    func isOverdue(now: Date = Date()) -> Bool {
        guard let scheduledAt, !isPublished, !isArchived else { return false }
        return scheduledAt < now
    }

    var publishedURL: URL? { URL(string: publishedURLString.trimmingCharacters(in: .whitespaces)) }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Ohne Titel" : t
    }

    var latestMetrics: PostMetricSnapshot? {
        (metricSnapshots ?? []).max { $0.capturedAt < $1.capturedAt }
    }

    var sortedPromptSnapshots: [PostPromptSnapshot] {
        (promptSnapshots ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    var captionLimit: Int {
        account?.effectiveCaptionLimit ?? (platform ?? .tiktok).defaultCaptionLimit
    }

    var sources: [String] {
        sourcesText.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    func touch() { updatedAt = Date() }

    // MARK: 0.3 workflow

    var aiDisclosure: AIDisclosure {
        get { AIDisclosure(rawValue: aiDisclosureRaw) ?? .unset }
        set { aiDisclosureRaw = newValue.rawValue }
    }

    /// Post value, otherwise series → format → account default.
    var effectiveAIDisclosure: AIDisclosure {
        AIDisclosure.resolve(post: aiDisclosure, series: series?.defaultAIDisclosure, format: format?.defaultAIDisclosure,
                             account: account?.defaultAIDisclosure)
    }

    var publishPreferences: PublishPreferences {
        get { PublishPreferences.decode(publishPreferencesData) }
        set { publishPreferencesData = newValue.encoded() }
    }

    var storedUploadState: UploadState? { UploadState(rawValue: uploadStateRaw) }

    var uploadState: UploadState {
        UploadStateResolver.effective(stored: storedUploadState, isPublished: isPublished, isProductionReady: isReady,
                                      isScheduled: scheduledAt != nil)
    }

    /// Media in slideshow order (persisted per asset).
    var orderedMedia: [MediaAsset] {
        SlideOrder.sorted(media ?? [], position: \.postSortIndex, fallback: \.importedAt)
    }

    var completeness: PostCompleteness {
        PostCompleteness(hasPrompt: !masterPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                         mediaCount: (media ?? []).count,
                         hasCaption: !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                         isScheduled: scheduledAt != nil, isProductionReady: isReady, aiDisclosure: effectiveAIDisclosure)
    }
}

@Model
final class ContentSeries {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var platformRaw: String = ""
    var colorHex: String = "#00674F"
    var symbolName: String = "square.stack.3d.up"
    var defaultPromptTemplateID: UUID?
    var defaultCTA: String = ""
    var captionTemplate: String = ""
    var defaultHashtags: String = ""
    var designGuidelines: String = ""
    var audience: String = ""
    var language: String = ""
    var defaultVideoLengthSeconds: Int = 60
    var nextEpisodeNumber: Int = 1
    var episodeTitlePattern: String = "Folge [FOLGE]"
    var notes: String = ""
    var isArchived: Bool = false
    var sortIndex: Int = 0
    var createdAt: Date = Date()
    var defaultAIDisclosureRaw: String = ""

    var account: SocialAccount?
    var format: ContentFormat?

    var defaultAIDisclosure: AIDisclosure {
        get { AIDisclosure(rawValue: defaultAIDisclosureRaw) ?? .unset }
        set { defaultAIDisclosureRaw = newValue.rawValue }
    }

    @Relationship(deleteRule: .nullify, inverse: \ContentPost.series) var episodes: [ContentPost]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentIdea.series) var ideas: [ContentIdea]? = []
    @Relationship(deleteRule: .cascade, inverse: \PromptTemplate.series) var promptTemplates: [PromptTemplate]? = []

    init(name: String, account: SocialAccount?) {
        self.id = UUID()
        self.name = name
        self.account = account
        self.platformRaw = account?.platformRaw ?? ""
        self.createdAt = Date()
    }

    var platform: SocialPlatform? {
        get { platformRaw.isEmpty ? account?.platform : SocialPlatform(storedValue: platformRaw) }
        set { platformRaw = newValue?.rawValue ?? "" }
    }

    var sortedEpisodes: [ContentPost] {
        (episodes ?? []).sorted { ($0.episodeNumber ?? 0, $0.createdAt) < ($1.episodeNumber ?? 0, $1.createdAt) }
    }

    var sortedTemplates: [PromptTemplate] {
        (promptTemplates ?? []).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    var videoLengthLabel: String {
        defaultVideoLengthSeconds >= 60 && defaultVideoLengthSeconds % 60 == 0
            ? "\(defaultVideoLengthSeconds / 60) Minute\(defaultVideoLengthSeconds == 60 ? "" : "n")"
            : "\(defaultVideoLengthSeconds) Sekunden"
    }
}

@Model
final class ContentIdea {
    var id: UUID = UUID()
    var title: String = ""
    var summary: String = ""
    var sourcesText: String = ""
    var notes: String = ""
    var priorityRaw: Int = Priority.normal.rawValue
    var isFavorite: Bool = false
    var isArchived: Bool = false
    var convertedPostID: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var account: SocialAccount?
    var category: ContentCategory?
    var format: ContentFormat?
    var series: ContentSeries?

    init(title: String) {
        self.id = UUID()
        self.title = title
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var isConverted: Bool { convertedPostID != nil }
}

/// Activity log ("Letzte Aktivitäten" and per-post "Änderungsverlauf").
@Model
final class ActivityEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = ActivityKind.updated.rawValue
    var title: String = ""
    var detail: String = ""
    var relatedID: UUID?
    var post: ContentPost?

    init(kind: ActivityKind, title: String, detail: String = "", post: ContentPost? = nil, relatedID: UUID? = nil) {
        self.id = UUID()
        self.date = Date()
        self.kindRaw = kind.rawValue
        self.title = title
        self.detail = detail
        self.post = post
        self.relatedID = relatedID ?? post?.id
    }

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .updated }
}
