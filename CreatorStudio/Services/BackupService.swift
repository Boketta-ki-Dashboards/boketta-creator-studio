import Foundation
import SwiftData
import CreatorStudioCore

/// Portable JSON backup of all organisational data. Media files themselves are not embedded
/// (they can be large); asset metadata is kept and re-linked when files exist on the device.
/// Secrets (API keys, tokens) are never part of a backup.
struct BackupDocument: Codable {
    static let currentVersion = 1

    var format = "boketta-creator-studio-backup"
    var formatVersion = BackupDocument.currentVersion
    var createdAt = Date()
    var appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    struct Account: Codable {
        var id: UUID, displayName, username, platformRaw, customPlatformName, profileURLString, bio, colorHex, symbolName: String
        var language, audience, timeZoneID: String, weeklyPostingGoal, captionLimit: Int
        var defaultHashtags, defaultCTA, captionTemplate, designGuidelines, notes: String
        var preferredFormatIDs, preferredCategoryIDs: [UUID], connectionKindRaw: String, isArchived: Bool, sortIndex: Int
        var createdAt, updatedAt: Date, profileImageData: Data?
    }
    struct Connection: Codable {
        var id: UUID, accountID: UUID?, platformRaw, externalIdentifier: String, grantedScopes: [String]
        var lastSyncAt: Date?, lastError: String, isEnabled: Bool
    }
    struct PostingTime: Codable { var id: UUID, accountID: UUID?, weekday, minuteOfDay: Int, label: String, defaultFormatID: UUID?, isEnabled: Bool }
    struct AccountMetric: Codable {
        var id: UUID, accountID: UUID?, capturedAt, recordedAt: Date, followers, following, likes, videoCount, views: Int?
        var adSpend: Double?, sourceRaw, note: String
    }
    struct Format: Codable { var id: UUID, name, symbolName, colorHex, defaultPlatformRaw: String, sortIndex: Int, isArchived: Bool }
    struct Category: Codable { var id: UUID, name, symbolName, colorHex: String, sortIndex: Int, isArchived: Bool }
    struct Status: Codable { var id: UUID, name, symbolName, colorHex, roleRaw: String, sortIndex: Int, isArchived: Bool }
    struct Series: Codable {
        var id: UUID, name, summary, platformRaw, colorHex, symbolName: String, defaultPromptTemplateID: UUID?
        var defaultCTA, captionTemplate, defaultHashtags, designGuidelines, audience, language: String
        var defaultVideoLengthSeconds, nextEpisodeNumber: Int, episodeTitlePattern, notes: String, isArchived: Bool, sortIndex: Int
        var createdAt: Date, accountID, formatID: UUID?
    }
    struct Post: Codable {
        var id: UUID, title, topic, platformRaw, summary, research, sourcesText, masterPrompt, voiceoverText, caption, hashtags: String
        var checklistData: Data, priorityRaw: Int, scheduledAt: Date?, timeZoneID: String, reminderMinutesBefore: Int?
        var publishedAt: Date?, publishedURLString, notes: String, episodeNumber: Int?, thumbnailAssetID, originIdeaID: UUID?
        var boardSortIndex: Double, isArchived: Bool, createdAt, updatedAt: Date
        var accountID, formatID, categoryID, statusID, seriesID: UUID?
    }
    struct Idea: Codable {
        var id: UUID, title, summary, sourcesText, notes: String, priorityRaw: Int, isFavorite, isArchived: Bool
        var convertedPostID: UUID?, createdAt, updatedAt: Date, accountID, categoryID, formatID, seriesID: UUID?
    }
    struct PostMetric: Codable {
        var id: UUID, postID, accountID: UUID?, capturedAt, recordedAt: Date, views, likes, comments, shares, saves: Int?
        var adSpend: Double?, sourceRaw, externalID, externalTitle, externalURLString: String, externalPublishedAt: Date?
    }
    struct Folder: Codable { var id: UUID, name, colorHex, symbolName: String, sortIndex: Int }
    struct Template: Codable {
        var id: UUID, title, body, summary, categoryName, purposeRaw, scopeRaw: String, tags: [String], colorHex, symbolName: String
        var isFavorite, isArchived: Bool, modelRecommendation, thinkingRecommendation: String, variablesData: Data
        var currentVersion, usageCount: Int, createdAt, updatedAt: Date, folderID, accountID, seriesID: UUID?
    }
    struct Version: Codable { var id: UUID, templateID: UUID?, versionNumber: Int, body, note: String, createdAt: Date }
    struct Snapshot: Codable {
        var id: UUID, postID, templateID: UUID?, templateTitle: String, templateVersion: Int, purposeRaw, resolvedText: String
        var valuesData: Data, createdAt: Date
    }
    struct Media: Codable {
        var id: UUID, fileName, relativePath, kindRaw, originRaw, uniformTypeIdentifier: String, byteSize: Int64
        var durationSeconds: Double?, pixelWidth, pixelHeight: Int?, videoCodec, sourceURLString, contentHash: String
        var fileCreatedAt: Date?, importedAt: Date, tags: [String], categoryName, notes: String, isFavorite, isOriginal: Bool
        var derivedFromID: UUID?, thumbnailRelativePath, rightsNote: String, accountID, postID: UUID?
    }
    struct Filter: Codable { var id: UUID, name: String, filterData: Data, sortIndex: Int }
    struct Settings: Codable {
        var appearanceRaw, defaultTimeZoneID: String, defaultReminderMinutes: Int, calendarColorModeRaw, calendarModeRaw: String
        var globalFilterData, dashboardModulesData: Data, favoriteToolsRaw: [String], mediaServiceURLString: String
        var preferMediaService, autoExportDownloadsToPhotos, keepOriginalAfterProcessing: Bool, uploadChecklistData: Data
        var automaticBackups: Bool, instagramAPIVersion: String
    }
    struct Activity: Codable { var id: UUID, date: Date, kindRaw, title, detail: String, relatedID, postID: UUID? }

    // 0.3 additions – optional, so 0.2 backups still restore and 0.2 ignores them.
    struct PostV2: Codable {
        var id: UUID, aiDisclosureRaw, uploadStateRaw: String, publishPreferencesData: Data, handoffAt: Date?
        var handoffChannel, handoffMessage, tiktokPublishID, externalVideoID: String
    }
    struct DefaultAI: Codable { var id: UUID, kind, raw: String }
    struct MediaPosition: Codable { var id: UUID, postSortIndex: Int }
    struct TemplateV2: Codable { var id: UUID, isSample: Bool, formatID, categoryID: UUID? }
    struct Campaign: Codable {
        var id: UUID, name, objective: String, accountID, postID: UUID?, startDate: Date, endDate: Date?
        var budget, spend: Double?, views, newFollowers: Int?, currencyCode, notes: String, createdAt, updatedAt: Date
    }
    struct SettingsV2: Codable {
        var connectServiceURLString, cloudMediaServiceURLString: String, tiktokPlanningCaptionLimit: Int
        var refreshStatsOnLaunch, copyCaptionBeforeTikTokHandoff, showAdvancedPromptFeatures: Bool
    }
    var postsV2: [PostV2]?
    var defaultAI: [DefaultAI]?
    var mediaPositions: [MediaPosition]?
    var templatesV2: [TemplateV2]?
    var campaigns: [Campaign]?
    var settingsV2: SettingsV2?

    var accounts: [Account] = []
    var connections: [Connection] = []
    var postingTimes: [PostingTime] = []
    var accountMetrics: [AccountMetric] = []
    var formats: [Format] = []
    var categories: [Category] = []
    var statuses: [Status] = []
    var series: [Series] = []
    var posts: [Post] = []
    var ideas: [Idea] = []
    var postMetrics: [PostMetric] = []
    var promptFolders: [Folder] = []
    var templates: [Template] = []
    var templateVersions: [Version] = []
    var promptSnapshots: [Snapshot] = []
    var mediaAssets: [Media] = []
    var savedFilters: [Filter] = []
    var settings: Settings?
    var activities: [Activity] = []

    var summary: String {
        "\(accounts.count) Accounts · \(posts.count) Beiträge · \(ideas.count) Ideen · \(series.count) Serien · \(templates.count) Prompts · \(accountMetrics.count + postMetrics.count) Messwerte · \(mediaAssets.count) Medien-Einträge"
    }
}

enum BackupError: LocalizedError {
    case unsupportedFormat
    case newerVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: return "Die Datei ist kein Creator-Studio-Backup."
        case .newerVersion(let v): return "Das Backup stammt aus einer neueren App-Version (Format \(v)). Bitte zuerst die App aktualisieren."
        }
    }
}

@MainActor
enum BackupService {
    static func fetchAll<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    static func makeDocument(context: ModelContext) -> BackupDocument {
        var doc = BackupDocument()
        doc.accounts = fetchAll(SocialAccount.self, context).map {
            .init(id: $0.id, displayName: $0.displayName, username: $0.username, platformRaw: $0.platformRaw, customPlatformName: $0.customPlatformName,
                  profileURLString: $0.profileURLString, bio: $0.bio, colorHex: $0.colorHex, symbolName: $0.symbolName, language: $0.language,
                  audience: $0.audience, timeZoneID: $0.timeZoneID, weeklyPostingGoal: $0.weeklyPostingGoal, captionLimit: $0.captionLimit,
                  defaultHashtags: $0.defaultHashtags, defaultCTA: $0.defaultCTA, captionTemplate: $0.captionTemplate,
                  designGuidelines: $0.designGuidelines, notes: $0.notes, preferredFormatIDs: $0.preferredFormatIDs,
                  preferredCategoryIDs: $0.preferredCategoryIDs, connectionKindRaw: $0.connectionKindRaw, isArchived: $0.isArchived,
                  sortIndex: $0.sortIndex, createdAt: $0.createdAt, updatedAt: $0.updatedAt, profileImageData: $0.profileImageData)
        }
        doc.connections = fetchAll(PlatformConnection.self, context).map {
            .init(id: $0.id, accountID: $0.account?.id, platformRaw: $0.platformRaw, externalIdentifier: $0.externalIdentifier,
                  grantedScopes: $0.grantedScopes, lastSyncAt: $0.lastSyncAt, lastError: $0.lastError, isEnabled: $0.isEnabled)
        }
        doc.postingTimes = fetchAll(PostingTimePreset.self, context).map {
            .init(id: $0.id, accountID: $0.account?.id, weekday: $0.weekday, minuteOfDay: $0.minuteOfDay, label: $0.label,
                  defaultFormatID: $0.defaultFormatID, isEnabled: $0.isEnabled)
        }
        doc.accountMetrics = fetchAll(AccountMetricSnapshot.self, context).map {
            .init(id: $0.id, accountID: $0.account?.id, capturedAt: $0.capturedAt, recordedAt: $0.recordedAt, followers: $0.followers,
                  following: $0.following, likes: $0.likes, videoCount: $0.videoCount, views: $0.views, adSpend: $0.adSpend,
                  sourceRaw: $0.sourceRaw, note: $0.note)
        }
        doc.formats = fetchAll(ContentFormat.self, context).map {
            .init(id: $0.id, name: $0.name, symbolName: $0.symbolName, colorHex: $0.colorHex, defaultPlatformRaw: $0.defaultPlatformRaw,
                  sortIndex: $0.sortIndex, isArchived: $0.isArchived)
        }
        doc.categories = fetchAll(ContentCategory.self, context).map {
            .init(id: $0.id, name: $0.name, symbolName: $0.symbolName, colorHex: $0.colorHex, sortIndex: $0.sortIndex, isArchived: $0.isArchived)
        }
        doc.statuses = fetchAll(ProductionStatus.self, context).map {
            .init(id: $0.id, name: $0.name, symbolName: $0.symbolName, colorHex: $0.colorHex, roleRaw: $0.roleRaw, sortIndex: $0.sortIndex,
                  isArchived: $0.isArchived)
        }
        doc.series = fetchAll(ContentSeries.self, context).map {
            .init(id: $0.id, name: $0.name, summary: $0.summary, platformRaw: $0.platformRaw, colorHex: $0.colorHex, symbolName: $0.symbolName,
                  defaultPromptTemplateID: $0.defaultPromptTemplateID, defaultCTA: $0.defaultCTA, captionTemplate: $0.captionTemplate,
                  defaultHashtags: $0.defaultHashtags, designGuidelines: $0.designGuidelines, audience: $0.audience, language: $0.language,
                  defaultVideoLengthSeconds: $0.defaultVideoLengthSeconds, nextEpisodeNumber: $0.nextEpisodeNumber,
                  episodeTitlePattern: $0.episodeTitlePattern, notes: $0.notes, isArchived: $0.isArchived, sortIndex: $0.sortIndex,
                  createdAt: $0.createdAt, accountID: $0.account?.id, formatID: $0.format?.id)
        }
        doc.posts = fetchAll(ContentPost.self, context).map {
            .init(id: $0.id, title: $0.title, topic: $0.topic, platformRaw: $0.platformRaw, summary: $0.summary, research: $0.research,
                  sourcesText: $0.sourcesText, masterPrompt: $0.masterPrompt, voiceoverText: $0.voiceoverText, caption: $0.caption,
                  hashtags: $0.hashtags, checklistData: $0.checklistData, priorityRaw: $0.priorityRaw, scheduledAt: $0.scheduledAt,
                  timeZoneID: $0.timeZoneID, reminderMinutesBefore: $0.reminderMinutesBefore, publishedAt: $0.publishedAt,
                  publishedURLString: $0.publishedURLString, notes: $0.notes, episodeNumber: $0.episodeNumber,
                  thumbnailAssetID: $0.thumbnailAssetID, originIdeaID: $0.originIdeaID, boardSortIndex: $0.boardSortIndex,
                  isArchived: $0.isArchived, createdAt: $0.createdAt, updatedAt: $0.updatedAt, accountID: $0.account?.id,
                  formatID: $0.format?.id, categoryID: $0.category?.id, statusID: $0.status?.id, seriesID: $0.series?.id)
        }
        doc.ideas = fetchAll(ContentIdea.self, context).map {
            .init(id: $0.id, title: $0.title, summary: $0.summary, sourcesText: $0.sourcesText, notes: $0.notes, priorityRaw: $0.priorityRaw,
                  isFavorite: $0.isFavorite, isArchived: $0.isArchived, convertedPostID: $0.convertedPostID, createdAt: $0.createdAt,
                  updatedAt: $0.updatedAt, accountID: $0.account?.id, categoryID: $0.category?.id, formatID: $0.format?.id, seriesID: $0.series?.id)
        }
        doc.postMetrics = fetchAll(PostMetricSnapshot.self, context).map {
            .init(id: $0.id, postID: $0.post?.id, accountID: $0.account?.id, capturedAt: $0.capturedAt, recordedAt: $0.recordedAt,
                  views: $0.views, likes: $0.likes, comments: $0.comments, shares: $0.shares, saves: $0.saves, adSpend: $0.adSpend,
                  sourceRaw: $0.sourceRaw, externalID: $0.externalID, externalTitle: $0.externalTitle,
                  externalURLString: $0.externalURLString, externalPublishedAt: $0.externalPublishedAt)
        }
        doc.promptFolders = fetchAll(PromptFolder.self, context).map {
            .init(id: $0.id, name: $0.name, colorHex: $0.colorHex, symbolName: $0.symbolName, sortIndex: $0.sortIndex)
        }
        doc.templates = fetchAll(PromptTemplate.self, context).map {
            .init(id: $0.id, title: $0.title, body: $0.body, summary: $0.summary, categoryName: $0.categoryName, purposeRaw: $0.purposeRaw,
                  scopeRaw: $0.scopeRaw, tags: $0.tags, colorHex: $0.colorHex, symbolName: $0.symbolName, isFavorite: $0.isFavorite,
                  isArchived: $0.isArchived, modelRecommendation: $0.modelRecommendation, thinkingRecommendation: $0.thinkingRecommendation,
                  variablesData: $0.variablesData, currentVersion: $0.currentVersion, usageCount: $0.usageCount, createdAt: $0.createdAt,
                  updatedAt: $0.updatedAt, folderID: $0.folder?.id, accountID: $0.account?.id, seriesID: $0.series?.id)
        }
        doc.templateVersions = fetchAll(PromptVersion.self, context).map {
            .init(id: $0.id, templateID: $0.template?.id, versionNumber: $0.versionNumber, body: $0.body, note: $0.note, createdAt: $0.createdAt)
        }
        doc.promptSnapshots = fetchAll(PostPromptSnapshot.self, context).map {
            .init(id: $0.id, postID: $0.post?.id, templateID: $0.templateID, templateTitle: $0.templateTitle,
                  templateVersion: $0.templateVersion, purposeRaw: $0.purposeRaw, resolvedText: $0.resolvedText,
                  valuesData: $0.valuesData, createdAt: $0.createdAt)
        }
        doc.mediaAssets = fetchAll(MediaAsset.self, context).map {
            .init(id: $0.id, fileName: $0.fileName, relativePath: $0.relativePath, kindRaw: $0.kindRaw, originRaw: $0.originRaw,
                  uniformTypeIdentifier: $0.uniformTypeIdentifier, byteSize: $0.byteSize, durationSeconds: $0.durationSeconds,
                  pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, videoCodec: $0.videoCodec, sourceURLString: $0.sourceURLString,
                  contentHash: $0.contentHash, fileCreatedAt: $0.fileCreatedAt, importedAt: $0.importedAt, tags: $0.tags,
                  categoryName: $0.categoryName, notes: $0.notes, isFavorite: $0.isFavorite, isOriginal: $0.isOriginal,
                  derivedFromID: $0.derivedFromID, thumbnailRelativePath: $0.thumbnailRelativePath, rightsNote: $0.rightsNote,
                  accountID: $0.account?.id, postID: $0.post?.id)
        }
        doc.savedFilters = fetchAll(SavedFilter.self, context).map {
            .init(id: $0.id, name: $0.name, filterData: $0.filterData, sortIndex: $0.sortIndex)
        }
        if let s = fetchAll(AppSettings.self, context).first {
            doc.settings = .init(appearanceRaw: s.appearanceRaw, defaultTimeZoneID: s.defaultTimeZoneID, defaultReminderMinutes: s.defaultReminderMinutes,
                                 calendarColorModeRaw: s.calendarColorModeRaw, calendarModeRaw: s.calendarModeRaw,
                                 globalFilterData: s.globalFilterData, dashboardModulesData: s.dashboardModulesData,
                                 favoriteToolsRaw: s.favoriteToolsRaw, mediaServiceURLString: s.mediaServiceURLString,
                                 preferMediaService: s.preferMediaService, autoExportDownloadsToPhotos: s.autoExportDownloadsToPhotos,
                                 keepOriginalAfterProcessing: s.keepOriginalAfterProcessing, uploadChecklistData: s.uploadChecklistData,
                                 automaticBackups: s.automaticBackups, instagramAPIVersion: s.instagramAPIVersion)
        }
        doc.activities = fetchAll(ActivityEntry.self, context).map {
            .init(id: $0.id, date: $0.date, kindRaw: $0.kindRaw, title: $0.title, detail: $0.detail, relatedID: $0.relatedID, postID: $0.post?.id)
        }
        exportV2(into: &doc, context: context)
        return doc
    }

    private static func exportV2(into doc: inout BackupDocument, context: ModelContext) {
        doc.postsV2 = fetchAll(ContentPost.self, context).map {
            .init(id: $0.id, aiDisclosureRaw: $0.aiDisclosureRaw, uploadStateRaw: $0.uploadStateRaw, publishPreferencesData: $0.publishPreferencesData,
                  handoffAt: $0.handoffAt, handoffChannel: $0.handoffChannel, handoffMessage: $0.handoffMessage,
                  tiktokPublishID: $0.tiktokPublishID, externalVideoID: $0.externalVideoID)
        }
        var defaults: [BackupDocument.DefaultAI] = []
        defaults += fetchAll(SocialAccount.self, context).filter { !$0.defaultAIDisclosureRaw.isEmpty }.map { .init(id: $0.id, kind: "account", raw: $0.defaultAIDisclosureRaw) }
        defaults += fetchAll(ContentFormat.self, context).filter { !$0.defaultAIDisclosureRaw.isEmpty }.map { .init(id: $0.id, kind: "format", raw: $0.defaultAIDisclosureRaw) }
        defaults += fetchAll(ContentSeries.self, context).filter { !$0.defaultAIDisclosureRaw.isEmpty }.map { .init(id: $0.id, kind: "series", raw: $0.defaultAIDisclosureRaw) }
        doc.defaultAI = defaults
        doc.mediaPositions = fetchAll(MediaAsset.self, context).filter { $0.postSortIndex != 0 }.map { .init(id: $0.id, postSortIndex: $0.postSortIndex) }
        doc.templatesV2 = fetchAll(PromptTemplate.self, context).map { .init(id: $0.id, isSample: $0.isSample, formatID: $0.formatID, categoryID: $0.categoryID) }
        doc.campaigns = fetchAll(AdCampaign.self, context).map {
            .init(id: $0.id, name: $0.name, objective: $0.objective, accountID: $0.accountID, postID: $0.postID, startDate: $0.startDate,
                  endDate: $0.endDate, budget: $0.budget, spend: $0.spend, views: $0.views, newFollowers: $0.newFollowers,
                  currencyCode: $0.currencyCode, notes: $0.notes, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        if let s = fetchAll(AppSettings.self, context).first {
            doc.settingsV2 = .init(connectServiceURLString: s.connectServiceURLString, cloudMediaServiceURLString: s.cloudMediaServiceURLString,
                                   tiktokPlanningCaptionLimit: s.tiktokPlanningCaptionLimit, refreshStatsOnLaunch: s.refreshStatsOnLaunch,
                                   copyCaptionBeforeTikTokHandoff: s.copyCaptionBeforeTikTokHandoff,
                                   showAdvancedPromptFeatures: s.showAdvancedPromptFeatures)
        }
    }

    /// Applies the 0.3 fields after the base restore (missing in 0.2 backups → defaults stay).
    static func restoreV2(_ doc: BackupDocument, context: ModelContext) {
        func index<T: PersistentModel>(_ type: T.Type, _ id: (T) -> UUID) -> [UUID: T] {
            Dictionary(fetchAll(type, context).map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        }
        let posts = index(ContentPost.self, \.id)
        for v in doc.postsV2 ?? [] {
            guard let p = posts[v.id] else { continue }
            p.aiDisclosureRaw = v.aiDisclosureRaw; p.uploadStateRaw = v.uploadStateRaw; p.publishPreferencesData = v.publishPreferencesData
            p.handoffAt = v.handoffAt; p.handoffChannel = v.handoffChannel; p.handoffMessage = v.handoffMessage
            p.tiktokPublishID = v.tiktokPublishID; p.externalVideoID = v.externalVideoID
        }
        let accounts = index(SocialAccount.self, \.id), formats = index(ContentFormat.self, \.id), series = index(ContentSeries.self, \.id)
        for d in doc.defaultAI ?? [] {
            switch d.kind {
            case "account": accounts[d.id]?.defaultAIDisclosureRaw = d.raw
            case "format": formats[d.id]?.defaultAIDisclosureRaw = d.raw
            case "series": series[d.id]?.defaultAIDisclosureRaw = d.raw
            default: break
            }
        }
        let media = index(MediaAsset.self, \.id)
        for position in doc.mediaPositions ?? [] { media[position.id]?.postSortIndex = position.postSortIndex }
        let templates = index(PromptTemplate.self, \.id)
        for t in doc.templatesV2 ?? [] {
            guard let m = templates[t.id] else { continue }
            m.isSample = t.isSample; m.formatID = t.formatID; m.categoryID = t.categoryID
        }
        for c in doc.campaigns ?? [] {
            let m = AdCampaign(name: c.name, accountID: c.accountID, postID: c.postID)
            m.id = c.id; m.objective = c.objective; m.startDate = c.startDate; m.endDate = c.endDate; m.budget = c.budget; m.spend = c.spend
            m.views = c.views; m.newFollowers = c.newFollowers; m.currencyCode = c.currencyCode; m.notes = c.notes
            m.createdAt = c.createdAt; m.updatedAt = c.updatedAt
            context.insert(m)
        }
        if let s = doc.settingsV2 {
            let m = AppSettings.current(in: context)
            m.connectServiceURLString = s.connectServiceURLString; m.cloudMediaServiceURLString = s.cloudMediaServiceURLString
            m.tiktokPlanningCaptionLimit = s.tiktokPlanningCaptionLimit; m.refreshStatsOnLaunch = s.refreshStatsOnLaunch
            m.copyCaptionBeforeTikTokHandoff = s.copyCaptionBeforeTikTokHandoff; m.showAdvancedPromptFeatures = s.showAdvancedPromptFeatures
        }
    }

    static func encode(_ document: BackupDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        encoder.dataEncodingStrategy = .base64
        return try encoder.encode(document)
    }

    static func decode(_ data: Data) throws -> BackupDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.dataDecodingStrategy = .base64
        guard let probe = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              probe["format"] as? String == "boketta-creator-studio-backup" else { throw BackupError.unsupportedFormat }
        if let version = probe["formatVersion"] as? Int, version > BackupDocument.currentVersion { throw BackupError.newerVersion(version) }
        return try decoder.decode(BackupDocument.self, from: data)
    }

    private static func deleteAll<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) {
        for object in fetchAll(type, context) { context.delete(object) }
    }

    static func exportData(context: ModelContext) throws -> Data {
        try? context.save()
        return try encode(makeDocument(context: context))
    }

    static var backupDirectory: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CreatorStudio/Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileName(for date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm"
        return "CreatorStudio-Backup_\(f.string(from: date)).json"
    }

    /// Writes a backup into Application Support and keeps the newest `keep` files.
    @discardableResult
    static func writeAutomaticBackup(context: ModelContext, keep: Int = 7) throws -> URL {
        let url = backupDirectory.appendingPathComponent(fileName())
        try exportData(context: context).write(to: url, options: .atomic)
        let files = localBackups()
        for old in files.dropFirst(keep) { try? FileManager.default.removeItem(at: old.url) }
        return url
    }

    struct LocalBackup: Identifiable {
        var url: URL
        var date: Date
        var size: Int64
        var id: URL { url }
    }

    static func localBackups() -> [LocalBackup] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: backupDirectory, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])) ?? []
        return urls.filter { $0.pathExtension == "json" }.compactMap { url in
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return LocalBackup(url: url, date: values?.contentModificationDate ?? .distantPast, size: Int64(values?.fileSize ?? 0))
        }
        .sorted { $0.date > $1.date }
    }

    /// Replaces all data with the backup content. A safety backup of the current state is written first.
    static func restore(_ doc: BackupDocument, context: ModelContext) throws {
        _ = try? writeAutomaticBackup(context: context, keep: 10)
        deleteAll(ActivityEntry.self, context)
        deleteAll(PostPromptSnapshot.self, context)
        deleteAll(PromptVersion.self, context)
        deleteAll(PostMetricSnapshot.self, context)
        deleteAll(AccountMetricSnapshot.self, context)
        deleteAll(PostingTimePreset.self, context)
        deleteAll(PlatformConnection.self, context)
        deleteAll(MediaAsset.self, context)
        deleteAll(ContentIdea.self, context)
        deleteAll(ContentPost.self, context)
        deleteAll(PromptTemplate.self, context)
        deleteAll(PromptFolder.self, context)
        deleteAll(ContentSeries.self, context)
        deleteAll(ContentFormat.self, context)
        deleteAll(ContentCategory.self, context)
        deleteAll(ProductionStatus.self, context)
        deleteAll(SocialAccount.self, context)
        deleteAll(SavedFilter.self, context)
        deleteAll(AdCampaign.self, context)
        try context.save()

        var accounts: [UUID: SocialAccount] = [:]
        for a in doc.accounts {
            let m = SocialAccount(displayName: a.displayName, username: a.username, platform: SocialPlatform(storedValue: a.platformRaw))
            m.id = a.id; m.platformRaw = a.platformRaw; m.customPlatformName = a.customPlatformName; m.profileURLString = a.profileURLString
            m.bio = a.bio; m.colorHex = a.colorHex; m.symbolName = a.symbolName; m.language = a.language; m.audience = a.audience
            m.timeZoneID = a.timeZoneID; m.weeklyPostingGoal = a.weeklyPostingGoal; m.captionLimit = a.captionLimit
            m.defaultHashtags = a.defaultHashtags; m.defaultCTA = a.defaultCTA; m.captionTemplate = a.captionTemplate
            m.designGuidelines = a.designGuidelines; m.notes = a.notes; m.preferredFormatIDs = a.preferredFormatIDs
            m.preferredCategoryIDs = a.preferredCategoryIDs; m.connectionKindRaw = a.connectionKindRaw; m.isArchived = a.isArchived
            m.sortIndex = a.sortIndex; m.createdAt = a.createdAt; m.updatedAt = a.updatedAt; m.profileImageData = a.profileImageData
            context.insert(m)
            accounts[a.id] = m
        }
        for c in doc.connections {
            let m = PlatformConnection(platform: SocialPlatform(storedValue: c.platformRaw))
            m.id = c.id; m.externalIdentifier = c.externalIdentifier; m.grantedScopes = c.grantedScopes; m.lastSyncAt = c.lastSyncAt
            m.lastError = c.lastError; m.isEnabled = c.isEnabled
            context.insert(m)
            m.account = c.accountID.flatMap { accounts[$0] }
        }
        for t in doc.postingTimes {
            let m = PostingTimePreset(account: nil, weekday: t.weekday, minuteOfDay: t.minuteOfDay, label: t.label)
            m.id = t.id; m.defaultFormatID = t.defaultFormatID; m.isEnabled = t.isEnabled
            context.insert(m)
            m.account = t.accountID.flatMap { accounts[$0] }
        }
        for s in doc.accountMetrics {
            let m = AccountMetricSnapshot(account: nil, capturedAt: s.capturedAt, source: MetricSource(rawValue: s.sourceRaw) ?? .manual)
            m.id = s.id; m.recordedAt = s.recordedAt; m.followers = s.followers; m.following = s.following; m.likes = s.likes
            m.videoCount = s.videoCount; m.views = s.views; m.adSpend = s.adSpend; m.note = s.note
            context.insert(m)
            m.account = s.accountID.flatMap { accounts[$0] }
        }
        var formats: [UUID: ContentFormat] = [:]
        for f in doc.formats {
            let m = ContentFormat(name: f.name, symbolName: f.symbolName, colorHex: f.colorHex, sortIndex: f.sortIndex)
            m.id = f.id; m.defaultPlatformRaw = f.defaultPlatformRaw; m.isArchived = f.isArchived
            context.insert(m); formats[f.id] = m
        }
        var categories: [UUID: ContentCategory] = [:]
        for c in doc.categories {
            let m = ContentCategory(name: c.name, symbolName: c.symbolName, colorHex: c.colorHex, sortIndex: c.sortIndex)
            m.id = c.id; m.isArchived = c.isArchived
            context.insert(m); categories[c.id] = m
        }
        var statuses: [UUID: ProductionStatus] = [:]
        for s in doc.statuses {
            let m = ProductionStatus(name: s.name, symbolName: s.symbolName, colorHex: s.colorHex, role: StatusRole(rawValue: s.roleRaw) ?? .other, sortIndex: s.sortIndex)
            m.id = s.id; m.isArchived = s.isArchived
            context.insert(m); statuses[s.id] = m
        }
        var seriesMap: [UUID: ContentSeries] = [:]
        for s in doc.series {
            let m = ContentSeries(name: s.name, account: nil)
            m.id = s.id; m.summary = s.summary; m.platformRaw = s.platformRaw; m.colorHex = s.colorHex; m.symbolName = s.symbolName
            m.defaultPromptTemplateID = s.defaultPromptTemplateID; m.defaultCTA = s.defaultCTA; m.captionTemplate = s.captionTemplate
            m.defaultHashtags = s.defaultHashtags; m.designGuidelines = s.designGuidelines; m.audience = s.audience; m.language = s.language
            m.defaultVideoLengthSeconds = s.defaultVideoLengthSeconds; m.nextEpisodeNumber = s.nextEpisodeNumber
            m.episodeTitlePattern = s.episodeTitlePattern; m.notes = s.notes; m.isArchived = s.isArchived; m.sortIndex = s.sortIndex
            m.createdAt = s.createdAt
            context.insert(m)
            m.account = s.accountID.flatMap { accounts[$0] }
            m.format = s.formatID.flatMap { formats[$0] }
            seriesMap[s.id] = m
        }
        var posts: [UUID: ContentPost] = [:]
        for p in doc.posts {
            let m = ContentPost(title: p.title)
            m.id = p.id; m.topic = p.topic; m.platformRaw = p.platformRaw; m.summary = p.summary; m.research = p.research
            m.sourcesText = p.sourcesText; m.masterPrompt = p.masterPrompt; m.voiceoverText = p.voiceoverText; m.caption = p.caption
            m.hashtags = p.hashtags; m.checklistData = p.checklistData; m.priorityRaw = p.priorityRaw; m.scheduledAt = p.scheduledAt
            m.timeZoneID = p.timeZoneID; m.reminderMinutesBefore = p.reminderMinutesBefore; m.publishedAt = p.publishedAt
            m.publishedURLString = p.publishedURLString; m.notes = p.notes; m.episodeNumber = p.episodeNumber
            m.thumbnailAssetID = p.thumbnailAssetID; m.originIdeaID = p.originIdeaID; m.boardSortIndex = p.boardSortIndex
            m.isArchived = p.isArchived; m.createdAt = p.createdAt; m.updatedAt = p.updatedAt
            context.insert(m)
            m.account = p.accountID.flatMap { accounts[$0] }
            m.format = p.formatID.flatMap { formats[$0] }
            m.category = p.categoryID.flatMap { categories[$0] }
            m.status = p.statusID.flatMap { statuses[$0] }
            m.series = p.seriesID.flatMap { seriesMap[$0] }
            posts[p.id] = m
        }
        for i in doc.ideas {
            let m = ContentIdea(title: i.title)
            m.id = i.id; m.summary = i.summary; m.sourcesText = i.sourcesText; m.notes = i.notes; m.priorityRaw = i.priorityRaw
            m.isFavorite = i.isFavorite; m.isArchived = i.isArchived; m.convertedPostID = i.convertedPostID
            m.createdAt = i.createdAt; m.updatedAt = i.updatedAt
            context.insert(m)
            m.account = i.accountID.flatMap { accounts[$0] }
            m.category = i.categoryID.flatMap { categories[$0] }
            m.format = i.formatID.flatMap { formats[$0] }
            m.series = i.seriesID.flatMap { seriesMap[$0] }
        }
        for s in doc.postMetrics {
            let m = PostMetricSnapshot(post: nil, account: nil, capturedAt: s.capturedAt, source: MetricSource(rawValue: s.sourceRaw) ?? .manual)
            m.id = s.id; m.recordedAt = s.recordedAt; m.views = s.views; m.likes = s.likes; m.comments = s.comments; m.shares = s.shares
            m.saves = s.saves; m.adSpend = s.adSpend; m.externalID = s.externalID; m.externalTitle = s.externalTitle
            m.externalURLString = s.externalURLString; m.externalPublishedAt = s.externalPublishedAt
            context.insert(m)
            m.post = s.postID.flatMap { posts[$0] }
            m.account = s.accountID.flatMap { accounts[$0] }
        }
        var folders: [UUID: PromptFolder] = [:]
        for f in doc.promptFolders {
            let m = PromptFolder(name: f.name, colorHex: f.colorHex, symbolName: f.symbolName, sortIndex: f.sortIndex)
            m.id = f.id
            context.insert(m); folders[f.id] = m
        }
        var templates: [UUID: PromptTemplate] = [:]
        for t in doc.templates {
            let m = PromptTemplate(title: t.title, body: t.body)
            m.id = t.id; m.summary = t.summary; m.categoryName = t.categoryName; m.purposeRaw = t.purposeRaw; m.scopeRaw = t.scopeRaw
            m.tags = t.tags; m.colorHex = t.colorHex; m.symbolName = t.symbolName; m.isFavorite = t.isFavorite; m.isArchived = t.isArchived
            m.modelRecommendation = t.modelRecommendation; m.thinkingRecommendation = t.thinkingRecommendation
            m.variablesData = t.variablesData; m.currentVersion = t.currentVersion; m.usageCount = t.usageCount
            m.createdAt = t.createdAt; m.updatedAt = t.updatedAt
            context.insert(m)
            m.folder = t.folderID.flatMap { folders[$0] }
            m.account = t.accountID.flatMap { accounts[$0] }
            m.series = t.seriesID.flatMap { seriesMap[$0] }
            templates[t.id] = m
        }
        for v in doc.templateVersions {
            let m = PromptVersion(versionNumber: v.versionNumber, body: v.body, note: v.note)
            m.id = v.id; m.createdAt = v.createdAt
            context.insert(m)
            m.template = v.templateID.flatMap { templates[$0] }
        }
        for s in doc.promptSnapshots {
            let m = PostPromptSnapshot(templateID: s.templateID, templateTitle: s.templateTitle, templateVersion: s.templateVersion,
                                       purpose: PromptPurpose(rawValue: s.purposeRaw) ?? .other, resolvedText: s.resolvedText, values: [:])
            m.id = s.id; m.valuesData = s.valuesData; m.createdAt = s.createdAt
            context.insert(m)
            m.post = s.postID.flatMap { posts[$0] }
        }
        for a in doc.mediaAssets {
            let m = MediaAsset(fileName: a.fileName, relativePath: a.relativePath, kind: MediaKind(rawValue: a.kindRaw) ?? .other,
                               origin: MediaOrigin(rawValue: a.originRaw) ?? .files)
            m.id = a.id; m.uniformTypeIdentifier = a.uniformTypeIdentifier; m.byteSize = a.byteSize; m.durationSeconds = a.durationSeconds
            m.pixelWidth = a.pixelWidth; m.pixelHeight = a.pixelHeight; m.videoCodec = a.videoCodec; m.sourceURLString = a.sourceURLString
            m.contentHash = a.contentHash; m.fileCreatedAt = a.fileCreatedAt; m.importedAt = a.importedAt; m.tags = a.tags
            m.categoryName = a.categoryName; m.notes = a.notes; m.isFavorite = a.isFavorite; m.isOriginal = a.isOriginal
            m.derivedFromID = a.derivedFromID; m.thumbnailRelativePath = a.thumbnailRelativePath; m.rightsNote = a.rightsNote
            context.insert(m)
            m.account = a.accountID.flatMap { accounts[$0] }
            m.post = a.postID.flatMap { posts[$0] }
        }
        for f in doc.savedFilters {
            let m = SavedFilter(name: f.name, filter: .all, sortIndex: f.sortIndex)
            m.id = f.id; m.filterData = f.filterData
            context.insert(m)
        }
        if let s = doc.settings {
            let m = AppSettings.current(in: context)
            m.appearanceRaw = s.appearanceRaw; m.defaultTimeZoneID = s.defaultTimeZoneID; m.defaultReminderMinutes = s.defaultReminderMinutes
            m.calendarColorModeRaw = s.calendarColorModeRaw; m.calendarModeRaw = s.calendarModeRaw; m.globalFilterData = s.globalFilterData
            m.dashboardModulesData = s.dashboardModulesData; m.favoriteToolsRaw = s.favoriteToolsRaw
            m.mediaServiceURLString = s.mediaServiceURLString; m.preferMediaService = s.preferMediaService
            m.autoExportDownloadsToPhotos = s.autoExportDownloadsToPhotos; m.keepOriginalAfterProcessing = s.keepOriginalAfterProcessing
            m.uploadChecklistData = s.uploadChecklistData; m.automaticBackups = s.automaticBackups
            m.instagramAPIVersion = s.instagramAPIVersion; m.seedVersion = Seeder.currentSeedVersion
        }
        for a in doc.activities {
            let m = ActivityEntry(kind: ActivityKind(rawValue: a.kindRaw) ?? .updated, title: a.title, detail: a.detail, relatedID: a.relatedID)
            m.id = a.id; m.date = a.date
            context.insert(m)
            m.post = a.postID.flatMap { posts[$0] }
        }
        restoreV2(doc, context: context)
        ActivityLog.add(.imported, title: "Backup wiederhergestellt", detail: doc.summary, in: context)
        try context.save()
    }
}
