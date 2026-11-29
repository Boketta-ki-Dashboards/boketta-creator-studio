import SwiftUI
import SwiftData
import Observation
import BackgroundTasks
import CreatorStudioCore

/// Composition root: owns the model container and all long-lived services.
@MainActor
@Observable
final class AppServices {
    static weak var shared: AppServices?

    let container: ModelContainer
    var storageError: String?
    let router = AppRouter()
    let reminders = ReminderScheduler()
    let network = NetworkMonitor()
    let mediaStore: MediaStore
    let downloads: DownloadManager
    let processing: MediaProcessingCenter
    let tiktok = TikTokHandoffService()
    private var lastAutoBackupCheck: Date?

    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    /// DEBUG-only demo mode for screenshots (in-memory, clearly marked demo data).
    static var isDemoMode: Bool {
        #if DEBUG
        return DemoData.isRequested
        #else
        return false
        #endif
    }

    init(container: ModelContainer, storageError: String? = nil) {
        self.container = container
        self.storageError = storageError
        let store = MediaStore()
        self.mediaStore = store
        self.downloads = DownloadManager(container: container, mediaStore: store)
        self.processing = MediaProcessingCenter(container: container, mediaStore: store)
        self.downloads.network = network
    }

    static func makeShared() -> AppServices {
        let services: AppServices
        do {
            let container = try PersistenceController.makeContainer(inMemory: isRunningTests || isDemoMode)
            services = AppServices(container: container)
        } catch {
            // Never delete the user's store automatically – show the error and run in memory.
            let fallback = try! PersistenceController.makeContainer(inMemory: true)
            services = AppServices(container: fallback, storageError: error.localizedDescription)
        }
        shared = services
        return services
    }

    var context: ModelContext { container.mainContext }

    func didLaunch() async {
        #if DEBUG
        if Self.isDemoMode {
            DemoData.seed(context)
            if let module = DemoData.initialModule { router.open(module) }
            DemoData.openRequestedSheet(router: router, context: context)
        }
        #endif
        Seeder.seedIfNeeded(context: context)
        Seeder.markUnchangedSampleTemplates(context: context)
        network.start()
        downloads.restoreAfterLaunch()
        consumePendingIntent()
        await reminders.refreshAuthorizationStatus()
        if reminders.isAuthorized {
            let posts = (try? context.fetch(FetchDescriptor<ContentPost>())) ?? []
            await reminders.resync(posts: posts)
        }
        if AppSettings.current(in: context).refreshStatsOnLaunch, !Self.isRunningTests, !Self.isDemoMode {
            await refreshStatistics(force: false)
        }
    }

    // MARK: Live statistics

    private(set) var isRefreshingStatistics = false
    private(set) var lastStatisticsRefresh: Date?
    private(set) var lastStatisticsMessage: String?

    static var backgroundRefreshIdentifier: String { (Bundle.main.bundleIdentifier ?? "de.boketta.creatorstudio") + ".statsrefresh" }

    /// Refreshes all officially connected accounts. `force` ignores the 30-minute interval
    /// (pull-to-refresh, "Alle aktualisieren").
    func refreshStatistics(force: Bool) async {
        guard !isRefreshingStatistics, network.isConnected else { return }
        isRefreshingStatistics = true
        defer { isRefreshingStatistics = false }
        let result = await PlatformSyncService.syncAll(in: context, onlyIfDue: !force)
        lastStatisticsRefresh = Date()
        if result.updated + result.failed > 0 {
            lastStatisticsMessage = result.failed == 0
                ? "\(result.updated) Account\(result.updated == 1 ? "" : "s") aktualisiert"
                : "\(result.updated) aktualisiert, \(result.failed) fehlgeschlagen – Details im Account"
        }
    }

    /// Best effort: iOS decides if and when this runs (battery, usage patterns). No interval is promised.
    func scheduleBackgroundRefresh() {
        guard !Self.isRunningTests else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundRefreshIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(StatsRefreshPolicy.backgroundInterval)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func performBackgroundRefresh() async {
        guard let services = shared else { return }
        services.scheduleBackgroundRefresh()
        await services.refreshStatistics(force: false)
        try? services.context.save()
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            try? context.save()
            runAutomaticBackupIfNeeded()
            scheduleBackgroundRefresh()
        case .active:
            downloads.resumePollingIfNeeded()
            consumePendingIntent()
            if AppSettings.current(in: context).refreshStatsOnLaunch, !Self.isRunningTests, !Self.isDemoMode {
                Task { await refreshStatistics(force: false) }
            }
        default:
            break
        }
    }

    /// Actions handed over by App Intents (Shortcuts, Siri, share sheet via Shortcuts).
    func consumePendingIntent() {
        if let url = PendingIntentStore.take() { handle(url: url) }
    }

    private func runAutomaticBackupIfNeeded() {
        guard !Self.isRunningTests else { return }
        let settings = AppSettings.current(in: context)
        guard settings.automaticBackups else { return }
        if let last = settings.lastBackupAt, Date().timeIntervalSince(last) < 20 * 3600 { return }
        do {
            _ = try BackupService.writeAutomaticBackup(context: context)
            settings.lastBackupAt = Date()
            try? context.save()
        } catch {
            ActivityLog.add(.imported, title: "Automatisches Backup fehlgeschlagen", detail: error.localizedDescription, in: context)
        }
    }

    /// `creatorstudio://download?url=…`, `creatorstudio://idea?text=…`, `creatorstudio://post/<uuid>`,
    /// `creatorstudio://upload/<uuid>`, `creatorstudio://open/<module>` (e.g. `open/calendar`).
    func handle(url: URL) {
        guard url.scheme == "creatorstudio" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        switch url.host {
        case "download":
            router.openDownloader(with: value("url"))
        case "idea":
            let text = value("text") ?? value("url") ?? ""
            guard !text.isEmpty else { router.sheet = .quickIdea; return }
            let idea = ContentIdea(title: String(text.prefix(120)))
            if let link = LinkAnalyzerBridge.firstURL(in: text) { idea.sourcesText = link }
            context.insert(idea)
            ActivityLog.add(.created, title: "Idee aus Link gespeichert", detail: idea.title, in: context)
            router.open(.ideas)
        case "post", "upload":
            if let id = UUID(uuidString: url.lastPathComponent) {
                router.sheet = url.host == "upload" ? .uploadAssistant(id) : .postEditor(id)
            }
        case "open":
            if let module = AppModule(rawValue: url.lastPathComponent) { router.open(module) }
        case "oauth":
            PlatformAuthCoordinator.shared.handleCallback(url)
        case "share":
            // Share Kit result forwarded by the Boketta Connect worker (creatorstudio://share/tiktok?...).
            let errorCode = Int(value("error_code") ?? value("errCode") ?? "") ?? -1
            let shareState = Int(value("share_state") ?? "") ?? 0
            tiktok.applyShareResult(postID: value("state").flatMap(UUID.init(uuidString:)), errorCode: errorCode, shareState: shareState,
                                    message: value("error_description"), context: context)
            if let id = value("state").flatMap(UUID.init(uuidString:)) { router.sheet = .uploadAssistant(id) }
        case "today":
            AppSettings.current(in: context).calendarModeRaw = "day"
            router.open(.calendar)
        case "new":
            // creatorstudio://new?date=2026-12-01 – used by Shortcuts and widgets.
            let date = value("date").flatMap { ISO8601DateFormatter.dayOnly.date(from: $0) }
            router.sheet = .newPost(date: date, accountID: nil)
        default:
            break
        }
    }
}

extension ISO8601DateFormatter {
    static let dayOnly: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = .current
        return formatter
    }()
}

extension AppSettings {
    /// Fetches or lazily creates the settings singleton.
    @MainActor
    static func current(in context: ModelContext) -> AppSettings {
        if let existing = try? context.fetch(FetchDescriptor<AppSettings>()).first { return existing }
        let settings = AppSettings()
        context.insert(settings)
        return settings
    }
}
