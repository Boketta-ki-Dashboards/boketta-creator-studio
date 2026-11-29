import Foundation
import SwiftData
import CreatorStudioCore

/// A media file stored inside the app container (`Application Support/Media/…`).
/// Only the relative path is persisted so references survive app restarts and container moves.
@Model
final class MediaAsset {
    var id: UUID = UUID()
    var fileName: String = ""
    var relativePath: String = ""
    var kindRaw: String = MediaKind.video.rawValue
    var originRaw: String = MediaOrigin.files.rawValue
    var uniformTypeIdentifier: String = ""
    var byteSize: Int64 = 0
    var durationSeconds: Double?
    var pixelWidth: Int?
    var pixelHeight: Int?
    var videoCodec: String = ""
    var sourceURLString: String = ""
    var contentHash: String = ""
    var fileCreatedAt: Date?
    var importedAt: Date = Date()
    var tags: [String] = []
    var categoryName: String = ""
    var notes: String = ""
    var isFavorite: Bool = false
    var isOriginal: Bool = true
    var derivedFromID: UUID?
    var thumbnailRelativePath: String = ""
    var rightsNote: String = ""
    /// Position inside the post (slideshow order). Schema V2.
    var postSortIndex: Int = 0

    var account: SocialAccount?
    var post: ContentPost?

    init(fileName: String, relativePath: String, kind: MediaKind, origin: MediaOrigin) {
        self.id = UUID()
        self.fileName = fileName
        self.relativePath = relativePath
        self.kindRaw = kind.rawValue
        self.originRaw = origin.rawValue
        self.importedAt = Date()
    }

    var kind: MediaKind {
        get { MediaKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var origin: MediaOrigin { MediaOrigin(rawValue: originRaw) ?? .files }

    var resolutionLabel: String? {
        guard let w = pixelWidth, let h = pixelHeight, w > 0, h > 0 else { return nil }
        return "\(w)×\(h)"
    }

    var fileExtension: String { (fileName as NSString).pathExtension.lowercased() }
}

/// Persisted download history entry. Active transfers are driven by `DownloadManager`.
@Model
final class DownloadJob {
    var id: UUID = UUID()
    var sourceURLString: String = ""
    var normalizedURLString: String = ""
    var platformRaw: String = ""
    var linkKindRaw: String = ""
    var providerRaw: String = DownloadProviderKind.nativeDirect.rawValue
    var title: String = ""
    var thumbnailURLString: String = ""
    var formatID: String = ""
    var formatLabel: String = ""
    var container: String = ""
    var rightsBasisRaw: String = ""
    var stateRaw: String = DownloadState.queued.rawValue
    var progress: Double = 0
    var bytesReceived: Int64 = 0
    var bytesExpected: Int64 = 0
    var speedBytesPerSecond: Double = 0
    var errorMessage: String = ""
    var remoteJobID: String = ""
    var resultAssetID: UUID?
    var targetAccountID: UUID?
    var targetPostID: UUID?
    var exportToPhotosWhenDone: Bool = false
    var attempt: Int = 0
    var createdAt: Date = Date()
    var finishedAt: Date?

    init(sourceURL: String, provider: DownloadProviderKind) {
        self.id = UUID()
        self.sourceURLString = sourceURL
        self.providerRaw = provider.rawValue
        self.createdAt = Date()
    }

    var state: DownloadState {
        get { DownloadState(rawValue: stateRaw) ?? .queued }
        set { stateRaw = newValue.rawValue }
    }

    var provider: DownloadProviderKind { DownloadProviderKind(rawValue: providerRaw) ?? .nativeDirect }
    var displayTitle: String { title.isEmpty ? (URL(string: sourceURLString)?.host ?? sourceURLString) : title }
}

/// History of media operations (tools, exports).
@Model
final class MediaOperationRecord {
    var id: UUID = UUID()
    var kindRaw: String = MediaOperationKind.compress.rawValue
    var stateRaw: String = OperationState.running.rawValue
    var inputAssetIDs: [UUID] = []
    var outputAssetID: UUID?
    var summary: String = ""
    var errorMessage: String = ""
    var startedAt: Date = Date()
    var finishedAt: Date?

    init(kind: MediaOperationKind, inputAssetIDs: [UUID]) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.inputAssetIDs = inputAssetIDs
        self.startedAt = Date()
    }

    var kind: MediaOperationKind { MediaOperationKind(rawValue: kindRaw) ?? .convert }
    var state: OperationState {
        get { OperationState(rawValue: stateRaw) ?? .running }
        set { stateRaw = newValue.rawValue }
    }
}
