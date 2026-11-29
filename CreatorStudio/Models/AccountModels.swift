import Foundation
import SwiftData
import CreatorStudioCore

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
    /// Schema V2 (0.3): default AI label for new posts of this account.
    var defaultAIDisclosureRaw: String = ""

    @Relationship(deleteRule: .nullify, inverse: \ContentPost.account) var posts: [ContentPost]? = []
    @Relationship(deleteRule: .cascade, inverse: \PostingTimePreset.account) var postingTimes: [PostingTimePreset]? = []
    @Relationship(deleteRule: .cascade, inverse: \AccountMetricSnapshot.account) var metricSnapshots: [AccountMetricSnapshot]? = []
    @Relationship(deleteRule: .nullify, inverse: \PostMetricSnapshot.account) var postMetricSnapshots: [PostMetricSnapshot]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentSeries.account) var series: [ContentSeries]? = []
    @Relationship(deleteRule: .nullify, inverse: \ContentIdea.account) var ideas: [ContentIdea]? = []
    @Relationship(deleteRule: .nullify, inverse: \MediaAsset.account) var mediaAssets: [MediaAsset]? = []
    @Relationship(deleteRule: .nullify, inverse: \PromptTemplate.account) var promptTemplates: [PromptTemplate]? = []
    @Relationship(deleteRule: .cascade, inverse: \PlatformConnection.account) var connection: PlatformConnection?

    init(displayName: String, username: String, platform: SocialPlatform, colorHex: String = "#00674F",
         symbolName: String = "person.crop.circle", sortIndex: Int = 0) {
        self.id = UUID()
        self.displayName = displayName
        self.username = username
        self.platformRaw = platform.rawValue
        self.colorHex = colorHex
        self.symbolName = symbolName
        self.sortIndex = sortIndex
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var platform: SocialPlatform {
        get { SocialPlatform(storedValue: platformRaw) }
        set { platformRaw = newValue.rawValue }
    }

    var platformName: String {
        platform == .custom && !customPlatformName.isEmpty ? customPlatformName : platform.displayName
    }

    var connectionKind: AccountConnectionKind {
        get { AccountConnectionKind(rawValue: connectionKindRaw) ?? .local }
        set { connectionKindRaw = newValue.rawValue }
    }

    var handle: String {
        let trimmed = username.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.hasPrefix("@") ? trimmed : "@" + trimmed
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    var effectiveCaptionLimit: Int { captionLimit > 0 ? captionLimit : platform.defaultCaptionLimit }

    var profileURL: URL? {
        let trimmed = profileURLString.trimmingCharacters(in: .whitespaces)
        if let url = URL(string: trimmed), url.scheme != nil { return url }
        switch platform {
        case .tiktok: return URL(string: "https://www.tiktok.com/\(handle)")
        case .instagram: return URL(string: "https://www.instagram.com/\(username.replacingOccurrences(of: "@", with: ""))/")
        case .youtube: return URL(string: "https://www.youtube.com/\(handle)")
        default: return nil
        }
    }

    var sortedSnapshots: [AccountMetricSnapshot] {
        (metricSnapshots ?? []).sorted { $0.capturedAt < $1.capturedAt }
    }

    var latestSnapshot: AccountMetricSnapshot? {
        (metricSnapshots ?? []).max { $0.capturedAt < $1.capturedAt }
    }

    var activePostingTimes: [PostingTimePreset] {
        (postingTimes ?? []).filter(\.isEnabled).sorted { ($0.weekday, $0.minuteOfDay) < ($1.weekday, $1.minuteOfDay) }
    }

    func touch() { updatedAt = Date() }

    var defaultAIDisclosure: AIDisclosure {
        get { AIDisclosure(rawValue: defaultAIDisclosureRaw) ?? .unset }
        set { defaultAIDisclosureRaw = newValue.rawValue }
    }

    /// Second-latest snapshot – used for the "change since last value" badge.
    var previousSnapshot: AccountMetricSnapshot? {
        let sorted = sortedSnapshots
        return sorted.count >= 2 ? sorted[sorted.count - 2] : nil
    }

    /// True only for a real OAuth connection whose token is stored in the Keychain.
    var hasLiveConnection: Bool {
        guard let connection, connection.isEnabled, connectionKind == .authenticated else { return false }
        return platform != .tiktok || KeychainStore.has(connection.refreshCredentialKey) || KeychainStore.has(connection.credentialKey)
    }
}

/// Connection state to an official platform API. Secrets live in the Keychain only
/// (key = `credentialKey`), never in SwiftData or backups.
@Model
final class PlatformConnection {
    var id: UUID = UUID()
    var platformRaw: String = SocialPlatform.tiktok.rawValue
    /// Channel handle / ID used for public lookups (YouTube).
    var externalIdentifier: String = ""
    var grantedScopes: [String] = []
    var lastSyncAt: Date?
    var lastError: String = ""
    var tokenExpiresAt: Date?
    var isEnabled: Bool = true
    var account: SocialAccount?
    // Schema V2 (0.3)
    var refreshTokenExpiresAt: Date?
    /// "cloud" = Boketta Connect worker, "mac" = optional Mac media service.
    var brokerRaw: String = ""
    var lastVideoSyncAt: Date?
    var profileDisplayName: String = ""
    var profileUsername: String = ""

    init(platform: SocialPlatform) {
        self.id = UUID()
        self.platformRaw = platform.rawValue
    }

    var platform: SocialPlatform { SocialPlatform(storedValue: platformRaw) }
    var credentialKey: String { "platform-credential-\(id.uuidString)" }
    var refreshCredentialKey: String { credentialKey + "-refresh" }
    func hasScope(_ scope: TikTokScope) -> Bool { grantedScopes.contains(scope.rawValue) }
}

/// Account-level metric snapshot. Every value carries its source and capture time.
@Model
final class AccountMetricSnapshot {
    var id: UUID = UUID()
    /// Point in time the numbers describe.
    var capturedAt: Date = Date()
    /// When the record was stored / last updated in the app.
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

    init(account: SocialAccount?, capturedAt: Date, source: MetricSource) {
        self.id = UUID()
        self.account = account
        self.capturedAt = capturedAt
        self.recordedAt = Date()
        self.sourceRaw = source.rawValue
    }

    var source: MetricSource { MetricSource(rawValue: sourceRaw) ?? .manual }
}

/// Post-level metric snapshot (views/likes/… at a point in time).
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
    /// Platform video ID when imported from an API without a matching post.
    var externalID: String = ""
    var externalTitle: String = ""
    var externalURLString: String = ""
    var externalPublishedAt: Date?
    var post: ContentPost?
    var account: SocialAccount?

    init(post: ContentPost?, account: SocialAccount?, capturedAt: Date, source: MetricSource) {
        self.id = UUID()
        self.post = post
        self.account = account ?? post?.account
        self.capturedAt = capturedAt
        self.recordedAt = Date()
        self.sourceRaw = source.rawValue
    }

    var source: MetricSource { MetricSource(rawValue: sourceRaw) ?? .manual }
    var publishedAt: Date? { post?.publishedAt ?? externalPublishedAt }
}

/// Recurring default upload time ("Zeitfenster") of an account.
@Model
final class PostingTimePreset {
    var id: UUID = UUID()
    /// 1 = Sunday … 7 = Saturday.
    var weekday: Int = 2
    var minuteOfDay: Int = 18 * 60
    var label: String = ""
    var defaultFormatID: UUID?
    var isEnabled: Bool = true
    var account: SocialAccount?

    init(account: SocialAccount?, weekday: Int, minuteOfDay: Int, label: String = "") {
        self.id = UUID()
        self.account = account
        self.weekday = weekday
        self.minuteOfDay = minuteOfDay
        self.label = label
    }

    var timeLabel: String { String(format: "%02d:%02d", minuteOfDay / 60, minuteOfDay % 60) }
}
