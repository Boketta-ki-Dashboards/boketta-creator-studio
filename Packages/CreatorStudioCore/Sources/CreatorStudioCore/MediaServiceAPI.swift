import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - DTOs shared with Backend/media_service (see docs/DOWNLOADER_SETUP.md)

public struct MediaServiceHealth: Codable, Equatable, Sendable {
    public var status: String
    public var version: String
    public var ytDlpVersion: String?
    public var ffmpegAvailable: Bool
    public var ffprobeAvailable: Bool
    public var javascriptRuntime: String?
    public var supportedPlatforms: [String]
    public var activeJobs: Int
    /// "local" (Mac) or "cloud" (container) – nil for 0.2 services.
    public var mode: String?

    /// Used when a successful analysis proves the service is up but no health payload is at hand.
    public static let placeholder = MediaServiceHealth(status: "ok", version: "", ytDlpVersion: nil, ffmpegAvailable: true,
                                                       ffprobeAvailable: true, javascriptRuntime: nil, supportedPlatforms: [],
                                                       activeJobs: 0, mode: nil)

    public init(status: String, version: String, ytDlpVersion: String?, ffmpegAvailable: Bool, ffprobeAvailable: Bool,
                javascriptRuntime: String?, supportedPlatforms: [String], activeJobs: Int, mode: String? = nil) {
        self.status = status
        self.version = version
        self.ytDlpVersion = ytDlpVersion
        self.ffmpegAvailable = ffmpegAvailable
        self.ffprobeAvailable = ffprobeAvailable
        self.javascriptRuntime = javascriptRuntime
        self.supportedPlatforms = supportedPlatforms
        self.activeJobs = activeJobs
        self.mode = mode
    }

    enum CodingKeys: String, CodingKey {
        case status, version, mode
        case ytDlpVersion = "yt_dlp_version"
        case ffmpegAvailable = "ffmpeg_available"
        case ffprobeAvailable = "ffprobe_available"
        case javascriptRuntime = "javascript_runtime"
        case supportedPlatforms = "supported_platforms"
        case activeJobs = "active_jobs"
    }
}

public struct MediaServiceFormat: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id: String
    public var label: String
    /// "video" (with audio), "audio"
    public var kind: String
    public var height: Int?
    public var width: Int?
    public var fps: Double?
    public var videoCodec: String?
    public var audioCodec: String?
    public var sourceExtension: String?
    public var estimatedBytes: Int64?
    public var estimateIsApproximate: Bool
    /// Output containers that can be produced without re-encoding the video stream.
    public var containers: [String]
    public var note: String?

    enum CodingKeys: String, CodingKey {
        case id, label, kind, height, width, fps, note, containers
        case videoCodec = "video_codec"
        case audioCodec = "audio_codec"
        case sourceExtension = "source_ext"
        case estimatedBytes = "estimated_bytes"
        case estimateIsApproximate = "estimate_is_approximate"
    }
}

public struct MediaServiceAnalysis: Codable, Equatable, Sendable {
    public var url: String
    public var platform: String
    public var extractor: String
    public var title: String
    public var uploader: String?
    public var durationSeconds: Double?
    public var thumbnailURL: String?
    public var webpageURL: String?
    public var formats: [MediaServiceFormat]

    enum CodingKeys: String, CodingKey {
        case url, platform, extractor, title, uploader, formats
        case durationSeconds = "duration_seconds"
        case thumbnailURL = "thumbnail_url"
        case webpageURL = "webpage_url"
    }
}

public enum RightsBasis: String, Codable, CaseIterable, Sendable {
    case ownContent = "own_content"
    case licensed = "licensed"
    case creativeCommons = "creative_commons"
    case publicDomain = "public_domain"

    public var displayName: String {
        switch self {
        case .ownContent: return "Eigener Inhalt"
        case .licensed: return "Lizenz / ausdrückliche Erlaubnis"
        case .creativeCommons: return "Creative-Commons-Lizenz"
        case .publicDomain: return "Gemeinfrei"
        }
    }
}

public struct MediaServiceJobRequest: Codable, Equatable, Sendable {
    public var url: String
    public var formatID: String
    public var container: String
    public var rightsBasis: RightsBasis

    public init(url: String, formatID: String, container: String, rightsBasis: RightsBasis) {
        self.url = url
        self.formatID = formatID
        self.container = container
        self.rightsBasis = rightsBasis
    }

    enum CodingKeys: String, CodingKey {
        case url, container
        case formatID = "format_id"
        case rightsBasis = "rights_basis"
    }
}

public struct MediaServiceFile: Codable, Equatable, Sendable {
    public var name: String
    public var sizeBytes: Int64
    public var sha256: String
    public var mimeType: String
    public var durationSeconds: Double?
    public var width: Int?
    public var height: Int?
    public var videoCodec: String?
    public var audioCodec: String?

    enum CodingKeys: String, CodingKey {
        case name, sha256, width, height
        case sizeBytes = "size_bytes"
        case mimeType = "mime_type"
        case durationSeconds = "duration_seconds"
        case videoCodec = "video_codec"
        case audioCodec = "audio_codec"
    }
}

public struct MediaServiceJob: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable {
        case queued, downloading, processing, verifying, completed, failed, cancelled
    }

    public var id: String
    public var state: State
    public var progress: Double
    public var downloadedBytes: Int64?
    public var totalBytes: Int64?
    public var speedBytesPerSecond: Double?
    public var etaSeconds: Double?
    public var error: String?
    public var title: String?
    public var file: MediaServiceFile?

    enum CodingKeys: String, CodingKey {
        case id, state, progress, error, title, file
        case downloadedBytes = "downloaded_bytes"
        case totalBytes = "total_bytes"
        case speedBytesPerSecond = "speed_bps"
        case etaSeconds = "eta_seconds"
    }
}

struct MediaServiceErrorBody: Codable {
    var detail: String
}

public enum MediaServiceError: Error, Equatable, LocalizedError {
    case notConfigured
    case unreachable(String)
    case unauthorized
    case rejected(String)
    case server(Int, String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "Der Mac-Media-Service ist nicht eingerichtet."
        case .unreachable(let reason): return "Mac-Media-Service nicht erreichbar (\(reason)). Ist der Mac eingeschaltet und im selben Netzwerk?"
        case .unauthorized: return "Zugriff verweigert: Das Service-Token ist falsch."
        case .rejected(let message): return message
        case .server(let code, let message): return "Serverfehler \(code): \(message)"
        case .invalidResponse: return "Ungültige Antwort vom Mac-Media-Service."
        }
    }
}

/// HTTP client for the optional self-hosted Mac media service.
public struct MediaServiceClient: Sendable {
    public var baseURL: URL
    public var token: String
    public var session: URLSession
    public var timeout: TimeInterval

    public init(baseURL: URL, token: String, session: URLSession = .shared, timeout: TimeInterval = 20) {
        self.baseURL = baseURL
        self.token = token
        self.session = session
        self.timeout = timeout
    }

    /// Validates a user-entered service address ("192.168.1.20:8787", "http://mac.local:8787").
    public static func normalizeBaseURL(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let host = url.host, !host.isEmpty, url.user == nil else { return nil }
        return url
    }

    public func request(_ path: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    public func fileRequest(jobID: String) -> URLRequest {
        var request = self.request("v1/jobs/\(jobID)/file")
        request.timeoutInterval = 600
        return request
    }

    public func health() async throws -> MediaServiceHealth {
        try await send(request("v1/health"))
    }

    public func analyze(url: String) async throws -> MediaServiceAnalysis {
        var req = request("v1/analyze", method: "POST", body: try JSONEncoder().encode(["url": url]))
        req.timeoutInterval = 90
        return try await send(req)
    }

    public func createJob(_ job: MediaServiceJobRequest) async throws -> MediaServiceJob {
        try await send(request("v1/jobs", method: "POST", body: try JSONEncoder().encode(job)))
    }

    public func job(id: String) async throws -> MediaServiceJob {
        try await send(request("v1/jobs/\(id)"))
    }

    public func cancel(id: String) async throws -> MediaServiceJob {
        try await send(request("v1/jobs/\(id)/cancel", method: "POST"))
    }

    public func delete(id: String) async throws {
        let (_, response) = try await perform(request("v1/jobs/\(id)", method: "DELETE"))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
            throw MediaServiceError.invalidResponse
        }
    }

    func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch let error as URLError {
            throw MediaServiceError.unreachable(error.localizedDescription)
        }
    }

    func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await perform(request)
        guard let http = response as? HTTPURLResponse else { throw MediaServiceError.invalidResponse }
        return try Self.decode(data: data, statusCode: http.statusCode)
    }

    public static func decode<T: Decodable>(data: Data, statusCode: Int) throws -> T {
        switch statusCode {
        case 200..<300:
            do { return try JSONDecoder().decode(T.self, from: data) } catch { throw MediaServiceError.invalidResponse }
        case 401, 403:
            throw MediaServiceError.unauthorized
        case 400, 404, 409, 413, 415, 422, 429:
            let message = (try? JSONDecoder().decode(MediaServiceErrorBody.self, from: data))?.detail ?? "Anfrage abgelehnt."
            throw MediaServiceError.rejected(message)
        default:
            let message = (try? JSONDecoder().decode(MediaServiceErrorBody.self, from: data))?.detail ?? "Unbekannter Fehler"
            throw MediaServiceError.server(statusCode, message)
        }
    }
}
