import Foundation
import SwiftData
import CreatorStudioCore

/// Creates editable defaults on first launch. Never creates statistics or other fake data.
enum Seeder {
    static let currentSeedVersion = 1

    @MainActor
    static func seedIfNeeded(context: ModelContext, includeExampleAccounts: Bool = true) {
        let settings = AppSettings.current(in: context)
        guard settings.seedVersion < currentSeedVersion else { return }

        if ((try? context.fetchCount(FetchDescriptor<ProductionStatus>())) ?? 0) == 0 {
            for (index, item) in defaultStatuses.enumerated() {
                context.insert(ProductionStatus(name: item.0, symbolName: item.1, colorHex: item.2, role: item.3, sortIndex: index))
            }
        }
        if ((try? context.fetchCount(FetchDescriptor<ContentFormat>())) ?? 0) == 0 {
            for (index, item) in defaultFormats.enumerated() {
                context.insert(ContentFormat(name: item.0, symbolName: item.1, colorHex: item.2, sortIndex: index, defaultPlatform: item.3))
            }
        }
        if ((try? context.fetchCount(FetchDescriptor<ContentCategory>())) ?? 0) == 0 {
            for (index, item) in defaultCategories.enumerated() {
                context.insert(ContentCategory(name: item.0, symbolName: item.1, colorHex: item.2, sortIndex: index))
            }
        }
        // Since 0.3 the prompt library starts empty: it is the user's personal collection.
        // The former starter templates can be added on demand (Prompts → Beispiele).
        if includeExampleAccounts, ((try? context.fetchCount(FetchDescriptor<SocialAccount>())) ?? 0) == 0 {
            let red = SocialAccount(displayName: "FrankfurtRed", username: "frankfurtred", platform: .tiktok,
                                    colorHex: "#E25A58", symbolName: "building.2", sortIndex: 0)
            red.notes = "Beispielaccount – frei bearbeitbar oder löschbar."
            red.timeZoneID = "Europe/Berlin"
            let news = SocialAccount(displayName: "FrankfurtRedNews", username: "frankfurtrednews", platform: .tiktok,
                                     colorHex: "#2D6CDF", symbolName: "newspaper", sortIndex: 1)
            news.notes = "Beispielaccount – frei bearbeitbar oder löschbar."
            news.timeZoneID = "Europe/Berlin"
            context.insert(red)
            context.insert(news)
        }
        settings.seedVersion = currentSeedVersion
        settings.defaultTimeZoneID = TimeZone.current.identifier
        try? context.save()
    }

    static let promptCleanupVersion = 1

    /// 0.3: hides unchanged starter templates from the personal library (never deletes anything).
    /// A template counts as unchanged when title and text still equal the shipped starter and it
    /// has at most its initial version – anything the user edited or created stays visible.
    @MainActor
    static func markUnchangedSampleTemplates(context: ModelContext) {
        let settings = AppSettings.current(in: context)
        guard settings.promptLibraryCleanupVersion < promptCleanupVersion else { return }
        let templates = (try? context.fetch(FetchDescriptor<PromptTemplate>())) ?? []
        for template in templates {
            guard let starter = starterTemplates.first(where: { $0.title == template.title }) else { continue }
            let unchanged = template.body == starter.body && (template.versions ?? []).count <= 1 && template.currentVersion <= 1
            if unchanged { template.isSample = true }
        }
        settings.promptLibraryCleanupVersion = promptCleanupVersion
        try? context.save()
    }

    /// Adds the starter templates again (marked as examples) – user initiated only.
    @MainActor
    static func addSampleTemplates(context: ModelContext) {
        let existing = Set(((try? context.fetch(FetchDescriptor<PromptTemplate>())) ?? []).map(\.title))
        for item in starterTemplates where !existing.contains(item.title) {
            let template = PromptTemplate(title: item.title, body: item.body, scope: .library, purpose: item.purpose)
            template.categoryName = item.purpose.displayName
            template.symbolName = item.purpose.symbolName
            template.isSample = true
            context.insert(template)
            template.commitVersion(note: "Beispielvorlage")
        }
        try? context.save()
    }

    static let defaultStatuses: [(String, String, String, StatusRole)] = [
        ("Idee", "lightbulb", "#D9A13B", .idea),
        ("Recherche", "magnifyingglass", "#B8A13A", .research),
        ("Prompt erstellt", "text.quote", "#7A5AC8", .prompt),
        ("In Produktion", "film", "#2D6CDF", .production),
        ("In Bearbeitung", "scissors", "#1F7A8C", .editing),
        ("Caption fehlt", "text.badge.xmark", "#E07A3F", .captionMissing),
        ("Überprüfung", "checkmark.seal", "#A64FB0", .review),
        ("Uploadbereit", "tray.full", "#079B70", .ready),
        ("Geplant", "calendar.badge.clock", "#3C8C74", .scheduled),
        ("Veröffentlicht", "paperplane", "#00674F", .published),
        ("Eingeschränkt", "xmark.octagon", "#C2413F", .restricted),
        ("Archiviert", "archivebox", "#8A9A91", .archived)
    ]

    static let defaultFormats: [(String, String, String, SocialPlatform?)] = [
        ("KI-Video", "sparkles", "#7A5AC8", nil),
        ("Slideshow", "photo.stack", "#D9A13B", nil),
        ("Real-Life-Clip", "video", "#2D6CDF", nil),
        ("Instagram Reel", "camera", "#D1477A", .instagram),
        ("YouTube Short", "play.rectangle", "#E25A58", .youtube)
    ]

    static let defaultCategories: [(String, String, String)] = [
        ("News", "newspaper", "#2D6CDF"),
        ("Erklärt", "graduationcap", "#00674F"),
        ("Stadtleben", "building.2", "#E07A3F"),
        ("Unterhaltung", "face.smiling", "#D1477A"),
        ("Kooperation", "megaphone", "#7D8B3A")
    ]

    struct StarterTemplate {
        var title: String
        var purpose: PromptPurpose
        var model: String
        var thinking: String
        var body: String
    }

    static let starterTemplates: [StarterTemplate] = [
        StarterTemplate(title: "Themenrecherche", purpose: .research, model: "Claude oder ChatGPT mit Websuche",
                        thinking: "Ausführliches Nachdenken für Faktenprüfung", body: """
        Recherchiere das Thema „[THEMA]“ für ein Kurzvideo auf [PLATTFORM].
        Zielgruppe: [ZIELGRUPPE] · Sprache: [SPRACHE]
        Vorhandene Quellen:
        [QUELLEN]

        Liefere: die 5 wichtigsten überprüfbaren Fakten mit Quellenangabe, einen überraschenden Einstieg (Hook),
        mögliche Missverständnisse und offene Fragen. Kennzeichne unsichere Angaben deutlich.
        """),
        StarterTemplate(title: "Masterprompt Kurzvideo", purpose: .master, model: "Claude (aktuelles Opus/Sonnet) oder ChatGPT",
                        thinking: "Mittel – strukturierte Planung", body: """
        Du bist ein erfahrener Social-Media-Producer für [PLATTFORM].
        Account: [ACCOUNT] · Serie: [SERIE] · Folge: [FOLGE]
        Zielgruppe: [ZIELGRUPPE] · Sprache: [SPRACHE]
        Format: [FORMAT] · Länge: [VIDEOLÄNGE]
        Thema: [THEMA]
        Quellen:
        [QUELLEN]
        Designrichtlinien: [DESIGNRICHTLINIEN]

        Erstelle ein vollständiges Produktionskonzept: Hook in den ersten 2 Sekunden, Szenenablauf mit Bildbeschreibungen,
        Sprechertext, Texteinblendungen und abschließend diesen Call-to-Action: [CTA].
        """),
        StarterTemplate(title: "Sprechertext", purpose: .voiceover, model: "Claude oder ChatGPT", thinking: "Niedrig", body: """
        Schreibe einen natürlichen Sprechertext auf [SPRACHE] für ein [VIDEOLÄNGE] langes Video zum Thema „[THEMA]“.
        Ton: passend für [ZIELGRUPPE]. Kurze Sätze, keine Füllwörter, starker Einstieg, Schluss mit: [CTA]
        """),
        StarterTemplate(title: "Caption & Hashtags", purpose: .caption, model: "Claude oder ChatGPT", thinking: "Niedrig", body: """
        Schreibe eine Caption für [PLATTFORM] zum Video „[TITEL]“ (Thema: [THEMA]) für [ACCOUNT].
        Maximal 3 kurze Absätze, 1 Frage an die Community, Call-to-Action: [CTA].
        Schlage 5 passende Hashtags vor und berücksichtige diese Standard-Hashtags: [HASHTAGS]
        """),
        StarterTemplate(title: "Qualitätskontrolle", purpose: .qualityCheck, model: "Claude oder ChatGPT", thinking: "Hoch", body: """
        Prüfe das folgende Skript für [ACCOUNT] auf sachliche Richtigkeit, Verständlichkeit, Länge ([VIDEOLÄNGE])
        und Plattformrichtlinien von [PLATTFORM]. Nenne konkrete Verbesserungen.
        Skript:
        [NOTIZEN]
        """)
    ]
}
