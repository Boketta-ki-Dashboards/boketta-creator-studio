import SwiftUI
import SwiftData
import CreatorStudioCore

struct IdeasView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var settingsList: [AppSettings]
    @Query(sort: \ContentIdea.createdAt, order: .reverse) private var ideas: [ContentIdea]
    @State private var quickText = ""
    @State private var search = ""
    @State private var scope: Scope = .open
    @State private var favoritesOnly = false
    @FocusState private var quickFocused: Bool

    enum Scope: String, CaseIterable, Identifiable {
        case open, converted, archived
        var id: String { rawValue }
        var title: String {
            switch self {
            case .open: return "Offen"
            case .converted: return "Umgesetzt"
            case .archived: return "Archiv"
            }
        }
    }

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }

    private var visible: [ContentIdea] {
        ideas.filter { idea in
            let scopeOK: Bool
            switch scope {
            case .open: scopeOK = !idea.isArchived && !idea.isConverted
            case .converted: scopeOK = idea.isConverted && !idea.isArchived
            case .archived: scopeOK = idea.isArchived
            }
            return scopeOK && (!favoritesOnly || idea.isFavorite) && filter.includesAccount(idea.account?.id)
                && (filter.formatIDs.isEmpty || idea.format.map { filter.formatIDs.contains($0.id) } ?? false)
                && (search.isEmpty || idea.title.localizedCaseInsensitiveContains(search) || idea.summary.localizedCaseInsensitiveContains(search))
        }
        .sorted { ($0.isFavorite ? 1 : 0, $0.priorityRaw, $0.createdAt) > ($1.isFavorite ? 1 : 0, $1.priorityRaw, $1.createdAt) }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "lightbulb").foregroundStyle(Theme.mint)
                    TextField("Idee schnell notieren … (Link einfügen möglich)", text: $quickText, axis: .vertical)
                        .focused($quickFocused)
                        .onSubmit(addQuick)
                    Button("Sichern", action: addQuick).buttonStyle(.boketta(.primary, compact: true))
                        .disabled(quickText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .bokettaField()
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                if let settings = settingsList.first {
                    ContentFilterBar(filter: settings.globalFilterBinding, showsOptional: false)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                HStack {
                    Picker("Bereich", selection: $scope) { ForEach(Scope.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                    Toggle(isOn: $favoritesOnly) { Image(systemName: favoritesOnly ? "star.fill" : "star") }
                        .toggleStyle(.button).accessibilityLabel("Nur Favoriten")
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section {
                if visible.isEmpty {
                    EmptyStateView(symbol: "lightbulb", title: "Keine Ideen", message: "Notiere spontane Ideen oben – sie lassen sich später mit einem Tipp in einen Beitrag umwandeln.")
                        .listRowBackground(Color.clear)
                }
                ForEach(visible) { idea in
                    NavigationLink(value: idea) { IdeaRow(idea: idea) }
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .leading) {
                            if !idea.isConverted {
                                Button("Beitrag", systemImage: "arrow.right.circle") { convert(idea) }.tint(Theme.mint)
                            }
                            Button(idea.isFavorite ? "Kein Favorit" : "Favorit", systemImage: "star") { idea.isFavorite.toggle() }.tint(.yellow)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Löschen", systemImage: "trash", role: .destructive) { context.delete(idea) }
                            Button(idea.isArchived ? "Zurückholen" : "Archivieren", systemImage: "archivebox") { idea.isArchived.toggle() }.tint(Theme.warning)
                        }
                        .contextMenu {
                            if !idea.isConverted { Button("In Beitrag umwandeln", systemImage: "arrow.right.circle") { convert(idea) } }
                            Button("Duplizieren", systemImage: "plus.square.on.square") { ContentService.duplicate(idea, in: context) }
                            Button(idea.isFavorite ? "Favorit entfernen" : "Als Favorit", systemImage: "star") { idea.isFavorite.toggle() }
                        }
                }
            }
        }
        .listStyle(.plain)
        .bokettaScreen()
        .searchable(text: $search, prompt: "Ideen durchsuchen")
        .navigationTitle("Ideen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func addQuick() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let link = LinkAnalyzer.extractFirstURL(from: text)
        var title = text
        if let link { title = text.replacingOccurrences(of: link.absoluteString, with: "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let idea = ContentIdea(title: title.isEmpty ? (link?.host ?? "Neue Idee") : String(title.prefix(140)))
        if let link { idea.sourcesText = link.absoluteString }
        if filter.accountIDs.count == 1, let id = filter.accountIDs.first {
            idea.account = try? context.fetch(FetchDescriptor<SocialAccount>(predicate: #Predicate { $0.id == id })).first
        }
        context.insert(idea)
        quickText = ""
        Haptics.success()
    }

    private func convert(_ idea: ContentIdea) {
        let post = ContentService.convert(idea, in: context)
        try? context.save()
        router.sheet = .postEditor(post.id)
    }
}

struct IdeaRow: View {
    var idea: ContentIdea

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: idea.isFavorite ? "star.fill" : (idea.isConverted ? "checkmark.circle" : "lightbulb"))
                .foregroundStyle(idea.isFavorite ? .yellow : Theme.mint)
            VStack(alignment: .leading, spacing: 4) {
                Text(idea.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                if !idea.summary.isEmpty { Text(idea.summary).font(.caption).foregroundStyle(Theme.sub).lineLimit(2) }
                HStack(spacing: 6) {
                    if let account = idea.account { Chip(title: account.displayName, colorHex: account.colorHex) }
                    if let format = idea.format { Badge(text: format.name, symbol: format.symbolName, color: Color(hexString: format.colorHex)) }
                    if let series = idea.series { Badge(text: series.name, symbol: series.symbolName, color: Color(hexString: series.colorHex)) }
                    if idea.priority.rawValue >= 2 { Badge(text: idea.priority.displayName, symbol: idea.priority.symbolName, color: Theme.danger) }
                }
            }
            Spacer()
            Text(idea.createdAt, format: .dateTime.day().month(.abbreviated)).font(.caption2).foregroundStyle(Theme.micro)
        }
        .padding(.vertical, 4)
    }
}

struct IdeaDetailView: View {
    @Bindable var idea: ContentIdea
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]

    var body: some View {
        Form {
            Section {
                TextField("Titel", text: $idea.title, axis: .vertical).font(.headline)
                TextField("Beschreibung", text: $idea.summary, axis: .vertical).lineLimit(3...10)
            }
            Section("Zuordnung") {
                Picker("Account", selection: $idea.account) {
                    Text("Kein Account").tag(SocialAccount?.none)
                    ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
                }
                Picker("Format", selection: $idea.format) {
                    Text("Kein Format").tag(ContentFormat?.none)
                    ForEach(formats) { Text($0.name).tag(Optional($0)) }
                }
                Picker("Kategorie", selection: $idea.category) {
                    Text("Keine").tag(ContentCategory?.none)
                    ForEach(categories) { Text($0.name).tag(Optional($0)) }
                }
                Picker("Serie", selection: $idea.series) {
                    Text("Keine").tag(ContentSeries?.none)
                    ForEach(seriesList) { Text($0.name).tag(Optional($0)) }
                }
                Picker("Priorität", selection: $idea.priorityRaw) {
                    ForEach(Priority.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                Toggle("Favorit", isOn: $idea.isFavorite)
            }
            Section("Quellen (eine pro Zeile)") {
                TextField("https://…", text: $idea.sourcesText, axis: .vertical).lineLimit(2...8).textInputAutocapitalization(.never)
            }
            Section("Notizen") {
                TextField("Notizen", text: $idea.notes, axis: .vertical).lineLimit(3...12)
            }
            Section {
                LabeledContent("Erstellt", value: idea.createdAt.formatted(date: .abbreviated, time: .shortened))
                if idea.isConverted, let id = idea.convertedPostID {
                    Button("Zum Beitrag", systemImage: "arrow.right.circle") { router.sheet = .postEditor(id) }
                } else {
                    Button("In Beitrag umwandeln", systemImage: "arrow.right.circle") {
                        let post = ContentService.convert(idea, in: context)
                        try? context.save()
                        router.sheet = .postEditor(post.id)
                    }
                    .fontWeight(.semibold)
                }
                Button("Duplizieren", systemImage: "plus.square.on.square") { ContentService.duplicate(idea, in: context) }
                Button(idea.isArchived ? "Aus Archiv holen" : "Archivieren", systemImage: "archivebox") { idea.isArchived.toggle() }
                Button("Löschen", systemImage: "trash", role: .destructive) { context.delete(idea); dismiss() }
            }
        }
        .bokettaScreen()
        .navigationTitle("Idee")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if !idea.isDeleted { idea.updatedAt = Date() } }
    }
}

struct QuickIdeaSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @State private var title = ""
    @State private var summary = ""
    @State private var account: SocialAccount?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField("Was ist die Idee?", text: $title, axis: .vertical).focused($focused)
                TextField("Details (optional)", text: $summary, axis: .vertical).lineLimit(2...6)
                Picker("Account", selection: $account) {
                    Text("Kein Account").tag(SocialAccount?.none)
                    ForEach(accounts.filter { !$0.isArchived }) { Text($0.displayName).tag(Optional($0)) }
                }
            }
            .navigationTitle("Neue Idee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let idea = ContentIdea(title: title.trimmingCharacters(in: .whitespacesAndNewlines))
                        idea.summary = summary
                        idea.account = account
                        if let link = LinkAnalyzer.extractFirstURL(from: title + " " + summary) { idea.sourcesText = link.absoluteString }
                        context.insert(idea)
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}
