import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Normalised account statistics from an official platform API.
public struct PlatformAccountStats: Equatable, Sendable {
    public var platform: SocialPlatform
    public var externalID: String?
    public var displayName: String?
    public var username: String?
    public var avatarURL: URL?
    public var followers: Int?
    public var following: Int?
    public var likes: Int?
    public var videoCount: Int?
    public var totalViews: Int?
    public var fetchedAt: Date
    /// Fields the API did not deliver (missing scope, hidden counter …).
    public var unavailableFields: [String]
    public var bio: String? = nil
    public var isVerified: Bool? = nil
    public var profileURL: URL? = nil
}

public struct PlatformPostStats: Equatable, Sendable {
    public var externalID: String
    public var title: String?
    public var url: URL?
    public var publishedAt: Date?
    public var views: Int?
    public var likes: Int?
    public var comments: Int?
    public var shares: Int?
    public var durationSeconds: Double?
    public var coverURL: URL? = nil
    public var description: String? = nil
    /// TikTok's own AI-generated-content flag as returned by the Display API (nil = not delivered).
    public var isAIGC: Bool? = nil
}

public enum PlatformAPIError: Error, Equatable, LocalizedError {
    case missingCredential(String)
    case http(Int, String)
    case api(String)
    case notFound(String)
    case decoding

    public var errorDescription: String? {
        switch self {
        case .missingCredential(let what): return "Zugangsdaten fehlen: \(what)"
        case .http(let code, let message): return "HTTP \(code): \(message)"
        case .api(let message): return message
        case .notFound(let what): return "Nicht gefunden: \(what)"
        case .decoding: return "Antwort der Plattform konnte nicht gelesen werden."
        }
    }
}

// MARK: - TikTok Display API v2

public enum TikTokDisplayAPI {
    public static let basicFields = ["open_id", "union_id", "avatar_url", "avatar_large_url", "display_name"]
    public static let profileFields = ["username", "bio_description", "profile_deep_link", "is_verified"]
    public static let statsFields = ["follower_count", "following_count", "likes_count", "video_count"]
    public static let userInfoFields = basicFields + profileFields + statsFields
    public static let videoFields = ["id", "title", "video_description", "create_time", "cover_image_url", "share_url", "duration",
                                     "view_count", "like_count", "comment_count", "share_count", "is_aigc"]
    public static let requiredScopes = TikTokScope.statistics.map(\.rawValue)

    /// Only requests fields covered by the granted scopes (asking for more makes TikTok reject the call).
    public static func fields(forGrantedScopes scopes: [String]) -> [String] {
        guard !scopes.isEmpty else { return userInfoFields }
        var fields = basicFields
        if scopes.contains(TikTokScope.profile.rawValue) { fields += profileFields }
        if scopes.contains(TikTokScope.stats.rawValue) { fields += statsFields }
        return fields
    }

    public static func userInfoRequest(accessToken: String, grantedScopes: [String] = []) -> URLRequest {
        var components = URLComponents(string: "https://open.tiktokapis.com/v2/user/info/")!
        components.queryItems = [URLQueryItem(name: "fields", value: fields(forGrantedScopes: grantedScopes).joined(separator: ","))]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    public static func videoListRequest(accessToken: String, cursor: Int64? = nil, maxCount: Int = 20) throws -> URLRequest {
        var components = URLComponents(string: "https://open.tiktokapis.com/v2/video/list/")!
        components.queryItems = [URLQueryItem(name: "fields", value: videoFields.joined(separator: ","))]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Int64] = ["max_count": Int64(min(max(maxCount, 1), 20))]
        if let cursor { body["cursor"] = cursor }
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    struct ErrorBody: Decodable { var code: String; var message: String? }
    struct UserEnvelope: Decodable {
        struct DataBody: Decodable { var user: User }
        struct User: Decodable {
            var open_id: String?
            var avatar_url: String?
            var avatar_large_url: String?
            var display_name: String?
            var username: String?
            var bio_description: String?
            var profile_deep_link: String?
            var is_verified: Bool?
            var follower_count: Int?
            var following_count: Int?
            var likes_count: Int?
            var video_count: Int?
        }
        var data: DataBody?
        var error: ErrorBody?
    }
    struct VideoEnvelope: Decodable {
        struct DataBody: Decodable { var videos: [Video]?; var cursor: Int64?; var has_more: Bool? }
        struct Video: Decodable {
            var id: String
            var title: String?
            var video_description: String?
            var create_time: Int64?
            var cover_image_url: String?
            var is_aigc: Bool?
            var share_url: String?
            var duration: Double?
            var view_count: Int?
            var like_count: Int?
            var comment_count: Int?
            var share_count: Int?
        }
        var data: DataBody?
        var error: ErrorBody?
    }

    public static func parseUserInfo(_ data: Data, fetchedAt: Date = Date()) throws -> PlatformAccountStats {
        guard let envelope = try? JSONDecoder().decode(UserEnvelope.self, from: data) else { throw PlatformAPIError.decoding }
        if let error = envelope.error, error.code != "ok" { throw PlatformAPIError.api("TikTok: \(error.message ?? error.code)") }
        guard let user = envelope.data?.user else { throw PlatformAPIError.decoding }
        var missing: [String] = []
        if user.follower_count == nil { missing.append("follower_count") }
        if user.likes_count == nil { missing.append("likes_count") }
        if user.video_count == nil { missing.append("video_count") }
        let avatar = (user.avatar_large_url ?? user.avatar_url).flatMap(URL.init(string:))
        return PlatformAccountStats(platform: .tiktok, externalID: user.open_id, displayName: user.display_name,
                                    username: user.username, avatarURL: avatar,
                                    followers: user.follower_count, following: user.following_count, likes: user.likes_count,
                                    videoCount: user.video_count, totalViews: nil, fetchedAt: fetchedAt, unavailableFields: missing,
                                    bio: user.bio_description, isVerified: user.is_verified,
                                    profileURL: user.profile_deep_link.flatMap(URL.init(string:)))
    }

    public static func parseVideoList(_ data: Data) throws -> (videos: [PlatformPostStats], cursor: Int64?, hasMore: Bool) {
        guard let envelope = try? JSONDecoder().decode(VideoEnvelope.self, from: data) else { throw PlatformAPIError.decoding }
        if let error = envelope.error, error.code != "ok" { throw PlatformAPIError.api("TikTok: \(error.message ?? error.code)") }
        let videos = (envelope.data?.videos ?? []).map { v in
            PlatformPostStats(externalID: v.id, title: v.title, url: v.share_url.flatMap(URL.init(string:)),
                              publishedAt: v.create_time.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                              views: v.view_count, likes: v.like_count, comments: v.comment_count, shares: v.share_count,
                              durationSeconds: v.duration, coverURL: v.cover_image_url.flatMap(URL.init(string:)),
                              description: v.video_description, isAIGC: v.is_aigc)
        }
        return (videos, envelope.data?.cursor, envelope.data?.has_more ?? false)
    }
}

// MARK: - YouTube Data API v3 (API key, public statistics)

public enum YouTubeDataAPI {
    public static func channelRequest(handleOrID: String, apiKey: String) -> URLRequest {
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/channels")!
        let trimmed = handleOrID.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter: URLQueryItem = trimmed.hasPrefix("UC") && trimmed.count == 24
            ? URLQueryItem(name: "id", value: trimmed)
            : URLQueryItem(name: "forHandle", value: trimmed.hasPrefix("@") ? trimmed : "@" + trimmed)
        components.queryItems = [URLQueryItem(name: "part", value: "snippet,statistics,contentDetails"), filter,
                                 URLQueryItem(name: "key", value: apiKey)]
        return URLRequest(url: components.url!)
    }

    public static func playlistItemsRequest(playlistID: String, apiKey: String, maxResults: Int = 25) -> URLRequest {
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/playlistItems")!
        components.queryItems = [URLQueryItem(name: "part", value: "contentDetails"),
                                 URLQueryItem(name: "playlistId", value: playlistID),
                                 URLQueryItem(name: "maxResults", value: String(min(max(maxResults, 1), 50))),
                                 URLQueryItem(name: "key", value: apiKey)]
        return URLRequest(url: components.url!)
    }

    public static func videosRequest(ids: [String], apiKey: String) -> URLRequest {
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/videos")!
        components.queryItems = [URLQueryItem(name: "part", value: "snippet,statistics,contentDetails"),
                                 URLQueryItem(name: "id", value: ids.prefix(50).joined(separator: ",")),
                                 URLQueryItem(name: "key", value: apiKey)]
        return URLRequest(url: components.url!)
    }

    struct ChannelList: Decodable {
        struct Item: Decodable {
            struct Snippet: Decodable {
                struct Thumbs: Decodable { struct T: Decodable { var url: String }; var high: T?; var medium: T?; var `default`: T? }
                var title: String?
                var customUrl: String?
                var thumbnails: Thumbs?
            }
            struct Statistics: Decodable {
                var viewCount: String?
                var subscriberCount: String?
                var hiddenSubscriberCount: Bool?
                var videoCount: String?
            }
            struct ContentDetails: Decodable { struct Related: Decodable { var uploads: String? }; var relatedPlaylists: Related? }
            var id: String
            var snippet: Snippet?
            var statistics: Statistics?
            var contentDetails: ContentDetails?
        }
        var items: [Item]?
    }

    struct PlaylistItems: Decodable {
        struct Item: Decodable { struct CD: Decodable { var videoId: String }; var contentDetails: CD }
        var items: [Item]?
    }

    struct VideoList: Decodable {
        struct Item: Decodable {
            struct Snippet: Decodable { var title: String?; var publishedAt: String? }
            struct Statistics: Decodable { var viewCount: String?; var likeCount: String?; var commentCount: String? }
            struct CD: Decodable { var duration: String? }
            var id: String
            var snippet: Snippet?
            var statistics: Statistics?
            var contentDetails: CD?
        }
        var items: [Item]?
    }

    struct GoogleError: Decodable { struct E: Decodable { var code: Int; var message: String }; var error: E }

    public static func checkError(_ data: Data, statusCode: Int) throws {
        guard !(200..<300).contains(statusCode) else { return }
        let message = (try? JSONDecoder().decode(GoogleError.self, from: data))?.error.message ?? "Unbekannter Fehler"
        throw PlatformAPIError.http(statusCode, message)
    }

    public static func parseChannel(_ data: Data, fetchedAt: Date = Date()) throws -> (stats: PlatformAccountStats, uploadsPlaylistID: String?) {
        guard let list = try? JSONDecoder().decode(ChannelList.self, from: data) else { throw PlatformAPIError.decoding }
        guard let item = list.items?.first else { throw PlatformAPIError.notFound("YouTube-Kanal") }
        let hidden = item.statistics?.hiddenSubscriberCount ?? false
        let subscribers = hidden ? nil : item.statistics?.subscriberCount.flatMap { Int($0) }
        var missing: [String] = []
        if subscribers == nil { missing.append(hidden ? "subscriberCount (verborgen)" : "subscriberCount") }
        let thumb = item.snippet?.thumbnails?.high?.url ?? item.snippet?.thumbnails?.medium?.url ?? item.snippet?.thumbnails?.default?.url
        let stats = PlatformAccountStats(platform: .youtube, externalID: item.id, displayName: item.snippet?.title,
                                         username: item.snippet?.customUrl, avatarURL: thumb.flatMap(URL.init(string:)),
                                         followers: subscribers, following: nil, likes: nil,
                                         videoCount: item.statistics?.videoCount.flatMap { Int($0) },
                                         totalViews: item.statistics?.viewCount.flatMap { Int($0) },
                                         fetchedAt: fetchedAt, unavailableFields: missing + ["likes (nicht über die API verfügbar)"])
        return (stats, item.contentDetails?.relatedPlaylists?.uploads)
    }

    public static func parsePlaylistVideoIDs(_ data: Data) throws -> [String] {
        guard let list = try? JSONDecoder().decode(PlaylistItems.self, from: data) else { throw PlatformAPIError.decoding }
        return (list.items ?? []).map(\.contentDetails.videoId)
    }

    public static func parseVideos(_ data: Data) throws -> [PlatformPostStats] {
        guard let list = try? JSONDecoder().decode(VideoList.self, from: data) else { throw PlatformAPIError.decoding }
        let iso = ISO8601DateFormatter()
        return (list.items ?? []).map { item in
            PlatformPostStats(externalID: item.id, title: item.snippet?.title,
                              url: URL(string: "https://www.youtube.com/watch?v=\(item.id)"),
                              publishedAt: item.snippet?.publishedAt.flatMap { iso.date(from: $0) },
                              views: item.statistics?.viewCount.flatMap { Int($0) },
                              likes: item.statistics?.likeCount.flatMap { Int($0) },
                              comments: item.statistics?.commentCount.flatMap { Int($0) },
                              shares: nil, durationSeconds: item.contentDetails?.duration.flatMap(parseISODuration))
        }
    }

    /// Parses ISO-8601 durations like "PT1M5S" or "PT1H2M3S".
    public static func parseISODuration(_ text: String) -> Double? {
        guard text.hasPrefix("P") else { return nil }
        var total = 0.0
        var number = ""
        var inTime = false
        for ch in text.dropFirst() {
            if ch == "T" { inTime = true; continue }
            if ch.isNumber || ch == "." { number.append(ch); continue }
            guard let value = Double(number) else { return nil }
            number = ""
            switch ch {
            case "D": total += value * 86_400
            case "H" where inTime: total += value * 3600
            case "M" where inTime: total += value * 60
            case "S" where inTime: total += value
            default: return nil
            }
        }
        return total
    }
}

// MARK: - Instagram API with Instagram Login (graph.instagram.com)

public enum InstagramGraphAPI {
    public static let defaultVersion = "v26.0"

    public static func meRequest(accessToken: String, version: String = defaultVersion) -> URLRequest {
        var components = URLComponents(string: "https://graph.instagram.com/\(version)/me")!
        components.queryItems = [URLQueryItem(name: "fields", value: "user_id,username,name,profile_picture_url,followers_count,follows_count,media_count"),
                                 URLQueryItem(name: "access_token", value: accessToken)]
        return URLRequest(url: components.url!)
    }

    public static func mediaRequest(accessToken: String, version: String = defaultVersion, limit: Int = 25) -> URLRequest {
        var components = URLComponents(string: "https://graph.instagram.com/\(version)/me/media")!
        components.queryItems = [URLQueryItem(name: "fields", value: "id,caption,media_type,permalink,timestamp,like_count,comments_count"),
                                 URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50))),
                                 URLQueryItem(name: "access_token", value: accessToken)]
        return URLRequest(url: components.url!)
    }

    struct Me: Decodable {
        var user_id: String?
        var id: String?
        var username: String?
        var name: String?
        var profile_picture_url: String?
        var followers_count: Int?
        var follows_count: Int?
        var media_count: Int?
    }
    struct MediaList: Decodable {
        struct Item: Decodable {
            var id: String
            var caption: String?
            var permalink: String?
            var timestamp: String?
            var like_count: Int?
            var comments_count: Int?
        }
        var data: [Item]?
    }
    struct GraphError: Decodable { struct E: Decodable { var message: String; var code: Int? }; var error: E }

    public static func checkError(_ data: Data, statusCode: Int) throws {
        if let error = try? JSONDecoder().decode(GraphError.self, from: data) {
            throw PlatformAPIError.api("Instagram: \(error.error.message)")
        }
        guard (200..<300).contains(statusCode) else { throw PlatformAPIError.http(statusCode, "Instagram-Anfrage fehlgeschlagen") }
    }

    public static func parseMe(_ data: Data, fetchedAt: Date = Date()) throws -> PlatformAccountStats {
        guard let me = try? JSONDecoder().decode(Me.self, from: data) else { throw PlatformAPIError.decoding }
        var missing: [String] = []
        if me.followers_count == nil { missing.append("followers_count") }
        if me.media_count == nil { missing.append("media_count") }
        return PlatformAccountStats(platform: .instagram, externalID: me.user_id ?? me.id, displayName: me.name,
                                    username: me.username, avatarURL: me.profile_picture_url.flatMap(URL.init(string:)),
                                    followers: me.followers_count, following: me.follows_count, likes: nil,
                                    videoCount: me.media_count, totalViews: nil, fetchedAt: fetchedAt,
                                    unavailableFields: missing + ["likes (Summe nicht über die API verfügbar)"])
    }

    public static func parseMedia(_ data: Data) throws -> [PlatformPostStats] {
        guard let list = try? JSONDecoder().decode(MediaList.self, from: data) else { throw PlatformAPIError.decoding }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return (list.data ?? []).map { item in
            PlatformPostStats(externalID: item.id, title: item.caption.map { String($0.prefix(80)) },
                              url: item.permalink.flatMap(URL.init(string:)),
                              publishedAt: item.timestamp.flatMap { formatter.date(from: $0) },
                              views: nil, likes: item.like_count, comments: item.comments_count, shares: nil, durationSeconds: nil)
        }
    }
}
