import Foundation
import SwiftData
import AuthenticationServices
import UIKit
import CreatorStudioCore

@MainActor
enum MetricsService {
    struct ImportSummary {
        var accountSnapshots = 0
        var postSnapshots = 0
        var matchedPosts = 0
        var unmatchedRows = 0
        var issues: [ImportIssue] = []

        var text: String {
            var parts: [String] = []
            if accountSnapshots > 0 { parts.append("\(accountSnapshots) Account-Werte") }
            if postSnapshots > 0 { parts.append("\(postSnapshots) Beitragswerte (\(matchedPosts) Beiträgen zugeordnet)") }
            if unmatchedRows > 0 { parts.append("\(unmatchedRows) Zeilen ohne passenden Account") }
            if !issues.isEmpty { parts.append("\(issues.count) Hinweise") }
            return parts.isEmpty ? "Keine Daten importiert." : parts.joined(separator: " · ")
        }
    }

    static func normalizedHandle(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "@", with: "")
    }

    static func matchAccount(_ handle: String?, platform: String?, accounts: [SocialAccount], fallback: SocialAccount?) -> SocialAccount? {
        if let handle, !handle.isEmpty {
            let key = normalizedHandle(handle)
            if let match = accounts.first(where: { normalizedHandle($0.username) == key || $0.displayName.lowercased() == key }) {
                return match
            }
        }
        if fallback == nil, let platform, accounts.filter({ $0.platformName.lowercased() == platform.lowercased() }).count == 1 {
            return accounts.first { $0.platformName.lowercased() == platform.lowercased() }
        }
        return fallback
    }

    /// Applies a parsed CSV. Rows are attached to the matching account (handle column) or `targetAccount`.
    static func apply(_ result: MetricsImportResult, targetAccount: SocialAccount?, in context: ModelContext) -> ImportSummary {
        var summary = ImportSummary(issues: result.issues)
        let accounts = (try? context.fetch(FetchDescriptor<SocialAccount>())) ?? []
        let posts = (try? context.fetch(FetchDescriptor<ContentPost>())) ?? []
        for row in result.accountMetrics {
            guard let account = matchAccount(row.accountHandle, platform: row.platform, accounts: accounts, fallback: targetAccount) else {
                summary.unmatchedRows += 1
                continue
            }
            // Same account + same day replaces the earlier CSV value instead of duplicating it.
            let day = Calendar.current.startOfDay(for: row.date)
            if let existing = (account.metricSnapshots ?? []).first(where: { $0.source == .csv && Calendar.current.startOfDay(for: $0.capturedAt) == day }) {
                context.delete(existing)
            }
            let snapshot = AccountMetricSnapshot(account: account, capturedAt: row.date, source: .csv)
            snapshot.followers = row.followers
            snapshot.following = row.following
            snapshot.likes = row.likes
            snapshot.videoCount = row.videos
            snapshot.views = row.views
            snapshot.adSpend = row.adSpend
            context.insert(snapshot)
            summary.accountSnapshots += 1
        }
        for row in result.postMetrics {
            let account = matchAccount(row.accountHandle, platform: row.platform, accounts: accounts, fallback: targetAccount)
            let match = posts.first { post in
                if let url = row.url, !url.isEmpty, post.publishedURLString.trimmingCharacters(in: .whitespaces) == url { return true }
                if let title = row.title, !title.isEmpty, post.title.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(title) == .orderedSame {
                    return account == nil || post.account?.id == account?.id
                }
                return false
            }
            let snapshot = PostMetricSnapshot(post: match, account: account ?? match?.account, capturedAt: row.capturedDate ?? Date(), source: .csv)
            snapshot.views = row.views
            snapshot.likes = row.likes
            snapshot.comments = row.comments
            snapshot.shares = row.shares
            snapshot.saves = row.saves
            snapshot.adSpend = row.adSpend
            snapshot.externalTitle = row.title ?? ""
            snapshot.externalURLString = row.url ?? ""
            snapshot.externalPublishedAt = row.publishedDate
            context.insert(snapshot)
            summary.postSnapshots += 1
            if match != nil { summary.matchedPosts += 1 }
        }
        ActivityLog.add(.imported, title: "CSV importiert", detail: summary.text, in: context)
        return summary
    }

    // MARK: - CSV export

    static func accountMetricsCSV(_ snapshots: [AccountMetricSnapshot]) -> String {
        let iso = ISO8601DateFormatter()
        var rows = [["date", "account", "platform", "followers", "following", "likes", "videos", "views", "spend", "source", "recorded_at"]]
        for s in snapshots.sorted(by: { $0.capturedAt < $1.capturedAt }) {
            rows.append([iso.string(from: s.capturedAt), s.account?.username ?? "", s.account?.platformName ?? "",
                         s.followers.map(String.init) ?? "", s.following.map(String.init) ?? "", s.likes.map(String.init) ?? "",
                         s.videoCount.map(String.init) ?? "", s.views.map(String.init) ?? "", s.adSpend.map { String($0) } ?? "",
                         s.source.rawValue, iso.string(from: s.recordedAt)])
        }
        return CSV.write(rows, includeBOM: true)
    }

    static func postsCSV(_ posts: [ContentPost]) -> String {
        let iso = ISO8601DateFormatter()
        var rows = [["title", "account", "platform", "format", "category", "status", "priority", "scheduled_at", "published_at", "url",
                     "views", "likes", "comments", "shares", "caption", "hashtags"]]
        for p in posts.sorted(by: { ($0.scheduledAt ?? .distantFuture) < ($1.scheduledAt ?? .distantFuture) }) {
            let m = p.latestMetrics
            rows.append([p.title, p.account?.username ?? "", p.platform?.displayName ?? "", p.format?.name ?? "", p.category?.name ?? "",
                         p.status?.name ?? "", p.priority.displayName, p.scheduledAt.map { iso.string(from: $0) } ?? "",
                         p.publishedAt.map { iso.string(from: $0) } ?? "", p.publishedURLString,
                         m?.views.map(String.init) ?? "", m?.likes.map(String.init) ?? "", m?.comments.map(String.init) ?? "",
                         m?.shares.map(String.init) ?? "", p.caption, p.hashtags])
        }
        return CSV.write(rows, includeBOM: true)
    }
}

// MARK: - Official platform synchronisation

@MainActor
enum PlatformSyncService {
    enum SyncError: LocalizedError {
        case notConnected
        case unsupported(String)

        var errorDescription: String? {
            switch self {
            case .notConnected: return "Dieser Account ist mit keiner offiziellen Schnittstelle verbunden."
            case .unsupported(let text): return text
            }
        }
    }

    static func canSync(_ account: SocialAccount) -> Bool {
        guard let connection = account.connection, connection.isEnabled else { return false }
        switch connection.platform {
        case .youtube: return KeychainStore.has(KeychainStore.youtubeAPIKey) && !connection.externalIdentifier.isEmpty
        case .instagram, .tiktok: return KeychainStore.has(connection.credentialKey)
        default: return false
        }
    }

    /// Fetches official statistics and stores them as snapshots with source + timestamp.
    @discardableResult
    static func sync(_ account: SocialAccount, in context: ModelContext, session: URLSession = .shared) async throws -> String {
        guard let connection = account.connection, connection.isEnabled else { throw SyncError.notConnected }
        do {
            let (stats, posts, source) = try await fetch(connection: connection, session: session, context: context)
            let snapshot = AccountMetricSnapshot(account: account, capturedAt: stats.fetchedAt, source: source)
            snapshot.followers = stats.followers
            snapshot.following = stats.following
            snapshot.likes = stats.likes
            snapshot.videoCount = stats.videoCount
            snapshot.views = stats.totalViews
            snapshot.note = stats.unavailableFields.isEmpty ? "" : "Nicht verfügbar: " + stats.unavailableFields.joined(separator: ", ")
            context.insert(snapshot)
            var matched = 0
            for item in posts {
                let post = (account.posts ?? []).first { p in
                    if let url = item.url?.absoluteString, !p.publishedURLString.isEmpty, url.contains(p.publishedURLString) || p.publishedURLString.contains(item.externalID) {
                        return true
                    }
                    return p.publishedURLString.contains(item.externalID)
                }
                let postSnapshot = PostMetricSnapshot(post: post, account: account, capturedAt: stats.fetchedAt, source: source)
                postSnapshot.views = item.views
                postSnapshot.likes = item.likes
                postSnapshot.comments = item.comments
                postSnapshot.shares = item.shares
                postSnapshot.externalID = item.externalID
                postSnapshot.externalTitle = item.title ?? ""
                postSnapshot.externalURLString = item.url?.absoluteString ?? ""
                postSnapshot.externalPublishedAt = item.publishedAt
                context.insert(postSnapshot)
                if post != nil { matched += 1 }
            }
            connection.lastSyncAt = Date()
            connection.lastError = ""
            account.connectionKind = .authenticated
            let text = "\(source.displayName): Profilwerte + \(posts.count) Beiträge (\(matched) zugeordnet)"
            ActivityLog.add(.metricsAdded, title: "Statistiken aktualisiert", detail: "\(account.displayName) · \(text)", in: context)
            return text
        } catch {
            connection.lastError = error.localizedDescription
            throw error
        }
    }

    private static func fetch(connection: PlatformConnection, session: URLSession, context: ModelContext) async throws
        -> (PlatformAccountStats, [PlatformPostStats], MetricSource) {
        switch connection.platform {
        case .youtube:
            guard let key = KeychainStore.get(KeychainStore.youtubeAPIKey) else { throw PlatformAPIError.missingCredential("YouTube API-Key") }
            let (data, response) = try await session.data(for: YouTubeDataAPI.channelRequest(handleOrID: connection.externalIdentifier, apiKey: key))
            try YouTubeDataAPI.checkError(data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
            let parsed = try YouTubeDataAPI.parseChannel(data)
            var posts: [PlatformPostStats] = []
            if let uploads = parsed.uploadsPlaylistID {
                let (listData, listResponse) = try await session.data(for: YouTubeDataAPI.playlistItemsRequest(playlistID: uploads, apiKey: key))
                try YouTubeDataAPI.checkError(listData, statusCode: (listResponse as? HTTPURLResponse)?.statusCode ?? 0)
                let ids = try YouTubeDataAPI.parsePlaylistVideoIDs(listData)
                if !ids.isEmpty {
                    let (videoData, videoResponse) = try await session.data(for: YouTubeDataAPI.videosRequest(ids: ids, apiKey: key))
                    try YouTubeDataAPI.checkError(videoData, statusCode: (videoResponse as? HTTPURLResponse)?.statusCode ?? 0)
                    posts = try YouTubeDataAPI.parseVideos(videoData)
                }
            }
            return (parsed.stats, posts, .youtubeAPI)
        case .instagram:
            guard let token = KeychainStore.get(connection.credentialKey) else { throw PlatformAPIError.missingCredential("Instagram-Token") }
            let version = AppSettings.current(in: context).instagramAPIVersion
            let (data, response) = try await session.data(for: InstagramGraphAPI.meRequest(accessToken: token, version: version))
            try InstagramGraphAPI.checkError(data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
            let stats = try InstagramGraphAPI.parseMe(data)
            let (mediaData, mediaResponse) = try await session.data(for: InstagramGraphAPI.mediaRequest(accessToken: token, version: version))
            try InstagramGraphAPI.checkError(mediaData, statusCode: (mediaResponse as? HTTPURLResponse)?.statusCode ?? 0)
            return (stats, try InstagramGraphAPI.parseMedia(mediaData), .instagramAPI)
        case .tiktok:
            let token = try await PlatformAuthCoordinator.shared.validTikTokAccessToken(for: connection, context: context)
            let (data, _) = try await session.data(for: TikTokDisplayAPI.userInfoRequest(accessToken: token))
            let stats = try TikTokDisplayAPI.parseUserInfo(data)
            let (listData, _) = try await session.data(for: try TikTokDisplayAPI.videoListRequest(accessToken: token))
            let videos = try TikTokDisplayAPI.parseVideoList(listData).videos
            return (stats, videos, .tiktokAPI)
        default:
            throw SyncError.unsupported("Für \(connection.platform.displayName) gibt es keine offizielle Statistik-Schnittstelle in dieser Version.")
        }
    }
}

/// TikTok Login Kit via the private Mac media service. The client secret lives only on the Mac
/// (`Backend/.env`); the app receives tokens through a one-time handoff code and keeps them in the Keychain.
@MainActor
final class PlatformAuthCoordinator: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PlatformAuthCoordinator()
    private var session: ASWebAuthenticationSession?

    struct TokenResponse: Decodable {
        var access_token: String
        var refresh_token: String?
        var expires_in: Int?
        var scope: String?
        var open_id: String?
    }

    enum AuthError: LocalizedError {
        case serviceMissing, cancelled, invalidCallback, refreshFailed(String)
        var errorDescription: String? {
            switch self {
            case .serviceMissing: return "Für die TikTok-Anmeldung muss der Mac-Media-Service eingerichtet sein (siehe docs/API_SETUP.md)."
            case .cancelled: return "Anmeldung abgebrochen."
            case .invalidCallback: return "Ungültige Antwort der Anmeldung."
            case .refreshFailed(let text): return "Token konnte nicht erneuert werden: \(text)"
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }

    func handleCallback(_ url: URL) {
        // ASWebAuthenticationSession receives the callback directly; nothing to do for external opens.
    }

    private func serviceClient(context: ModelContext) throws -> MediaServiceClient {
        let settings = AppSettings.current(in: context)
        guard let base = MediaServiceClient.normalizeBaseURL(settings.mediaServiceURLString),
              let token = KeychainStore.get(KeychainStore.mediaServiceToken) else { throw AuthError.serviceMissing }
        return MediaServiceClient(baseURL: base, token: token)
    }

    func connectTikTok(connection: PlatformConnection, context: ModelContext) async throws {
        let client = try serviceClient(context: context)
        var startRequest = client.request("v1/oauth/tiktok/start", method: "POST")
        startRequest.timeoutInterval = 15
        let (startData, startResponse) = try await URLSession.shared.data(for: startRequest)
        guard (startResponse as? HTTPURLResponse)?.statusCode == 200,
              let start = try? JSONDecoder().decode([String: String].self, from: startData),
              let authURLString = start["authorize_url"], let authURL = URL(string: authURLString) else {
            throw AuthError.serviceMissing
        }
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "creatorstudio") { url, error in
                if let url { continuation.resume(returning: url) } else {
                    continuation.resume(throwing: (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin ? AuthError.cancelled : (error ?? AuthError.invalidCallback))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
            self.session = session
            session.start()
        }
        guard let handoff = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "handoff" })?.value else {
            throw AuthError.invalidCallback
        }
        let body = try JSONEncoder().encode(["handoff": handoff])
        let (tokenData, tokenResponse) = try await URLSession.shared.data(for: client.request("v1/oauth/tiktok/handoff", method: "POST", body: body))
        guard (tokenResponse as? HTTPURLResponse)?.statusCode == 200 else { throw AuthError.invalidCallback }
        store(try JSONDecoder().decode(TokenResponse.self, from: tokenData), connection: connection)
    }

    private func store(_ token: TokenResponse, connection: PlatformConnection) {
        KeychainStore.set(token.access_token, for: connection.credentialKey)
        if let refresh = token.refresh_token { KeychainStore.set(refresh, for: connection.credentialKey + "-refresh") }
        connection.tokenExpiresAt = token.expires_in.map { Date().addingTimeInterval(TimeInterval($0 - 60)) }
        if let scope = token.scope { connection.grantedScopes = scope.split(separator: ",").map { String($0) } }
        if let openID = token.open_id { connection.externalIdentifier = openID }
    }

    func validTikTokAccessToken(for connection: PlatformConnection, context: ModelContext) async throws -> String {
        if let token = KeychainStore.get(connection.credentialKey), (connection.tokenExpiresAt ?? .distantFuture) > Date() {
            return token
        }
        guard let refresh = KeychainStore.get(connection.credentialKey + "-refresh") else {
            throw PlatformAPIError.missingCredential("TikTok-Anmeldung abgelaufen – bitte neu verbinden")
        }
        let client = try serviceClient(context: context)
        let body = try JSONEncoder().encode(["refresh_token": refresh])
        let (data, response) = try await URLSession.shared.data(for: client.request("v1/oauth/tiktok/refresh", method: "POST", body: body))
        guard (response as? HTTPURLResponse)?.statusCode == 200, let token = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            throw AuthError.refreshFailed(String(data: data, encoding: .utf8) ?? "")
        }
        store(token, connection: connection)
        return token.access_token
    }
}
