import SwiftUI
import SwiftData
import AVKit
import UIKit
import CreatorStudioCore

/// Guides through a manual upload via the official app. No automated posting.
struct UploadAssistantView: View {
    @Bindable var post: ContentPost
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(MediaStore.self) private var store
    @Environment(AppServices.self) private var services
    @State private var publishedAt = Date()
    @State private var publishedURL = ""
    @State private var exportMessage: String?
    @State private var exportError: String?
    @State private var filesExportURL: URL?
    @State private var done = false

    private var media: [MediaAsset] {
        (post.media ?? []).sorted { lhs, rhs in
            if lhs.kind == .video && rhs.kind != .video { return true }
            if lhs.kind != .video && rhs.kind == .video { return false }
            return lhs.importedAt > rhs.importedAt
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    mediaStep
                    captionStep
                    checklistStep
                    openStep
                    confirmStep
                }
                .pageWidth(800)
                .padding(.vertical, 12)
            }
            .bokettaScreen()
            .navigationTitle("Upload-Assistent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
            .sheet(item: Binding(get: { filesExportURL.map(ShareItem.init) }, set: { filesExportURL = $0?.url })) { item in
                DocumentExporter(urls: [item.url]) { ok in
                    if ok { exportMessage = "In Dateien gespeichert." }
                    filesExportURL = nil
                }
            }
            .onAppear {
                publishedURL = post.publishedURLString
                if let date = post.publishedAt { publishedAt = date }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            AccountAvatar(account: post.account, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(post.account?.platformName ?? post.platform?.displayName ?? "Upload")
                Text(post.displayTitle).font(.title3.bold()).foregroundStyle(Theme.headline)
                Text(post.account.map { "\($0.displayName) \($0.handle)" } ?? "Kein Account zugeordnet").font(.subheadline).foregroundStyle(Theme.sub)
                if let date = post.scheduledAt {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                        Text("(\(date, format: .relative(presentation: .named)))")
                    }
                    .font(.caption)
                    .foregroundStyle(post.isOverdue() ? Theme.danger : Theme.sub)
                }
            }
            Spacer()
        }
        .glassCard()
    }

    private var mediaStep: some View {
        SectionCard("1 · Mediendatei", symbol: "film") {
            if media.isEmpty {
                Text("Diesem Beitrag ist noch keine Datei zugeordnet. Ordne im Beitrag ein Video aus der Medienbibliothek zu oder importiere es aus Fotos.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(media) { asset in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        MediaThumbnailView(asset: asset, size: 64).clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading) {
                            Text(asset.fileName).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text([CoreFormat.bytes(asset.byteSize), asset.resolutionLabel, asset.durationSeconds.map(CoreFormat.duration)].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(Theme.sub)
                        }
                    }
                    if store.fileExists(asset) {
                        HStack {
                            Button { Task { await saveToPhotos(asset) } } label: { Label("In Fotos", systemImage: "photo.badge.arrow.down") }
                                .buttonStyle(.boketta(.primary, compact: true))
                            ShareLink(item: store.url(for: asset)) { Label("Teilen", systemImage: "square.and.arrow.up") }
                                .buttonStyle(.boketta(.secondary, compact: true))
                            Button { filesExportURL = store.url(for: asset) } label: { Label("Dateien", systemImage: "folder") }
                                .buttonStyle(.boketta(.secondary, compact: true))
                        }
                    } else {
                        ErrorBanner(title: "Datei fehlt", message: "Die Datei ist auf diesem Gerät nicht mehr vorhanden.")
                    }
                }
            }
            if let exportMessage { NoticeBanner(text: exportMessage, symbol: "checkmark.circle") }
            if let exportError { ErrorBanner(message: exportError) }
        }
    }

    private var captionStep: some View {
        let composed = CaptionAnalyzer.composePostText(caption: post.caption, hashtags: post.hashtags)
        return SectionCard("2 · Caption & Hashtags", symbol: "text.alignleft") {
            Text(composed.isEmpty ? "Keine Caption hinterlegt." : composed)
                .font(.callout).foregroundStyle(composed.isEmpty ? Theme.micro : Theme.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
            CaptionMeter(caption: post.caption, hashtags: post.hashtags, limit: post.captionLimit)
            HStack {
                CopyButton(text: post.caption, label: "Nur Caption")
                CopyButton(text: CaptionAnalyzer.parseHashtags(post.hashtags).joined(separator: " "), label: "Nur Hashtags")
            }
        }
    }

    private var checklistStep: some View {
        SectionCard("3 · Upload-Checkliste", symbol: "checklist") {
            if post.checklist.isEmpty {
                Button("Standard-Checkliste laden") {
                    post.checklist = AppSettings.current(in: context).uploadChecklist.map { ChecklistItem(title: $0) }
                }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            ForEach(post.checklist) { item in
                Button {
                    var list = post.checklist
                    if let i = list.firstIndex(where: { $0.id == item.id }) { list[i].isDone.toggle() }
                    post.checklist = list
                    Haptics.selection()
                } label: {
                    HStack {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(item.isDone ? Theme.mint : Theme.micro)
                        Text(item.title).foregroundStyle(Theme.ink).strikethrough(item.isDone)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var openStep: some View {
        SectionCard("4 · Offizielle App öffnen", symbol: "arrow.up.right.square") {
            Text("Lade die Datei in der offiziellen App hoch, füge die kopierte Caption ein und veröffentliche oder plane dort. Creator Studio postet nicht automatisch.")
                .font(.footnote).foregroundStyle(Theme.sub)
            let platform = post.platform ?? post.account?.platform ?? .tiktok
            if let url = platform.uploadURL ?? post.account?.profileURL {
                Button {
                    UIPasteboard.general.string = CaptionAnalyzer.composePostText(caption: post.caption, hashtags: post.hashtags)
                    openURL(url)
                } label: {
                    Label("Caption kopieren & \(post.account?.platformName ?? platform.displayName) öffnen", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.boketta(.primary, fullWidth: true))
            }
        }
    }

    private var confirmStep: some View {
        SectionCard("5 · Veröffentlichung bestätigen", symbol: "paperplane") {
            DatePicker("Veröffentlicht am", selection: $publishedAt)
            LabeledField("Link zum Beitrag (optional)") {
                TextField("https://www.tiktok.com/@…/video/…", text: $publishedURL).keyboardType(.URL).textInputAutocapitalization(.never).bokettaField()
            }
            Button {
                ContentService.markPublished(post, at: publishedAt, url: publishedURL, in: context)
                services.reminders.remove(postID: post.id)
                try? context.save()
                done = true
                Haptics.success()
            } label: {
                Label(post.isPublished ? "Veröffentlichung aktualisieren" : "Als veröffentlicht markieren", systemImage: "checkmark.seal")
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            if done || post.isPublished {
                NoticeBanner(text: "Gespeichert. Status „\(post.status?.name ?? "Veröffentlicht")“, Erinnerung entfernt.", symbol: "checkmark.circle")
            }
        }
    }

    private func saveToPhotos(_ asset: MediaAsset) async {
        exportError = nil
        exportMessage = nil
        do {
            try await PhotoLibraryExporter.save(store.url(for: asset), kind: asset.kind)
            exportMessage = "„\(asset.fileName)“ wurde in Fotos gespeichert (Originaldatei, ohne Neukodierung)."
            Haptics.success()
        } catch {
            exportError = error.localizedDescription
        }
    }
}
