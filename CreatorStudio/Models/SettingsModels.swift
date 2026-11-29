import Foundation
import SwiftData
import CreatorStudioCore

enum DashboardModuleKind: String, Codable, CaseIterable, Identifiable {
    case quickActions, accountOverview, followerTrend, todayUploads, upcomingUploads, pipeline, weeklyGoals,
         openIdeas, activeDownloads, mediaProcessing, recentActivity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quickActions: return "Schnellaktionen"
        case .accountOverview: return "Accountübersicht"
        case .followerTrend: return "Followerentwicklung"
        case .todayUploads: return "Heutige Uploads"
        case .upcomingUploads: return "Kommende Uploads"
        case .pipeline: return "Produktion & Planung"
        case .weeklyGoals: return "Wochenziele"
        case .openIdeas: return "Offene Ideen"
        case .activeDownloads: return "Aktive Downloads"
        case .mediaProcessing: return "Medienverarbeitung"
        case .recentActivity: return "Letzte Aktivitäten"
        }
    }

    var symbolName: String {
        switch self {
        case .quickActions: return "bolt"
        case .accountOverview: return "person.2"
        case .followerTrend: return "chart.line.uptrend.xyaxis"
        case .todayUploads: return "sun.max"
        case .upcomingUploads: return "calendar"
        case .pipeline: return "rectangle.split.3x1"
        case .weeklyGoals: return "target"
        case .openIdeas: return "lightbulb"
        case .activeDownloads: return "arrow.down.circle"
        case .mediaProcessing: return "wand.and.rays"
        case .recentActivity: return "clock.arrow.circlepath"
        }
    }
}

struct DashboardModuleConfig: Codable, Identifiable, Hashable {
    var kind: DashboardModuleKind
    var isVisible: Bool
    var id: String { kind.rawValue }

    static let defaults: [DashboardModuleConfig] = [
        .init(kind: .quickActions, isVisible: true),
        .init(kind: .accountOverview, isVisible: true),
        .init(kind: .todayUploads, isVisible: true),
        .init(kind: .upcomingUploads, isVisible: true),
        .init(kind: .pipeline, isVisible: true),
        .init(kind: .weeklyGoals, isVisible: true),
        .init(kind: .followerTrend, isVisible: true),
        .init(kind: .openIdeas, isVisible: true),
        .init(kind: .activeDownloads, isVisible: true),
        .init(kind: .mediaProcessing, isVisible: false),
        .init(kind: .recentActivity, isVisible: true)
    ]
}

/// Singleton with user preferences. Persisted in SwiftData so it is part of backups.
@Model
final class AppSettings {
    var id: UUID = UUID()
    var appearanceRaw: String = AppearancePreference.system.rawValue
    var defaultTimeZoneID: String = TimeZone.current.identifier
    var defaultReminderMinutes: Int = 30
    var calendarColorModeRaw: String = CalendarColorMode.account.rawValue
    var calendarModeRaw: String = "month"
    var globalFilterData: Data = Data()
    var dashboardModulesData: Data = Data()
    var favoriteToolsRaw: [String] = []
    var mediaServiceURLString: String = ""
    var preferMediaService: Bool = true
    var autoExportDownloadsToPhotos: Bool = false
    var keepOriginalAfterProcessing: Bool = true
    var uploadChecklistData: Data = Data()
    var lastBackupAt: Date?
    var automaticBackups: Bool = true
    var instagramAPIVersion: String = InstagramGraphAPI.defaultVersion
    var onboardingCompleted: Bool = false
    var seedVersion: Int = 0
    // Schema V2 (0.3): Mac-independent connectivity and simplified workflow.
    /// Boketta Connect worker (TikTok login broker). Token lives in the Keychain.
    var connectServiceURLString: String = ""
    /// Cloud media service (container). Token lives in the Keychain.
    var cloudMediaServiceURLString: String = ""
    var tiktokPlanningCaptionLimit: Int = 4000
    var refreshStatsOnLaunch: Bool = true
    var copyCaptionBeforeTikTokHandoff: Bool = true
    var showAdvancedPromptFeatures: Bool = false
    var promptLibraryCleanupVersion: Int = 0
    var editorDefaultSectionRaw: String = ""

    init() {
        self.id = UUID()
    }

    var appearance: AppearancePreference {
        get { AppearancePreference(rawValue: appearanceRaw) ?? .system }
        set { appearanceRaw = newValue.rawValue }
    }

    var calendarColorMode: CalendarColorMode {
        get { CalendarColorMode(rawValue: calendarColorModeRaw) ?? .account }
        set { calendarColorModeRaw = newValue.rawValue }
    }

    var globalFilter: ContentFilter {
        get { ContentFilter.decoded(globalFilterData) }
        set { globalFilterData = newValue.encoded() }
    }

    var dashboardModules: [DashboardModuleConfig] {
        get {
            var stored = JSONCoding.decode([DashboardModuleConfig].self, from: dashboardModulesData, default: DashboardModuleConfig.defaults)
            for kind in DashboardModuleKind.allCases where !stored.contains(where: { $0.kind == kind }) {
                stored.append(DashboardModuleConfig(kind: kind, isVisible: false))
            }
            return stored
        }
        set { dashboardModulesData = JSONCoding.encode(newValue) }
    }

    static let defaultUploadChecklist = [
        "Video in voller Qualität geprüft",
        "Ton und Lautstärke kontrolliert",
        "Caption und Hashtags eingefügt",
        "Cover / Thumbnail gewählt",
        "Richtiger Account ausgewählt",
        "Kennzeichnung (z. B. KI-Inhalt, Werbung) gesetzt"
    ]

    var uploadChecklist: [String] {
        get { JSONCoding.decode([String].self, from: uploadChecklistData, default: AppSettings.defaultUploadChecklist) }
        set { uploadChecklistData = JSONCoding.encode(newValue) }
    }
}

/// Named filter combination ("Gespeicherte Filter").
@Model
final class SavedFilter {
    var id: UUID = UUID()
    var name: String = ""
    var filterData: Data = Data()
    var sortIndex: Int = 0
    var createdAt: Date = Date()

    init(name: String, filter: ContentFilter, sortIndex: Int = 0) {
        self.id = UUID()
        self.name = name
        self.filterData = filter.encoded()
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var filter: ContentFilter {
        get { ContentFilter.decoded(filterData) }
        set { filterData = newValue.encoded() }
    }
}
