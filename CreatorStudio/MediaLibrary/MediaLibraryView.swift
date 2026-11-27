import SwiftUI
import SwiftData
import PhotosUI
import AVKit
import UniformTypeIdentifiers
import QuickLook
import CreatorStudioCore

struct MediaLibraryView: View {
    @Environment(\.modelContext) private var context
    @Environment(MediaStore.self) private var store
    @Query private var settingsList: [AppSettings]
    @Query(sort: \MediaAsset.importedAt, order: .reverse) private var assets: [MediaAsset]
    @State private var search = ""
    @State private var kindFilter: MediaKind?
    @State private var sort: SortOrder = .newest
    @State private var favoritesOnly = false
    @State private var showDuplicatesOnly = false
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showsFileImporter = false
    @State private var message: String?
    @State private var isImporting = false
    @State private var confirmDelete = false
    @State private var shareURLs: [URL] = []

    enum SortOrder: String, CaseIterable, Identifiable {
        case newest, oldest, largest, name
        var id: String { rawValue }
        var title: String {
            switch self {
            case .newest: return "Neueste"
            case .oldest: return "Älteste"
            case .largest: return "Größte"
            case .name: return "Name"
            }
        }
    }

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }

    private var duplicateHashes: Set<String> {
        let counts = Dictionary(grouping: assets.filter { !$0.contentHash.isEmpty }, by: \.contentHash).filter { $0.value.count > 1 }
        return Set(counts.keys)
    }

    private var visible: [MediaAsset] {
        let dupes = duplicateHashes
        let list = assets.filter { asset in
            (kindFilter == nil || asset.kind == kindFilter) && (!favoritesOnly || asset.isFavorite)
                && (!showDuplicatesOnly || dupes.contains(asset.contentHash))
                && (filter.accountIDs.isEmpty || asset.account.map { filter.accountIDs.contains($0.id) } ?? filter.includeUnassigned)
                && (search.isEmpty || asset.fileName.localizedCaseInsensitiveContains(search) || asset.tags.contains { $0.localizedCaseInsensitiveContains(search) }
                    || asset.categoryName.localizedCaseInsensitiveContains(search) || asset.sourceURLString.localizedCaseInsensitiveContains(search))
        }
        switch sort {
        case .newest: return list.sorted { $0.importedAt > $1.importedAt }
        case .oldest: return list.sorted { $0.importedAt < $1.importedAt }
        case .largest: return list.sorted { $0.byteSize > $1.byteSize }
        case .name: return list.sorted { $0.fileName.localizedCompare($1.fileName) == .orderedAscending }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header.pageWidth()
                if let settings = settingsList.first { ContentFilterBar(filter: settings.globalFilterBinding, showsFormats: false) }
                filters.pageWidth()
                if let message { NoticeBanner(text: message).pageWidth() }
                if isImporting { LoadingStateView(message: "Importiere und prüfe Dateien …").pageWidth() }
                if visible.isEmpty {
                    EmptyStateView(symbol: "photo.on.rectangle.angled", title: "Keine Medien", message: "Importiere Videos, Bilder oder Audio aus Fotos oder Dateien – oder lade sie im Downloader herunter.")
                        .glassCard().pageWidth()
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 14) {
                    ForEach(visible) { asset in
                        if selecting {
                            Button { toggle(asset) } label: { MediaTile(asset: asset, isSelected: selection.contains(asset.id)) }.buttonStyle(.plain)
                        } else {
                            NavigationLink(value: asset) { MediaTile(asset: asset) }.buttonStyle(.plain)
                                .contextMenu {
                                    Button(asset.isFavorite ? "Favorit entfernen" : "Favorit", systemImage: "star") { asset.isFavorite.toggle() }
                                    ShareLink(item: store.url(for: asset)) { Label("Teilen", systemImage: "square.and.arrow.up") }
                                    Button("Löschen", systemImage: "trash", role: .destructive) { store.delete(asset, context: context) }
                                }
                        }
                    }
                }
                .pageWidth()
            }
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .searchable(text: $search, prompt: "Dateiname, Tags, Quelle")
        .navigationTitle("Medien")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 20, matching: .any(of: [.videos, .images])) {
                        Label("Aus Fotos importieren", systemImage: "photo.on.rectangle")
                    }
                    Button("Aus Dateien importieren", systemImage: "folder") { showsFileImporter = true }
                } label: { Label("Importieren", systemImage: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(selecting ? "Fertig" : "Auswählen") { selecting.toggle(); selection = [] }
            }
            if selecting && !selection.isEmpty {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { shareSelection() } label: { Label("Teilen", systemImage: "square.and.arrow.up") }
                    Spacer()
                    Button { Task { await exportSelectionToPhotos() } } label: { Label("Fotos", systemImage: "photo.badge.arrow.down") }
                    Spacer()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Löschen", systemImage: "trash") }
                }
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                isImporting = true
                let outcome = await MediaImporter.importPhotos(items, store: store, context: context)
                message = outcome.message
                isImporting = false
                photoItems = []
            }
        }
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.movie, .audio, .image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                isImporting = true
                let outcome = await MediaImporter.importFiles(urls, store: store, context: context)
                message = outcome.message
                isImporting = false
            }
        }
        .confirmationDialog("\(selection.count) Dateien löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                for asset in assets where selection.contains(asset.id) { store.delete(asset, context: context) }
                selection = []
            }
        } message: {
            Text("Die Dateien werden aus der App entfernt. Bereits in Fotos oder Dateien exportierte Kopien bleiben erhalten.")
        }
        .sheet(isPresented: Binding(get: { !shareURLs.isEmpty }, set: { if !$0 { shareURLs = [] } })) { ShareSheet(items: shareURLs) }
    }

    private var header: some View {
        let summary = store.storageSummary(assets: assets)
        return VStack(alignment: .leading, spacing: 10) {
            PageHeader(eyebrow: "Medienbibliothek", title: "Dein Material.", subtitle: "Originale, Downloads und Exporte – lokal auf diesem Gerät.")
            HStack(spacing: 10) {
                StatTile(value: "\(assets.count)", label: "Dateien")
                StatTile(value: CoreFormat.bytes(summary.totalBytes), label: "Belegt")
                StatTile(value: "\(duplicateHashes.count)", label: "Duplikat-Gruppen", tint: duplicateHashes.isEmpty ? Theme.ink : Theme.warning)
                if summary.missingFiles > 0 { StatTile(value: "\(summary.missingFiles)", label: "Fehlende Dateien", tint: Theme.danger) }
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { kindFilter = nil } label: { Chip(title: "Alle", isSelected: kindFilter == nil) }.buttonStyle(.plain)
                ForEach([MediaKind.video, .image, .audio, .thumbnail]) { kind in
                    Button { kindFilter = kind } label: { Chip(title: kind.displayName, symbol: kind.symbolName, isSelected: kindFilter == kind) }.buttonStyle(.plain)
                }
                Button { favoritesOnly.toggle() } label: { Chip(title: "Favoriten", symbol: "star", isSelected: favoritesOnly) }.buttonStyle(.plain)
                Button { showDuplicatesOnly.toggle() } label: { Chip(title: "Duplikate", symbol: "doc.on.doc", isSelected: showDuplicatesOnly) }.buttonStyle(.plain)
                Menu {
                    Picker("Sortierung", selection: $sort) { ForEach(SortOrder.allCases) { Text($0.title).tag($0) } }
                } label: { Chip(title: "Sortierung: \(sort.title)", symbol: "arrow.up.arrow.down") }
            }
        }
    }

    private func toggle(_ asset: MediaAsset) {
        if selection.contains(asset.id) { selection.remove(asset.id) } else { selection.insert(asset.id) }
        Haptics.selection()
    }

    private func shareSelection() {
        shareURLs = assets.filter { selection.contains($0.id) && store.fileExists($0) }.map { store.url(for: $0) }
    }

    private func exportSelectionToPhotos() async {
        var ok = 0
        var failed: [String] = []
        for asset in assets where selection.contains(asset.id) {
            do { try await PhotoLibraryExporter.save(store.url(for: asset), kind: asset.kind); ok += 1 }
            catch { failed.append("\(asset.fileName): \(error.localizedDescription)") }
        }
        message = "\(ok) in Fotos gespeichert" + (failed.isEmpty ? "." : " · Fehler: " + failed.joined(separator: "; "))
    }
}

// MARK: - Detail

struct MediaDetailView: View {
    @Bindable var asset: MediaAsset
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(MediaStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentPost.updatedAt, order: .reverse) private var posts: [ContentPost]
    @State private var player: AVPlayer?
    @State private var exportMessage: String?
    @State private var exportError: String?
    @State private var filesExportURL: URL?
    @State private var quickLookURL: URL?
    @State private var tagsText = ""
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                preview
                actions
                metadata
                assignment
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle(asset.fileName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            tagsText = asset.tags.joined(separator: ", ")
            if asset.kind == .video || asset.kind == .audio, store.fileExists(asset) { player = AVPlayer(url: store.url(for: asset)) }
        }
        .onDisappear { player?.pause() }
        .sheet(item: Binding(get: { filesExportURL.map(ShareItem.init) }, set: { filesExportURL = $0?.url })) { item in
            DocumentExporter(urls: [item.url]) { ok in
                if ok { exportMessage = "In Dateien gespeichert." }
                filesExportURL = nil
            }
        }
        .quickLookPreview($quickLookURL)
        .confirmationDialog("Datei löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { store.delete(asset, context: context); dismiss() }
        } message: { Text("Die Datei wird aus Creator Studio entfernt. Das Original in Fotos/Dateien bleibt unberührt.") }
    }

    @ViewBuilder
    private var preview: some View {
        if !store.fileExists(asset) {
            ErrorBanner(title: "Datei fehlt", message: "Die Datei unter \(asset.relativePath) existiert nicht mehr. Metadaten bleiben erhalten; du kannst den Eintrag löschen.")
        } else {
            switch asset.kind {
            case .video, .audio:
                VideoPlayer(player: player)
                    .frame(height: asset.kind == .audio ? 80 : 360)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            default:
                MediaThumbnailView(asset: asset)
                    .frame(maxWidth: .infinity, minHeight: 240, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .onTapGesture { quickLookURL = store.url(for: asset) }
            }
        }
    }

    private var actions: some View {
        SectionCard("Export & Weiterverarbeitung", symbol: "square.and.arrow.up") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                Button { Task { await saveToPhotos() } } label: { Label("In Fotos", systemImage: "photo.badge.arrow.down").frame(maxWidth: .infinity) }
                    .buttonStyle(.boketta(.primary, fullWidth: true))
                Button { filesExportURL = store.url(for: asset) } label: { Label("In Dateien", systemImage: "folder").frame(maxWidth: .infinity) }
                    .buttonStyle(.boketta(.secondary, fullWidth: true))
                ShareLink(item: store.url(for: asset)) { Label("Teilen", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.boketta(.secondary, fullWidth: true))
                if asset.kind == .video || asset.kind == .audio {
                    Button { router.openVideoTools(assetID: asset.id) } label: { Label("Bearbeiten", systemImage: "wand.and.rays").frame(maxWidth: .infinity) }
                        .buttonStyle(.boketta(.secondary, fullWidth: true))
                }
                Button { quickLookURL = store.url(for: asset) } label: { Label("Vorschau", systemImage: "eye").frame(maxWidth: .infinity) }
                    .buttonStyle(.boketta(.secondary, fullWidth: true))
                Button(role: .destructive) { confirmDelete = true } label: { Label("Löschen", systemImage: "trash").frame(maxWidth: .infinity) }
                    .buttonStyle(.boketta(.destructive, fullWidth: true))
            }
            .disabled(!store.fileExists(asset))
            if let exportMessage { NoticeBanner(text: exportMessage, symbol: "checkmark.circle") }
            if let exportError { ErrorBanner(message: exportError) }
        }
    }

    private var metadata: some View {
        SectionCard("Details", symbol: "info.circle") {
            info("Dateiname", asset.fileName)
            info("Größe", CoreFormat.bytes(asset.byteSize))
            if let d = asset.durationSeconds { info("Dauer", CoreFormat.duration(d)) }
            if let r = asset.resolutionLabel { info("Auflösung", r) }
            info("Format", asset.fileExtension.uppercased() + (asset.videoCodec.isEmpty ? "" : " · \(asset.videoCodec)"))
            info("Herkunft", asset.origin.displayName + (asset.isOriginal ? " · Original" : " · bearbeitete Kopie"))
            if let created = asset.fileCreatedAt { info("Erstellt", created.formatted(date: .abbreviated, time: .shortened)) }
            info("Importiert", asset.importedAt.formatted(date: .abbreviated, time: .shortened))
            if !asset.sourceURLString.isEmpty { info("Quelle", asset.sourceURLString) }
            if !asset.rightsNote.isEmpty { info("Rechtegrundlage", asset.rightsNote) }
            if !asset.contentHash.isEmpty { info("SHA-256", String(asset.contentHash.prefix(16)) + "…") }
        }
    }

    private func info(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label).frame(width: 110, alignment: .leading)
            Text(value).font(.subheadline).foregroundStyle(Theme.ink).textSelection(.enabled)
            Spacer()
        }
    }

    private var assignment: some View {
        SectionCard("Zuordnung & Organisation", symbol: "tag") {
            Picker("Account", selection: $asset.account) {
                Text("Kein Account").tag(SocialAccount?.none)
                ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
            }
            Picker("Beitrag", selection: $asset.post) {
                Text("Kein Beitrag").tag(ContentPost?.none)
                ForEach(posts.filter { !$0.isArchived }.prefix(100)) { Text($0.displayTitle).tag(Optional($0)) }
            }
            LabeledField("Kategorie") { TextField("z. B. B-Roll, Interview", text: $asset.categoryName).bokettaField() }
            LabeledField("Tags (kommagetrennt)") {
                TextField("frankfurt, skyline", text: $tagsText).textInputAutocapitalization(.never).bokettaField()
                    .onChange(of: tagsText) { _, text in asset.tags = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
            }
            Toggle("Favorit", isOn: $asset.isFavorite)
            LabeledField("Notizen") { TextField("Notizen", text: $asset.notes, axis: .vertical).bokettaField() }
        }
    }

    private func saveToPhotos() async {
        exportMessage = nil
        exportError = nil
        do {
            try await PhotoLibraryExporter.save(store.url(for: asset), kind: asset.kind)
            exportMessage = "In Fotos gespeichert – Originaldatei ohne Neukodierung."
            ActivityLog.add(.processed, title: "Export in Fotos", detail: asset.fileName, relatedID: asset.id, in: context)
            Haptics.success()
        } catch {
            exportError = error.localizedDescription
        }
    }
}
