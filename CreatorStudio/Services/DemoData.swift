#if DEBUG
import Foundation
import SwiftData
import CreatorStudioCore

/// Clearly marked demo content for SwiftUI previews and automated screenshot runs only.
/// Activated exclusively in DEBUG builds with the launch argument `-CreatorStudioDemoData YES`,
/// and always together with an in-memory store – it never touches real user data.
@MainActor
enum DemoData {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-CreatorStudioDemoData")
    }

    /// Screenshot runs: `-CreatorStudioOpenModule calendar` opens a module directly after launch
    /// (avoids the system confirmation dialog that `simctl openurl` triggers).
    static var initialModule: AppModule? {
        guard isRequested, let raw = UserDefaults.standard.string(forKey: "CreatorStudioOpenModule") else { return nil }
        return AppModule(rawValue: raw)
    }

    /// Screenshot runs for sheets: "editor", "newpost", "upload".
    static var requestedSheet: String? {
        guard isRequested, initialModule == nil else { return nil }
        return UserDefaults.standard.string(forKey: "CreatorStudioOpenModule")
    }

    static func openRequestedSheet(router: AppRouter, context: ModelContext) {
        guard let sheet = requestedSheet else { return }
        let posts = ((try? context.fetch(FetchDescriptor<ContentPost>())) ?? []).sorted { $0.title < $1.title }
        let featured = posts.first { !$0.masterPrompt.isEmpty } ?? posts.first
        switch sheet {
        case "editor": if let featured { router.sheet = .postEditor(featured.id) }
        case "upload": if let featured { router.sheet = .uploadAssistant(featured.id) }
        case "newpost": router.sheet = .newPost(date: Date(), accountID: nil)
        default: break
        }
    }

    static func seed(_ context: ModelContext) {
        Seeder.seedIfNeeded(context: context, includeExampleAccounts: false)
        let formats = (try? context.fetch(FetchDescriptor<ContentFormat>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        let categories = (try? context.fetch(FetchDescriptor<ContentCategory>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        let calendar = Calendar.current
        let now = Date()

        let red = SocialAccount(displayName: "Demo Red", username: "demo_red", platform: .tiktok, colorHex: "#E25A58", symbolName: "building.2", sortIndex: 0)
        let news = SocialAccount(displayName: "Demo News", username: "demo_news", platform: .tiktok, colorHex: "#2D6CDF", symbolName: "newspaper", sortIndex: 1)
        let insta = SocialAccount(displayName: "Demo Insta", username: "demo_insta", platform: .instagram, colorHex: "#D1477A", symbolName: "camera", sortIndex: 2)
        for account in [red, news, insta] {
            account.notes = "DEMO – nur für Vorschau/Screenshots"
            account.weeklyPostingGoal = 5
            context.insert(account)
            for weekday in 2...6 {
                context.insert(PostingTimePreset(account: account, weekday: weekday, minuteOfDay: account === insta ? 12 * 60 : 18 * 60))
            }
            for day in 0..<14 {
                let snapshot = AccountMetricSnapshot(account: account, capturedAt: calendar.date(byAdding: .day, value: -13 + day, to: now)!, source: .manual)
                snapshot.followers = 1000 + day * (account === red ? 40 : 15)
                snapshot.likes = 20_000 + day * 300
                snapshot.videoCount = 40 + day / 2
                snapshot.note = "DEMO"
                context.insert(snapshot)
            }
        }
        let series = ContentSeries(name: "Demo-Serie: Stadt erklärt in 60 Sekunden", account: red)
        series.format = formats.first
        series.nextEpisodeNumber = 4
        context.insert(series)

        let titles = ["Skyline bei Nacht", "Warum heißt die Straße so?", "3 Fakten zum Fluss", "Wochenmarkt-Tour", "Altstadt im Zeitraffer",
                      "Brücken-Ranking", "Museumsufer erklärt", "Café-Tipp", "Regen-Edition", "Q&A Folge"]
        let accounts = [red, news, insta]
        let statuses = ContentService.statuses(in: context)
        for (index, title) in titles.enumerated() {
            let account = accounts[index % accounts.count]
            let day = calendar.date(byAdding: .day, value: index - 3, to: now)!
            let date = calendar.date(bySettingHour: index % 2 == 0 ? 18 : 12, minute: 0, second: 0, of: day)
            let post = ContentService.createPost(title: title, account: account, format: formats[index % max(formats.count, 1)],
                                                 category: categories.isEmpty ? nil : categories[index % categories.count],
                                                 scheduledAt: index == 9 ? nil : date, in: context)
            post.status = statuses[min(index, statuses.count - 1)]
            post.caption = "DEMO-Caption für „\(title)“ – kurze Beschreibung mit Frage an die Community?"
            post.hashtags = "#demo #stadt #creator"
            post.priorityRaw = index % 4
            if index < 3 {
                post.publishedAt = date
                post.status = ContentService.firstStatus(role: .published, in: context)
                let metric = PostMetricSnapshot(post: post, account: account, capturedAt: calendar.date(byAdding: .day, value: 2, to: date ?? now)!, source: .manual)
                metric.views = 4000 + index * 2500
                metric.likes = 300 + index * 90
                metric.comments = 20 + index
                metric.shares = 10 + index
                context.insert(metric)
            }
            if index == 4 { post.series = series; post.episodeNumber = 3 }
            if index == 3 {
                post.masterPrompt = "DEMO-Masterprompt: Erstelle eine Slideshow mit 8 Bildern über den Wochenmarkt – Stil hell, freundlich, kurze Texte pro Slide."
                post.caption = "DEMO: Samstags auf dem Wochenmarkt 🍎 Was kaufst du zuerst? #wochenmarkt #frankfurt #demo"
                post.aiDisclosure = .partlyAI
                post.publishPreferences = PublishPreferences(allowComments: true, visibility: .everyone)
            }
        }
        for title in ["Drohnenflug am Fluss (Genehmigung prüfen)", "Interview mit Marktstand", "Vorher/Nachher Baustelle"] {
            let idea = ContentIdea(title: title)
            idea.account = red
            context.insert(idea)
        }
        try? context.save()
    }
}
#endif
