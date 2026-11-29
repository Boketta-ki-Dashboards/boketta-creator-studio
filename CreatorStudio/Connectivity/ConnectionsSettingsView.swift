import SwiftUI
import SwiftData
import CreatorStudioCore

/// One place for everything that connects Creator Studio to the internet – set up once,
/// afterwards the app works without the Mac. Tokens are stored only in the Keychain.
struct ConnectionsSettingsView: View {
    @Bindable var settings: AppSettings
    @Environment(DownloadManager.self) private var downloads
    @Environment(AppServices.self) private var services
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]

    @State private var connectToken = ""
    @State private var hasConnectToken = KeychainStore.has(KeychainStore.connectAppToken)
    @State private var connectStatus: String?
    @State private var connectOK: Bool?
    @State private var cloudToken = ""
    @State private var hasCloudToken = KeychainStore.has(KeychainStore.cloudMediaServiceToken)
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Ohne Mac nutzbar", systemImage: "icloud").font(.headline).foregroundStyle(Theme.mint)
                    Text("1. Verbindungsdienst für TikTok-Anmeldung und Live-Statistiken (kostenloser Cloudflare Worker).\n2. Cloud-Media-Service für TikTok-, Instagram- und YouTube-Downloads (kostenloses Container-Hosting).\nBeides einmal einrichten – Schritt für Schritt in docs/TIKTOK_QUICKSTART.md und docs/CLOUD_DEPLOYMENT.md.")
                        .font(.footnote).foregroundStyle(Theme.sub)
                }
                .padding(.vertical, 4)
            }

            Section {
                TextField("https://boketta-connect.<name>.workers.dev", text: $settings.connectServiceURLString)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                tokenRow(has: $hasConnectToken, input: $connectToken, key: KeychainStore.connectAppToken, placeholder: "App-Token (APP_TOKEN des Workers)")
                Button(testing ? "Prüfe …" : "Verbindung testen") { Task { await testConnect() } }
                    .disabled(testing || settings.connectServiceURLString.isEmpty || !hasConnectToken)
                if let connectStatus {
                    Label(connectStatus, systemImage: connectOK == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(connectOK == true ? Theme.success : Theme.warning)
                }
            } header: {
                Text("1 · TikTok-Verbindungsdienst")
            } footer: {
                Text("Bewahrt das TikTok-Client-Secret sicher auf und tauscht nur den Anmeldecode. Statistiken lädt die App danach direkt bei TikTok.")
            }

            Section {
                TextField("https://creatorstudio-media-<name>.koyeb.app", text: $settings.cloudMediaServiceURLString)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                tokenRow(has: $hasCloudToken, input: $cloudToken, key: KeychainStore.cloudMediaServiceToken, placeholder: "Zugriffstoken (MEDIA_SERVICE_TOKEN)")
                ServiceStatusRow(status: downloads.cloudStatus)
                Button("Verbindung testen") { Task { await downloads.checkService(.cloudService) } }
                    .disabled(settings.cloudMediaServiceURLString.isEmpty || !hasCloudToken)
                if case .online(let health) = downloads.cloudStatus, !health.version.isEmpty {
                    LabeledContent("Version", value: health.version)
                    LabeledContent("yt-dlp", value: health.ytDlpVersion ?? "nicht gefunden")
                    LabeledContent("FFmpeg", value: health.ffmpegAvailable ? "verfügbar" : "fehlt")
                    LabeledContent("JavaScript-Runtime", value: health.javascriptRuntime ?? "keine")
                }
            } header: {
                Text("2 · Cloud-Media-Service")
            } footer: {
                Text("Kostenlose Instanzen schlafen bei Nichtnutzung – die erste Anfrage kann bis zu einer Minute dauern. YouTube und Instagram blockieren Rechenzentrums-Adressen häufig; der Dienst meldet das ehrlich und umgeht nichts.")
            }

            Section {
                NavigationLink { MediaServiceSettingsView(settings: settings) } label: {
                    LabeledContent("Mac-Media-Service", value: downloads.isMacConfigured ? "eingerichtet" : "nicht eingerichtet")
                }
            } header: {
                Text("Optionaler Ausweichweg")
            } footer: {
                Text("Wird nur verwendet, wenn kein Cloud-Dienst eingerichtet oder dieser nicht erreichbar ist.")
            }

            Section {
                Toggle("Statistiken beim Öffnen aktualisieren", isOn: $settings.refreshStatsOnLaunch)
                Stepper("TikTok-Planungslimit Caption: \(settings.tiktokPlanningCaptionLimit) Zeichen",
                        value: $settings.tiktokPlanningCaptionLimit, in: 150...40_000, step: 50)
                Toggle("Caption vor der TikTok-Übergabe kopieren", isOn: $settings.copyCaptionBeforeTikTokHandoff)
                LabeledContent("Share Kit", value: TikTokHandoffService.isShareKitConfigured ? "eingerichtet" : "nicht eingerichtet (Fallback aktiv)")
                Button {
                    Task { await services.refreshStatistics(force: true) }
                } label: {
                    Label(services.isRefreshingStatistics ? "Aktualisiere …" : "Alle verbundenen Accounts jetzt aktualisieren",
                          systemImage: "arrow.clockwise")
                }
                .disabled(services.isRefreshingStatistics)
                if let message = services.lastStatisticsMessage {
                    Text(message).font(.footnote).foregroundStyle(Theme.sub)
                }
            } header: {
                Text("Live-Statistiken & TikTok")
            } footer: {
                Text("iOS entscheidet selbst, wann Hintergrund-Aktualisierungen laufen – feste Intervalle sind nicht möglich. Beim Öffnen der App wird höchstens alle 30 Minuten aktualisiert.")
            }

            Section("Verbundene Accounts") {
                let connected = accounts.filter { $0.connectionKind == .authenticated }
                if connected.isEmpty {
                    Text("Noch keine offizielle Verbindung. Account öffnen → „Mit TikTok verbinden“.").font(.footnote).foregroundStyle(Theme.sub)
                }
                ForEach(connected) { account in
                    HStack(spacing: 10) {
                        AccountAvatar(account: account, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName).font(.subheadline.weight(.semibold))
                            Text(account.connection?.lastSyncAt.map { "Aktualisiert \($0.formatted(.relative(presentation: .named)))" } ?? "Noch nicht aktualisiert")
                                .font(.caption).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        if let error = account.connection?.lastError, !error.isEmpty {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning).accessibilityLabel("Fehler: \(error)")
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Verbindungen")
        .navigationBarTitleDisplayMode(.inline)
        .task { if downloads.isCloudConfigured { await downloads.checkService(.cloudService) } }
    }

    @ViewBuilder
    private func tokenRow(has: Binding<Bool>, input: Binding<String>, key: String, placeholder: String) -> some View {
        if has.wrappedValue {
            HStack {
                Label("Token im Schlüsselbund", systemImage: "key.fill").foregroundStyle(Theme.success)
                Spacer()
                Button("Ersetzen", role: .destructive) { KeychainStore.delete(key); has.wrappedValue = false }
            }
        } else {
            SecureField(placeholder, text: input)
            Button("Token speichern") {
                KeychainStore.set(input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines), for: key)
                input.wrappedValue = ""
                has.wrappedValue = true
            }
            .disabled(input.wrappedValue.trimmingCharacters(in: .whitespaces).count < 16)
        }
    }

    private func testConnect() async {
        testing = true
        defer { testing = false }
        guard let base = MediaServiceClient.normalizeBaseURL(settings.connectServiceURLString),
              let token = KeychainStore.get(KeychainStore.connectAppToken) else { return }
        let client = ConnectServiceClient(baseURL: base, appToken: token)
        do {
            let (data, response) = try await URLSession.shared.data(for: client.healthRequest())
            let health = try ConnectServiceClient.decode(ConnectServiceClient.Health.self, data: data,
                                                         statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
            connectOK = health.tiktokConfigured == true
            connectStatus = health.tiktokConfigured == true
                ? "Verbunden (Version \(health.version ?? "?")) – TikTok-Anmeldung bereit"
                : "Dienst erreichbar, aber TikTok-Zugangsdaten fehlen noch im Worker"
        } catch {
            connectOK = false
            connectStatus = error.localizedDescription
        }
    }
}
