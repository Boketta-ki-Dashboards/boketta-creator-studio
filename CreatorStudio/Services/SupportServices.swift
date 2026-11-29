import Foundation
import SwiftData
import Security
import Network
import Observation
import UserNotifications
import CreatorStudioCore

enum ActivityLog {
    @MainActor
    static func add(_ kind: ActivityKind, title: String, detail: String = "", post: ContentPost? = nil, relatedID: UUID? = nil,
                    in context: ModelContext) {
        let entry = ActivityEntry(kind: kind, title: title, detail: detail, post: post, relatedID: relatedID)
        context.insert(entry)
    }
}

/// Minimal Keychain wrapper (generic passwords, this device only).
enum KeychainStore {
    static let service = "de.boketta.creatorstudio"

    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        let data = Data(value.utf8)
        delete(key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func has(_ key: String) -> Bool { get(key)?.isEmpty == false }

    // Well-known keys
    static let mediaServiceToken = "media-service-token"
    static let youtubeAPIKey = "youtube-api-key"
    /// App token for the Boketta Connect worker (TikTok login broker).
    static let connectAppToken = "connect-app-token"
    /// Token of the cloud media service container.
    static let cloudMediaServiceToken = "cloud-media-service-token"
}

@MainActor
@Observable
final class NetworkMonitor {
    private(set) var isConnected = true
    private(set) var isExpensive = false
    private(set) var interfaceDescription = "Unbekannt"
    private let monitor = NWPathMonitor()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isConnected = path.status == .satisfied
                self?.isExpensive = path.isExpensive
                if path.usesInterfaceType(.wifi) { self?.interfaceDescription = "WLAN" }
                else if path.usesInterfaceType(.cellular) { self?.interfaceDescription = "Mobilfunk" }
                else if path.usesInterfaceType(.wiredEthernet) { self?.interfaceDescription = "Ethernet" }
                else { self?.interfaceDescription = path.status == .satisfied ? "Verbunden" : "Offline" }
            }
        }
        monitor.start(queue: DispatchQueue(label: "creatorstudio.network"))
    }
}

/// Local upload reminders via UNUserNotificationCenter.
@MainActor
@Observable
final class ReminderScheduler {
    nonisolated static let categoryID = "UPLOAD_REMINDER"
    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    var isAuthorized: Bool { authorizationStatus == .authorized || authorizationStatus == .provisional }

    nonisolated static func registerCategories() {
        let open = UNNotificationAction(identifier: "OPEN_ASSISTANT", title: "Upload-Assistent öffnen", options: [.foreground])
        let category = UNNotificationCategory(identifier: categoryID, actions: [open], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshAuthorizationStatus()
        return granted
    }

    static func identifier(for postID: UUID) -> String { "post-\(postID.uuidString)" }

    /// Creates, updates or removes the reminder of a post. Returns a user-facing problem, if any.
    @discardableResult
    func sync(post: ContentPost) async -> String? {
        let id = Self.identifier(for: post.id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        guard let scheduled = post.scheduledAt, let minutes = post.reminderMinutesBefore, !post.isPublished, !post.isArchived else {
            return nil
        }
        let fireDate = scheduled.addingTimeInterval(TimeInterval(-minutes * 60))
        guard fireDate > Date() else { return "Der Erinnerungszeitpunkt liegt in der Vergangenheit." }
        if !isAuthorized {
            let granted = await requestAuthorization()
            if !granted { return "Mitteilungen sind nicht erlaubt. Aktiviere sie in den iOS-Einstellungen." }
        }
        let content = UNMutableNotificationContent()
        content.title = "Upload: \(post.displayTitle)"
        let account = post.account.map { "\($0.displayName) · " } ?? ""
        content.body = "\(account)geplant für \(scheduled.formatted(date: .omitted, time: .shortened)) – Upload-Assistent öffnen"
        content.sound = .default
        content.categoryIdentifier = Self.categoryID
        content.userInfo = ["postID": post.id.uuidString]
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func remove(postID: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier(for: postID)])
    }

    func resync(posts: [ContentPost]) async {
        for post in posts where post.reminderMinutesBefore != nil {
            await sync(post: post)
        }
    }

    func pendingCount() async -> Int {
        await UNUserNotificationCenter.current().pendingNotificationRequests().count
    }
}

enum LinkAnalyzerBridge {
    static func firstURL(in text: String) -> String? {
        LinkAnalyzer.extractFirstURL(from: text)?.absoluteString
    }
}
