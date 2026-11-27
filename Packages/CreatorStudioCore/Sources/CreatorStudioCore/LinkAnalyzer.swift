import Foundation

public enum MediaLinkKind: String, Codable, Sendable, Equatable {
    case tiktokVideo
    case tiktokPhoto
    case tiktokShortLink
    case instagramReel
    case instagramPost
    case youtubeShort
    case youtubeVideo
    case directMedia
    case possiblyDirect
    case unsupported

    public var displayName: String {
        switch self {
        case .tiktokVideo: return "TikTok-Video"
        case .tiktokPhoto: return "TikTok-Fotobeitrag"
        case .tiktokShortLink: return "TikTok-Kurzlink"
        case .instagramReel: return "Instagram Reel"
        case .instagramPost: return "Instagram-Beitrag"
        case .youtubeShort: return "YouTube Short"
        case .youtubeVideo: return "YouTube-Video"
        case .directMedia: return "Direkte Mediendatei"
        case .possiblyDirect: return "Web-Link (wird geprüft)"
        case .unsupported: return "Nicht unterstützt"
        }
    }

    /// Platform links need the optional Mac media service; direct links work natively.
    public var requiresMediaService: Bool {
        switch self {
        case .tiktokVideo, .tiktokPhoto, .tiktokShortLink, .instagramReel, .instagramPost, .youtubeShort, .youtubeVideo: return true
        case .directMedia, .possiblyDirect, .unsupported: return false
        }
    }
}

public struct LinkAnalysis: Equatable, Sendable {
    public var originalText: String
    public var url: URL?
    public var normalizedURL: URL?
    public var platform: SocialPlatform?
    public var kind: MediaLinkKind
    public var contentID: String?
    public var fileExtension: String?
    public var problem: String?

    public var isSupported: Bool { kind != .unsupported && normalizedURL != nil }
}

public enum LinkAnalyzer {
    public static let videoExtensions: Set<String> = ["mp4", "mov", "m4v"]
    public static let audioExtensions: Set<String> = ["m4a", "mp3", "wav", "aac", "aif", "aiff", "caf"]
    public static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif"]
    public static var mediaExtensions: Set<String> { videoExtensions.union(audioExtensions).union(imageExtensions) }

    /// Finds the first http(s) URL in arbitrary shared text ("Schau mal https://vm.tiktok.com/abc/ …").
    public static func extractFirstURL(from text: String) -> URL? {
        guard let regex = try? NSRegularExpression(pattern: "https?://[^\\s<>\"'“”]+", options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var candidate = ns.substring(with: match.range)
        while let last = candidate.last, ".,;:!?)]}".contains(last) { candidate.removeLast() }
        return URL(string: candidate)
    }

    public static func analyze(_ text: String) -> LinkAnalysis {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = extractFirstURL(from: trimmed) ?? URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let rawHost = url.host?.lowercased(), !rawHost.isEmpty else {
            return LinkAnalysis(originalText: text, url: nil, normalizedURL: nil, platform: nil, kind: .unsupported,
                                problem: "Kein gültiger http(s)-Link erkannt.")
        }
        if url.user != nil || url.password != nil {
            return LinkAnalysis(originalText: text, url: url, normalizedURL: nil, platform: nil, kind: .unsupported,
                                problem: "Links mit eingebetteten Zugangsdaten werden aus Sicherheitsgründen abgelehnt.")
        }
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        let parts = url.path.split(separator: "/").map(String.init)

        // TikTok
        if host == "tiktok.com" || host == "m.tiktok.com" {
            if let idx = parts.firstIndex(where: { $0 == "video" || $0 == "photo" }), idx + 1 < parts.count,
               parts[idx + 1].allSatisfy(\.isNumber) {
                let id = parts[idx + 1]
                let user = parts.first(where: { $0.hasPrefix("@") }) ?? "@"
                let kind: MediaLinkKind = parts[idx] == "video" ? .tiktokVideo : .tiktokPhoto
                let normalized = URL(string: "https://www.tiktok.com/\(user)/\(parts[idx])/\(id)")
                return LinkAnalysis(originalText: text, url: url, normalizedURL: normalized, platform: .tiktok, kind: kind, contentID: id)
            }
            if parts.first == "t", parts.count >= 2 {
                return LinkAnalysis(originalText: text, url: url, normalizedURL: url, platform: .tiktok, kind: .tiktokShortLink)
            }
            return unsupported(text, url, .tiktok, "Nur einzelne TikTok-Videos werden unterstützt (keine Profile oder Sounds).")
        }
        if host == "vm.tiktok.com" || host == "vt.tiktok.com" {
            guard parts.count == 1 else { return unsupported(text, url, .tiktok, "Unbekanntes TikTok-Kurzlinkformat.") }
            return LinkAnalysis(originalText: text, url: url, normalizedURL: URL(string: "https://\(host)/\(parts[0])/"),
                                platform: .tiktok, kind: .tiktokShortLink, contentID: parts[0])
        }

        // Instagram
        if host == "instagram.com" || host == "m.instagram.com" {
            let types = ["reel", "reels", "p", "tv"]
            if let offset = parts.prefix(2).firstIndex(where: { types.contains($0) }), offset + 1 < parts.count {
                let type = parts[offset]
                let code = parts[offset + 1]
                let isReel = type == "reel" || type == "reels"
                let normalized = URL(string: "https://www.instagram.com/\(isReel ? "reel" : type)/\(code)/")
                return LinkAnalysis(originalText: text, url: url, normalizedURL: normalized, platform: .instagram,
                                    kind: isReel ? .instagramReel : .instagramPost, contentID: code)
            }
            return unsupported(text, url, .instagram, "Nur einzelne Reels oder Beiträge werden unterstützt (keine Stories oder Profile).")
        }

        // YouTube
        if host == "youtu.be" {
            guard let id = parts.first, isYouTubeID(id) else { return unsupported(text, url, .youtube, "Ungültige YouTube-Video-ID.") }
            return LinkAnalysis(originalText: text, url: url, normalizedURL: URL(string: "https://www.youtube.com/watch?v=\(id)"),
                                platform: .youtube, kind: .youtubeVideo, contentID: id)
        }
        if host == "youtube.com" || host == "m.youtube.com" || host == "music.youtube.com" {
            if parts.first == "shorts", parts.count >= 2, isYouTubeID(parts[1]) {
                return LinkAnalysis(originalText: text, url: url, normalizedURL: URL(string: "https://www.youtube.com/shorts/\(parts[1])"),
                                    platform: .youtube, kind: .youtubeShort, contentID: parts[1])
            }
            if parts.first == "live" || parts.first == "embed", parts.count >= 2, isYouTubeID(parts[1]) {
                return LinkAnalysis(originalText: text, url: url, normalizedURL: URL(string: "https://www.youtube.com/watch?v=\(parts[1])"),
                                    platform: .youtube, kind: .youtubeVideo, contentID: parts[1])
            }
            if parts.first == "watch" || parts.isEmpty {
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let id = items.first(where: { $0.name == "v" })?.value, isYouTubeID(id) {
                    return LinkAnalysis(originalText: text, url: url, normalizedURL: URL(string: "https://www.youtube.com/watch?v=\(id)"),
                                        platform: .youtube, kind: .youtubeVideo, contentID: id)
                }
            }
            return unsupported(text, url, .youtube, "Nur einzelne Videos oder Shorts werden unterstützt (keine Playlists oder Kanäle).")
        }

        // Direct media
        let ext = url.pathExtension.lowercased()
        if mediaExtensions.contains(ext) {
            return LinkAnalysis(originalText: text, url: url, normalizedURL: url, platform: nil, kind: .directMedia, fileExtension: ext)
        }
        let blockedHosts = ["facebook.com", "fb.watch", "x.com", "twitter.com", "snapchat.com", "netflix.com", "spotify.com"]
        if blockedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            return unsupported(text, url, nil, "Diese Plattform wird vom Downloader nicht unterstützt.")
        }
        return LinkAnalysis(originalText: text, url: url, normalizedURL: url, platform: nil, kind: .possiblyDirect)
    }

    /// Classifies a MIME type from a HEAD/GET response.
    public static func isMediaMIMEType(_ mime: String?) -> Bool {
        guard let mime = mime?.lowercased() else { return false }
        return mime.hasPrefix("video/") || mime.hasPrefix("audio/") || mime.hasPrefix("image/")
    }

    static func isYouTubeID(_ id: String) -> Bool {
        id.count == 11 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    private static func unsupported(_ text: String, _ url: URL, _ platform: SocialPlatform?, _ problem: String) -> LinkAnalysis {
        LinkAnalysis(originalText: text, url: url, normalizedURL: nil, platform: platform, kind: .unsupported, problem: problem)
    }
}
