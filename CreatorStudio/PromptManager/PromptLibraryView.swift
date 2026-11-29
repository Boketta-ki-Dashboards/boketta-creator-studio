import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit
import CreatorStudioCore

/// Personal prompt library (0.3): your own templates – name, text, copy. Levels, variables,
/// versions and recommendations still exist, but only under "Erweitert" in a template.
struct PromptLibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PromptTemplate.updatedAt, order: .reverse) private var templates: [PromptTemplate]
    @Query(sort: \PromptFolder.sortIndex) private var folders: [PromptFolder]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @State private var search = ""
    @State private var folderFilter: UUID?
    @State private var formatFilter: UUID?
    @State private var favoritesOnly = false
    @State private var showsArchived = false
    @State private var showsSamples = false
    @State private var newTemplate: PromptTemplate?
    @State private var showsFolderEditor = false
    @State private var showsImporter = false
    @State private var exportURL: URL?
    @State private var message: String?
    @State private var pendingDelete: PromptTemplate?

    private var visible: [PromptTemplate] {
        templates.filter { t in
            t.isArchived == showsArchived
                && (showsSamples || !t.isSample)
                && (folderFilter == nil || t.folder?.id == folderFilter)
                && (formatFilter == nil || t.formatID == formatFilter)
                && (!favoritesOnly || t.isFavorite)
                && (search.isEmpty || t.title.localizedCaseInsensitiveContains(search) || t.body.localizedCaseInsensitiveContains(search)
                    || t.categoryName.localizedCaseInsensitiveContains(search))
        }
        .sorted { ($0.isFavorite ? 0 : 1, $0.updatedAt.timeIntervalSince1970 * -1) < ($1.isFavorite ? 0 : 1, $1.updatedAt.timeIntervalSince1970 * -1) }
    }

    private var hiddenSamples: Int { templates.filter { $0.isSample && !$0.isArchived }.count }
    private var usedFormats: [ContentFormat] {
        let ids = Set(templates.compactMap(\.formatID))
        return formats.filter { ids.contains($0.id) }
    }

    var body: some View {
        List {
            Section {
                PageHeader(eyebrow: "Prompt-Bibliothek", title: "Meine Prompts.", accent: nil,
                           subtitle: "Eigene Vorlagen speichern, mit einem Tipp kopieren oder in einen Beitrag übernehmen.")
                    .listRowBackground(Color.clear)
                filters.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                if let message { NoticeBanner(text: message).listRowBackground(Color.clear) }
            }
            if visible.isEmpty {
                EmptyStateView(symbol: "text.quote", title: templates.isEmpty || (hiddenSamples == templates.count) ? "Noch keine eigenen Vorlagen" : "Keine Treffer",
                               message: "Tipp: Lass dir in ChatGPT oder Claude eine Vorlage erstellen und füge sie hier ein – fertig.",
                               actionTitle: "Neue Vorlage", action: createTemplate)
                    .listRowBackground(Color.clear)
            }
            ForEach(visible) { template in
                NavigationLink(value: template) { SimplePromptRow(template: template) }
                    .swipeActions(edge: .leading) {
                        Button("Kopieren", systemImage: "doc.on.doc") { copy(template) }.tint(Theme.mint)
                        Button(template.isFavorite ? "Kein Favorit" : "Favorit", systemImage: "star") { template.isFavorite.toggle() }.tint(.yellow)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Löschen", systemImage: "trash", role: .destructive) { pendingDelete = template }
                        Button(template.isArchived ? "Zurückholen" : "Archivieren", systemImage: "archivebox") { template.isArchived.toggle() }.tint(Theme.warning)
                        Button("Duplizieren", systemImage: "plus.square.on.square") { PromptComposer.duplicate(template, in: context) }.tint(Theme.info)
                    }
            }
            if hiddenSamples > 0 && !showsSamples {
                Button("\(hiddenSamples) ausgeblendete Beispielvorlage(n) anzeigen") { showsSamples = true }
                    .font(.footnote).listRowBackground(Color.clear)
            }
        }
        .bokettaScreen()
        .searchable(text: $search, prompt: "Name oder Inhalt")
        .navigationTitle("Prompts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(action: createTemplate) { Label("Neue Vorlage", systemImage: "plus") } }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Neuer Ordner", systemImage: "folder.badge.plus") { showsFolderEditor = true }
                    Toggle("Beispielvorlagen anzeigen", isOn: $showsSamples)
                    Button("Beispielvorlagen hinzufügen", systemImage: "sparkles.rectangle.stack") {
                        Seeder.addSampleTemplates(context: context)
                        showsSamples = true
                    }
                    Toggle("Archiv anzeigen", isOn: $showsArchived)
                    Divider()
                    Button("Importieren (JSON)", systemImage: "square.and.arrow.down") { showsImporter = true }
                    Button("Sichtbare exportieren (JSON)", systemImage: "square.and.arrow.up") { export() }
                } label: { Label("Mehr", systemImage: "ellipsis.circle") }
            }
        }
        .navigationDestination(item: $newTemplate) { SimplePromptEditorView(template: $0) }
        .sheet(isPresented: $showsFolderEditor) { PromptFolderEditor() }
        .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { ShareSheet(items: [$0.url]) }
        .confirmationDialog("Vorlage löschen?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                if let pendingDelete { context.delete(pendingDelete) }
                pendingDelete = nil
            }
        } message: {
            Text("Bereits in Beiträgen gespeicherte Prompts bleiben unverändert.")
        }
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

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button { favoritesOnly = false; folderFilter = nil; formatFilter = nil } label: {
                    Chip(title: "Alle", isSelected: !favoritesOnly && folderFilter == nil && formatFilter == nil)
                }.buttonStyle(.plain)
                Button { favoritesOnly.toggle() } label: { Chip(title: "Favoriten", symbol: "star", isSelected: favoritesOnly) }.buttonStyle(.plain)
                ForEach(folders) { folder in
                    Button { folderFilter = folderFilter == folder.id ? nil : folder.id } label: {
                        Chip(title: folder.name, symbol: folder.symbolName, colorHex: folder.colorHex, isSelected: folderFilter == folder.id)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Ordner löschen", systemImage: "trash", role: .destructive) { context.delete(folder) } }
                }
                ForEach(usedFormats) { format in
                    Button { formatFilter = formatFilter == format.id ? nil : format.id } label: {
                        Chip(title: format.name, symbol: format.symbolName, isSelected: formatFilter == format.id)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func copy(_ template: PromptTemplate) {
        UIPasteboard.general.string = template.body
        template.usageCount += 1
        Haptics.success()
        message = "„\(template.title)“ kopiert"
    }

    private func createTemplate() {
        let template = PromptTemplate(title: "", body: "", scope: .library, purpose: .master)
        template.folder = folders.first { $0.id == folderFilter }
        template.formatID = formatFilter
        context.insert(template)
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

struct SimplePromptRow: View {
    var template: PromptTemplate
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolTile(symbol: template.symbolName, colorHex: template.colorHex, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(template.title.isEmpty ? "Ohne Namen" : template.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    if template.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow) }
                    if template.isSample { Badge(text: "Beispiel", color: Theme.sub) }
                }
                Text(template.body.isEmpty ? "Noch kein Text" : template.body).font(.caption).foregroundStyle(Theme.sub).lineLimit(2)
                if let account = template.account { Text(account.displayName).font(.caption2).foregroundStyle(Theme.micro) }
            }
            Spacer(minLength: 4)
            Button {
                UIPasteboard.general.string = template.body
                template.usageCount += 1
                Haptics.success()
                withAnimation { copied = true }
                Task { try? await Task.sleep(for: .seconds(1.4)); withAnimation { copied = false } }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 34, height: 34)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.mint)
            .accessibilityLabel(copied ? "Kopiert" : "Prompt kopieren")
            .disabled(template.body.isEmpty)
        }
        .padding(.vertical, 2)
    }
}

/// Default editor: name, text, optional assignments. Saving a changed text records a version,
/// so prompts already stored in posts never change.
struct SimplePromptEditorView: View {
    @Bindable var template: PromptTemplate
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \PromptFolder.sortIndex) private var folders: [PromptFolder]
    @State private var showsFullscreen = false
    @State private var showsAdvanced = false
    @State private var showsAppearance = false
    @State private var savedNote: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    TextField("Name der Vorlage", text: $template.title).font(.title3.weight(.semibold))
                    Button { template.isFavorite.toggle() } label: { Image(systemName: template.isFavorite ? "star.fill" : "star") }
                        .foregroundStyle(.yellow).accessibilityLabel("Favorit")
                }
                .bokettaField()

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Label("Prompt", systemImage: "text.quote").font(.headline).foregroundStyle(Theme.ink)
                        Spacer()
                        Button {
                            if let pasted = UIPasteboard.general.string { template.body = template.body.isEmpty ? pasted : template.body + "\n" + pasted }
                        } label: { Image(systemName: "doc.on.clipboard") }
                            .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Einfügen")
                        CopyButton(text: template.body, label: "Prompt kopieren", compact: true)
                        Button { showsFullscreen = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                            .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Vollbild")
                    }
                    TextEditor(text: $template.body)
                        .frame(minHeight: 320)
                        .scrollContentBackground(.hidden)
                        .bokettaField()
                    Text("\(template.body.count.formatted()) Zeichen · Platzhalter sind optional").font(.caption).foregroundStyle(Theme.sub)
                }
                .glassCard(padding: 14)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Optional zuordnen").font(.headline).foregroundStyle(Theme.ink)
                    FlowLayout(spacing: 8) {
                        Menu {
                            Picker("Account", selection: Binding(get: { template.account?.id }, set: { id in template.account = accounts.first { $0.id == id } })) {
                                Text("Kein Account").tag(UUID?.none)
                                ForEach(accounts.filter { !$0.isArchived }) { Text($0.displayName).tag(Optional($0.id)) }
                            }
                        } label: { Chip(title: template.account?.displayName ?? "Account", symbol: "person.crop.circle", isSelected: template.account != nil) }
                        Menu {
                            Picker("Format", selection: $template.formatID) {
                                Text("Kein Format").tag(UUID?.none)
                                ForEach(formats.filter { !$0.isArchived }) { Label($0.name, systemImage: $0.symbolName).tag(Optional($0.id)) }
                            }
                        } label: {
                            let format = formats.first { $0.id == template.formatID }
                            Chip(title: format?.name ?? "Format", symbol: format?.symbolName ?? "film", isSelected: format != nil)
                        }
                        Menu {
                            Picker("Serie", selection: Binding(get: { template.series?.id }, set: { id in template.series = seriesList.first { $0.id == id } })) {
                                Text("Keine Serie").tag(UUID?.none)
                                ForEach(seriesList.filter { !$0.isArchived }) { Text($0.name).tag(Optional($0.id)) }
                            }
                        } label: { Chip(title: template.series?.name ?? "Serie", symbol: "square.stack.3d.up", isSelected: template.series != nil) }
                        Menu {
                            Picker("Kategorie", selection: Binding(get: { template.categoryID }, set: { id in
                                template.categoryID = id
                                template.categoryName = categories.first { $0.id == id }?.name ?? ""
                            })) {
                                Text("Keine Kategorie").tag(UUID?.none)
                                ForEach(categories.filter { !$0.isArchived }) { Text($0.name).tag(Optional($0.id)) }
                            }
                        } label: {
                            Chip(title: categories.first { $0.id == template.categoryID }?.name ?? "Kategorie", symbol: "tag", isSelected: template.categoryID != nil)
                        }
                        Menu {
                            Picker("Ordner", selection: Binding(get: { template.folder?.id }, set: { id in template.folder = folders.first { $0.id == id } })) {
                                Text("Ohne Ordner").tag(UUID?.none)
                                ForEach(folders) { Label($0.name, systemImage: $0.symbolName).tag(Optional($0.id)) }
                            }
                        } label: { Chip(title: template.folder?.name ?? "Ordner", symbol: "folder", isSelected: template.folder != nil) }
                    }
                    DisclosureGroup("Farbe & Symbol", isExpanded: $showsAppearance) {
                        AppearanceEditor(symbolName: $template.symbolName, colorHex: $template.colorHex).padding(.top, 8)
                    }
                    .tint(Theme.mint)
                }
                .glassCard()

                Button { showsAdvanced = true } label: {
                    Label("Erweitert: Ebenen, Variablen, Versionen, Prompt-Builder", systemImage: "slider.horizontal.below.square.filled.and.square")
                        .font(.subheadline)
                }
                .buttonStyle(.boketta(.ghost))
                if let savedNote { NoticeBanner(text: savedNote, symbol: "checkmark.circle") }
            }
            .pageWidth(820)
            .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .bokettaScreen()
        .navigationTitle(template.title.isEmpty ? "Neue Vorlage" : template.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Speichern") { save(); savedNote = "Gespeichert (Version \(template.currentVersion))" }
            }
        }
        .navigationDestination(isPresented: $showsAdvanced) { PromptEditorView(template: template) }
        .fullScreenCover(isPresented: $showsFullscreen) { FullscreenTextEditor(title: "Prompt", text: $template.body, limit: nil) }
        .onDisappear { save() }
    }

    private func save() {
        if template.title.trimmingCharacters(in: .whitespaces).isEmpty {
            if template.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Nothing entered: discard the empty draft instead of leaving "Ohne Namen" behind.
                if template.versions?.isEmpty ?? true { context.delete(template) }
                try? context.save()
                return
            }
            template.title = String(template.body.split(separator: "\n").first ?? "Vorlage").prefix(60).trimmingCharacters(in: .whitespaces)
        }
        template.isSample = false
        template.updatedAt = Date()
        template.commitVersion(note: "Gespeichert")
        try? context.save()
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
