import SwiftUI
import UIKit
import SwiftData
import UserNotifications

@main
struct CreatorStudioApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var services: AppServices
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let services = AppServices.makeShared()
        _services = State(initialValue: services)
    }

    var body: some Scene {
        WindowGroup {
            AppRootContainer()
                .environment(services)
                .environment(services.router)
                .environment(services.downloads)
                .environment(services.processing)
                .environment(services.mediaStore)
                .environment(services.network)
                .environment(services.tiktok)
                .modelContainer(services.container)
                .onOpenURL { url in services.handle(url: url) }
                .task { await services.didLaunch() }
        }
        .onChange(of: scenePhase) { _, phase in
            services.scenePhaseChanged(phase)
        }
        .backgroundTask(.appRefresh(AppServices.backgroundRefreshIdentifier)) {
            await AppServices.performBackgroundRefresh()
        }
    }
}

/// Applies the appearance preference and shows a fatal storage error instead of crashing.
struct AppRootContainer: View {
    @Environment(AppServices.self) private var services
    @Query private var settings: [AppSettings]

    var body: some View {
        Group {
            if let error = services.storageError {
                StorageErrorView(message: error)
            } else {
                RootView()
            }
        }
        .tint(Theme.mint)
        .preferredColorScheme(colorScheme)
    }

    private var colorScheme: ColorScheme? {
        switch settings.first?.appearance ?? .system {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct StorageErrorView: View {
    var message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle).foregroundStyle(Theme.danger)
            Text("Datenbank konnte nicht geöffnet werden").font(.title3.bold())
            Text(message).font(.footnote).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            Text("Deine Daten wurden nicht gelöscht. Bitte installiere ein Update oder stelle ein Backup wieder her.")
                .font(.footnote).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
        }
        .padding(30)
        .bokettaScreen()
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        ReminderScheduler.registerCategories()
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        BackgroundTransferBridge.shared.storeCompletionHandler(completionHandler, for: identifier)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if let raw = info["postID"] as? String, let id = UUID(uuidString: raw) {
            Task { @MainActor in
                AppServices.shared?.router.presentUploadAssistant(postID: id)
            }
        }
        completionHandler()
    }
}
