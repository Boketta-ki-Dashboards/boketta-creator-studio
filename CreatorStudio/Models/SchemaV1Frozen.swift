import Foundation
import SwiftData
import CreatorStudioCore

// Frozen copy of the persistent models as shipped in Creator Studio 0.1/0.2
// (git tag position c1a8ac0). DO NOT EDIT: SwiftData identifies the store version by
// these exact definitions. Generated from the 0.2 sources (stored properties only).
extension CreatorStudioSchemaV1 {
    @Model
    final class SocialAccount {
        var id: UUID = UUID()
        var displayName: String = ""
        var username: String = ""
        var platformRaw: String = SocialPlatform.tiktok.rawValue
        var customPlatformName: String = ""
        var profileURLString: String = ""
        var bio: String = ""
        var colorHex: String = "#00674F"
        var symbolName: String = "person.crop.circle"
        var language: String = "Deutsch"
        var audience: String = ""
        var timeZoneID: String = TimeZone.current.identifier
        var weeklyPostingGoal: Int = 7
        var captionLimit: Int = 0
        var defaultHashtags: String = ""
        var defaultCTA: String = ""
        var captionTemplate: String = ""
        var designGuidelines: String = ""
        var notes: String = ""
        var preferredFormatIDs: [UUID] = []
        var preferredCategoryIDs: [UUID] = []
        var connectionKindRaw: String = AccountConnectionKind.local.rawValue
        var isArchived: Bool = false
        var sortIndex: Int = 0
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        @Attribute(.externalStorage) var profileImageData: Data?
        @Relationship(deleteRule: .nullify, inverse: \ContentPost.account) var posts: [ContentPost]? = []
        @Relationship(deleteRule: .cascade, inverse: \PostingTimePreset.account) var postingTimes: [PostingTimePreset]? = []
        @Relationship(deleteRule: .cascade, inverse: \AccountMetricSnapshot.account) var metricSnapshots: [AccountMetricSnapshot]? = []
        @Relationship(deleteRule: .nullify, inverse: \PostMetricSnapshot.account) var postMetricSnapshots: [PostMetricSnapshot]? = []
        @Relationship(deleteRule: .nullify, inverse: \ContentSeries.account) var series: [ContentSeries]? = []
        @Relationship(deleteRule: .nullify, inverse: \ContentIdea.account) var ideas: [ContentIdea]? = []
        @Relationship(deleteRule: .nullify, inverse: \MediaAsset.account) var mediaAssets: [MediaAsset]? = []
        @Relationship(deleteRule: .nullify, inverse: \PromptTemplate.account) var promptTemplates: [PromptTemplate]? = []
        @Relationship(deleteRule: .cascade, inverse: \PlatformConnection.account) var connection: PlatformConnection?

        init() {}
    }

    @Model
    final class PlatformConnection {
        var id: UUID = UUID()
        var platformRaw: String = SocialPlatform.tiktok.rawValue
        var externalIdentifier: String = ""
        var grantedScopes: [String] = []
        var lastSyncAt: Date?
        var lastError: String = ""
        var tokenExpiresAt: Date?
        var isEnabled: Bool = true
        var account: SocialAccount?

        init() {}
    }

    @Model
    final class AccountMetricSnapshot {
        var id: UUID = UUID()
        var capturedAt: Date = Date()
        var recordedAt: Date = Date()
        var followers: Int?
        var following: Int?
        var likes: Int?
        var videoCount: Int?
        var views: Int?
        var adSpend: Double?
        var sourceRaw: String = MetricSource.manual.rawValue
        var note: String = ""
        var account: SocialAccount?

        init() {}
    }

    @Model
    final class PostMetricSnapshot {
        var id: UUID = UUID()
        var capturedAt: Date = Date()
        var recordedAt: Date = Date()
        var views: Int?
        var likes: Int?
        var comments: Int?
        var shares: Int?
        var saves: Int?
        var adSpend: Double?
        var sourceRaw: String = MetricSource.manual.rawValue
        var externalID: String = ""
        var externalTitle: String = ""
        var externalURLString: String = ""
        var externalPublishedAt: Date?
        var post: ContentPost?
        var account: SocialAccount?

        init() {}
    }

    @Model
    final class PostingTimePreset {
        var id: UUID = UUID()
        var weekday: Int = 2
        var minuteOfDay: Int = 18 * 60
        var label: String = ""
        var defaultFormatID: UUID?
        var isEnabled: Bool = true
        var account: SocialAccount?

        init() {}
    }

    @Model
    final class ContentFormat {
        var id: UUID = UUID()
        var name: String = ""
        var symbolName: String = "film"
        var colorHex: String = "#3C8C74"
        var defaultPlatformRaw: String = ""
        var sortIndex: Int = 0
        var isArchived: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \ContentPost.format) var posts: [ContentPost]? = []
        @Relationship(deleteRule: .nullify, inverse: \ContentSeries.format) var series: [ContentSeries]? = []
        @Relationship(deleteRule: .nullify, inverse: \ContentIdea.format) var ideas: [ContentIdea]? = []

        init() {}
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

        init() {}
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

        init() {}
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
        var account: SocialAccount?
        var format: ContentFormat?
        var category: ContentCategory?
        var status: ProductionStatus?
        var series: ContentSeries?
        @Relationship(deleteRule: .nullify, inverse: \MediaAsset.post) var media: [MediaAsset]? = []
        @Relationship(deleteRule: .cascade, inverse: \PostPromptSnapshot.post) var promptSnapshots: [PostPromptSnapshot]? = []
        @Relationship(deleteRule: .cascade, inverse: \PostMetricSnapshot.post) var metricSnapshots: [PostMetricSnapshot]? = []
        @Relationship(deleteRule: .cascade, inverse: \ActivityEntry.post) var history: [ActivityEntry]? = []

        init() {}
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
        var account: SocialAccount?
        var format: ContentFormat?
        @Relationship(deleteRule: .nullify, inverse: \ContentPost.series) var episodes: [ContentPost]? = []
        @Relationship(deleteRule: .nullify, inverse: \ContentIdea.series) var ideas: [ContentIdea]? = []
        @Relationship(deleteRule: .cascade, inverse: \PromptTemplate.series) var promptTemplates: [PromptTemplate]? = []

        init() {}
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

        init() {}
    }

    @Model
    final class ActivityEntry {
        var id: UUID = UUID()
        var date: Date = Date()
        var kindRaw: String = ActivityKind.updated.rawValue
        var title: String = ""
        var detail: String = ""
        var relatedID: UUID?
        var post: ContentPost?

        init() {}
    }

    @Model
    final class PromptFolder {
        var id: UUID = UUID()
        var name: String = ""
        var colorHex: String = "#00674F"
        var symbolName: String = "folder"
        var sortIndex: Int = 0
        @Relationship(deleteRule: .nullify, inverse: \PromptTemplate.folder) var templates: [PromptTemplate]? = []

        init() {}
    }

    @Model
    final class PromptTemplate {
        var id: UUID = UUID()
        var title: String = ""
        var body: String = ""
        var summary: String = ""
        var categoryName: String = ""
        var purposeRaw: String = PromptPurpose.master.rawValue
        var scopeRaw: String = PromptScope.library.rawValue
        var tags: [String] = []
        var colorHex: String = "#00674F"
        var symbolName: String = "text.quote"
        var isFavorite: Bool = false
        var isArchived: Bool = false
        var modelRecommendation: String = ""
        var thinkingRecommendation: String = ""
        var variablesData: Data = Data()
        var currentVersion: Int = 1
        var usageCount: Int = 0
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var folder: PromptFolder?
        var account: SocialAccount?
        var series: ContentSeries?
        @Relationship(deleteRule: .cascade, inverse: \PromptVersion.template) var versions: [PromptVersion]? = []

        init() {}
    }

    @Model
    final class PromptVersion {
        var id: UUID = UUID()
        var versionNumber: Int = 1
        var body: String = ""
        var note: String = ""
        var createdAt: Date = Date()
        var template: PromptTemplate?

        init() {}
    }

    @Model
    final class PostPromptSnapshot {
        var id: UUID = UUID()
        var templateID: UUID?
        var templateTitle: String = ""
        var templateVersion: Int = 0
        var purposeRaw: String = PromptPurpose.master.rawValue
        var resolvedText: String = ""
        var valuesData: Data = Data()
        var createdAt: Date = Date()
        var post: ContentPost?

        init() {}
    }

    @Model
    final class MediaAsset {
        var id: UUID = UUID()
        var fileName: String = ""
        var relativePath: String = ""
        var kindRaw: String = MediaKind.video.rawValue
        var originRaw: String = MediaOrigin.files.rawValue
        var uniformTypeIdentifier: String = ""
        var byteSize: Int64 = 0
        var durationSeconds: Double?
        var pixelWidth: Int?
        var pixelHeight: Int?
        var videoCodec: String = ""
        var sourceURLString: String = ""
        var contentHash: String = ""
        var fileCreatedAt: Date?
        var importedAt: Date = Date()
        var tags: [String] = []
        var categoryName: String = ""
        var notes: String = ""
        var isFavorite: Bool = false
        var isOriginal: Bool = true
        var derivedFromID: UUID?
        var thumbnailRelativePath: String = ""
        var rightsNote: String = ""
        var account: SocialAccount?
        var post: ContentPost?

        init() {}
    }

    @Model
    final class DownloadJob {
        var id: UUID = UUID()
        var sourceURLString: String = ""
        var normalizedURLString: String = ""
        var platformRaw: String = ""
        var linkKindRaw: String = ""
        var providerRaw: String = DownloadProviderKind.nativeDirect.rawValue
        var title: String = ""
        var thumbnailURLString: String = ""
        var formatID: String = ""
        var formatLabel: String = ""
        var container: String = ""
        var rightsBasisRaw: String = ""
        var stateRaw: String = DownloadState.queued.rawValue
        var progress: Double = 0
        var bytesReceived: Int64 = 0
        var bytesExpected: Int64 = 0
        var speedBytesPerSecond: Double = 0
        var errorMessage: String = ""
        var remoteJobID: String = ""
        var resultAssetID: UUID?
        var targetAccountID: UUID?
        var targetPostID: UUID?
        var exportToPhotosWhenDone: Bool = false
        var attempt: Int = 0
        var createdAt: Date = Date()
        var finishedAt: Date?

        init() {}
    }

    @Model
    final class MediaOperationRecord {
        var id: UUID = UUID()
        var kindRaw: String = MediaOperationKind.compress.rawValue
        var stateRaw: String = OperationState.running.rawValue
        var inputAssetIDs: [UUID] = []
        var outputAssetID: UUID?
        var summary: String = ""
        var errorMessage: String = ""
        var startedAt: Date = Date()
        var finishedAt: Date?

        init() {}
    }

    @Model
    final class AppSettings {
        var id: UUID = UUID()
        var appearanceRaw: String = AppearancePreference.system.rawValue
        var defaultTimeZoneID: String = TimeZone.current.identifier
        var defaultReminderMinutes: Int = 30
        var calendarColorModeRaw: String = CalendarColorMode.account.rawValue
        var calendarModeRaw: String = "month"
        var globalFilterData: Data = Data()
        var dashboardModulesData: Data = Data()
        var favoriteToolsRaw: [String] = []
        var mediaServiceURLString: String = ""
        var preferMediaService: Bool = true
        var autoExportDownloadsToPhotos: Bool = false
        var keepOriginalAfterProcessing: Bool = true
        var uploadChecklistData: Data = Data()
        var lastBackupAt: Date?
        var automaticBackups: Bool = true
        var instagramAPIVersion: String = InstagramGraphAPI.defaultVersion
        var onboardingCompleted: Bool = false
        var seedVersion: Int = 0

        init() {}
    }

    @Model
    final class SavedFilter {
        var id: UUID = UUID()
        var name: String = ""
        var filterData: Data = Data()
        var sortIndex: Int = 0
        var createdAt: Date = Date()

        init() {}
    }
}
