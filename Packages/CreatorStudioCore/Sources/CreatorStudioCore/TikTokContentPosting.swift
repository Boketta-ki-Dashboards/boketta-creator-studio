import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// TikTok Content Posting API – "Upload" mode (video lands as a draft in the creator's
/// TikTok inbox; the creator finishes and publishes inside TikTok). Requires the
/// `video.upload` scope. Direct Post is intentionally not implemented.
///
/// Limits (developer docs, Nov 2026): chunks 5–64 MB (last chunk up to 128 MB),
/// 1–1000 chunks, sequential upload, video ≤ 4 GB, MP4/MOV/WebM, H.264/H.265/VP8/VP9,
/// at most 5 pending shares per 24 h, 6 init requests per minute.
public enum TikTokContentPostingAPI {
    public static let minChunk: Int64 = 5 * 1024 * 1024
    public static let maxChunk: Int64 = 64 * 1024 * 1024
    public static let maxFinalChunk: Int64 = 128 * 1024 * 1024
    public static let maxVideoBytes: Int64 = 4 * 1024 * 1024 * 1024
    public static let maxChunkCount = 1000
    public static let maxShareImages = 35
    public static let maxShareVideos = 12

    public struct ChunkPlan: Equatable, Sendable {
        public var videoSize: Int64
        public var chunkSize: Int64
        public var totalChunkCount: Int
        /// Inclusive byte ranges, the last one absorbs the remainder.
        public var ranges: [ClosedRange<Int64>]
    }

    public enum PlanError: Error, Equatable, LocalizedError {
        case empty, tooLarge
        public var errorDescription: String? {
            switch self {
            case .empty: return "Die Videodatei ist leer."
            case .tooLarge: return "TikTok akzeptiert über diese Schnittstelle höchstens 4 GB."
            }
        }
    }

    /// Chunk plan following TikTok's rule `total_chunk_count = floor(video_size / chunk_size)`.
    public static func chunkPlan(videoSize: Int64, preferredChunk: Int64 = 10 * 1024 * 1024) throws -> ChunkPlan {
        guard videoSize > 0 else { throw PlanError.empty }
        guard videoSize <= maxVideoBytes else { throw PlanError.tooLarge }
        if videoSize < minChunk {
            return ChunkPlan(videoSize: videoSize, chunkSize: videoSize, totalChunkCount: 1, ranges: [0...(videoSize - 1)])
        }
        var chunk = min(max(preferredChunk, minChunk), maxChunk)
        if videoSize / chunk > Int64(maxChunkCount) { chunk = (videoSize + Int64(maxChunkCount) - 1) / Int64(maxChunkCount) }
        var count = Int(videoSize / chunk)
        // The final chunk must not exceed 128 MB; with ≤ 64 MB chunks it never does, but keep the guard.
        while videoSize - Int64(count - 1) * chunk > maxFinalChunk { count += 1 }
        var ranges: [ClosedRange<Int64>] = []
        for index in 0..<count {
            let start = Int64(index) * chunk
            let end = index == count - 1 ? videoSize - 1 : start + chunk - 1
            ranges.append(start...end)
        }
        return ChunkPlan(videoSize: videoSize, chunkSize: chunk, totalChunkCount: count, ranges: ranges)
    }

    public static func inboxVideoInitRequest(accessToken: String, plan: ChunkPlan) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/post/publish/inbox/video/init/")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        let body: [String: [String: Any]] = ["source_info": [
            "source": "FILE_UPLOAD", "video_size": plan.videoSize, "chunk_size": plan.chunkSize, "total_chunk_count": plan.totalChunkCount
        ]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    public static func chunkRequest(uploadURL: URL, range: ClosedRange<Int64>, totalSize: Int64, mimeType: String) -> URLRequest {
        var request = URLRequest(url: uploadURL)
        request.httpMethod = "PUT"
        request.timeoutInterval = 300
        request.setValue(mimeType, forHTTPHeaderField: "Content-Type")
        request.setValue(String(range.count), forHTTPHeaderField: "Content-Length")
        request.setValue("bytes \(range.lowerBound)-\(range.upperBound)/\(totalSize)", forHTTPHeaderField: "Content-Range")
        return request
    }

    public static func statusRequest(accessToken: String, publishID: String) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/post/publish/status/fetch/")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["publish_id": publishID])
        return request
    }

    public struct InitResult: Equatable, Sendable {
        public var publishID: String
        public var uploadURL: URL
    }

    struct ErrorBody: Decodable { var code: String; var message: String? }

    public static func parseInit(_ data: Data) throws -> InitResult {
        struct Envelope: Decodable {
            struct Body: Decodable { var publish_id: String?; var upload_url: String? }
            var data: Body?
            var error: ErrorBody?
        }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { throw PlatformAPIError.decoding }
        if let error = envelope.error, error.code != "ok" { throw PlatformAPIError.api(readable(error.code, error.message)) }
        guard let id = envelope.data?.publish_id, let urlString = envelope.data?.upload_url, let url = URL(string: urlString) else {
            throw PlatformAPIError.decoding
        }
        return InitResult(publishID: id, uploadURL: url)
    }

    public enum PublishStatus: String, Sendable {
        case processingUpload = "PROCESSING_UPLOAD"
        case processingDownload = "PROCESSING_DOWNLOAD"
        case sentToInbox = "SEND_TO_USER_INBOX"
        case publishComplete = "PUBLISH_COMPLETE"
        case failed = "FAILED"
        case unknown

        public var displayName: String {
            switch self {
            case .processingUpload, .processingDownload: return "TikTok verarbeitet die Datei"
            case .sentToInbox: return "Im TikTok-Posteingang – dort fertigstellen"
            case .publishComplete: return "Von TikTok als veröffentlicht gemeldet"
            case .failed: return "Fehlgeschlagen"
            case .unknown: return "Unbekannt"
            }
        }
    }

    public static func parseStatus(_ data: Data) throws -> (status: PublishStatus, failReason: String?) {
        struct Envelope: Decodable {
            struct Body: Decodable { var status: String?; var fail_reason: String? }
            var data: Body?
            var error: ErrorBody?
        }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { throw PlatformAPIError.decoding }
        if let error = envelope.error, error.code != "ok" { throw PlatformAPIError.api(readable(error.code, error.message)) }
        return (PublishStatus(rawValue: envelope.data?.status ?? "") ?? .unknown, envelope.data?.fail_reason)
    }

    static func readable(_ code: String, _ message: String?) -> String {
        switch code {
        case "scope_not_authorized": return "TikTok: Die Berechtigung „video.upload“ fehlt. Account mit Upload-Berechtigung neu verbinden."
        case "spam_risk_too_many_pending_share": return "TikTok: Höchstens 5 offene Entwürfe pro 24 Stunden. Erst vorhandene Entwürfe in TikTok abschließen."
        case "unaudited_client_can_only_post_to_private_accounts": return "TikTok: Nicht geprüfte Apps dürfen nur an private Accounts senden."
        case "access_token_invalid": return "TikTok: Anmeldung abgelaufen – bitte Account neu verbinden."
        case "rate_limit_exceeded": return "TikTok: Zu viele Anfragen – bitte eine Minute warten."
        default: return "TikTok: \(message?.isEmpty == false ? message! : code)"
        }
    }
}
