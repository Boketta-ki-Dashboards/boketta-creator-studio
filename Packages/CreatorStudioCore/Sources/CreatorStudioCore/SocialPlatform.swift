import Foundation

/// Social platforms known to Creator Studio. `custom` is used for user-defined
/// platforms; the human readable name of such a platform lives on the account.
public enum SocialPlatform: String, Codable, CaseIterable, Sendable, Identifiable {
    case tiktok
    case instagram
    case youtube
    case facebook
    case x
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tiktok: return "TikTok"
        case .instagram: return "Instagram"
        case .youtube: return "YouTube"
        case .facebook: return "Facebook"
        case .x: return "X"
        case .custom: return "Eigene Plattform"
        }
    }

    /// SF Symbol used when no brand asset is available (brand logos are not bundled).
    public var symbolName: String {
        switch self {
        case .tiktok: return "music.note"
        case .instagram: return "camera"
        case .youtube: return "play.rectangle"
        case .facebook: return "person.2"
        case .x: return "xmark"
        case .custom: return "globe"
        }
    }

    /// Default caption limit in characters (grapheme clusters). User-configurable per account.
    public var defaultCaptionLimit: Int {
        switch self {
        case .tiktok: return 4000
        case .instagram: return 2200
        case .youtube: return 5000
        case .facebook: return 63206
        case .x: return 280
        case .custom: return 2200
        }
    }

    /// Official upload entry point that opens in the platform app (universal link) or browser.
    public var uploadURL: URL? {
        switch self {
        case .tiktok: return URL(string: "https://www.tiktok.com/upload")
        case .instagram: return URL(string: "https://www.instagram.com/")
        case .youtube: return URL(string: "https://studio.youtube.com/")
        case .facebook: return URL(string: "https://business.facebook.com/")
        case .x: return URL(string: "https://x.com/compose/post")
        case .custom: return nil
        }
    }

    public init(storedValue: String) {
        self = SocialPlatform(rawValue: storedValue) ?? .custom
    }
}
