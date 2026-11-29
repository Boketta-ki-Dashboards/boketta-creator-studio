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

    /// A new history snapshot is written when values changed or this much time passed;
    /// otherwise the latest API snapshot is only marked as freshly confirmed.
    static let snapshotInterval: TimeInterval = 3 * 3600

    static func canSync(_ account: SocialAccount) -> Bool {
        guard let connection = account.connection, connection.isEnabled else { return false }
        switch connection.platform {
        case .youtube: return KeychainStore.has(KeychainStore.youtubeAPIKey) && !connection.externalIdentifier.isEmpty
        case .instagram: return KeychainStore.has(connection.credentialKey)
        case .tiktok: return KeychainStore.has(connection.credentialKey) || KeychainStore.has(connection.refreshCredentialKey)
        default: return false
        }
    }

    /// Fetches official statistics and stores them as snapshots with source + timestamp.
    @discardableResult
    static func sync(_ account: SocialAccount, in context: ModelContext, session: URLSession = .shared) async throws -> String {
        guard let connection = account.connection, connection.isEnabled else { throw SyncError.notConnected }
        do {
            let (stats, posts, source) = try await fetch(connection: connection, session: session, context: context)
            applyProfile(stats, to: account, connection: connection)
            await loadAvatarIfNeeded(stats.avatarURL, account: account, session: session)
            storeAccountSnapshot(stats, source: source, account: account, context: context)
            let matched = storePostSnapshots(posts, source: source, account: account, fetchedAt: stats.fetchedAt, context: context)
            connection.lastSyncAt = Date()
            if !posts.isEmpty { connection.lastVideoSyncAt = Date() }
            connection.lastError = ""
            account.connectionKind = .authenticated
            try? context.save()
            let text = "\(source.displayName): Profilwerte + \(posts.count) Beiträge (\(matched) zugeordnet)"
            ActivityLog.add(.metricsAdded, title: "Statistiken aktualisiert", detail: "\(account.displayName) · \(text)", in: context)
            return text
        } catch {
            connection.lastError = error.localizedDescription
            try? context.save()
            throw error
        }
    }

    /// Refreshes every account with a working official connection. Errors are stored per
    /// account; the function itself never throws so one broken account does not stop others.
    @discardableResult
    static func syncAll(in context: ModelContext, onlyIfDue: Bool, session: URLSession = .shared) async -> (updated: Int, failed: Int) {
        let accounts = ((try? context.fetch(FetchDescriptor<SocialAccount>())) ?? []).filter { !$0.isArchived && canSync($0) }
        var updated = 0, failed = 0
        for account in accounts {
            if onlyIfDue, !StatsRefreshPolicy.isDue(lastSync: account.connection?.lastSyncAt) { continue }
            do {
                try await sync(account, in: context, session: session)
                updated += 1
            } catch {
                failed += 1
            }
        }
        return (updated, failed)
    }

    private static func applyProfile(_ stats: PlatformAccountStats, to account: SocialAccount, connection: PlatformConnection) {
        if let name = stats.displayName, !name.isEmpty { connection.profileDisplayName = name }
        if let username = stats.username, !username.isEmpty {
            connection.profileUsername = username
            if account.username.trimmingCharacters(in: .whitespaces).isEmpty { account.username = username }
        }
        if let bio = stats.bio, !bio.isEmpty, account.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { account.bio = bio }
        if let url = stats.profileURL, account.profileURLString.isEmpty { account.profileURLString = url.absoluteString }
    }

    private static func loadAvatarIfNeeded(_ url: URL?, account: SocialAccount, session: URLSession) async {
        guard let url, account.profileImageData == nil || account.connection?.lastSyncAt == nil
                || Date().timeIntervalSince(account.connection?.lastSyncAt ?? .distantPast) > 24 * 3600 else { return }
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data) else { return }
        let size = CGSize(width: 256, height: 256)
        let rendered = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        account.profileImageData = rendered.jpegData(compressionQuality: 0.85)
    }

    private static func storeAccountSnapshot(_ stats: PlatformAccountStats, source: MetricSource, account: SocialAccount, context: ModelContext) {
        let latestAPI = account.sortedSnapshots.last { $0.source == source }
        if let latestAPI, latestAPI.followers == stats.followers, latestAPI.likes == stats.likes, latestAPI.videoCount == stats.videoCount,
           latestAPI.following == stats.following, stats.fetchedAt.timeIntervalSince(latestAPI.capturedAt) < snapshotInterval {
            latestAPI.recordedAt = stats.fetchedAt
            return
        }
        let snapshot = AccountMetricSnapshot(account: account, capturedAt: stats.fetchedAt, source: source)
        snapshot.followers = stats.followers
        snapshot.following = stats.following
        snapshot.likes = stats.likes
        snapshot.videoCount = stats.videoCount
        snapshot.views = stats.totalViews
        snapshot.note = stats.unavailableFields.isEmpty ? "" : "Nicht verfügbar: " + stats.unavailableFields.joined(separator: ", ")
        context.insert(snapshot)
    }

    private static func storePostSnapshots(_ items: [PlatformPostStats], source: MetricSource, account: SocialAccount, fetchedAt: Date,
                                           context: ModelContext) -> Int {
        var matched = 0
        let existing = Dictionary(grouping: account.postMetricSnapshots ?? [], by: \.externalID)
        for item in items {
            let post = (account.posts ?? []).first { p in
                if !p.externalVideoID.isEmpty { return p.externalVideoID == item.externalID }
                guard !p.publishedURLString.isEmpty else { return false }
                return p.publishedURLString.contains(item.externalID)
                    || (item.url.map { $0.absoluteString.contains(p.publishedURLString) } ?? false)
            }
            if let post, post.externalVideoID.isEmpty { post.externalVideoID = item.externalID }
            if let post, post.publishedAt == nil, let date = item.publishedAt { post.publishedAt = date }
            if let last = existing[item.externalID]?.max(by: { $0.capturedAt < $1.capturedAt }),
               last.views == item.views, last.likes == item.likes, last.comments == item.comments, last.shares == item.shares,
               fetchedAt.timeIntervalSince(last.capturedAt) < snapshotInterval {
                last.recordedAt = fetchedAt
                if last.post == nil, let post { last.post = post }
                if post != nil { matched += 1 }
                continue
            }
            let snapshot = PostMetricSnapshot(post: post, account: account, capturedAt: fetchedAt, source: source)
            snapshot.views = item.views
            snapshot.likes = item.likes
            snapshot.comments = item.comments
            snapshot.shares = item.shares
            snapshot.externalID = item.externalID
            snapshot.externalTitle = item.title ?? item.description ?? ""
            snapshot.externalURLString = item.url?.absoluteString ?? ""
            snapshot.externalPublishedAt = item.publishedAt
            context.insert(snapshot)
            if post != nil { matched += 1 }
        }
        return matched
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
            let (data, response) = try await session.data(for: TikTokDisplayAPI.userInfoRequest(accessToken: token, grantedScopes: connection.grantedScopes))
            if (response as? HTTPURLResponse)?.statusCode == 401 {
                throw PlatformAPIError.missingCredential("TikTok-Anmeldung abgelaufen – bitte neu verbinden")
            }
            let stats = try TikTokDisplayAPI.parseUserInfo(data)
            var videos: [PlatformPostStats] = []
            if connection.grantedScopes.isEmpty || connection.hasScope(.videoList) {
                var cursor: Int64?
                for _ in 0..<3 { // newest 60 public videos – enough for analytics, well inside rate limits
                    let (listData, _) = try await session.data(for: try TikTokDisplayAPI.videoListRequest(accessToken: token, cursor: cursor))
                    let page = try TikTokDisplayAPI.parseVideoList(listData)
                    videos += page.videos
                    guard page.hasMore, let next = page.cursor else { break }
                    cursor = next
                }
            }
            return (stats, videos, .tiktokAPI)
        default:
            throw SyncError.unsupported("Für \(connection.platform.displayName) gibt es keine offizielle Statistik-Schnittstelle in dieser Version.")
        }
    }
}

/// TikTok Login Kit for Web through a private OAuth broker: the free Boketta Connect worker
/// (recommended, works without the Mac) or the optional Mac media service. The client secret
/// stays on the broker; the app receives tokens via a one-time handoff code and keeps them in
/// the Keychain. Several TikTok accounts can be connected independently.
@MainActor
final class PlatformAuthCoordinator: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PlatformAuthCoordinator()
    private var session: ASWebAuthenticationSession?

    enum AuthError: LocalizedError {
        case brokerMissing, cancelled, invalidCallback, denied(String), duplicate(String), refreshFailed(String)
        var errorDescription: String? {
            switch self {
            case .brokerMissing:
                return "Für die TikTok-Anmeldung wird der Verbindungsdienst benötigt (Einstellungen → Verbindungen). Anleitung: docs/TIKTOK_QUICKSTART.md."
            case .cancelled: return "Anmeldung abgebrochen."
            case .invalidCallback: return "Ungültige Antwort der Anmeldung."
            case .denied(let text): return "TikTok hat die Anmeldung nicht bestätigt: \(text)"
            case .duplicate(let name): return "Dieser TikTok-Account ist bereits mit „\(name)“ verbunden. Melde dich bei TikTok mit dem anderen Account an."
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

    /// Cloud broker first, the Mac service as fallback (identical API).
    static func broker(context: ModelContext) -> (client: ConnectServiceClient, kind: String)? {
        let settings = AppSettings.current(in: context)
        if let base = MediaServiceClient.normalizeBaseURL(settings.connectServiceURLString),
           let token = KeychainStore.get(KeychainStore.connectAppToken) {
            return (ConnectServiceClient(baseURL: base, appToken: token), "cloud")
        }
        if let base = MediaServiceClient.normalizeBaseURL(settings.mediaServiceURLString),
           let token = KeychainStore.get(KeychainStore.mediaServiceToken) {
            return (ConnectServiceClient(baseURL: base, appToken: token), "mac")
        }
        return nil
    }

    private func perform<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)
        return try ConnectServiceClient.decode(type, data: data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Official TikTok login in an ephemeral browser session (no shared cookies), so a
    /// different TikTok account can be chosen for every Creator Studio account.
    func connectTikTok(account: SocialAccount, scopes: [TikTokScope] = TikTokScope.statistics, context: ModelContext) async throws {
        guard let broker = Self.broker(context: context) else { throw AuthError.brokerMissing }
        let start = try await perform(broker.client.startRequest(scopes: scopes), as: ConnectServiceClient.StartResponse.self)
        guard let authURL = URL(string: start.authorizeURL), authURL.host?.hasSuffix("tiktok.com") == true else { throw AuthError.invalidCallback }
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
        switch OAuthCallbackResult.parse(callback) {
        case .failure(let code, let description)?:
            throw code == "access_denied" ? AuthError.cancelled : AuthError.denied(description.isEmpty ? code : description)
        case .handoff(let handoff)?:
            let tokens = try await perform(broker.client.handoffRequest(handoff), as: OAuthTokenBundle.self)
            try ensureNotConnectedElsewhere(openID: tokens.openID, account: account, context: context)
            let connection = account.connection ?? {
                let created = PlatformConnection(platform: .tiktok)
                context.insert(created)
                account.connection = created
                return created
            }()
            store(tokens, connection: connection, broker: broker.kind)
            connection.isEnabled = true
            connection.lastError = ""
            account.connectionKind = .authenticated
            try? context.save()
        case nil:
            throw AuthError.invalidCallback
        }
    }

    private func ensureNotConnectedElsewhere(openID: String?, account: SocialAccount, context: ModelContext) throws {
        guard let openID, !openID.isEmpty else { return }
        let others = ((try? context.fetch(FetchDescriptor<SocialAccount>())) ?? []).filter { $0.id != account.id }
        if let other = others.first(where: { $0.connection?.externalIdentifier == openID && $0.connection?.isEnabled == true }) {
            throw AuthError.duplicate(other.displayName)
        }
    }

    private func store(_ token: OAuthTokenBundle, connection: PlatformConnection, broker: String) {
        let now = Date()
        KeychainStore.set(token.accessToken, for: connection.credentialKey)
        if let refresh = token.refreshToken { KeychainStore.set(refresh, for: connection.refreshCredentialKey) }
        connection.tokenExpiresAt = token.accessExpiry(issuedAt: now)
        if let refreshExpiry = token.refreshExpiry(issuedAt: now) { connection.refreshTokenExpiresAt = refreshExpiry }
        if !token.scopes.isEmpty { connection.grantedScopes = token.scopes }
        if let openID = token.openID, !openID.isEmpty { connection.externalIdentifier = openID }
        if !broker.isEmpty { connection.brokerRaw = broker }
    }

    func validTikTokAccessToken(for connection: PlatformConnection, context: ModelContext) async throws -> String {
        if let token = KeychainStore.get(connection.credentialKey), !StatsRefreshPolicy.needsTokenRefresh(expiresAt: connection.tokenExpiresAt) {
            return token
        }
        guard let refresh = KeychainStore.get(connection.refreshCredentialKey) else {
            throw PlatformAPIError.missingCredential("TikTok-Anmeldung abgelaufen – bitte neu verbinden")
        }
        guard let broker = Self.broker(context: context) else { throw AuthError.brokerMissing }
        do {
            let token = try await perform(broker.client.refreshRequest(refreshToken: refresh), as: OAuthTokenBundle.self)
            store(token, connection: connection, broker: broker.kind)
            return token.accessToken
        } catch {
            throw AuthError.refreshFailed(error.localizedDescription)
        }
    }

    /// Removes the connection locally and asks TikTok to revoke the token (best effort).
    func disconnect(_ account: SocialAccount, context: ModelContext) async {
        guard let connection = account.connection else { return }
        if let token = KeychainStore.get(connection.credentialKey), let broker = Self.broker(context: context) {
            _ = try? await URLSession.shared.data(for: broker.client.revokeRequest(accessToken: token))
        }
        KeychainStore.delete(connection.credentialKey)
        KeychainStore.delete(connection.refreshCredentialKey)
        connection.isEnabled = false
        connection.tokenExpiresAt = nil
        connection.refreshTokenExpiresAt = nil
        account.connectionKind = .local
        try? context.save()
    }
}
