import SwiftUI
import SwiftData
import PhotosUI
import AVKit
import UniformTypeIdentifiers
import CreatorStudioCore

// MARK: - Shared text panel

/// Large text area with paste / copy / full screen in the top-right corner.
struct EditorTextPanel<Footer: View>: View {
    var title: String
    var symbol: String
    var placeholder: String
    @Binding var text: String
    var onFullscreen: () -> Void
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(title, systemImage: symbol).font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                        text = text.isEmpty ? pasted : text + "\n" + pasted
                        Haptics.tap()
                    }
                } label: { Image(systemName: "doc.on.clipboard") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                    .accessibilityLabel("Aus Zwischenablage einfügen")
                CopyButton(text: text, label: "\(title) kopieren", compact: true)
                Button(action: onFullscreen) { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                    .accessibilityLabel("Vollbild")
            }
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder).font(.body).foregroundStyle(Theme.micro).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.hidden)
            }
            .frame(maxHeight: .infinity)
            .bokettaField()
            footer()
        }
        .glassCard(padding: 14)
        .padding(.horizontal, 1)
    }
}

/// Full-screen editor for long prompts and captions – same text binding, nothing gets lost.
struct FullscreenTextEditor: View {
    var title: String
    @Binding var text: String
    var limit: Int?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $text)
                    .font(.body)
                    .focused($focused)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, 12)
                CharacterCountBar(text: text, limit: limit)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.bar)
            }
            .background(BokettaBackground())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
                ToolbarItemGroup(placement: .topBarLeading) {
                    CopyButton(text: text, compact: true)
                    Button {
                        if let pasted = UIPasteboard.general.string { text = text.isEmpty ? pasted : text + "\n" + pasted }
                    } label: { Image(systemName: "doc.on.clipboard") }
                        .accessibilityLabel("Einfügen")
                }
            }
            .onAppear { focused = true }
        }
    }
}

/// Counter that stays cheap for 40 000 characters (one grapheme pass, no regex per keystroke).
struct CharacterCountBar: View {
    var text: String
    var limit: Int?

    var body: some View {
        let evaluation = CaptionBudget.evaluate(text, limit: limit ?? 0)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                if let limit, limit > 0 {
                    Text("\(evaluation.characters.formatted()) / \(limit.formatted()) Zeichen")
                        .font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(color(evaluation.state))
                } else {
                    Text("\(evaluation.characters.formatted()) Zeichen").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.sub)
                }
                Spacer()
                if case .exceeded(let by) = evaluation.state {
                    Text("+\(by.formatted()) über dem Limit").font(.caption.weight(.semibold)).foregroundStyle(Theme.danger)
                } else if case .nearLimit(let remaining) = evaluation.state {
                    Text("noch \(remaining.formatted())").font(.caption).foregroundStyle(Theme.warning)
                }
            }
            if let limit, limit > 0 {
                BokettaProgressBar(value: evaluation.fraction, tint: color(evaluation.state))
            }
            if evaluation.exceedsInternalCapacity {
                Text("Sehr langer Text (über \(CaptionBudget.internalCapacity.formatted()) Zeichen) – wird vollständig gespeichert, aber prüfe die Plattformgrenzen.")
                    .font(.caption2).foregroundStyle(Theme.warning)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func color(_ state: CaptionLimitState) -> Color {
        switch state {
        case .ok: return Theme.mint
        case .nearLimit: return Theme.warning
        case .exceeded: return Theme.danger
        }
    }
}

// MARK: - Masterprompt

struct PromptPanel: View {
    @Bindable var model: PostEditorModel
    @State private var showsFullscreen = false
    @State private var showsTemplates = false

    var body: some View {
        EditorTextPanel(title: "Masterprompt", symbol: "text.quote",
                        placeholder: "Fertigen Prompt aus ChatGPT oder Claude einfügen – keine Variablen, keine Vorlage nötig.",
                        text: $model.masterPrompt, onFullscreen: { showsFullscreen = true }) {
            HStack(spacing: 8) {
                Text("\(model.masterPrompt.count.formatted()) Zeichen").font(.caption.monospacedDigit()).foregroundStyle(Theme.sub)
                Spacer()
                Button { showsTemplates = true } label: { Label("Vorlage", systemImage: "square.stack") }
                    .buttonStyle(.boketta(.ghost, compact: true))
                Menu {
                    Button("In ChatGPT weiterbearbeiten", systemImage: "bubble.left.and.text.bubble.right") { openAssistant(.chatGPT) }
                    Button("In Claude weiterbearbeiten", systemImage: "sparkles") { openAssistant(.claude) }
                } label: {
                    Label("Weiter in …", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(.boketta(.ghost, compact: true))
                .disabled(model.masterPrompt.isEmpty)
            }
        }
        .fullScreenCover(isPresented: $showsFullscreen) {
            FullscreenTextEditor(title: "Masterprompt", text: $model.masterPrompt, limit: nil)
        }
        .sheet(isPresented: $showsTemplates) {
            TemplatePickerSheet { model.insertTemplate($0) }
        }
    }

    enum Assistant { case chatGPT, claude }

    /// Copies the prompt and opens the app (or website). No automatic input – there is no
    /// officially supported interface for that.
    private func openAssistant(_ assistant: Assistant) {
        UIPasteboard.general.string = model.masterPrompt
        Haptics.success()
        model.toast = "Prompt kopiert – in \(assistant == .chatGPT ? "ChatGPT" : "Claude") einfügen"
        let candidates: [String] = assistant == .chatGPT ? ["chatgpt://", "https://chatgpt.com/"] : ["claude://", "https://claude.ai/new"]
        for candidate in candidates {
            guard let url = URL(string: candidate) else { continue }
            if url.scheme == "https" || UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
        }
    }
}

struct TemplatePickerSheet: View {
    var onPick: (PromptTemplate) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<PromptTemplate> { !$0.isArchived }, sort: \PromptTemplate.updatedAt, order: .reverse)
    private var templates: [PromptTemplate]
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                let visible = templates.filter { !$0.isSample || !search.isEmpty }
                    .filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.body.localizedCaseInsensitiveContains(search) }
                if visible.isEmpty {
                    Text("Noch keine eigenen Vorlagen. Lege sie unter Content → Prompts an.").foregroundStyle(Theme.sub)
                }
                ForEach(visible) { template in
                    Button {
                        onPick(template)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(template.title).font(.headline).foregroundStyle(Theme.ink)
                            Text(template.body).font(.caption).foregroundStyle(Theme.sub).lineLimit(2)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .searchable(text: $search)
            .navigationTitle("Vorlage einfügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }
}

// MARK: - Caption

struct CaptionPanel: View {
    @Bindable var model: PostEditorModel
    var accounts: [SocialAccount]
    @Query private var settingsList: [AppSettings]
    @State private var showsFullscreen = false
    @State private var hashtagCount = 0

    private var account: SocialAccount? { accounts.first { $0.id == model.accountID } }

    /// Account limit if set; for TikTok the editable planning limit (default 4 000); else the platform default.
    private var limit: Int {
        if let account, account.captionLimit > 0 { return account.captionLimit }
        if account == nil || account?.platform == .tiktok { return settingsList.first?.tiktokPlanningCaptionLimit ?? CaptionBudget.defaultTikTokPlanningLimit }
        return account?.platform.defaultCaptionLimit ?? CaptionBudget.defaultTikTokPlanningLimit
    }

    var body: some View {
        EditorTextPanel(title: "Caption", symbol: "text.bubble",
                        placeholder: "Komplette Caption inklusive Hashtags einfügen – wird nie gekürzt.",
                        text: $model.caption, onFullscreen: { showsFullscreen = true }) {
            VStack(alignment: .leading, spacing: 6) {
                CharacterCountBar(text: model.caption, limit: limit)
                HStack {
                    Text("\(hashtagCount) Hashtags · Limit für \(account?.displayName ?? "TikTok-Planung")")
                        .font(.caption2).foregroundStyle(Theme.micro)
                    Spacer()
                    if let template = account?.captionTemplate, !template.isEmpty, model.caption.isEmpty {
                        Button("Account-Vorlage") { model.caption = template }
                            .font(.caption.weight(.semibold))
                    }
                }
            }
        }
        // Hashtag analysis (regex) is debounced so long captions never slow down typing.
        .task(id: model.caption) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            hashtagCount = CaptionAnalyzer.analyze(model.caption).hashtagCount
        }
        .fullScreenCover(isPresented: $showsFullscreen) {
            FullscreenTextEditor(title: "Caption", text: $model.caption, limit: limit)
        }
    }
}

// MARK: - Media

struct MediaPanel: View {
    @Bindable var model: PostEditorModel
    @Environment(MediaStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var replaceItems: [PhotosPickerItem] = []
    @State private var replaceTarget: UUID?
    @State private var showsReplacePicker = false
    @State private var showsFiles = false
    @State private var showsLibrary = false
    @State private var previewIndex: Int?

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let assets = model.mediaAssets
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(assets.isEmpty ? "Medien" : "\(assets.count) \(assets.allSatisfy { $0.kind != .video } ? "Bild(er)" : "Datei(en)")",
                      systemImage: "photo.stack")
                    .font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                addMenu
            }
            if assets.isEmpty {
                emptyState
            } else if assets.count == 1, let video = assets.first, video.kind == .video {
                VideoMediaCard(asset: video, onPreview: { previewIndex = 0 }, onReplace: { replace(video.id) },
                               onRemove: { model.remove(video.id) }, onEdit: { router.openVideoTools(assetID: video.id) })
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(Array(assets.enumerated()), id: \.element.id) { index, asset in
                            SlideTile(asset: asset, number: index + 1)
                                .onTapGesture { previewIndex = index }
                                .draggable(asset.id.uuidString) {
                                    MediaThumbnailView(asset: asset, size: 80).clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .dropDestination(for: String.self) { items, _ in
                                    guard let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                                    withAnimation(.snappy) { model.move(id: dragged, before: asset.id) }
                                    return true
                                }
                                .contextMenu {
                                    Button("Vorschau", systemImage: "eye") { previewIndex = index }
                                    if index > 0 { Button("Nach vorne", systemImage: "arrow.left") { model.move(from: index, to: index - 1) } }
                                    if index < assets.count - 1 { Button("Nach hinten", systemImage: "arrow.right") { model.move(from: index, to: index + 1) } }
                                    Button("Ersetzen", systemImage: "arrow.triangle.2.circlepath") { replace(asset.id) }
                                    if asset.kind == .video {
                                        Button("Bearbeiten", systemImage: "wand.and.rays") { router.openVideoTools(assetID: asset.id) }
                                    }
                                    Button("Vom Beitrag entfernen", systemImage: "minus.circle", role: .destructive) { model.remove(asset.id) }
                                }
                                .accessibilityLabel("Slide \(index + 1) von \(assets.count)")
                                .accessibilityAction(named: "Nach vorne") { if index > 0 { model.move(from: index, to: index - 1) } }
                                .accessibilityAction(named: "Nach hinten") { if index < assets.count - 1 { model.move(from: index, to: index + 1) } }
                        }
                    }
                    .padding(2)
                }
                .scrollIndicators(.hidden)
                Text("Gedrückt halten und ziehen zum Umsortieren · Reihenfolge wird so an TikTok übergeben")
                    .font(.caption2).foregroundStyle(Theme.micro)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard(padding: 14)
        .padding(.horizontal, 1)
        .overlay {
            if model.isImporting {
                ProgressView("Importiere …").padding(16).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                await model.importPhotos(items, store: store)
                photoItems = []
            }
        }
        .onChange(of: replaceItems) { _, items in
            guard !items.isEmpty, let target = replaceTarget else { return }
            Task {
                await model.replace(target, with: items, store: store)
                replaceItems = []
                replaceTarget = nil
            }
        }
        .photosPicker(isPresented: $showsReplacePicker, selection: $replaceItems, maxSelectionCount: 1, matching: .any(of: [.images, .videos]))
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await model.importFiles(urls, store: store) } }
        }
        .sheet(isPresented: $showsLibrary) {
            LibraryPickerSheet(excluded: Set(model.mediaIDs)) { model.attachLibraryAssets($0) }
        }
        .fullScreenCover(item: Binding(get: { previewIndex.map(PreviewStart.init) }, set: { previewIndex = $0?.index })) { start in
            MediaPreviewPager(assets: model.mediaAssets, startIndex: start.index)
        }
    }

    private struct PreviewStart: Identifiable { var index: Int; var id: Int { index } }

    private var addMenu: some View {
        Menu {
            PhotosPicker(selection: $photoItems, maxSelectionCount: TikTokContentPostingAPI.maxShareImages, selectionBehavior: .ordered,
                         matching: .any(of: [.images, .videos])) {
                Label("Aus Fotos (Mehrfachauswahl)", systemImage: "photo.on.rectangle")
            }
            Button("Aus Dateien", systemImage: "folder") { showsFiles = true }
            Button("Aus Medienbibliothek / Downloads", systemImage: "square.grid.2x2") { showsLibrary = true }
        } label: {
            Label("Hinzufügen", systemImage: "plus")
        }
        .buttonStyle(.boketta(.secondary, compact: true))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.stack").font(.system(size: 36)).foregroundStyle(Theme.mint)
            Text("Slideshow-Bilder oder Video hinzufügen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            Text("Bis zu 35 Bilder auf einmal – Reihenfolge wie ausgewählt. Originale werden nicht neu kodiert.")
                .font(.caption).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItems, maxSelectionCount: TikTokContentPostingAPI.maxShareImages, selectionBehavior: .ordered,
                             matching: .any(of: [.images, .videos])) {
                    Label("Fotos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.boketta(.primary, compact: true))
                Button { showsFiles = true } label: { Label("Dateien", systemImage: "folder") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                Button { showsLibrary = true } label: { Label("Bibliothek", systemImage: "square.grid.2x2") }
                    .buttonStyle(.boketta(.secondary, compact: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func replace(_ id: UUID) {
        replaceTarget = id
        showsReplacePicker = true
    }
}

private struct SlideTile: View {
    var asset: MediaAsset

    var number: Int

    var body: some View {
        MediaThumbnailView(asset: asset)
            .aspectRatio(9.0 / 16.0, contentMode: .fill)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.glassBorder))
            .overlay(alignment: .topLeading) {
                Text("\(number)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Theme.mint, in: Circle())
                    .padding(6)
            }
            .overlay(alignment: .bottomTrailing) {
                if asset.kind == .video {
                    Image(systemName: "play.fill").font(.caption).foregroundStyle(.white).padding(6)
                        .background(.black.opacity(0.5), in: Circle()).padding(6)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

private struct VideoMediaCard: View {
    var asset: MediaAsset
    var onPreview: () -> Void
    var onReplace: () -> Void
    var onRemove: () -> Void
    var onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onPreview) {
                MediaThumbnailView(asset: asset)
                    .aspectRatio(9.0 / 16.0, contentMode: .fill)
                    .frame(width: 120, height: 213)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay { Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(.white.opacity(0.9)) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Video abspielen")
            VStack(alignment: .leading, spacing: 6) {
                Text(asset.fileName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                if let duration = asset.durationSeconds { detail("Dauer", CoreFormat.duration(duration)) }
                if let resolution = asset.resolutionLabel { detail("Auflösung", resolution) }
                detail("Größe", CoreFormat.bytes(asset.byteSize))
                detail("Format", asset.fileExtension.uppercased() + (asset.videoCodec.isEmpty ? "" : " · \(asset.videoCodec)"))
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Button(action: onReplace) { Image(systemName: "arrow.triangle.2.circlepath") }
                        .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Video ersetzen")
                    Button(action: onEdit) { Image(systemName: "wand.and.rays") }
                        .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Video bearbeiten")
                    Button(role: .destructive, action: onRemove) { Image(systemName: "minus.circle") }
                        .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Video entfernen")
                }
            }
        }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Theme.sub)
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink)
        }
    }
}

/// Full-screen preview with left/right swipe between slides and native video playback.
struct MediaPreviewPager: View {
    var assets: [MediaAsset]
    @State var startIndex: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(MediaStore.self) private var store

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            TabView(selection: $startIndex) {
                ForEach(Array(assets.enumerated()), id: \.element.id) { index, asset in
                    Group {
                        if asset.kind == .video {
                            VideoPlayer(player: AVPlayer(url: store.url(for: asset)))
                        } else {
                            FullImageView(url: store.url(for: asset))
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: assets.count > 1 ? .automatic : .never))
            HStack {
                Text("\(min(startIndex + 1, assets.count)) / \(assets.count)").font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.5), in: Capsule())
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).foregroundStyle(.white) }
                    .padding(10).background(.black.opacity(0.5), in: Circle())
                    .accessibilityLabel("Schließen")
            }
            .padding()
        }
    }
}

private struct FullImageView: View {
    var url: URL
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                ProgressView().tint(.white)
            }
        }
        .task(id: url) {
            // Decode off the main thread; downsample to the screen to keep memory low with 35 slides.
            let target = url
            image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let source = CGImageSourceCreateWithURL(target as CFURL, nil) else { return nil }
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                kCGImageSourceThumbnailMaxPixelSize: 2400,
                                                kCGImageSourceCreateThumbnailWithTransform: true]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
            }.value
        }
    }
}

/// Picks existing library files (incl. finished downloads) for the post.
struct LibraryPickerSheet: View {
    var excluded: Set<UUID>
    var onPick: ([MediaAsset]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MediaAsset.importedAt, order: .reverse) private var assets: [MediaAsset]
    @State private var selection: [UUID] = []
    @State private var onlyDownloads = false

    var body: some View {
        NavigationStack {
            ScrollView {
                let visible = assets.filter { !excluded.contains($0.id) && ($0.kind == .image || $0.kind == .video) && (!onlyDownloads || $0.origin == .download) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(visible) { asset in
                        let position = selection.firstIndex(of: asset.id)
                        MediaThumbnailView(asset: asset)
                            .aspectRatio(1, contentMode: .fill)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(position != nil ? Theme.mint : .clear, lineWidth: 3))
                            .overlay(alignment: .topTrailing) {
                                if let position {
                                    Text("\(position + 1)").font(.caption.bold()).foregroundStyle(.white)
                                        .frame(width: 22, height: 22).background(Theme.mint, in: Circle()).padding(5)
                                }
                            }
                            .onTapGesture {
                                if let position { selection.remove(at: position) } else { selection.append(asset.id) }
                            }
                    }
                }
                .padding()
                if visible.isEmpty {
                    EmptyStateView(symbol: "photo.on.rectangle", title: "Keine passenden Medien", message: "Importiere zuerst Dateien oder lade sie herunter.")
                }
            }
            .scrollIndicators(.hidden)
            .background(BokettaBackground())
            .navigationTitle("Medienbibliothek")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen (\(selection.count))") {
                        let byID = Dictionary(assets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                        onPick(selection.compactMap { byID[$0] })
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    Toggle("Nur Downloads", isOn: $onlyDownloads).toggleStyle(.button)
                }
            }
        }
    }
}
