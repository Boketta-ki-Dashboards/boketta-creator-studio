import SwiftUI
import SwiftData
import CreatorStudioCore

/// Official API connection of an account. Never shows stored secrets; never fakes a connection.
struct PlatformConnectionSection: View {
    @Bindable var account: SocialAccount
    @Environment(\.modelContext) private var context
    @State private var identifier = ""
    @State private var token = ""
    @State private var apiKey = ""
    @State private var message: String?
    @State private var errorText: String?
    @State private var working = false

    var body: some View {
        SectionCard("Offizielle Verbindung", symbol: "dot.radiowaves.left.and.right", subtitle: subtitle) {
            switch account.platform {
            case .youtube: youtube
            case .instagram: instagram
            case .tiktok: tiktok
            default:
                Text("Für \(account.platformName) ist keine offizielle Statistik-Schnittstelle integriert. Nutze manuelle Werte oder CSV-Import.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
            if let connection = account.connection {
                VStack(alignment: .leading, spacing: 4) {
                    if let last = connection.lastSyncAt {
                        Text("Letzte Aktualisierung: \(last.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.sub)
                    }
                    if !connection.grantedScopes.isEmpty {
                        Text("Freigegebene Scopes: \(connection.grantedScopes.joined(separator: ", "))").font(.caption).foregroundStyle(Theme.sub)
                    }
                    if !connection.lastError.isEmpty { ErrorBanner(title: "Letzter Fehler", message: connection.lastError) }
                }
                Button("Verbindung entfernen", role: .destructive) { disconnect(connection) }
                    .buttonStyle(.boketta(.destructive, compact: true))
            }
            if let message { NoticeBanner(text: message, symbol: "checkmark.circle") }
            if let errorText { ErrorBanner(message: errorText) }
        }
        .onAppear { identifier = account.connection?.externalIdentifier ?? account.username }
    }

    private var subtitle: String {
        account.connection == nil ? "Nicht verbunden – Werte manuell oder per CSV" : "Verbunden über offizielle Schnittstelle"
    }

    private var youtube: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YouTube Data API v3: öffentliche Kanalstatistiken (Abonnenten, Aufrufe, Videos) und Statistiken der letzten Uploads. Benötigt einen eigenen, kostenlosen API-Key aus der Google Cloud Console (siehe docs/API_SETUP.md).")
                .font(.footnote).foregroundStyle(Theme.sub)
            LabeledField("Kanal-Handle oder Kanal-ID") {
                TextField("@kanal oder UC…", text: $identifier).textInputAutocapitalization(.never).autocorrectionDisabled().bokettaField()
            }
            if !KeychainStore.has(KeychainStore.youtubeAPIKey) {
                LabeledField("YouTube API-Key (wird nur im Schlüsselbund gespeichert)") {
                    SecureField("AIza…", text: $apiKey).bokettaField()
                }
            } else {
                Label("API-Key im Schlüsselbund hinterlegt", systemImage: "key.fill").font(.caption).foregroundStyle(Theme.success)
            }
            Button {
                connectYouTube()
            } label: {
                Label(working ? "Prüfe …" : "Speichern & testen", systemImage: "checkmark.shield")
            }
            .buttonStyle(.boketta(.primary, compact: true))
            .disabled(working || identifier.isEmpty || (!KeychainStore.has(KeychainStore.youtubeAPIKey) && apiKey.isEmpty))
        }
    }

    private var instagram: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Instagram API mit Instagram-Login (Professional-Account nötig). Erzeuge im Meta App Dashboard ein Zugriffstoken für deinen eigenen Account und füge es hier ein. Das Token wird nur im Schlüsselbund gespeichert.")
                .font(.footnote).foregroundStyle(Theme.sub)
            LabeledField("Zugriffstoken") { SecureField("IGAA…", text: $token).bokettaField() }
            Button {
                connectWithToken(.instagram)
            } label: {
                Label(working ? "Prüfe …" : "Speichern & testen", systemImage: "checkmark.shield")
            }
            .buttonStyle(.boketta(.primary, compact: true))
            .disabled(working || token.isEmpty)
        }
    }

    private var tiktok: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TikTok Login Kit + Display API (Scopes user.info.basic, user.info.profile, user.info.stats, video.list). Die Anmeldung läuft über deinen privaten Mac-Media-Service, der das Client-Secret sicher verwahrt. Voraussetzung: TikTok-Developer-App mit freigeschalteten Scopes (Sandbox oder Review).")
                .font(.footnote).foregroundStyle(Theme.sub)
            Button {
                Task { await connectTikTok() }
            } label: {
                Label(working ? "Anmeldung läuft …" : "Mit TikTok anmelden", systemImage: "person.badge.key")
            }
            .buttonStyle(.boketta(.primary, compact: true))
            .disabled(working)
        }
    }

    private func ensureConnection(_ platform: SocialPlatform) -> PlatformConnection {
        if let existing = account.connection, existing.platform == platform { return existing }
        if let existing = account.connection { disconnect(existing) }
        let connection = PlatformConnection(platform: platform)
        context.insert(connection)
        connection.account = account
        return connection
    }

    private func connectYouTube() {
        if !apiKey.isEmpty { KeychainStore.set(apiKey.trimmingCharacters(in: .whitespaces), for: KeychainStore.youtubeAPIKey) }
        let connection = ensureConnection(.youtube)
        connection.externalIdentifier = identifier.trimmingCharacters(in: .whitespaces)
        apiKey = ""
        Task { await test() }
    }

    private func connectWithToken(_ platform: SocialPlatform) {
        let connection = ensureConnection(platform)
        KeychainStore.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: connection.credentialKey)
        token = ""
        Task { await test() }
    }

    private func connectTikTok() async {
        working = true
        errorText = nil
        let connection = ensureConnection(.tiktok)
        do {
            try await PlatformAuthCoordinator.shared.connectTikTok(connection: connection, context: context)
            await test()
        } catch {
            errorText = error.localizedDescription
            if !KeychainStore.has(connection.credentialKey) {
                context.delete(connection)
            }
        }
        working = false
    }

    private func test() async {
        working = true
        errorText = nil
        message = nil
        do {
            message = try await PlatformSyncService.sync(account, in: context)
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
            account.connectionKind = .local
        }
        working = false
    }

    private func disconnect(_ connection: PlatformConnection) {
        KeychainStore.delete(connection.credentialKey)
        KeychainStore.delete(connection.credentialKey + "-refresh")
        account.connection = nil
        context.delete(connection)
        account.connectionKind = .local
        message = nil
    }
}
