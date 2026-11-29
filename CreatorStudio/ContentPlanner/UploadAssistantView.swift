import SwiftUI
import SwiftData
import AVKit
import UIKit
import CreatorStudioCore

/// Compact upload preparation: check account, media, caption, AI label and wishes – then hand the
/// post to TikTok's own editor (Share Kit, inbox upload or manual fallback). A hand-off is never
/// counted as a publication; publishing is confirmed manually or by TikTok's status API.
struct UploadAssistantView: View {
    @Bindable var post: ContentPost
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(MediaStore.self) private var store
    @Environment(AppServices.self) private var services
    @Environment(TikTokHandoffService.self) private var tiktok
    @Query private var settingsList: [AppSettings]
    @State private var publishedAt = Date()
    @State private var publishedURL = ""
    @State private var message: String?
    @State private var errorText: String?
    @State private var working = false
    @State private var confirmHandoff = false
    @State private var copyCaption = true
    @State private var showsEditor = false

    private var media: [MediaAsset] { post.orderedMedia }
    private var settings: AppSettings? { settingsList.first }
    private var effectiveAI: AIDisclosure { post.effectiveAIDisclosure }
    private var canUploadDraft: Bool {
        media.count == 1 && media.first?.kind == .video && (post.account?.connection?.hasScope(.videoUpload) ?? false)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    mediaCard
                    captionCard
                    preparationCard
                    actionsCard
                    statusCard
                }
                .pageWidth(800)
                .padding(.vertical, 12)
            }
            .bokettaScreen()
            .navigationTitle("Upload vorbereiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Bearbeiten") { showsEditor = true } }
            }
            .navigationDestination(isPresented: $showsEditor) { PostEditorView(post: post, presentedAsSheet: false) }
            .onAppear {
                publishedURL = post.publishedURLString
                if let date = post.publishedAt { publishedAt = date }
                copyCaption = settings?.copyCaptionBeforeTikTokHandoff ?? true
            }
            .confirmationDialog("An TikTok übergeben?", isPresented: $confirmHandoff, titleVisibility: .visible) {
                Button(TikTokHandoffService.isShareKitConfigured ? "In TikTok öffnen (Share Kit)" : "In Fotos sichern & TikTok öffnen") {
                    Task { await handoff(shareKit: TikTokHandoffService.isShareKitConfigured) }
                }
                if TikTokHandoffService.isShareKitConfigured {
                    Button("Manuell über Fotos übergeben") { Task { await handoff(shareKit: false) } }
                }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text(confirmationText)
            }
        }
    }

    private var confirmationText: String {
        var lines = ["Account in Creator Studio: \(post.account?.displayName ?? "keiner")."]
        lines.append("TikTok verwendet den Account, der in der TikTok-App gerade angemeldet ist – bitte dort prüfen bzw. wechseln.")
        lines.append("\(media.count) \(media.first?.kind == .video ? "Video(s)" : "Bild(er)") in der gespeicherten Reihenfolge.")
        if copyCaption { lines.append("Die Caption wird in die Zwischenablage kopiert.") }
        if effectiveAI.requiresPlatformLabel { lines.append("Denke an die KI-Kennzeichnung in TikTok.") }
        return lines.joined(separator: "\n")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                AccountAvatar(account: post.account, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(post.account?.platformName ?? "Upload")
                    Text(post.displayTitle).font(.title3.bold()).foregroundStyle(Theme.headline).lineLimit(2)
                    Text(post.account.map { "\($0.displayName) \($0.handle)" } ?? "Kein Account zugeordnet")
                        .font(.subheadline).foregroundStyle(Theme.sub)
                }
                Spacer()
                CopyButton(text: post.displayTitle, label: "Titel kopieren", compact: true)
            }
            FlowLayout(spacing: 6) {
                Badge(text: post.uploadState.displayName, symbol: post.uploadState.symbolName, color: stateColor(post.uploadState))
                if let date = post.scheduledAt {
                    Badge(text: date.formatted(date: .abbreviated, time: .shortened), symbol: "clock", color: post.isOverdue() ? Theme.danger : Theme.info)
                }
                StatusBadge(status: post.status)
                Badge(text: effectiveAI.displayName, symbol: effectiveAI.symbolName, color: effectiveAI == .unset ? Theme.warning : Theme.mint)
            }
        }
        .glassCard()
    }

    // MARK: Media

    private var mediaCard: some View {
        SectionCard("Medien", symbol: "photo.stack", subtitle: mediaSubtitle) {
            if media.isEmpty {
                Text("Noch keine Bilder oder kein Video. Über „Bearbeiten“ hinzufügen.").font(.footnote).foregroundStyle(Theme.sub)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(media.enumerated()), id: \.element.id) { index, asset in
                            MediaThumbnailView(asset: asset)
                                .aspectRatio(9.0 / 16.0, contentMode: .fill)
                                .frame(width: 84, height: 150)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(alignment: .topLeading) {
                                    Text("\(index + 1)").font(.caption2.bold()).foregroundStyle(.white)
                                        .frame(width: 20, height: 20).background(Theme.mint, in: Circle()).padding(4)
                                }
                                .overlay {
                                    if !store.fileExists(asset) {
                                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
                                    }
                                }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var mediaSubtitle: String? {
        guard !media.isEmpty else { return nil }
        if media.count == 1, let video = media.first, video.kind == .video {
            return [video.durationSeconds.map(CoreFormat.duration), video.resolutionLabel, CoreFormat.bytes(video.byteSize)].compactMap { $0 }.joined(separator: " · ")
        }
        return "\(media.count) Dateien in Upload-Reihenfolge"
    }

    // MARK: Caption

    private var captionCard: some View {
        SectionCard("Caption", symbol: "text.bubble", trailing: { CopyButton(text: post.caption, label: "Caption kopieren") }) {
            Text(post.caption.isEmpty ? "Keine Caption hinterlegt." : post.caption)
                .font(.callout).foregroundStyle(post.caption.isEmpty ? Theme.micro : Theme.ink)
                .lineLimit(8)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
            CharacterCountBar(text: post.caption, limit: captionLimit)
        }
    }

    private var captionLimit: Int {
        if let account = post.account, account.captionLimit > 0 { return account.captionLimit }
        if (post.platform ?? .tiktok) == .tiktok { return settings?.tiktokPlanningCaptionLimit ?? CaptionBudget.defaultTikTokPlanningLimit }
        return post.captionLimit
    }

    // MARK: Preparation

    private var preparationCard: some View {
        let completeness = post.completeness
        let wishes = post.publishPreferences.summaryLines
        return SectionCard("Vorbereitung", symbol: "checklist") {
            CompletenessChips(completeness: completeness)
            if !completeness.missingForUpload.isEmpty {
                Label("Fehlt noch: \(completeness.missingForUpload.joined(separator: ", "))", systemImage: "exclamationmark.circle")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.warning)
            }
            if effectiveAI.requiresPlatformLabel {
                Label("In TikTok „KI-generierter Inhalt“ aktivieren (\(effectiveAI.displayName)).", systemImage: "sparkles")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.mint)
            } else if effectiveAI == .unset {
                Label("KI-Kennzeichnung noch nicht festgelegt – im Editor auswählen.", systemImage: "questionmark.circle")
                    .font(.footnote).foregroundStyle(Theme.warning)
            }
            if !wishes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Deine Upload-Wünsche (in TikTok einstellen):").font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
                    ForEach(wishes, id: \.self) { Text("• \($0)").font(.caption).foregroundStyle(Theme.sub) }
                }
            }
            if post.checklist.isEmpty {
                Button("Upload-Checkliste laden") {
                    post.checklist = AppSettings.current(in: context).uploadChecklist.map { ChecklistItem(title: $0) }
                }
                .buttonStyle(.boketta(.ghost, compact: true))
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

    // MARK: Actions

    private var actionsCard: some View {
        SectionCard("An TikTok übergeben", symbol: "arrow.up.forward.app") {
            Toggle("Caption vorher kopieren", isOn: $copyCaption).tint(Theme.mint).font(.subheadline)
            Button {
                confirmHandoff = true
            } label: {
                Label(working ? "Übergebe …" : "In TikTok weiterbearbeiten", systemImage: "arrow.up.forward.app.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(working || media.isEmpty)
            if !TikTokHandoffService.isShareKitConfigured {
                Text("Share Kit ist nicht eingerichtet – die Medien werden in der richtigen Reihenfolge in Fotos gesichert und TikTok wird geöffnet (docs/TIKTOK_SHARE_KIT.md).")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
            if canUploadDraft, let video = media.first {
                Button {
                    Task { await uploadDraft(video) }
                } label: {
                    Label("Als Entwurf in den TikTok-Posteingang senden", systemImage: "tray.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.boketta(.secondary, fullWidth: true))
                .disabled(working)
                if let progress = tiktok.uploadProgress[post.id] { BokettaProgressBar(value: progress) }
            }
            HStack(spacing: 8) {
                Button { Task { await saveAllToPhotos() } } label: { Label("In Fotos", systemImage: "photo.badge.arrow.down") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                    .disabled(media.isEmpty || working)
                if !media.isEmpty {
                    ShareLink(items: media.filter { store.fileExists($0) }.map { store.url(for: $0) }) {
                        Label("Teilen", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.boketta(.secondary, compact: true))
                }
                Button { TikTokHandoffService.openTikTok() } label: { Label("TikTok", systemImage: "arrow.up.right.square") }
                    .buttonStyle(.boketta(.secondary, compact: true))
            }
            if let message { NoticeBanner(text: message, symbol: "checkmark.circle") }
            if let errorText { ErrorBanner(message: errorText) }
        }
    }

    // MARK: Status

    private var statusCard: some View {
        SectionCard("Status", symbol: "flag.checkered", subtitle: post.uploadState.displayName) {
            if !post.handoffMessage.isEmpty {
                Text(post.handoffMessage).font(.footnote).foregroundStyle(post.uploadState == .failed ? Theme.danger : Theme.sub)
            }
            if let at = post.handoffAt {
                Text("Übergeben \(at.formatted(date: .abbreviated, time: .shortened)) · \(post.handoffChannel)").font(.caption).foregroundStyle(Theme.micro)
            }
            if !post.tiktokPublishID.isEmpty {
                Button("TikTok-Verarbeitungsstatus abfragen") { Task { await refreshStatus() } }
                    .buttonStyle(.boketta(.ghost, compact: true))
            }
            if post.uploadState == .handedOff {
                Button {
                    TikTokHandoffService.confirmDraftSaved(post, context: context)
                    Haptics.success()
                } label: { Label("In TikTok als Entwurf gespeichert", systemImage: "tray.full") }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            Divider()
            DatePicker("Veröffentlicht am", selection: $publishedAt)
            TextField("Link zum TikTok-Beitrag (optional)", text: $publishedURL)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().bokettaField()
            Button {
                ContentService.markPublished(post, at: publishedAt, url: publishedURL, in: context)
                post.uploadStateRaw = UploadState.published.rawValue
                services.reminders.remove(postID: post.id)
                try? context.save()
                Haptics.success()
                message = "Als veröffentlicht bestätigt."
            } label: {
                Label(post.isPublished ? "Veröffentlichung aktualisieren" : "Veröffentlichung bestätigen", systemImage: "checkmark.seal")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            if post.uploadState == .failed || post.uploadState == .handedOff || post.uploadState == .draftConfirmed {
                Button("Übergabestatus zurücksetzen") { TikTokHandoffService.resetHandoff(post, context: context) }
                    .font(.caption).foregroundStyle(Theme.sub)
            }
        }
    }

    private func stateColor(_ state: UploadState) -> Color {
        switch state {
        case .draft: return Theme.sub
        case .planned: return Theme.info
        case .ready: return Theme.mint
        case .handedOff, .draftConfirmed: return Theme.warning
        case .published: return Theme.success
        case .failed: return Theme.danger
        }
    }

    // MARK: Work

    private func handoff(shareKit: Bool) async {
        working = true
        errorText = nil
        message = nil
        do {
            if shareKit {
                try await tiktok.shareWithShareKit(post, store: store, context: context, copyCaption: copyCaption)
            } else {
                try await tiktok.manualHandoff(post, store: store, context: context, copyCaption: copyCaption)
            }
            message = "An TikTok übergeben – dort fertigstellen. Nicht als veröffentlicht markiert."
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
            Haptics.error()
        }
        working = false
    }

    private func uploadDraft(_ video: MediaAsset) async {
        working = true
        errorText = nil
        do {
            try await tiktok.uploadDraft(post, video: video, store: store, context: context)
            message = "Upload abgeschlossen – das Video liegt im TikTok-Posteingang."
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        working = false
    }

    private func refreshStatus() async {
        do {
            message = try await tiktok.refreshUploadStatus(post, context: context)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func saveAllToPhotos() async {
        working = true
        errorText = nil
        do {
            let prepared = try await TikTokHandoffService.saveToPhotos(media, store: store)
            message = "\(prepared.localIdentifiers.count) Datei(en) in Fotos gesichert – Originale, gleiche Reihenfolge."
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        working = false
    }
}
