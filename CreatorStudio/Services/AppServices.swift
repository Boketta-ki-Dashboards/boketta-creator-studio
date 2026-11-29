import SwiftUI
import SwiftData
import Observation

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
        }
        #endif
        Seeder.seedIfNeeded(context: context)
        network.start()
        downloads.restoreAfterLaunch()
        consumePendingIntent()
        await reminders.refreshAuthorizationStatus()
        if reminders.isAuthorized {
            let posts = (try? context.fetch(FetchDescriptor<ContentPost>())) ?? []
            await reminders.resync(posts: posts)
        }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            try? context.save()
            runAutomaticBackupIfNeeded()
        case .active:
            downloads.resumePollingIfNeeded()
            consumePendingIntent()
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
        default:
            break
        }
    }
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
