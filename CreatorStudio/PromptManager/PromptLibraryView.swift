import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit
import CreatorStudioCore

struct PromptLibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PromptTemplate.title) private var templates: [PromptTemplate]
    @Query(sort: \PromptFolder.sortIndex) private var folders: [PromptFolder]
    @State private var search = ""
    @State private var scopeFilter: PromptScope?
    @State private var folderFilter: UUID?
    @State private var favoritesOnly = false
    @State private var showsArchived = false
    @State private var newTemplate: PromptTemplate?
    @State private var showsFolderEditor = false
    @State private var showsImporter = false
    @State private var exportURL: URL?
    @State private var message: String?

    private var visible: [PromptTemplate] {
        templates.filter { t in
            t.isArchived == showsArchived
                && (scopeFilter == nil || t.scope == scopeFilter)
                && (folderFilter == nil || t.folder?.id == folderFilter)
                && (!favoritesOnly || t.isFavorite)
                && (search.isEmpty || t.title.localizedCaseInsensitiveContains(search) || t.body.localizedCaseInsensitiveContains(search)
                    || t.tags.contains { $0.localizedCaseInsensitiveContains(search) } || t.categoryName.localizedCaseInsensitiveContains(search))
        }
        .sorted { ($0.isFavorite ? 0 : 1, $0.title) < ($1.isFavorite ? 0 : 1, $1.title) }
    }

    var body: some View {
        List {
            Section {
                PageHeader(eyebrow: "Prompt Manager", title: "Prompts.", accent: "Einmal schreiben.",
                           subtitle: "A Bibliothek · B Account-Standards · C Serien-Standards · D gespeicherte Beitrags-Prompts")
                    .listRowBackground(Color.clear)
                filters.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                if let message { NoticeBanner(text: message).listRowBackground(Color.clear) }
            }
            if visible.isEmpty {
                EmptyStateView(symbol: "text.quote", title: "Keine Vorlagen", message: "Lege eine Vorlage an oder ändere die Filter.",
                               actionTitle: "Neue Vorlage", action: createTemplate)
                    .listRowBackground(Color.clear)
            }
            ForEach(groupedFolders, id: \.0) { title, items in
                Section(title) {
                    ForEach(items) { template in
                        NavigationLink(value: template) { PromptRow(template: template) }
                            .swipeActions(edge: .leading) {
                                Button("Kopieren", systemImage: "doc.on.doc") { UIPasteboard.general.string = template.body; Haptics.success() }.tint(Theme.mint)
                                Button(template.isFavorite ? "Kein Favorit" : "Favorit", systemImage: "star") { template.isFavorite.toggle() }.tint(.yellow)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Löschen", systemImage: "trash", role: .destructive) { context.delete(template) }
                                Button(template.isArchived ? "Zurückholen" : "Archivieren", systemImage: "archivebox") { template.isArchived.toggle() }.tint(Theme.warning)
                                Button("Duplizieren", systemImage: "plus.square.on.square") { PromptComposer.duplicate(template, in: context) }.tint(Theme.info)
                            }
                    }
                }
            }
        }
        .bokettaScreen()
        .searchable(text: $search, prompt: "Titel, Inhalt, Tags")
        .navigationTitle("Prompts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(action: createTemplate) { Label("Neue Vorlage", systemImage: "plus") } }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Neuer Ordner", systemImage: "folder.badge.plus") { showsFolderEditor = true }
                    Button("Importieren (JSON)", systemImage: "square.and.arrow.down") { showsImporter = true }
                    Button("Sichtbare exportieren (JSON)", systemImage: "square.and.arrow.up") { export() }
                    Toggle("Archiv anzeigen", isOn: $showsArchived)
                } label: { Label("Mehr", systemImage: "ellipsis.circle") }
            }
        }
        .navigationDestination(item: $newTemplate) { PromptEditorView(template: $0) }
        .sheet(isPresented: $showsFolderEditor) { PromptFolderEditor() }
        .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { ShareSheet(items: [$0.url]) }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let count = try PromptComposer.importJSON(try Data(contentsOf: url), in: context)
                message = "\(count) Vorlagen importiert."
            } catch {
                message = "Import fehlgeschlagen: \(error.localizedDescription)"
            }
        }
    }

    private var groupedFolders: [(String, [PromptTemplate])] {
        let grouped = Dictionary(grouping: visible) { $0.folder?.name ?? "Ohne Ordner" }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { scopeFilter = nil } label: { Chip(title: "Alle Ebenen", isSelected: scopeFilter == nil) }.buttonStyle(.plain)
                    ForEach(PromptScope.allCases) { scope in
                        Button { scopeFilter = scope } label: { Chip(title: "\(scope.levelLetter) · \(scope.displayName)", isSelected: scopeFilter == scope) }
                            .buttonStyle(.plain)
                    }
                    Button { favoritesOnly.toggle() } label: { Chip(title: "Favoriten", symbol: "star", isSelected: favoritesOnly) }.buttonStyle(.plain)
                }
                .padding(.horizontal, Theme.Spacing.page)
            }
            if !folders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { folderFilter = nil } label: { Chip(title: "Alle Ordner", symbol: "folder", isSelected: folderFilter == nil) }.buttonStyle(.plain)
                        ForEach(folders) { folder in
                            Button { folderFilter = folder.id } label: {
                                Chip(title: folder.name, symbol: folder.symbolName, colorHex: folder.colorHex, isSelected: folderFilter == folder.id)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { Button("Ordner löschen", systemImage: "trash", role: .destructive) { context.delete(folder) } }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.page)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func createTemplate() {
        let template = PromptTemplate(title: "Neue Vorlage", body: "Thema: [THEMA]\nAccount: [ACCOUNT]\n", scope: .library, purpose: .master)
        template.folder = folders.first { $0.id == folderFilter }
        context.insert(template)
        template.commitVersion(note: "Erstellt")
        newTemplate = template
    }

    private func export() {
        do {
            let data = try PromptComposer.exportJSON(visible)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("CreatorStudio-Prompts.json")
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            message = error.localizedDescription
        }
    }
}

struct PromptRow: View {
    var template: PromptTemplate

    var body: some View {
        HStack(spacing: 12) {
            SymbolTile(symbol: template.symbolName, colorHex: template.colorHex, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(template.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    if template.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow) }
                }
                HStack(spacing: 6) {
                    Badge(text: template.scope.levelLetter, color: Theme.mint)
                    Text(template.purpose.displayName).font(.caption).foregroundStyle(Theme.sub)
                    if let account = template.account { Text("· \(account.displayName)").font(.caption).foregroundStyle(Theme.sub) }
                    if let series = template.series { Text("· \(series.name)").font(.caption).foregroundStyle(Theme.sub).lineLimit(1) }
                }
            }
            Spacer()
            Text("v\(template.currentVersion)").font(.caption2.monospacedDigit()).foregroundStyle(Theme.micro)
        }
    }
}

struct PromptFolderEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var folders: [PromptFolder]
    @State private var name = ""
    @State private var colorHex = "#00674F"
    @State private var symbol = "folder"

    var body: some View {
        NavigationStack {
            Form {
                TextField("Ordnername", text: $name)
                AppearanceEditor(symbolName: $symbol, colorHex: $colorHex)
            }
            .navigationTitle("Neuer Ordner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Anlegen") {
                        context.insert(PromptFolder(name: name, colorHex: colorHex, symbolName: symbol, sortIndex: folders.count))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Editor

struct PromptEditorView: View {
    @Bindable var template: PromptTemplate
    @Environment(\.modelContext) private var context
    @Query(sort: \PromptFolder.sortIndex) private var folders: [PromptFolder]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]
    @State private var bodyAtAppear = ""
    @State private var versionNote = ""
    @State private var showsBuilder = false
    @State private var tagsText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SectionCard("Vorlage", symbol: "text.quote") {
                    TextField("Titel", text: $template.title).font(.title3.bold()).bokettaField()
                    TextField("Kurzbeschreibung", text: $template.summary, axis: .vertical).bokettaField()
                    HStack {
                        Picker("Zweck", selection: Binding(get: { template.purpose }, set: { template.purpose = $0 })) {
                            ForEach(PromptPurpose.allCases) { Label($0.displayName, systemImage: $0.symbolName).tag($0) }
                        }
                        Spacer()
                        Toggle(isOn: $template.isFavorite) { Image(systemName: template.isFavorite ? "star.fill" : "star") }.toggleStyle(.button)
                    }
                    LabeledField("Kategorie (frei wählbar)") { TextField("z. B. Recherche, Video, Caption", text: $template.categoryName).bokettaField() }
                    Picker("Ordner", selection: $template.folder) {
                        Text("Ohne Ordner").tag(PromptFolder?.none)
                        ForEach(folders) { Text($0.name).tag(Optional($0)) }
                    }
                    LabeledField("Tags (kommagetrennt)") {
                        TextField("tiktok, frankfurt, erklärvideo", text: $tagsText).textInputAutocapitalization(.never).bokettaField()
                            .onChange(of: tagsText) { _, text in
                                template.tags = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                            }
                    }
                }
                SectionCard("Ebene & Zuordnung", symbol: "square.3.layers.3d") {
                    Picker("Ebene", selection: Binding(get: { template.scope }, set: { template.scope = $0 })) {
                        ForEach(PromptScope.allCases) { Text("\($0.levelLetter) · \($0.displayName)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if template.scope == .account || template.scope == .series {
                        Picker("Account", selection: $template.account) {
                            Text("Kein Account").tag(SocialAccount?.none)
                            ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
                        }
                    }
                    if template.scope == .series {
                        Picker("Serie", selection: $template.series) {
                            Text("Keine Serie").tag(ContentSeries?.none)
                            ForEach(seriesList) { Text($0.name).tag(Optional($0)) }
                        }
                    }
                    Text("Änderungen an dieser Vorlage verändern niemals bereits gespeicherte Beitrags-Prompts (Ebene D).")
                        .font(.caption).foregroundStyle(Theme.sub)
                }
                SectionCard("Prompt", symbol: "doc.plaintext", subtitle: "Platzhalter in eckigen Klammern, z. B. [THEMA]") {
                    TextEditor(text: $template.body)
                        .font(.system(.callout, design: .monospaced))
                        .frame(minHeight: 240)
                        .scrollContentBackground(.hidden)
                        .bokettaField()
                    HStack {
                        CopyButton(text: template.body)
                        Button { showsBuilder = true } label: { Label("Im Builder verwenden", systemImage: "wand.and.stars") }
                            .buttonStyle(.boketta(.primary, compact: true))
                    }
                    placeholderList
                }
                SectionCard("Eigene Variablen", symbol: "curlybraces", subtitle: "Standardwerte gelten auf Vorlagenebene (niedrigste Priorität)") {
                    VariableEditor(template: template)
                }
                SectionCard("Empfehlungen", symbol: "lightbulb") {
                    LabeledField("Modell-Empfehlung") { TextField("z. B. Claude Opus, ChatGPT mit Websuche", text: $template.modelRecommendation).bokettaField() }
                    LabeledField("Thinking-Empfehlung") { TextField("z. B. ausführlich für Faktenprüfung", text: $template.thinkingRecommendation).bokettaField() }
                }
                SectionCard("Darstellung", symbol: "paintpalette") {
                    AppearanceEditor(symbolName: $template.symbolName, colorHex: $template.colorHex)
                }
                versions
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle(template.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsBuilder) { PromptBuilderView(post: nil, initialTemplate: template) }
        .onAppear {
            bodyAtAppear = template.body
            tagsText = template.tags.joined(separator: ", ")
        }
        .onDisappear {
            guard !template.isDeleted else { return }
            if template.body != bodyAtAppear { template.commitVersion(note: "Automatisch beim Schließen") }
            template.updatedAt = Date()
        }
    }

    private var placeholderList: some View {
        let names = template.placeholders
        let builtIn = Set(BuiltInPlaceholder.allCases.map(\.rawValue))
        let custom = Set(template.customVariables.map { PromptEngine.normalize($0.name) })
        return VStack(alignment: .leading, spacing: 6) {
            Eyebrow("Erkannte Platzhalter (\(names.count))")
            if names.isEmpty { Text("Keine Platzhalter.").font(.caption).foregroundStyle(Theme.micro) }
            ForEach(names, id: \.self) { name in
                HStack {
                    Text("[\(name)]").font(.caption.monospaced().weight(.semibold))
                    Spacer()
                    if let known = BuiltInPlaceholder(rawValue: name) {
                        Text(known.explanation).font(.caption).foregroundStyle(Theme.sub)
                    } else if custom.contains(name) {
                        Badge(text: "Eigene Variable", color: Theme.info)
                    } else if !builtIn.contains(name) {
                        Badge(text: "Wird im Builder abgefragt", color: Theme.warning)
                    }
                }
            }
            Menu {
                ForEach(BuiltInPlaceholder.allCases, id: \.self) { item in
                    Button("[\(item.rawValue)] – \(item.explanation)") { template.body += "[\(item.rawValue)]" }
                }
            } label: {
                Label("Platzhalter einfügen", systemImage: "plus.square")
            }
            .buttonStyle(.boketta(.ghost, compact: true))
        }
    }

    private var versions: some View {
        SectionCard("Versionshistorie", symbol: "clock.arrow.circlepath", subtitle: "Aktuell v\(template.currentVersion)") {
            HStack {
                TextField("Notiz zur Version (optional)", text: $versionNote).bokettaField()
                Button("Version sichern") {
                    if template.commitVersion(note: versionNote) != nil {
                        bodyAtAppear = template.body
                        versionNote = ""
                        Haptics.success()
                    }
                }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            ForEach(template.sortedVersions) { version in
                DisclosureGroup {
                    Text(version.body).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        CopyButton(text: version.body)
                        Button("Wiederherstellen") {
                            template.body = version.body
                            template.commitVersion(note: "Wiederhergestellt aus v\(version.versionNumber)")
                            bodyAtAppear = template.body
                        }
                        .buttonStyle(.boketta(.ghost, compact: true))
                    }
                } label: {
                    VStack(alignment: .leading) {
                        Text("Version \(version.versionNumber)").font(.subheadline.weight(.semibold))
                        Text("\(version.createdAt.formatted(date: .abbreviated, time: .shortened))\(version.note.isEmpty ? "" : " · \(version.note)")")
                            .font(.caption).foregroundStyle(Theme.sub)
                    }
                }
            }
        }
    }
}

struct VariableEditor: View {
    @Bindable var template: PromptTemplate
    @State private var name = ""
    @State private var defaultValue = ""
    @State private var explanation = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(template.customVariables) { variable in
                HStack {
                    VStack(alignment: .leading) {
                        Text("[\(PromptEngine.normalize(variable.name))]").font(.caption.monospaced().bold())
                        Text(variable.defaultValue.isEmpty ? "Kein Standardwert" : "Standard: \(variable.defaultValue)").font(.caption).foregroundStyle(Theme.sub)
                        if !variable.explanation.isEmpty { Text(variable.explanation).font(.caption2).foregroundStyle(Theme.micro) }
                    }
                    Spacer()
                    Button(role: .destructive) {
                        template.customVariables = template.customVariables.filter { $0.id != variable.id }
                    } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).foregroundStyle(Theme.danger)
                    .accessibilityLabel("Variable löschen")
                }
            }
            TextField("Name, z. B. HOOK_STIL", text: $name).textInputAutocapitalization(.characters).bokettaField()
            TextField("Standardwert (optional)", text: $defaultValue).bokettaField()
            TextField("Erklärung (optional)", text: $explanation).bokettaField()
            Button("Variable hinzufügen") {
                let normalized = PromptEngine.normalize(name).replacingOccurrences(of: " ", with: "_")
                guard !normalized.isEmpty else { return }
                template.customVariables = template.customVariables + [PromptVariableDefinition(name: normalized, defaultValue: defaultValue, explanation: explanation)]
                if !template.body.contains("[\(normalized)]") { template.body += "\n[\(normalized)]" }
                name = ""; defaultValue = ""; explanation = ""
            }
            .buttonStyle(.boketta(.secondary, compact: true))
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}
