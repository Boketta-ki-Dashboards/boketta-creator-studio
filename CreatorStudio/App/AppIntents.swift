import AppIntents
import Foundation

/// Hands an action from Shortcuts / Siri / the share sheet (via Shortcuts) to the running app.
/// The intent stores a `creatorstudio://` URL; `AppServices` consumes it when the app becomes active.
enum PendingIntentStore {
    static let key = "pendingIntentURL"

    static func store(_ url: URL) {
        UserDefaults.standard.set(url.absoluteString, forKey: key)
    }

    static func take() -> URL? {
        guard let text = UserDefaults.standard.string(forKey: key) else { return nil }
        UserDefaults.standard.removeObject(forKey: key)
        return URL(string: text)
    }

    static func url(host: String, item: String, value: String) -> URL? {
        var components = URLComponents()
        components.scheme = "creatorstudio"
        components.host = host
        components.queryItems = [URLQueryItem(name: item, value: value)]
        return components.url
    }
}

struct SaveIdeaIntent: AppIntent {
    static let title: LocalizedStringResource = "Idee in Creator Studio speichern"
    static let description = IntentDescription("Speichert einen Text oder Link als neue Idee in der Ideenbibliothek.")
    static let openAppWhenRun = true

    @Parameter(title: "Text oder Link")
    var text: String

    func perform() async throws -> some IntentResult {
        if let url = PendingIntentStore.url(host: "idea", item: "text", value: text) {
            PendingIntentStore.store(url)
        }
        return .result()
    }
}

struct DownloadLinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Link in Creator Studio laden"
    static let description = IntentDescription("Öffnet den Downloader mit diesem Link und analysiert ihn.")
    static let openAppWhenRun = true

    @Parameter(title: "Link")
    var link: String

    func perform() async throws -> some IntentResult {
        if let url = PendingIntentStore.url(host: "download", item: "url", value: link) {
            PendingIntentStore.store(url)
        }
        return .result()
    }
}

struct NewPostIntent: AppIntent {
    static let title: LocalizedStringResource = "Neuen Beitrag in Creator Studio erstellen"
    static let description = IntentDescription("Öffnet den Beitragseditor – optional für ein bestimmtes Datum.")
    static let openAppWhenRun = true

    @Parameter(title: "Datum (optional)")
    var date: Date?

    func perform() async throws -> some IntentResult {
        var components = URLComponents()
        components.scheme = "creatorstudio"
        components.host = "new"
        if let date {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withFullDate]
            formatter.timeZone = .current
            components.queryItems = [URLQueryItem(name: "date", value: formatter.string(from: date))]
        }
        if let url = components.url { PendingIntentStore.store(url) }
        return .result()
    }
}

struct OpenPromptsIntent: AppIntent {
    static let title: LocalizedStringResource = "Prompts in Creator Studio öffnen"
    static let description = IntentDescription("Öffnet die persönliche Prompt-Bibliothek.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        if let url = URL(string: "creatorstudio://open/prompts") { PendingIntentStore.store(url) }
        return .result()
    }
}

struct TodayUploadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Heutige Uploads anzeigen"
    static let description = IntentDescription("Öffnet den Kalender mit den heute geplanten Beiträgen.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        if let url = URL(string: "creatorstudio://today") { PendingIntentStore.store(url) }
        return .result()
    }
}

struct CreatorStudioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NewPostIntent(), phrases: ["Neuer Beitrag in \(.applicationName)"],
                    shortTitle: "Neuer Beitrag", systemImageName: "square.and.pencil")
        AppShortcut(intent: SaveIdeaIntent(), phrases: ["Idee in \(.applicationName) speichern"],
                    shortTitle: "Idee speichern", systemImageName: "lightbulb")
        AppShortcut(intent: DownloadLinkIntent(), phrases: ["Link in \(.applicationName) laden"],
                    shortTitle: "Link laden", systemImageName: "arrow.down.circle")
        AppShortcut(intent: OpenPromptsIntent(), phrases: ["Prompts in \(.applicationName) öffnen"],
                    shortTitle: "Prompts", systemImageName: "text.quote")
        AppShortcut(intent: TodayUploadsIntent(), phrases: ["Heutige Uploads in \(.applicationName)"],
                    shortTitle: "Heute", systemImageName: "calendar")
    }
}
