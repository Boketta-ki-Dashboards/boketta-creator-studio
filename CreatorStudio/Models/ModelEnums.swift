import Foundation

/// Semantic meaning of a (user-defined) production status. Business logic such as
/// "uploadbereit", "überfällig" or "veröffentlicht" relies on the role, never on names.
enum StatusRole: String, CaseIterable, Codable, Identifiable {
    case idea, research, prompt, production, editing, captionMissing, review, ready, scheduled, published, restricted, archived, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .idea: return "Idee"
        case .research: return "Recherche"
        case .prompt: return "Prompt"
        case .production: return "Produktion"
        case .editing: return "Bearbeitung"
        case .captionMissing: return "Caption fehlt"
        case .review: return "Überprüfung"
        case .ready: return "Uploadbereit"
        case .scheduled: return "Geplant"
        case .published: return "Veröffentlicht"
        case .restricted: return "Eingeschränkt"
        case .archived: return "Archiviert"
        case .other: return "Sonstiges"
        }
    }

    /// Ready means: content finished, can be uploaded.
    var isReadyForUpload: Bool { self == .ready || self == .scheduled }
    var isDone: Bool { self == .published || self == .archived || self == .restricted }
    var isInProduction: Bool { [.research, .prompt, .production, .editing, .captionMissing, .review].contains(self) }
}

enum Priority: Int, CaseIterable, Codable, Identifiable {
    case low = 0, normal = 1, high = 2, urgent = 3

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .low: return "Niedrig"
        case .normal: return "Normal"
        case .high: return "Hoch"
        case .urgent: return "Dringend"
        }
    }

    var symbolName: String {
        switch self {
        case .low: return "arrow.down"
        case .normal: return "minus"
        case .high: return "arrow.up"
        case .urgent: return "exclamationmark.2"
        }
    }
}

enum AccountConnectionKind: String, Codable, CaseIterable {
    /// Created in the app only; statistics are entered manually or via CSV.
    case local
    /// Linked to an official platform API with a stored credential.
    case authenticated

    var displayName: String { self == .local ? "Lokal angelegt" : "Offiziell verbunden" }
}

enum MetricSource: String, Codable, CaseIterable {
    case manual, csv, tiktokAPI, youtubeAPI, instagramAPI

    var displayName: String {
        switch self {
        case .manual: return "Manuell"
        case .csv: return "CSV-Import"
        case .tiktokAPI: return "TikTok API"
        case .youtubeAPI: return "YouTube Data API"
        case .instagramAPI: return "Instagram API"
        }
    }

    var isLive: Bool { self == .tiktokAPI || self == .youtubeAPI || self == .instagramAPI }
}

enum PromptScope: String, Codable, CaseIterable, Identifiable {
    /// A – reusable library template.
    case library
    /// B – default prompt of an account.
    case account
    /// C – default prompt of a series.
    case series

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .library: return "Bibliothek"
        case .account: return "Account-Standard"
        case .series: return "Serien-Standard"
        }
    }

    var levelLetter: String {
        switch self {
        case .library: return "A"
        case .account: return "B"
        case .series: return "C"
        }
    }
}

enum PromptPurpose: String, Codable, CaseIterable, Identifiable {
    case research, master, voiceover, caption, qualityCheck, thumbnail, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .research: return "Themenrecherche"
        case .master: return "Masterprompt"
        case .voiceover: return "Sprechertext"
        case .caption: return "Caption"
        case .qualityCheck: return "Qualitätskontrolle"
        case .thumbnail: return "Thumbnail"
        case .other: return "Sonstiges"
        }
    }

    var symbolName: String {
        switch self {
        case .research: return "magnifyingglass"
        case .master: return "wand.and.stars"
        case .voiceover: return "waveform"
        case .caption: return "text.alignleft"
        case .qualityCheck: return "checkmark.seal"
        case .thumbnail: return "photo"
        case .other: return "doc.text"
        }
    }
}

enum MediaKind: String, Codable, CaseIterable, Identifiable {
    case video, image, audio, slideshow, thumbnail, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .video: return "Video"
        case .image: return "Bild"
        case .audio: return "Audio"
        case .slideshow: return "Slideshow"
        case .thumbnail: return "Thumbnail"
        case .other: return "Datei"
        }
    }

    var symbolName: String {
        switch self {
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "waveform"
        case .slideshow: return "photo.stack"
        case .thumbnail: return "photo.on.rectangle"
        case .other: return "doc"
        }
    }
}

enum MediaOrigin: String, Codable, CaseIterable {
    case photos, files, download, toolOutput, camera

    var displayName: String {
        switch self {
        case .photos: return "Aus Fotos"
        case .files: return "Aus Dateien"
        case .download: return "Download"
        case .toolOutput: return "Bearbeitung / Export"
        case .camera: return "Aufnahme"
        }
    }
}

enum DownloadState: String, Codable, CaseIterable {
    case queued, analyzing, waitingForService, downloading, transferring, verifying, completed, failed, cancelled

    var displayName: String {
        switch self {
        case .queued: return "Wartet"
        case .analyzing: return "Analysiert"
        case .waitingForService: return "Mac verarbeitet"
        case .downloading: return "Lädt"
        case .transferring: return "Überträgt"
        case .verifying: return "Prüft Datei"
        case .completed: return "Fertig"
        case .failed: return "Fehlgeschlagen"
        case .cancelled: return "Abgebrochen"
        }
    }

    var isActive: Bool { ![.completed, .failed, .cancelled].contains(self) }
}

enum DownloadProviderKind: String, Codable, CaseIterable {
    case nativeDirect
    case macService
    /// 0.3: private media service container in the cloud (works without the Mac).
    case cloudService

    var displayName: String {
        switch self {
        case .nativeDirect: return "Native iOS-Engine"
        case .macService: return "Mac-Media-Service"
        case .cloudService: return "Cloud-Media-Service"
        }
    }

    var symbolName: String {
        switch self {
        case .nativeDirect: return "iphone"
        case .macService: return "laptopcomputer"
        case .cloudService: return "cloud"
        }
    }

    var isService: Bool { self != .nativeDirect }
}

enum MediaOperationKind: String, Codable, CaseIterable {
    case compress, convert, resize, trim, merge, removeAudio, extractAudio, volume, aspectRatio, thumbnail, exportPhotos, exportFiles
    case anonymize, stabilize, subtitles

    var displayName: String {
        switch self {
        case .compress: return "Komprimierung"
        case .convert: return "Konvertierung"
        case .resize: return "Auflösung ändern"
        case .trim: return "Zuschneiden"
        case .merge: return "Zusammenfügen"
        case .removeAudio: return "Ton entfernen"
        case .extractAudio: return "Ton extrahieren"
        case .volume: return "Lautstärke"
        case .aspectRatio: return "Seitenverhältnis"
        case .thumbnail: return "Thumbnail"
        case .exportPhotos: return "Export in Fotos"
        case .exportFiles: return "Export in Dateien"
        case .anonymize: return "Gesichter anonymisiert"
        case .stabilize: return "Stabilisiert"
        case .subtitles: return "Untertitel eingebrannt"
        }
    }
}

enum OperationState: String, Codable {
    case running, completed, failed, cancelled
}

enum ActivityKind: String, Codable {
    case created, updated, statusChanged, scheduled, published, promptSaved, mediaAttached, metricsAdded, downloaded, processed, imported, deleted, converted

    var symbolName: String {
        switch self {
        case .created: return "plus.circle"
        case .updated: return "pencil"
        case .statusChanged: return "arrow.triangle.swap"
        case .scheduled: return "calendar.badge.clock"
        case .published: return "paperplane"
        case .promptSaved: return "text.quote"
        case .mediaAttached: return "paperclip"
        case .metricsAdded: return "chart.line.uptrend.xyaxis"
        case .downloaded: return "arrow.down.circle"
        case .processed: return "wand.and.rays"
        case .imported: return "square.and.arrow.down"
        case .deleted: return "trash"
        case .converted: return "arrow.right.circle"
        }
    }
}

enum CalendarColorMode: String, Codable, CaseIterable, Identifiable {
    case account, format, category

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .account: return "Account"
        case .format: return "Format"
        case .category: return "Kategorie"
        }
    }
}

enum AppearancePreference: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Hell"
        case .dark: return "Dunkel"
        }
    }
}

/// Checklist entry stored as JSON inside a post.
struct ChecklistItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
}

/// User-defined prompt variable with optional default and description.
struct PromptVariableDefinition: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var defaultValue: String = ""
    var explanation: String = ""
}

enum JSONCoding {
    static func encode<T: Encodable>(_ value: T) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data?, default fallback: T) -> T {
        guard let data, !data.isEmpty, let value = try? JSONDecoder().decode(T.self, from: data) else { return fallback }
        return value
    }
}
