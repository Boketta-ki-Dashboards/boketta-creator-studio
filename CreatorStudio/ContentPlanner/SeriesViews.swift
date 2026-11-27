import SwiftUI
import SwiftData
import CreatorStudioCore

struct SeriesListView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [AppSettings]
    @Query(sort: \ContentSeries.sortIndex) private var series: [ContentSeries]
    @State private var showsNew = false
    @State private var showsArchived = false

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHeader(eyebrow: "Content-Serien", title: "Wiederkehrend.", accent: "Ohne Neuschreiben.",
                           subtitle: "Serien speichern Standards, Prompt-Vorlagen und Folgennummern. Neue Folgen übernehmen alles automatisch.")
                let visible = series.filter { $0.isArchived == showsArchived && filter.includesAccount($0.account?.id) }
                if visible.isEmpty {
                    EmptyStateView(symbol: "square.stack.3d.up", title: "Noch keine Serie", message: "Zum Beispiel „Frankfurt erklärt in 60 Sekunden“.",
                                   actionTitle: "Serie anlegen") { showsNew = true }
                        .glassCard()
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], spacing: 14) {
                    ForEach(visible) { item in
                        NavigationLink(value: item) { SeriesCard(series: item) }.buttonStyle(.plain)
                            .contextMenu {
                                Button("Neue Folge", systemImage: "plus") { _ = ContentService.newEpisode(of: item, in: context) }
                                Button(item.isArchived ? "Reaktivieren" : "Archivieren", systemImage: "archivebox") { item.isArchived.toggle() }
                            }
                    }
                }
            }
            .pageWidth()
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle("Serien")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button { showsNew = true } label: { Label("Neue Serie", systemImage: "plus") } }
            ToolbarItem(placement: .topBarTrailing) { Toggle(isOn: $showsArchived) { Label("Archiv", systemImage: "archivebox") }.toggleStyle(.button) }
        }
        .sheet(isPresented: $showsNew) { SeriesEditorView(series: nil) }
    }
}

struct SeriesCard: View {
    var series: ContentSeries

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SymbolTile(symbol: series.symbolName, colorHex: series.colorHex, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(series.name).font(.headline).foregroundStyle(Theme.ink).lineLimit(2)
                    Text([series.account?.displayName, series.format?.name, series.platform?.displayName].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Theme.sub)
                }
            }
            if !series.summary.isEmpty { Text(series.summary).font(.footnote).foregroundStyle(Theme.sub).lineLimit(2) }
            HStack {
                Badge(text: "\(series.episodes?.count ?? 0) Folgen", symbol: "number", color: Color(hexString: series.colorHex))
                Badge(text: "\(series.promptTemplates?.count ?? 0) Prompts", symbol: "text.quote", color: Theme.sub)
                Badge(text: series.videoLengthLabel, symbol: "timer", color: Theme.sub)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

struct SeriesDetailView: View {
    @Bindable var series: ContentSeries
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var showsEditor = false
    @State private var showsTemplatePicker = false
    @State private var newEpisodeTopic = ""
    @State private var showsNewEpisode = false
    @State private var builderPost: ContentPost?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                newEpisode
                templates
                defaults
                episodes
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle(series.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Bearbeiten") { showsEditor = true } }
        }
        .sheet(isPresented: $showsEditor) { SeriesEditorView(series: series) }
        .sheet(isPresented: $showsTemplatePicker) { SeriesTemplatePicker(series: series) }
        .sheet(item: $builderPost) { post in
            PromptBuilderView(post: post, initialTemplate: series.promptTemplates?.first { $0.id == series.defaultPromptTemplateID })
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            SymbolTile(symbol: series.symbolName, colorHex: series.colorHex, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow("Content-Serie")
                Text(series.name).font(.system(.title2, weight: .heavy)).foregroundStyle(Theme.headline)
                Text([series.account?.displayName, series.format?.name, series.platform?.displayName, series.videoLengthLabel]
                    .compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.sub)
                if !series.summary.isEmpty { Text(series.summary).font(.footnote).foregroundStyle(Theme.sub) }
            }
            Spacer()
        }
        .glassCard()
    }

    private var newEpisode: some View {
        SectionCard("Neue Folge \(series.nextEpisodeNumber)", symbol: "plus.circle", subtitle: "Übernimmt Account, Format, Plattform, Caption-Vorlage, Hashtags, CTA und Prompt-Vorlagen") {
            LabeledField("Thema der Folge") {
                TextField("z. B. Warum heißt die Zeil „Zeil“?", text: $newEpisodeTopic, axis: .vertical).bokettaField()
            }
            HStack {
                Button {
                    let post = ContentService.newEpisode(of: series, topic: newEpisodeTopic, in: context)
                    try? context.save()
                    newEpisodeTopic = ""
                    builderPost = post
                } label: {
                    Label("Folge anlegen & Prompt bauen", systemImage: "wand.and.stars")
                }
                .buttonStyle(.boketta(.primary, compact: true))
                Button {
                    let post = ContentService.newEpisode(of: series, topic: newEpisodeTopic, in: context)
                    try? context.save()
                    newEpisodeTopic = ""
                    router.sheet = .postEditor(post.id)
                } label: {
                    Label("Nur anlegen", systemImage: "plus")
                }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            Stepper("Nächste Folgennummer: \(series.nextEpisodeNumber)", value: $series.nextEpisodeNumber, in: 1...99_999)
                .font(.footnote)
        }
    }

    private var templates: some View {
        SectionCard("Prompt-Vorlagen der Serie", symbol: "text.quote", subtitle: "Ebene C – gelten nur für diese Serie", trailing: {
            Button { showsTemplatePicker = true } label: { Label("Hinzufügen", systemImage: "plus") }.buttonStyle(.boketta(.secondary, compact: true))
        }) {
            if series.sortedTemplates.isEmpty {
                Text("Noch keine Vorlagen. Übernimm eine Vorlage aus der Bibliothek (als unabhängige Kopie) oder lege eine neue an.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(series.sortedTemplates) { template in
                HStack {
                    NavigationLink(value: template) {
                        HStack {
                            Image(systemName: template.purpose.symbolName).foregroundStyle(Theme.mint)
                            VStack(alignment: .leading) {
                                Text(template.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                                Text("\(template.purpose.displayName) · v\(template.currentVersion)").font(.caption).foregroundStyle(Theme.sub)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        series.defaultPromptTemplateID = template.id
                    } label: {
                        Image(systemName: series.defaultPromptTemplateID == template.id ? "star.fill" : "star")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(series.defaultPromptTemplateID == template.id ? .yellow : Theme.micro)
                    .accessibilityLabel(series.defaultPromptTemplateID == template.id ? "Standard-Prompt" : "Als Standard-Prompt festlegen")
                }
            }
        }
    }

    private var defaults: some View {
        SectionCard("Serien-Standards", symbol: "slider.horizontal.3", trailing: {
            Button("Bearbeiten") { showsEditor = true }.buttonStyle(.bokettaGhost)
        }) {
            row("Zielgruppe", series.audience)
            row("Sprache", series.language)
            row("Standard-CTA", series.defaultCTA)
            row("Caption-Vorlage", series.captionTemplate)
            row("Hashtags", series.defaultHashtags)
            row("Designrichtlinien", series.designGuidelines)
            row("Titelmuster", series.episodeTitlePattern)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label).frame(width: 120, alignment: .leading)
            Text(value.isEmpty ? "– (Account-Standard)" : value).font(.subheadline).foregroundStyle(value.isEmpty ? Theme.micro : Theme.ink)
            Spacer()
        }
    }

    private var episodes: some View {
        SectionCard("Folgen", symbol: "list.number", subtitle: "\(series.episodes?.count ?? 0) Folgen") {
            if series.sortedEpisodes.isEmpty { Text("Noch keine Folgen.").font(.footnote).foregroundStyle(Theme.sub) }
            ForEach(series.sortedEpisodes.reversed()) { post in
                NavigationLink(value: post) {
                    HStack {
                        Text("#\(post.episodeNumber ?? 0)").font(.subheadline.monospacedDigit().bold()).foregroundStyle(Color(hexString: series.colorHex))
                            .frame(width: 44, alignment: .leading)
                        PostCard(post: post, compact: true)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SeriesTemplatePicker: View {
    var series: ContentSeries
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PromptTemplate.title) private var templates: [PromptTemplate]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Neue leere Vorlage für diese Serie", systemImage: "plus") {
                        let template = PromptTemplate(title: "\(series.name) – Masterprompt", body: "", scope: .series, purpose: .master)
                        context.insert(template)
                        template.series = series
                        template.account = series.account
                        if series.defaultPromptTemplateID == nil { series.defaultPromptTemplateID = template.id }
                        dismiss()
                    }
                }
                Section("Aus Bibliothek übernehmen (unabhängige Kopie)") {
                    ForEach(templates.filter { $0.scope == .library && !$0.isArchived }) { template in
                        Button {
                            let copy = PromptComposer.duplicate(template, scope: .series, series: series, in: context)
                            copy.title = template.title
                            copy.account = series.account
                            if series.defaultPromptTemplateID == nil { series.defaultPromptTemplateID = copy.id }
                            Haptics.success()
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: template.purpose.symbolName).foregroundStyle(Theme.mint)
                                VStack(alignment: .leading) {
                                    Text(template.title).foregroundStyle(Theme.ink)
                                    Text(template.purpose.displayName).font(.caption).foregroundStyle(Theme.sub)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Vorlage hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }
}

struct SeriesEditorView: View {
    var series: ContentSeries?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentSeries.sortIndex) private var allSeries: [ContentSeries]
    @State private var name = ""
    @State private var summary = ""
    @State private var account: SocialAccount?
    @State private var platform: SocialPlatform?
    @State private var format: ContentFormat?
    @State private var colorHex = "#00674F"
    @State private var symbolName = "square.stack.3d.up"
    @State private var cta = ""
    @State private var captionTemplate = ""
    @State private var hashtags = ""
    @State private var guidelines = ""
    @State private var audience = ""
    @State private var language = ""
    @State private var videoLength = 60
    @State private var titlePattern = "Folge [FOLGE]"
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Serie") {
                    TextField("Name, z. B. Frankfurt erklärt in 60 Sekunden", text: $name)
                    TextField("Beschreibung", text: $summary, axis: .vertical).lineLimit(2...5)
                    Picker("Account", selection: $account) {
                        Text("Kein Account").tag(SocialAccount?.none)
                        ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
                    }
                    Picker("Plattform", selection: $platform) {
                        Text("Wie Account").tag(SocialPlatform?.none)
                        ForEach(SocialPlatform.allCases) { Text($0.displayName).tag(Optional($0)) }
                    }
                    Picker("Format", selection: $format) {
                        Text("Kein Format").tag(ContentFormat?.none)
                        ForEach(formats) { Text($0.name).tag(Optional($0)) }
                    }
                    Stepper("Standard-Videolänge: \(videoLength) s", value: $videoLength, in: 5...3600, step: 5)
                    TextField("Titelmuster (Platzhalter [FOLGE], [THEMA])", text: $titlePattern)
                }
                Section("Darstellung") { AppearanceEditor(symbolName: $symbolName, colorHex: $colorHex) }
                Section {
                    TextField("Zielgruppe", text: $audience, axis: .vertical)
                    TextField("Sprache", text: $language)
                    TextField("Standard-CTA", text: $cta, axis: .vertical)
                    TextField("Caption-Vorlage", text: $captionTemplate, axis: .vertical).lineLimit(2...8)
                    TextField("Standard-Hashtags", text: $hashtags, axis: .vertical).textInputAutocapitalization(.never)
                    TextField("Designrichtlinien", text: $guidelines, axis: .vertical).lineLimit(2...8)
                } header: {
                    Text("Standards")
                } footer: {
                    Text("Leere Felder fallen auf die Account-Standards zurück. Jede Folge kann alle Werte individuell überschreiben.")
                }
                Section("Notizen") { TextField("Notizen", text: $notes, axis: .vertical).lineLimit(2...8) }
            }
            .navigationTitle(series == nil ? "Neue Serie" : "Serie bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let s = series else { return }
        name = s.name; summary = s.summary; account = s.account; platform = s.platformRaw.isEmpty ? nil : s.platform; format = s.format
        colorHex = s.colorHex; symbolName = s.symbolName; cta = s.defaultCTA; captionTemplate = s.captionTemplate; hashtags = s.defaultHashtags
        guidelines = s.designGuidelines; audience = s.audience; language = s.language; videoLength = s.defaultVideoLengthSeconds
        titlePattern = s.episodeTitlePattern; notes = s.notes
    }

    private func save() {
        let target = series ?? ContentSeries(name: name, account: account)
        if series == nil {
            target.sortIndex = allSeries.count
            context.insert(target)
            ActivityLog.add(.created, title: "Serie angelegt", detail: name, relatedID: target.id, in: context)
        }
        target.name = name; target.summary = summary; target.account = account; target.platformRaw = platform?.rawValue ?? ""
        target.format = format; target.colorHex = colorHex; target.symbolName = symbolName; target.defaultCTA = cta
        target.captionTemplate = captionTemplate; target.defaultHashtags = hashtags; target.designGuidelines = guidelines
        target.audience = audience; target.language = language; target.defaultVideoLengthSeconds = videoLength
        target.episodeTitlePattern = titlePattern; target.notes = notes
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
