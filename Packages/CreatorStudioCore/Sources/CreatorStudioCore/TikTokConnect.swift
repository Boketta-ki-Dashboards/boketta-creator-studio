import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// OAuth token set as returned by TikTok's `/v2/oauth/token/` (passed through by the
/// Boketta Connect worker or the optional Mac service). Values are never logged.
public struct OAuthTokenBundle: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    /// Seconds until the access token expires (TikTok: currently 2 hours).
    public var expiresIn: Int?
    /// Seconds until the refresh token expires (TikTok: 180 days, rotated on every refresh).
    public var refreshExpiresIn: Int?
    public var scope: String?
    public var openID: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case refreshExpiresIn = "refresh_expires_in"
        case scope
        case openID = "open_id"
    }

    public init(accessToken: String, refreshToken: String? = nil, expiresIn: Int? = nil, refreshExpiresIn: Int? = nil,
                scope: String? = nil, openID: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.refreshExpiresIn = refreshExpiresIn
        self.scope = scope
        self.openID = openID
    }

    public var scopes: [String] {
        (scope ?? "").split(whereSeparator: { $0 == "," || $0 == " " }).map { String($0) }.filter { !$0.isEmpty }
    }

    /// Expiry with a safety margin so a request never starts with an almost expired token.
    public func accessExpiry(issuedAt: Date, safetyMargin: TimeInterval = 120) -> Date? {
        expiresIn.map { issuedAt.addingTimeInterval(max(0, TimeInterval($0) - safetyMargin)) }
    }

    public func refreshExpiry(issuedAt: Date) -> Date? {
        refreshExpiresIn.map { issuedAt.addingTimeInterval(TimeInterval($0)) }
    }
}

/// TikTok scopes used by Creator Studio. Each one must be enabled for the app in the
/// TikTok developer portal; the user grants them in the official login dialog.
public enum TikTokScope: String, CaseIterable, Sendable {
    case basic = "user.info.basic"
    case profile = "user.info.profile"
    case stats = "user.info.stats"
    case videoList = "video.list"
    case videoUpload = "video.upload"

    public static let statistics: [TikTokScope] = [.basic, .profile, .stats, .videoList]

    public var displayName: String {
        switch self {
        case .basic: return "Profilbild & Name"
        case .profile: return "Benutzername & Profilbeschreibung"
        case .stats: return "Follower, Likes, Videoanzahl"
        case .videoList: return "Öffentliche Videos mit Aufrufen/Likes/Kommentaren/Shares"
        case .videoUpload: return "Videos als Entwurf an TikTok senden"
        }
    }
}

/// Result of the custom-scheme callback `creatorstudio://oauth/tiktok?...`.
public enum OAuthCallbackResult: Equatable, Sendable {
    case handoff(String)
    case failure(code: String, description: String)

    public static func parse(_ url: URL) -> OAuthCallbackResult? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let items = Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        if let handoff = items["handoff"], !handoff.isEmpty { return .handoff(handoff) }
        if let error = items["error"], !error.isEmpty {
            return .failure(code: error, description: items["error_description"] ?? "")
        }
        return nil
    }
}

/// Client for the OAuth broker – either the free Boketta Connect worker (recommended,
/// works without the Mac) or the optional Mac media service. Both expose the same paths.
public struct ConnectServiceClient: Sendable {
    public var baseURL: URL
    public var appToken: String

    public init(baseURL: URL, appToken: String) {
        self.baseURL = baseURL
        self.appToken = appToken
    }

    public struct Health: Codable, Equatable, Sendable {
        public var ok: Bool
        public var service: String?
        public var version: String?
        public var tiktokConfigured: Bool?
        public var redirectURI: String?

        enum CodingKeys: String, CodingKey {
            case ok, service, version
            case tiktokConfigured = "tiktok_configured"
            case redirectURI = "redirect_uri"
        }
    }

    public struct StartResponse: Codable, Equatable, Sendable {
        public var authorizeURL: String
        enum CodingKeys: String, CodingKey { case authorizeURL = "authorize_url" }
    }

    func makeRequest(_ path: String, method: String = "GET", json: [String: String]? = nil, timeout: TimeInterval = 30) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Bearer \(appToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        }
        return request
    }

    public func healthRequest() -> URLRequest { makeRequest("v1/health", timeout: 20) }
    public func startRequest(scopes: [TikTokScope]) -> URLRequest {
        makeRequest("v1/oauth/tiktok/start", method: "POST", json: ["scope": scopes.map(\.rawValue).joined(separator: ",")])
    }
    public func handoffRequest(_ handoff: String) -> URLRequest {
        makeRequest("v1/oauth/tiktok/handoff", method: "POST", json: ["handoff": handoff])
    }
    public func refreshRequest(refreshToken: String) -> URLRequest {
        makeRequest("v1/oauth/tiktok/refresh", method: "POST", json: ["refresh_token": refreshToken])
    }
    public func revokeRequest(accessToken: String) -> URLRequest {
        makeRequest("v1/oauth/tiktok/revoke", method: "POST", json: ["token": accessToken])
    }

    /// Maps HTTP + JSON error bodies (`{"error": "...", "message": "..."}`) to readable German errors.
    public static func decode<T: Decodable>(_ type: T.Type, data: Data, statusCode: Int) throws -> T {
        if (200..<300).contains(statusCode), let value = try? JSONDecoder().decode(T.self, from: data) { return value }
        let body = try? JSONDecoder().decode(ConnectErrorBody.self, from: data)
        let message = body?.message ?? body?.detail ?? body?.error ?? String(data: data.prefix(200), encoding: .utf8) ?? ""
        switch statusCode {
        case 401, 403: throw ConnectServiceError.unauthorized
        case 404: throw ConnectServiceError.notConfigured(message)
        case 410: throw ConnectServiceError.handoffExpired
        case 200..<300: throw ConnectServiceError.invalidResponse
        default: throw ConnectServiceError.server(statusCode, message)
        }
    }
}

struct ConnectErrorBody: Decodable {
    var error: String?
    var message: String?
    var detail: String?
}

public enum ConnectServiceError: Error, Equatable, LocalizedError {
    case notConfigured(String)
    case unauthorized
    case handoffExpired
    case invalidResponse
    case server(Int, String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let text):
            return "Der Verbindungsdienst ist nicht vollständig eingerichtet\(text.isEmpty ? "" : " (\(text))"). Siehe docs/TIKTOK_QUICKSTART.md."
        case .unauthorized: return "Der Verbindungsdienst hat das App-Token abgelehnt. Prüfe das Token in Einstellungen → Verbindungen."
        case .handoffExpired: return "Die Anmeldung ist abgelaufen (Übergabe älter als 2 Minuten). Bitte erneut verbinden."
        case .invalidResponse: return "Unerwartete Antwort des Verbindungsdienstes."
        case .server(let code, let text): return "Verbindungsdienst meldet HTTP \(code)\(text.isEmpty ? "" : ": \(text)")"
        }
    }
}

/// When to refresh account statistics. iOS decides when background refreshes really run,
/// so this only answers "is a refresh due" – it never promises an interval.
public enum StatsRefreshPolicy {
    public static let foregroundInterval: TimeInterval = 30 * 60
    public static let backgroundInterval: TimeInterval = 4 * 3600

    public static func isDue(lastSync: Date?, now: Date = Date(), interval: TimeInterval = foregroundInterval) -> Bool {
        guard let lastSync else { return true }
        return now.timeIntervalSince(lastSync) >= interval
    }

    public static func needsTokenRefresh(expiresAt: Date?, now: Date = Date()) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= now
    }
}

/// Official oEmbed endpoints (no login, no key) – used for link previews only.
public enum OEmbed {
    public struct Info: Codable, Equatable, Sendable {
        public var title: String?
        public var authorName: String?
        public var thumbnailURL: String?
        public var providerName: String?

        enum CodingKeys: String, CodingKey {
            case title
            case authorName = "author_name"
            case thumbnailURL = "thumbnail_url"
            case providerName = "provider_name"
        }
    }

    public static func request(for url: URL, platform: SocialPlatform) -> URLRequest? {
        let endpoint: String
        switch platform {
        case .tiktok: endpoint = "https://www.tiktok.com/oembed"
        case .youtube: endpoint = "https://www.youtube.com/oembed"
        default: return nil // Instagram oEmbed requires an app token.
        }
        var components = URLComponents(string: endpoint)!
        components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString), URLQueryItem(name: "format", value: "json")]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 12
        return request
    }

    public static func parse(_ data: Data) -> Info? { try? JSONDecoder().decode(Info.self, from: data) }
}
