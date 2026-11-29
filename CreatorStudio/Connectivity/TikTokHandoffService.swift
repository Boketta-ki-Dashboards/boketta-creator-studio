import Foundation
import SwiftData
import Photos
import UIKit
import Observation
import CreatorStudioCore
import TikTokOpenShareSDK

/// Hands a prepared post to TikTok's own editor. Three official routes:
/// 1. Share Kit (TikTok OpenSDK): media from Photos in the stored order, TikTok opens its editor.
/// 2. Content Posting API "Upload": a single video lands as a draft in the TikTok inbox (scope video.upload).
/// 3. Manual fallback: save to Photos in order, copy the caption, open TikTok.
/// None of them publishes – the creator finishes (music, effects, AI label) and posts in TikTok.
@MainActor
@Observable
final class TikTokHandoffService {
    enum HandoffError: LocalizedError {
        case noMedia
        case mixedMedia
        case tooMany(Int, Int)
        case photosDenied
        case shareKitNotConfigured
        case tiktokNotInstalled
        case sendFailed
        case missingFile(String)
        case uploadNotAllowed
        case uploadFailed(String)

        var errorDescription: String? {
            switch self {
            case .noMedia: return "Diesem Beitrag sind noch keine Bilder oder Videos zugeordnet."
            case .mixedMedia: return "TikTok akzeptiert pro Übergabe entweder nur Bilder oder nur Videos."
            case .tooMany(let count, let max): return "\(count) Medien – TikTok erlaubt höchstens \(max) pro Übergabe."
            case .photosDenied: return "Kein Zugriff zum Hinzufügen in Fotos. Erlaube „Fotos hinzufügen“ in den iOS-Einstellungen für Creator Studio."
            case .shareKitNotConfigured: return "Share Kit ist nicht eingerichtet (TikTok-Client-Key fehlt, docs/TIKTOK_SHARE_KIT.md). Nutze die manuelle Übergabe."
            case .tiktokNotInstalled: return "Die TikTok-App ist auf diesem Gerät nicht installiert."
            case .sendFailed: return "TikTok konnte nicht geöffnet werden."
            case .missingFile(let name): return "Datei fehlt: \(name). Bitte in der Medienbibliothek prüfen."
            case .uploadNotAllowed: return "Für den Entwurfs-Upload muss der Account mit der Berechtigung „video.upload“ verbunden sein."
            case .uploadFailed(let text): return text
            }
        }
    }

    struct PreparedMedia {
        var localIdentifiers: [String]
        var mediaType: MediaKind
    }

    /// Progress of a running inbox upload (0…1) keyed by post ID.
    private(set) var uploadProgress: [UUID: Double] = [:]
    private var activeShareRequest: TikTokShareRequest?

    static let pendingPostKey = "tiktok-share-pending-post"

    // MARK: Configuration

    static var clientKey: String? {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "TikTokClientKey") as? String else { return nil }
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed == "notconfigured" || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    static var shareRedirectURI: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "CreatorStudioShareRedirectURI") as? String,
              value.hasPrefix("https://") else { return nil }
        return value
    }

    static var isShareKitConfigured: Bool { clientKey != nil && shareRedirectURI != nil }

    static var isTikTokInstalled: Bool {
        ["snssdk1233://", "snssdk1180://", "tiktok://"].contains { URL(string: $0).map(UIApplication.shared.canOpenURL) ?? false }
    }

    // MARK: Validation

    static func validate(_ assets: [MediaAsset]) throws -> MediaKind {
        let usable = assets.filter { $0.kind == .image || $0.kind == .video || $0.kind == .thumbnail }
        guard !usable.isEmpty else { throw HandoffError.noMedia }
        let hasVideo = usable.contains { $0.kind == .video }
        let hasImage = usable.contains { $0.kind != .video }
        if hasVideo && hasImage { throw HandoffError.mixedMedia }
        let limit = hasVideo ? TikTokContentPostingAPI.maxShareVideos : TikTokContentPostingAPI.maxShareImages
        if usable.count > limit { throw HandoffError.tooMany(usable.count, limit) }
        return hasVideo ? .video : .image
    }

    // MARK: Photos

    /// Saves the files (originals, no re-encoding) to Photos in exactly the given order and
    /// returns their local identifiers. Uses the add-only permission.
    static func saveToPhotos(_ assets: [MediaAsset], store: MediaStore) async throws -> PreparedMedia {
        let kind = try validate(assets)
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .addOnly) }
        guard status == .authorized || status == .limited else { throw HandoffError.photosDenied }
        let files: [(URL, PHAssetResourceType)] = try assets.map { asset in
            let url = store.url(for: asset)
            guard FileManager.default.fileExists(atPath: url.path) else { throw HandoffError.missingFile(asset.fileName) }
            return (url, asset.kind == .video ? .video : .photo)
        }
        final class IdentifierBox: @unchecked Sendable { var ids: [String] = [] }
        let box = IdentifierBox()
        try await PHPhotoLibrary.shared().performChanges {
            for (url, type) in files {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: type, fileURL: url, options: nil)
                if let id = request.placeholderForCreatedAsset?.localIdentifier { box.ids.append(id) }
            }
        }
        return PreparedMedia(localIdentifiers: box.ids, mediaType: kind)
    }

    // MARK: Share Kit

    /// Opens TikTok's editor with the post's media. Marks the post as "An TikTok übergeben" –
    /// never as published.
    func shareWithShareKit(_ post: ContentPost, store: MediaStore, context: ModelContext, copyCaption: Bool) async throws {
        guard Self.isShareKitConfigured, let redirect = Self.shareRedirectURI else { throw HandoffError.shareKitNotConfigured }
        guard Self.isTikTokInstalled else { throw HandoffError.tiktokNotInstalled }
        let prepared = try await Self.saveToPhotos(post.orderedMedia, store: store)
        if copyCaption { UIPasteboard.general.string = post.caption }
        let request = TikTokShareRequest(localIdentifiers: prepared.localIdentifiers,
                                         mediaType: prepared.mediaType == .video ? .video : .image,
                                         redirectURI: redirect)
        request.state = post.id.uuidString
        activeShareRequest = request
        UserDefaults.standard.set(post.id.uuidString, forKey: Self.pendingPostKey)
        let postID = post.id
        let opened = request.send { [weak self] response in
            Task { @MainActor in
                guard let shareResponse = response as? TikTokShareResponse else { return }
                self?.applyShareResult(postID: postID, errorCode: shareResponse.errorCode.rawValue,
                                       shareState: shareResponse.shareState.rawValue, message: shareResponse.errorDescription, context: context)
            }
        }
        guard opened else {
            markFailed(post, channel: "Share Kit", message: HandoffError.sendFailed.localizedDescription, context: context)
            throw HandoffError.sendFailed
        }
        markHandedOff(post, channel: "Share Kit (\(prepared.localIdentifiers.count) \(prepared.mediaType == .video ? "Video(s)" : "Bild(er)"))", context: context)
    }

    /// Result forwarded by the connect worker (`creatorstudio://share/tiktok?...`) or the SDK callback.
    func applyShareResult(postID: UUID?, errorCode: Int, shareState: Int, message: String?, context: ModelContext) {
        let id = postID ?? UserDefaults.standard.string(forKey: Self.pendingPostKey).flatMap(UUID.init(uuidString:))
        guard let id, let post = (try? context.fetch(FetchDescriptor<ContentPost>(predicate: #Predicate { $0.id == id })))?.first else { return }
        switch (errorCode, shareState) {
        case (0, 20015):
            post.uploadStateRaw = UploadState.draftConfirmed.rawValue
            post.handoffMessage = "TikTok meldet: als Entwurf gespeichert."
        case (0, _):
            // TikTok confirms the hand-off, not a publication.
            post.uploadStateRaw = UploadState.handedOff.rawValue
            post.handoffMessage = "TikTok hat die Medien übernommen. Veröffentlichung bitte in TikTok abschließen und hier bestätigen."
        case (-2, _), (_, 20013):
            post.uploadStateRaw = UploadState.ready.rawValue
            post.handoffMessage = "Übergabe in TikTok abgebrochen."
        default:
            post.uploadStateRaw = UploadState.failed.rawValue
            post.handoffMessage = Self.describe(shareState: shareState, fallback: message)
        }
        post.touch()
        try? context.save()
        UserDefaults.standard.removeObject(forKey: Self.pendingPostKey)
        activeShareRequest = nil
    }

    static func describe(shareState: Int, fallback: String?) -> String {
        switch shareState {
        case 20003: return "TikTok: Berechtigung für Share Kit fehlt (App im Developer-Portal prüfen)."
        case 20004: return "TikTok: Nicht angemeldet."
        case 20005: return "TikTok: Kein Zugriff auf die Fotomediathek."
        case 20007: return "TikTok: Videolänge passt nicht zu den Vorgaben."
        case 20008, 20010: return "TikTok: Ein Bild erfüllt die Vorgaben nicht."
        case 20011: return "TikTok: Videoauflösung passt nicht."
        case 20012: return "TikTok: Videoformat wird nicht unterstützt."
        case 20014: return "TikTok: Es läuft bereits ein anderer Upload."
        case 21001: return "TikTok: iCloud-Download fehlgeschlagen."
        case 21003: return "TikTok: Medien nicht gefunden."
        default: return "TikTok-Übergabe fehlgeschlagen\(fallback.map { ": \($0)" } ?? " (Status \(shareState)).")"
        }
    }

    // MARK: Manual fallback

    /// Always available: media into Photos (ordered), caption to the clipboard, TikTok opens.
    func manualHandoff(_ post: ContentPost, store: MediaStore, context: ModelContext, copyCaption: Bool) async throws {
        let prepared = try await Self.saveToPhotos(post.orderedMedia, store: store)
        if copyCaption { UIPasteboard.general.string = post.caption }
        markHandedOff(post, channel: "Manuell über Fotos (\(prepared.localIdentifiers.count) Datei(en))", context: context)
        Self.openTikTok()
    }

    static func openTikTok() {
        for candidate in ["snssdk1233://", "tiktok://"] {
            if let url = URL(string: candidate), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
        }
        if let web = URL(string: "https://www.tiktok.com/upload") { UIApplication.shared.open(web) }
    }

    // MARK: Content Posting API – upload as draft (inbox)

    func uploadDraft(_ post: ContentPost, video: MediaAsset, store: MediaStore, context: ModelContext) async throws {
        guard let account = post.account, let connection = account.connection, connection.hasScope(.videoUpload) else {
            throw HandoffError.uploadNotAllowed
        }
        let url = store.url(for: video)
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value, size > 0 else {
            throw HandoffError.missingFile(video.fileName)
        }
        let token = try await PlatformAuthCoordinator.shared.validTikTokAccessToken(for: connection, context: context)
        let plan = try TikTokContentPostingAPI.chunkPlan(videoSize: size)
        let (initData, _) = try await URLSession.shared.data(for: try TikTokContentPostingAPI.inboxVideoInitRequest(accessToken: token, plan: plan))
        let result: TikTokContentPostingAPI.InitResult
        do { result = try TikTokContentPostingAPI.parseInit(initData) } catch {
            markFailed(post, channel: "TikTok-Posteingang", message: error.localizedDescription, context: context)
            throw HandoffError.uploadFailed(error.localizedDescription)
        }
        post.tiktokPublishID = result.publishID
        let mime = video.fileExtension == "mov" ? "video/quicktime" : "video/mp4"
        uploadProgress[post.id] = 0
        defer { uploadProgress[post.id] = nil }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        for (index, range) in plan.ranges.enumerated() {
            try handle.seek(toOffset: UInt64(range.lowerBound))
            let chunk = handle.readData(ofLength: range.count)
            var request = TikTokContentPostingAPI.chunkRequest(uploadURL: result.uploadURL, range: range, totalSize: size, mimeType: mime)
            request.httpBody = chunk
            let (_, response) = try await URLSession.shared.upload(for: request, from: chunk)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 201 || status == 206 || (200..<300).contains(status) else {
                let message = "TikTok hat einen Teil des Uploads abgelehnt (HTTP \(status))."
                markFailed(post, channel: "TikTok-Posteingang", message: message, context: context)
                throw HandoffError.uploadFailed(message)
            }
            uploadProgress[post.id] = Double(index + 1) / Double(plan.ranges.count)
        }
        markHandedOff(post, channel: "TikTok-Posteingang (Upload API)", context: context)
        post.handoffMessage = "Video liegt als Entwurf im TikTok-Posteingang. In TikTok auf die Benachrichtigung tippen, bearbeiten und veröffentlichen."
        try? context.save()
    }

    /// Asks TikTok for the processing status of an inbox upload.
    func refreshUploadStatus(_ post: ContentPost, context: ModelContext) async throws -> String {
        guard !post.tiktokPublishID.isEmpty, let connection = post.account?.connection else { return "Kein TikTok-Upload vorhanden." }
        let token = try await PlatformAuthCoordinator.shared.validTikTokAccessToken(for: connection, context: context)
        let (data, _) = try await URLSession.shared.data(for: try TikTokContentPostingAPI.statusRequest(accessToken: token, publishID: post.tiktokPublishID))
        let status = try TikTokContentPostingAPI.parseStatus(data)
        switch status.status {
        case .publishComplete:
            // TikTok itself reports the publication – the only automatic "published".
            post.publishedAt = post.publishedAt ?? Date()
            post.uploadStateRaw = UploadState.published.rawValue
        case .failed:
            post.uploadStateRaw = UploadState.failed.rawValue
            post.handoffMessage = "TikTok: \(status.failReason ?? "Verarbeitung fehlgeschlagen")"
        default:
            break
        }
        try? context.save()
        return status.status.displayName
    }

    // MARK: State helpers

    private func markHandedOff(_ post: ContentPost, channel: String, context: ModelContext) {
        post.uploadStateRaw = UploadState.handedOff.rawValue
        post.handoffAt = Date()
        post.handoffChannel = channel
        post.handoffMessage = "Übergeben – Musik, Effekte und KI-Kennzeichnung in TikTok ergänzen, dann veröffentlichen oder als Entwurf speichern."
        post.touch()
        ActivityLog.add(.updated, title: "An TikTok übergeben", detail: channel, post: post, in: context)
        try? context.save()
    }

    private func markFailed(_ post: ContentPost, channel: String, message: String, context: ModelContext) {
        post.uploadStateRaw = UploadState.failed.rawValue
        post.handoffChannel = channel
        post.handoffMessage = message
        try? context.save()
    }

    /// Manual confirmations from the upload assistant.
    static func confirmDraftSaved(_ post: ContentPost, context: ModelContext) {
        post.uploadStateRaw = UploadState.draftConfirmed.rawValue
        post.touch()
        try? context.save()
    }

    static func resetHandoff(_ post: ContentPost, context: ModelContext) {
        post.uploadStateRaw = ""
        post.handoffMessage = ""
        post.touch()
        try? context.save()
    }
}
