import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import UIKit
import CoreTransferable
import CreatorStudioCore

/// File received from the Photos picker, copied into our temporary folder.
struct PickedMediaFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            PickedMediaFile(url: try copy(received.file))
        }
        FileRepresentation(importedContentType: .image) { received in
            PickedMediaFile(url: try copy(received.file))
        }
    }

    static func copy(_ source: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CreatorStudio", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ext = source.pathExtension.isEmpty ? "dat" : source.pathExtension
        let stem = MediaStore.sanitizedFileName(source.deletingPathExtension().lastPathComponent)
        let target = dir.appendingPathComponent("\(UUID().uuidString.prefix(6))_\(stem).\(ext)")
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }
}

/// Shared import logic for Photos and Files.
@MainActor
enum MediaImporter {
    struct Outcome {
        var imported: [MediaAsset] = []
        var duplicates = 0
        var failures: [String] = []

        var message: String {
            var parts: [String] = []
            if !imported.isEmpty { parts.append("\(imported.count) importiert") }
            if duplicates > 0 { parts.append("\(duplicates) Duplikat(e) erkannt – nicht erneut gespeichert") }
            if !failures.isEmpty { parts.append("\(failures.count) fehlgeschlagen: \(failures.joined(separator: "; "))") }
            return parts.joined(separator: " · ")
        }
    }

    static func importPhotos(_ items: [PhotosPickerItem], store: MediaStore, context: ModelContext,
                             account: SocialAccount? = nil, post: ContentPost? = nil) async -> Outcome {
        var outcome = Outcome()
        for item in items {
            do {
                guard let picked = try await item.loadTransferable(type: PickedMediaFile.self) else {
                    outcome.failures.append("Format nicht unterstützt")
                    continue
                }
                let result = try await store.importFile(at: picked.url, origin: .photos, moveFile: true, context: context)
                attach(result.asset, account: account, post: post)
                if result.wasDuplicate { outcome.duplicates += 1 }
                outcome.imported.append(result.asset)
            } catch {
                outcome.failures.append(error.localizedDescription)
            }
        }
        finish(outcome, context: context)
        return outcome
    }

    static func importFiles(_ urls: [URL], store: MediaStore, context: ModelContext,
                            account: SocialAccount? = nil, post: ContentPost? = nil) async -> Outcome {
        var outcome = Outcome()
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let result = try await store.importFile(at: url, origin: .files, moveFile: false, context: context)
                attach(result.asset, account: account, post: post)
                if result.wasDuplicate { outcome.duplicates += 1 }
                outcome.imported.append(result.asset)
            } catch {
                outcome.failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        finish(outcome, context: context)
        return outcome
    }

    private static func attach(_ asset: MediaAsset, account: SocialAccount?, post: ContentPost?) {
        if let post, asset.post == nil { asset.post = post }
        if let owner = account ?? post?.account, asset.account == nil { asset.account = owner }
    }

    private static func finish(_ outcome: Outcome, context: ModelContext) {
        if !outcome.imported.isEmpty {
            ActivityLog.add(.imported, title: "Medien importiert", detail: outcome.message, in: context)
        }
        try? context.save()
    }
}

/// Lazily loaded, cached thumbnail.
struct MediaThumbnailView: View {
    var asset: MediaAsset
    var size: CGFloat? = nil
    @Environment(MediaStore.self) private var store
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.fieldBackground
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: asset.kind.symbolName).font(.title2).foregroundStyle(Theme.micro)
            }
            if !store.fileExists(asset) {
                Color.black.opacity(0.45)
                Label("Datei fehlt", systemImage: "exclamationmark.triangle").font(.caption2.bold()).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .task(id: asset.id) { await load() }
        .accessibilityLabel("\(asset.kind.displayName): \(asset.fileName)")
    }

    private func load() async {
        if let cached = ThumbnailCache.shared.image(for: asset.id) { image = cached; return }
        guard let url = store.thumbnailURL(for: asset) else { return }
        let loaded = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return UIImage(data: data)?.preparingForDisplay()
        }.value
        if let loaded {
            ThumbnailCache.shared.store(loaded, for: asset.id)
            image = loaded
        }
    }
}

struct MediaTile: View {
    var asset: MediaAsset
    var isSelected: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MediaThumbnailView(asset: asset)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 4) {
                        Image(systemName: asset.kind.symbolName)
                        if let duration = asset.durationSeconds { Text(CoreFormatBridge.duration(duration)) }
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(6)
                }
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.white, Theme.mint).padding(6)
                    } else if asset.isFavorite {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).padding(6)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(isSelected ? Theme.mint : Color.clear, lineWidth: 3))
            Text(asset.fileName).font(.caption).foregroundStyle(Theme.ink).lineLimit(1)
            Text(CoreFormatBridge.bytes(asset.byteSize) + (asset.resolutionLabel.map { " · \($0)" } ?? ""))
                .font(.caption2).foregroundStyle(Theme.micro).lineLimit(1)
        }
    }
}

/// Media attached to a post.
struct PostMediaSection: View {
    @Bindable var post: ContentPost
    @Binding var showsPicker: Bool
    @Environment(\.modelContext) private var context
    @Environment(MediaStore.self) private var store
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var message: String?

    var body: some View {
        let media = (post.media ?? []).sorted { $0.importedAt > $1.importedAt }
        SectionCard("Medien", symbol: "photo.on.rectangle", subtitle: media.isEmpty ? nil : "\(media.count) Dateien") {
            if media.isEmpty {
                Text("Noch keine Medien zugeordnet: Thumbnail, Bilder, Videos oder Audio.").font(.footnote).foregroundStyle(Theme.sub)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(media) { asset in
                            NavigationLink(value: asset) {
                                MediaTile(asset: asset).frame(width: 120)
                                    .overlay(alignment: .topLeading) {
                                        if post.thumbnailAssetID == asset.id {
                                            Badge(text: "Thumbnail", color: Theme.mint).padding(6)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Als Thumbnail verwenden", systemImage: "photo") { post.thumbnailAssetID = asset.id }
                                Button("Vom Beitrag lösen", systemImage: "link.badge.plus") { asset.post = nil }
                            }
                        }
                    }
                }
            }
            HStack {
                Button { showsPicker = true } label: { Label("Aus Bibliothek", systemImage: "photo.on.rectangle.angled") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .any(of: [.videos, .images])) {
                    Label("Aus Fotos", systemImage: "photo.badge.plus")
                }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            if let message { Text(message).font(.caption).foregroundStyle(Theme.sub) }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                message = "Importiere …"
                let outcome = await MediaImporter.importPhotos(items, store: store, context: context, post: post)
                message = outcome.message
                photoItems = []
            }
        }
    }
}

/// Pick existing library media for a post.
struct MediaPickerSheet: View {
    var post: ContentPost
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MediaAsset.importedAt, order: .reverse) private var assets: [MediaAsset]
    @State private var selection: Set<UUID> = []
    @State private var search = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], spacing: 12) {
                    ForEach(assets.filter { search.isEmpty || $0.fileName.localizedCaseInsensitiveContains(search) }) { asset in
                        Button {
                            if selection.contains(asset.id) { selection.remove(asset.id) } else { selection.insert(asset.id) }
                        } label: {
                            MediaTile(asset: asset, isSelected: selection.contains(asset.id) || asset.post?.id == post.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
                if assets.isEmpty {
                    EmptyStateView(symbol: "photo.on.rectangle", title: "Bibliothek ist leer", message: "Importiere Medien in der Medienbibliothek oder lade sie herunter.")
                }
            }
            .searchable(text: $search)
            .bokettaScreen()
            .navigationTitle("Medien zuordnen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zuordnen (\(selection.count))") {
                        for asset in assets where selection.contains(asset.id) {
                            asset.post = post
                            if asset.account == nil { asset.account = post.account }
                        }
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }
}

/// Exports a file via the system document picker (iCloud Drive, local, other providers).
struct DocumentExporter: UIViewControllerRepresentable {
    var urls: [URL]
    var onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onFinish(true) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onFinish(false) }
    }
}

/// Formatting helpers usable without importing the core module in every view file.
enum CoreFormatBridge {
    static func bytes(_ value: Int64) -> String { CoreFormat.bytes(value) }
    static func duration(_ seconds: Double) -> String { CoreFormat.duration(seconds) }
}
