import SwiftUI
import Observation

enum AppTab: String, Hashable, CaseIterable {
    case home, calendar, content, tools, more

    var title: String {
        switch self {
        case .home: return "Home"
        case .calendar: return "Kalender"
        case .content: return "Content"
        case .tools: return "Tools"
        case .more: return "Mehr"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "square.grid.2x2"
        case .calendar: return "calendar"
        case .content: return "rectangle.split.3x1"
        case .tools: return "wrench.and.screwdriver"
        case .more: return "ellipsis.circle"
        }
    }
}

/// Every module of the app. Used by the iPad sidebar, hub screens and deep links.
enum AppModule: String, Hashable, CaseIterable, Identifiable {
    case dashboard, calendar, posts, kanban, ideas, series, prompts, downloader, mediaLibrary, videoTools, accounts, analytics,
         settings, backup, systemStatus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .calendar: return "Kalender"
        case .posts: return "Beiträge"
        case .kanban: return "Produktion"
        case .ideas: return "Ideen"
        case .series: return "Serien"
        case .prompts: return "Prompts"
        case .downloader: return "Downloader"
        case .mediaLibrary: return "Medien"
        case .videoTools: return "Video-Tools"
        case .accounts: return "Accounts"
        case .analytics: return "Analytics"
        case .settings: return "Einstellungen"
        case .backup: return "Backup"
        case .systemStatus: return "Systemstatus"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .calendar: return "calendar"
        case .posts: return "list.bullet.rectangle"
        case .kanban: return "rectangle.split.3x1"
        case .ideas: return "lightbulb"
        case .series: return "square.stack.3d.up"
        case .prompts: return "text.quote"
        case .downloader: return "arrow.down.circle"
        case .mediaLibrary: return "photo.on.rectangle.angled"
        case .videoTools: return "wand.and.rays"
        case .accounts: return "person.2"
        case .analytics: return "chart.line.uptrend.xyaxis"
        case .settings: return "gearshape"
        case .backup: return "externaldrive"
        case .systemStatus: return "stethoscope"
        }
    }

    var tab: AppTab {
        switch self {
        case .dashboard: return .home
        case .calendar: return .calendar
        case .posts, .kanban, .ideas, .series, .prompts: return .content
        case .downloader, .mediaLibrary, .videoTools: return .tools
        case .accounts, .analytics, .settings, .backup, .systemStatus: return .more
        }
    }

    static let sidebarGroups: [(title: String, modules: [AppModule])] = [
        ("Workspace", [.dashboard, .calendar]),
        ("Content", [.posts, .kanban, .ideas, .series, .prompts]),
        ("Tools", [.downloader, .mediaLibrary, .videoTools]),
        ("Organisation", [.accounts, .analytics]),
        ("System", [.settings, .backup, .systemStatus])
    ]
}

enum AppSheet: Identifiable {
    case newPost(date: Date?, accountID: UUID?)
    case quickIdea
    case uploadAssistant(UUID)
    case postEditor(UUID)

    var id: String {
        switch self {
        case .newPost(let date, let account): return "new-\(date?.timeIntervalSince1970 ?? 0)-\(account?.uuidString ?? "")"
        case .quickIdea: return "idea"
        case .uploadAssistant(let id): return "upload-\(id)"
        case .postEditor(let id): return "post-\(id)"
        }
    }
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .home
    var sidebarSelection: AppModule? = .dashboard
    var contentSection: AppModule = .posts
    var toolsSection: AppModule = .downloader
    var homePath = NavigationPath()
    var calendarPath = NavigationPath()
    var contentPath = NavigationPath()
    var toolsPath = NavigationPath()
    var morePath = NavigationPath()
    var detailPath = NavigationPath()
    var sheet: AppSheet?
    /// Link handed over by URL scheme / quick action for the downloader.
    var pendingDownloadLink: String?
    /// Media asset to open in the video tools.
    var pendingToolAssetID: UUID?

    /// Opens a module on iPhone (tab + section) and iPad (sidebar).
    func open(_ module: AppModule) {
        sidebarSelection = module
        detailPath = NavigationPath()
        selectedTab = module.tab
        switch module.tab {
        case .content: contentSection = module
        case .tools: toolsSection = module
        case .more:
            morePath = NavigationPath()
            morePath.append(module)
        default: break
        }
    }

    func presentUploadAssistant(postID: UUID) {
        sheet = .uploadAssistant(postID)
    }

    func openDownloader(with link: String?) {
        pendingDownloadLink = link
        open(.downloader)
    }

    func openVideoTools(assetID: UUID) {
        pendingToolAssetID = assetID
        open(.videoTools)
    }
}
