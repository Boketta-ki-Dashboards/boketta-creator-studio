import Foundation
import SwiftData
import CreatorStudioCore

/// Business operations on posts, ideas and series. All mutations go through here so
/// history entries, reminders and defaults stay consistent.
@MainActor
enum ContentService {
    static func statuses(in context: ModelContext) -> [ProductionStatus] {
        let descriptor = FetchDescriptor<ProductionStatus>(sortBy: [SortDescriptor(\.sortIndex)])
        return ((try? context.fetch(descriptor)) ?? []).filter { !$0.isArchived }
    }

    static func firstStatus(role: StatusRole, in context: ModelContext) -> ProductionStatus? {
        statuses(in: context).first { $0.role == role }
    }

    @discardableResult
    static func createPost(title: String, account: SocialAccount?, format: ContentFormat? = nil, category: ContentCategory? = nil,
                           scheduledAt: Date? = nil, in context: ModelContext) -> ContentPost {
        let post = ContentPost(title: title, account: account)
        post.format = format
        post.category = category
        post.status = firstStatus(role: .idea, in: context) ?? statuses(in: context).first
        post.scheduledAt = scheduledAt
        post.hashtags = account?.defaultHashtags ?? ""
        post.caption = account?.captionTemplate ?? ""
        if let format, !format.defaultPlatformRaw.isEmpty { post.platformRaw = format.defaultPlatformRaw }
        if scheduledAt != nil {
            post.reminderMinutesBefore = AppSettings.current(in: context).defaultReminderMinutes
        }
        post.boardSortIndex = Date().timeIntervalSince1970
        context.insert(post)
        ActivityLog.add(.created, title: "Beitrag erstellt", detail: post.displayTitle, post: post, in: context)
        return post
    }

    /// Copy of a post for re-use. Publication data, metrics and prompt history are not copied;
    /// the current master prompt text is kept.
    @discardableResult
    static func duplicate(_ source: ContentPost, in context: ModelContext) -> ContentPost {
        let copy = ContentPost(title: source.title + " (Kopie)", account: source.account)
        copy.topic = source.topic
        copy.platformRaw = source.platformRaw
        copy.summary = source.summary
        copy.research = source.research
        copy.sourcesText = source.sourcesText
        copy.masterPrompt = source.masterPrompt
        copy.voiceoverText = source.voiceoverText
        copy.caption = source.caption
        copy.hashtags = source.hashtags
        copy.checklist = source.checklist.map { ChecklistItem(title: $0.title, isDone: false) }
        copy.priorityRaw = source.priorityRaw
        copy.scheduledAt = source.scheduledAt
        copy.timeZoneID = source.timeZoneID
        copy.reminderMinutesBefore = source.reminderMinutesBefore
        copy.notes = source.notes
        copy.format = source.format
        copy.category = source.category
        copy.series = source.series
        copy.status = source.isPublished ? (firstStatus(role: .ready, in: context) ?? source.status) : source.status
        copy.boardSortIndex = Date().timeIntervalSince1970
        context.insert(copy)
        ActivityLog.add(.created, title: "Beitrag dupliziert", detail: "Kopie von „\(source.displayTitle)“", post: copy, in: context)
        return copy
    }

    static func setStatus(_ status: ProductionStatus?, for post: ContentPost, in context: ModelContext) {
        guard post.status?.id != status?.id else { return }
        let old = post.status?.name ?? "Ohne Status"
        post.status = status
        if status?.role == .published, post.publishedAt == nil { post.publishedAt = Date() }
        post.touch()
        ActivityLog.add(.statusChanged, title: "Status geändert", detail: "\(old) → \(status?.name ?? "Ohne Status")", post: post, in: context)
    }

    static func reschedule(_ post: ContentPost, to date: Date?, in context: ModelContext) {
        let old = post.scheduledAt
        post.scheduledAt = date
        if date != nil, post.reminderMinutesBefore == nil {
            post.reminderMinutesBefore = AppSettings.current(in: context).defaultReminderMinutes
        }
        post.touch()
        let detail: String
        switch (old, date) {
        case (_, .none): detail = "Termin entfernt"
        case (.none, .some(let new)): detail = "Geplant für \(new.formatted(date: .abbreviated, time: .shortened))"
        case (.some(let o), .some(let new)): detail = "\(o.formatted(date: .abbreviated, time: .shortened)) → \(new.formatted(date: .abbreviated, time: .shortened))"
        }
        ActivityLog.add(.scheduled, title: "Termin geändert", detail: detail, post: post, in: context)
    }

    /// Moves a post to another day keeping its time of day (calendar drag & drop).
    static func move(_ post: ContentPost, toDay day: Date, in context: ModelContext) {
        var calendar = Calendar.current
        calendar.timeZone = post.timeZone
        let time = post.scheduledAt.map { calendar.dateComponents([.hour, .minute], from: $0) } ?? DateComponents(hour: 18, minute: 0)
        let start = calendar.startOfDay(for: day)
        let target = calendar.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: start) ?? start
        reschedule(post, to: target, in: context)
    }

    static func markPublished(_ post: ContentPost, at date: Date, url: String, in context: ModelContext) {
        post.publishedAt = date
        post.publishedURLString = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let published = firstStatus(role: .published, in: context) { post.status = published }
        post.touch()
        ActivityLog.add(.published, title: "Als veröffentlicht markiert", detail: url.isEmpty ? date.formatted() : url, post: post, in: context)
    }

    @discardableResult
    static func convert(_ idea: ContentIdea, in context: ModelContext) -> ContentPost {
        let post = createPost(title: idea.title, account: idea.account, format: idea.format, category: idea.category, in: context)
        post.topic = idea.title
        post.summary = idea.summary
        post.sourcesText = idea.sourcesText
        post.notes = idea.notes
        post.priorityRaw = idea.priorityRaw
        post.originIdeaID = idea.id
        if let series = idea.series {
            post.series = series
            post.episodeNumber = series.nextEpisodeNumber
            series.nextEpisodeNumber += 1
        }
        idea.convertedPostID = post.id
        idea.updatedAt = Date()
        ActivityLog.add(.converted, title: "Idee in Beitrag umgewandelt", detail: idea.title, post: post, relatedID: idea.id, in: context)
        return post
    }

    @discardableResult
    static func duplicate(_ idea: ContentIdea, in context: ModelContext) -> ContentIdea {
        let copy = ContentIdea(title: idea.title + " (Kopie)")
        copy.summary = idea.summary
        copy.sourcesText = idea.sourcesText
        copy.notes = idea.notes
        copy.priorityRaw = idea.priorityRaw
        copy.account = idea.account
        copy.category = idea.category
        copy.format = idea.format
        copy.series = idea.series
        context.insert(copy)
        return copy
    }

    /// New episode with all series defaults (each value stays editable on the episode).
    @discardableResult
    static func newEpisode(of series: ContentSeries, topic: String = "", in context: ModelContext) -> ContentPost {
        let number = series.nextEpisodeNumber
        let titlePattern = series.episodeTitlePattern.isEmpty ? "Folge [FOLGE]" : series.episodeTitlePattern
        var titleContext = PromptContext()
        titleContext.set(String(number), for: "FOLGE", in: .post)
        titleContext.set(series.name, for: "SERIE", in: .series)
        titleContext.set(topic, for: "THEMA", in: .post)
        let title = PromptEngine.resolve(titlePattern, context: titleContext).text
        let post = createPost(title: "\(series.name) · \(title)", account: series.account, format: series.format, in: context)
        post.series = series
        post.episodeNumber = number
        post.topic = topic
        if let platform = series.platform { post.platform = platform }
        if !series.captionTemplate.isEmpty { post.caption = series.captionTemplate }
        if !series.defaultHashtags.isEmpty { post.hashtags = series.defaultHashtags }
        series.nextEpisodeNumber = number + 1
        ActivityLog.add(.created, title: "Neue Folge \(number)", detail: series.name, post: post, in: context)
        return post
    }

    struct AccountDeletionImpact {
        var posts: Int
        var publishedPosts: Int
        var media: Int
        var accountSnapshots: Int
        var postSnapshots: Int
        var series: Int
        var ideas: Int
        var templates: Int
        var postingTimes: Int
    }

    static func deletionImpact(of account: SocialAccount) -> AccountDeletionImpact {
        let posts = account.posts ?? []
        return AccountDeletionImpact(posts: posts.count, publishedPosts: posts.filter(\.isPublished).count,
                                     media: account.mediaAssets?.count ?? 0, accountSnapshots: account.metricSnapshots?.count ?? 0,
                                     postSnapshots: account.postMetricSnapshots?.count ?? 0, series: account.series?.count ?? 0,
                                     ideas: account.ideas?.count ?? 0, templates: account.promptTemplates?.count ?? 0,
                                     postingTimes: account.postingTimes?.count ?? 0)
    }

    /// Deletes an account. Posts are either deleted or kept without account. Account statistics and
    /// posting times are always removed; media files stay in the library (unassigned).
    static func delete(_ account: SocialAccount, deletePosts: Bool, reminders: ReminderScheduler, in context: ModelContext) {
        let name = account.displayName
        if deletePosts {
            for post in account.posts ?? [] {
                reminders.remove(postID: post.id)
                context.delete(post)
            }
        }
        for template in account.promptTemplates ?? [] where template.scope == .account {
            template.scope = .library
        }
        if let connection = account.connection {
            KeychainStore.delete(connection.credentialKey)
            KeychainStore.delete(connection.credentialKey + "-refresh")
        }
        context.delete(account)
        ActivityLog.add(.deleted, title: "Account gelöscht", detail: name, in: context)
    }
}
