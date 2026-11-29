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
    @State private var allowUpload = false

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
            let broker = PlatformAuthCoordinator.broker(context: context)
            if let connection = account.connection, connection.isEnabled, account.connectionKind == .authenticated {
                VStack(alignment: .leading, spacing: 6) {
                    Label(connection.profileDisplayName.isEmpty ? "Mit TikTok verbunden" : "Verbunden als \(connection.profileDisplayName)",
                          systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.success)
                    if !connection.profileUsername.isEmpty {
                        Text("@\(connection.profileUsername)").font(.caption).foregroundStyle(Theme.sub)
                    }
                    ForEach(TikTokScope.allCases.filter { connection.hasScope($0) }, id: \.self) { scope in
                        Label(scope.displayName, systemImage: "checkmark").font(.caption).foregroundStyle(Theme.sub)
                    }
                    if let refreshExpiry = connection.refreshTokenExpiresAt {
                        Text("Anmeldung gültig bis \(refreshExpiry.formatted(date: .abbreviated, time: .omitted)) – wird bei jeder Aktualisierung verlängert.")
                            .font(.caption2).foregroundStyle(Theme.micro)
                    }
                }
            } else {
                Text("Offizielle TikTok-Anmeldung (Login Kit + Display API). Danach lädt Creator Studio Profilbild, Follower, Likes, Videoanzahl und die Werte deiner öffentlichen Videos direkt von TikTok – ohne Mac.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
            if broker == nil {
                NoticeBanner(text: "Noch kein Verbindungsdienst eingerichtet. Einmalig: Einstellungen → Verbindungen (Anleitung docs/TIKTOK_QUICKSTART.md).",
                             symbol: "info.circle")
            } else if broker?.kind == "mac" {
                Text("Anmeldung läuft über den Mac-Media-Service (Fallback). Für Mac-unabhängige Nutzung den Cloud-Verbindungsdienst einrichten.")
                    .font(.caption).foregroundStyle(Theme.warning)
            }
            Toggle("Videos als Entwurf an TikTok senden erlauben (video.upload)", isOn: $allowUpload)
                .font(.footnote).tint(Theme.mint)
            Button {
                Task { await connectTikTok() }
            } label: {
                Label(working ? "Anmeldung läuft …" : (account.connectionKind == .authenticated ? "Erneut mit TikTok verbinden" : "Mit TikTok verbinden"),
                      systemImage: "person.badge.key")
            }
            .buttonStyle(.boketta(.primary, compact: true))
            .disabled(working || broker == nil)
            Text("Tipp: TikTok zeigt eine frische Anmeldeseite. Melde dich dort mit genau dem Account an, der zu „\(account.displayName)“ gehört.")
                .font(.caption2).foregroundStyle(Theme.micro)
        }
        .onAppear { allowUpload = account.connection?.hasScope(.videoUpload) ?? false }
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
        if let existing = account.connection, existing.platform != .tiktok { disconnect(existing) }
        do {
            let scopes = TikTokScope.statistics + (allowUpload ? [.videoUpload] : [])
            try await PlatformAuthCoordinator.shared.connectTikTok(account: account, scopes: scopes, context: context)
            await test()
        } catch {
            errorText = error.localizedDescription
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
            // A failed statistics request does not undo a successful TikTok login (tokens stay valid).
            if account.platform != .tiktok { account.connectionKind = .local }
        }
        working = false
    }

    private func disconnect(_ connection: PlatformConnection) {
        if connection.platform == .tiktok, let token = KeychainStore.get(connection.credentialKey),
           let broker = PlatformAuthCoordinator.broker(context: context) {
            Task { _ = try? await URLSession.shared.data(for: broker.client.revokeRequest(accessToken: token)) }
        }
        KeychainStore.delete(connection.credentialKey)
        KeychainStore.delete(connection.refreshCredentialKey)
        account.connection = nil
        context.delete(connection)
        account.connectionKind = .local
        message = nil
    }
}
