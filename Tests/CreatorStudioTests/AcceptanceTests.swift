import XCTest
import SwiftData
@testable import CreatorStudio
import CreatorStudioCore

/// Data-level versions of the acceptance tests TEST 01–12 (see docs/TEST_REPORT.md).
/// UI interaction itself is verified manually on device; these tests prove the underlying
/// persistence and business rules.
@MainActor
final class AcceptanceTests: XCTestCase {
    var storeURL: URL!
    /// Keeps containers alive for the duration of a test.
    var containers: [ModelContainer] = []

    override func setUp() async throws {
        storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString).store")
    }

    override func tearDown() async throws {
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix))
        }
    }

    func makeContext(onDisk: Bool = false) throws -> (ModelContainer, ModelContext) {
        let container = try PersistenceController.makeContainer(inMemory: !onDisk, url: onDisk ? storeURL : nil)
        containers.append(container)
        let context = ModelContext(container)
        return (container, context)
    }

    func seeded() throws -> ModelContext {
        let (_, context) = try makeContext()
        Seeder.seedIfNeeded(context: context, includeExampleAccounts: false)
        return context
    }

    // TEST 01 + TEST 06: create three customised accounts, change colours/symbols, "restart" (new container on same file).
    func testAccountsPersistAcrossRestartWithCustomAppearance() throws {
        var ids: [UUID] = []
        do {
            let (container, context) = try makeContext(onDisk: true)
            Seeder.seedIfNeeded(context: context, includeExampleAccounts: false)
            for (i, name) in ["FrankfurtRed", "FrankfurtRedNews", "MainTalk"].enumerated() {
                let account = SocialAccount(displayName: name, username: name.lowercased(), platform: i == 2 ? .instagram : .tiktok,
                                            colorHex: Theme.palette[i], symbolName: "star", sortIndex: i)
                account.audience = "Frankfurt \(i)"
                context.insert(account)
                ids.append(account.id)
            }
            let format = try context.fetch(FetchDescriptor<ContentFormat>()).first!
            format.symbolName = "wand.and.stars"
            let first = try context.fetch(FetchDescriptor<SocialAccount>(predicate: #Predicate { $0.displayName == "FrankfurtRed" })).first!
            first.colorHex = "#123456"
            first.symbolName = "flame"
            try context.save()
            _ = container
        }
        let (_, reopened) = try makeContext(onDisk: true)
        let accounts = try reopened.fetch(FetchDescriptor<SocialAccount>(sortBy: [SortDescriptor(\.sortIndex)]))
        XCTAssertEqual(accounts.map(\.id), ids)
        XCTAssertEqual(accounts.first?.colorHex, "#123456")
        XCTAssertEqual(accounts.first?.symbolName, "flame")
        XCTAssertEqual(accounts[2].platform, .instagram)
        XCTAssertEqual(accounts[1].audience, "Frankfurt 1")
        let formats = try reopened.fetch(FetchDescriptor<ContentFormat>())
        XCTAssertTrue(formats.contains { $0.symbolName == "wand.and.stars" })
    }

    // TEST 02–05: posts for several accounts/formats, filtered by account first, then format.
    func testCalendarFilteringByAccountsAndFormats() throws {
        let context = try seeded()
        let formats = try context.fetch(FetchDescriptor<ContentFormat>(sortBy: [SortDescriptor(\.sortIndex)]))
        let a = SocialAccount(displayName: "A", username: "a", platform: .tiktok)
        let b = SocialAccount(displayName: "B", username: "b", platform: .instagram)
        let c = SocialAccount(displayName: "C", username: "c", platform: .youtube)
        [a, b, c].forEach(context.insert)
        let day = Date().addingTimeInterval(86_400)
        var posts: [ContentPost] = []
        for (account, format) in [(a, formats[0]), (a, formats[1]), (b, formats[0]), (b, formats[2]), (c, formats[1])] {
            posts.append(ContentService.createPost(title: "\(account.displayName)-\(format.name)", account: account, format: format, scheduledAt: day, in: context))
        }
        try context.save()
        // TEST 03: all accounts.
        XCTAssertEqual(posts.filter { ContentFilter.all.matches($0) }.count, 5)
        // TEST 04: only one account.
        var only = ContentFilter.all
        only.showOnly(account: a.id)
        XCTAssertEqual(posts.filter { only.matches($0) }.map(\.title).sorted(), ["A-KI-Video", "A-Slideshow"])
        // TEST 05: several accounts + format.
        var multi = ContentFilter(accountIDs: [a.id, b.id])
        multi.formatIDs = [formats[0].id]
        XCTAssertEqual(posts.filter { multi.matches($0) }.map(\.title).sorted(), ["A-KI-Video", "B-KI-Video"])
        // Filter persists in settings.
        let settings = AppSettings.current(in: context)
        settings.globalFilter = multi
        try context.save()
        XCTAssertEqual(AppSettings.current(in: context).globalFilter, multi)
    }

    // TEST 07: move a post and create a reminder configuration.
    func testMovePostKeepsTimeAndSetsReminder() throws {
        let context = try seeded()
        var calendar = Calendar.current
        calendar.timeZone = .current
        let start = calendar.date(from: DateComponents(year: 2027, month: 3, day: 10, hour: 18, minute: 30))!
        let post = ContentService.createPost(title: "Verschieben", account: nil, scheduledAt: start, in: context)
        XCTAssertEqual(post.reminderMinutesBefore, AppSettings.current(in: context).defaultReminderMinutes)
        let target = calendar.date(from: DateComponents(year: 2027, month: 3, day: 14))!
        ContentService.move(post, toDay: target, in: context)
        let comps = calendar.dateComponents([.day, .hour, .minute], from: post.scheduledAt!)
        XCTAssertEqual(comps.day, 14)
        XCTAssertEqual(comps.hour, 18)
        XCTAssertEqual(comps.minute, 30)
        post.reminderMinutesBefore = 60
        try context.save()
        XCTAssertEqual(ReminderScheduler.identifier(for: post.id), "post-\(post.id.uuidString)")
        XCTAssertTrue((post.history ?? []).contains { $0.kind == .scheduled })
    }

    // TEST 08–10: series with default template, new episode, generated master prompt, template change does not alter snapshot.
    func testSeriesEpisodePromptSnapshotIsImmutable() throws {
        let context = try seeded()
        let account = SocialAccount(displayName: "FrankfurtRed", username: "frankfurtred", platform: .tiktok)
        account.audience = "Junge Frankfurter"
        account.defaultCTA = "Folge für mehr!"
        context.insert(account)
        let series = ContentSeries(name: "Frankfurt erklärt in 60 Sekunden", account: account)
        series.defaultVideoLengthSeconds = 60
        series.defaultCTA = "Welche Frage soll ich als Nächstes beantworten?"
        context.insert(series)
        let template = PromptTemplate(title: "Master", body: "Serie [SERIE], Folge [FOLGE]: [THEMA] für [ZIELGRUPPE], [VIDEOLÄNGE]. CTA: [CTA]",
                                      scope: .series, purpose: .master)
        context.insert(template)
        template.series = series
        template.commitVersion()
        series.defaultPromptTemplateID = template.id

        let episode = ContentService.newEpisode(of: series, topic: "Warum heißt die Zeil Zeil?", in: context)
        XCTAssertEqual(episode.episodeNumber, 1)
        XCTAssertEqual(series.nextEpisodeNumber, 2)
        XCTAssertEqual(episode.account?.id, account.id)

        let ctx = PromptComposer.context(template: template, account: account, series: series, post: episode)
        let resolution = PromptEngine.resolve(template.body, context: ctx)
        XCTAssertTrue(resolution.isComplete, "\(resolution.unresolved)")
        XCTAssertEqual(resolution.text, "Serie Frankfurt erklärt in 60 Sekunden, Folge 1: Warum heißt die Zeil Zeil? für Junge Frankfurter, 1 Minute. CTA: Welche Frage soll ich als Nächstes beantworten?")
        XCTAssertEqual(resolution.values["CTA"]?.source, .series)
        XCTAssertEqual(resolution.values["ZIELGRUPPE"]?.source, .account)

        let snapshot = PromptComposer.saveSnapshot(text: resolution.text, template: template, purpose: .master, values: resolution.values, to: episode, in: context)
        try context.save()
        XCTAssertEqual(episode.masterPrompt, resolution.text)

        // TEST 10: change the standard template afterwards.
        template.body = "Komplett neue Vorlage [THEMA]"
        template.commitVersion(note: "Änderung")
        try context.save()
        XCTAssertEqual(template.currentVersion, 2)
        XCTAssertEqual(snapshot.resolvedText, resolution.text)
        XCTAssertEqual(snapshot.templateVersion, 1)
        XCTAssertEqual(episode.masterPrompt, resolution.text)
        XCTAssertEqual(episode.sortedPromptSnapshots.first?.resolvedText, resolution.text)
    }

    // TEST 11: idea becomes a post without re-typing.
    func testIdeaConversion() throws {
        let context = try seeded()
        let account = SocialAccount(displayName: "News", username: "news", platform: .tiktok)
        context.insert(account)
        let idea = ContentIdea(title: "Skyline bei Nacht")
        idea.summary = "Zeitraffer vom Main"
        idea.sourcesText = "https://example.com/quelle"
        idea.account = account
        idea.priority = .high
        context.insert(idea)
        let post = ContentService.convert(idea, in: context)
        XCTAssertEqual(post.title, "Skyline bei Nacht")
        XCTAssertEqual(post.summary, "Zeitraffer vom Main")
        XCTAssertEqual(post.sourcesText, "https://example.com/quelle")
        XCTAssertEqual(post.account?.id, account.id)
        XCTAssertEqual(post.priority, .high)
        XCTAssertEqual(idea.convertedPostID, post.id)
        XCTAssertEqual(post.role, .idea)
    }

    // TEST 12: statistics captured manually and via CSV, visible for dashboard/analytics.
    func testMetricsManualAndCSV() throws {
        let context = try seeded()
        let account = SocialAccount(displayName: "FrankfurtRed", username: "frankfurtred", platform: .tiktok)
        context.insert(account)
        let manual = AccountMetricSnapshot(account: account, capturedAt: Date().addingTimeInterval(-7 * 86_400), source: .manual)
        manual.followers = 1000
        manual.likes = 20_000
        context.insert(manual)
        let csv = "date,account,followers,likes,videos\n\(ISO8601DateFormatter().string(from: Date())),@frankfurtred,1250,24000,40\n"
        let summary = MetricsService.apply(MetricsCSVImporter.importCSV(csv), targetAccount: nil, in: context)
        XCTAssertEqual(summary.accountSnapshots, 1)
        try context.save()
        XCTAssertEqual(account.latestSnapshot?.followers, 1250)
        XCTAssertEqual(account.latestSnapshot?.source, .csv)
        let points = account.sortedSnapshots.compactMap { s in s.followers.map { MetricPoint(date: s.capturedAt, value: Double($0)) } }
        XCTAssertEqual(AnalyticsMath.growth(points)?.absolute, 250)
        if case .manual = MetricFreshness.evaluate(account.latestSnapshot) {} else { XCTFail("CSV values count as manually provided data") }
    }

    func testBackupRoundTrip() throws {
        let context = try seeded()
        let account = SocialAccount(displayName: "Backup", username: "backup", platform: .youtube)
        context.insert(account)
        let post = ContentService.createPost(title: "Gesichert", account: account, in: context)
        post.caption = "Caption mit #hashtag"
        post.checklist = [ChecklistItem(title: "Prüfen", isDone: true)]
        let preset = PostingTimePreset(account: account, weekday: 2, minuteOfDay: 1080)
        context.insert(preset)
        try context.save()
        let data = try BackupService.exportData(context: context)
        let doc = try BackupService.decode(data)
        XCTAssertEqual(doc.accounts.count, 1)

        let (_, fresh) = try makeContext()
        try BackupService.restore(doc, context: fresh)
        let restoredPosts = try fresh.fetch(FetchDescriptor<ContentPost>())
        XCTAssertEqual(restoredPosts.count, 1)
        XCTAssertEqual(restoredPosts.first?.caption, "Caption mit #hashtag")
        XCTAssertEqual(restoredPosts.first?.account?.displayName, "Backup")
        XCTAssertEqual(restoredPosts.first?.checklist.first?.isDone, true)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<PostingTimePreset>()).first?.account?.username, "backup")
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<ProductionStatus>()), Seeder.defaultStatuses.count)
        XCTAssertThrowsError(try BackupService.decode(Data("{\"format\":\"other\"}".utf8)))
    }

    func testAccountDeletionImpactAndKeepPosts() throws {
        let context = try seeded()
        let account = SocialAccount(displayName: "Weg", username: "weg", platform: .tiktok)
        context.insert(account)
        let post = ContentService.createPost(title: "Bleibt", account: account, in: context)
        let snap = AccountMetricSnapshot(account: account, capturedAt: Date(), source: .manual)
        snap.followers = 5
        context.insert(snap)
        try context.save()
        let impact = ContentService.deletionImpact(of: account)
        XCTAssertEqual(impact.posts, 1)
        XCTAssertEqual(impact.accountSnapshots, 1)
        ContentService.delete(account, deletePosts: false, reminders: ReminderScheduler(), in: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SocialAccount>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<AccountMetricSnapshot>()), 0)
        let remaining = try context.fetch(FetchDescriptor<ContentPost>())
        XCTAssertEqual(remaining.map(\.title), ["Bleibt"])
        XCTAssertNil(remaining.first?.account)
        _ = post
    }

    func testStatusRolesDriveReadinessAndPublishing() throws {
        let context = try seeded()
        let post = ContentService.createPost(title: "Rolle", account: nil, scheduledAt: Date().addingTimeInterval(-3600), in: context)
        XCTAssertTrue(post.isOverdue())
        ContentService.setStatus(ContentService.firstStatus(role: .ready, in: context), for: post, in: context)
        XCTAssertTrue(post.isReady)
        ContentService.markPublished(post, at: Date(), url: "https://www.tiktok.com/@x/video/1", in: context)
        XCTAssertTrue(post.isPublished)
        XCTAssertFalse(post.isOverdue())
        XCTAssertEqual(post.role, .published)
    }
}
