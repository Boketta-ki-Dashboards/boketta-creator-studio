import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UserNotifications
import CreatorStudioCore

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [AppSettings]
    @Environment(AppServices.self) private var services

    var body: some View {
        Form {
            if let settings = settingsList.first {
                GeneralSettingsSection(settings: settings)
                Section("Struktur & Farben") {
                    NavigationLink { TaxonomyManagerView(kind: .format) } label: { Label("Content-Formate", systemImage: "film") }
                    NavigationLink { TaxonomyManagerView(kind: .category) } label: { Label("Kategorien", systemImage: "tag") }
                    NavigationLink { TaxonomyManagerView(kind: .status) } label: { Label("Produktionsstatus", systemImage: "rectangle.split.3x1") }
                    NavigationLink { ChecklistSettingsView(settings: settings) } label: { Label("Upload-Checkliste", systemImage: "checklist") }
                }
                Section("Verbindungen") {
                    NavigationLink { ConnectionsSettingsView(settings: settings) } label: { Label("Verbindungen (TikTok, Cloud)", systemImage: "network") }
                }
                Section("Downloader & Medien") {
                    NavigationLink { MediaServiceSettingsView(settings: settings) } label: { Label("Mac-Media-Service (optional)", systemImage: "laptopcomputer") }
                    Toggle("Downloads automatisch in Fotos speichern", isOn: Binding(get: { settings.autoExportDownloadsToPhotos }, set: { settings.autoExportDownloadsToPhotos = $0 }))
                }
                Section("Plattform-APIs") {
                    NavigationLink { APISettingsView(settings: settings) } label: { Label("Schlüssel & Versionen", systemImage: "key") }
                }
                Section("Daten") {
                    NavigationLink(value: AppModule.backup) { Label("Backup & Export", systemImage: "externaldrive") }
                    NavigationLink(value: AppModule.systemStatus) { Label("Systemstatus", systemImage: "stethoscope") }
                }
                Section("Über") {
                    LabeledContent("Version", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"))")
                    Text("Boketta Creator Studio – persönlicher Creator Workspace. Alle Daten bleiben lokal auf diesem Gerät, außer du verbindest bewusst offizielle Schnittstellen oder deinen eigenen Mac-Service.")
                        .font(.footnote).foregroundStyle(Theme.sub)
                }
            }
        }
        .bokettaScreen()
        .navigationTitle("Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct GeneralSettingsSection: View {
    @Bindable var settings: AppSettings
    @Environment(AppServices.self) private var services

    var body: some View {
        Section("Allgemein") {
            Picker("Darstellung", selection: Binding(get: { settings.appearance }, set: { settings.appearance = $0 })) {
                ForEach(AppearancePreference.allCases) { Text($0.displayName).tag($0) }
            }
            TimeZonePicker(identifier: $settings.defaultTimeZoneID)
            Picker("Standard-Erinnerung", selection: $settings.defaultReminderMinutes) {
                ForEach([0, 5, 15, 30, 60, 120, 1440], id: \.self) { minutes in
                    Text(minutes == 0 ? "Zum Termin" : minutes >= 1440 ? "1 Tag vorher" : minutes >= 60 ? "\(minutes / 60) Std. vorher" : "\(minutes) Min. vorher").tag(minutes)
                }
            }
            Picker("Kalenderfarbe nach", selection: Binding(get: { settings.calendarColorMode }, set: { settings.calendarColorMode = $0 })) {
                ForEach(CalendarColorMode.allCases) { Text($0.displayName).tag($0) }
            }
            Toggle("Automatische lokale Backups (täglich)", isOn: $settings.automaticBackups)
            if !services.reminders.isAuthorized {
                Button("Mitteilungen für Upload-Erinnerungen erlauben") { Task { await services.reminders.requestAuthorization() } }
            }
        }
    }
}

struct ChecklistSettingsView: View {
    @Bindable var settings: AppSettings
    @State private var items: [String] = []
    @State private var newItem = ""

    var body: some View {
        Form {
            Section {
                ForEach(items, id: \.self) { Text($0) }
                    .onDelete { items.remove(atOffsets: $0) }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Neuer Punkt", text: $newItem)
                    Button("Hinzufügen") { items.append(newItem); newItem = "" }.disabled(newItem.isEmpty)
                }
            } footer: {
                Text("Wird im Upload-Assistenten und auf Wunsch in neuen Beiträgen verwendet.")
            }
            Section { Button("Standard wiederherstellen") { items = AppSettings.defaultUploadChecklist } }
        }
        .navigationTitle("Upload-Checkliste")
        .toolbar { EditButton() }
        .onAppear { items = settings.uploadChecklist }
        .onDisappear { settings.uploadChecklist = items }
    }
}

// MARK: - Formats / categories / statuses

enum TaxonomyKind {
    case format, category, status

    var title: String {
        switch self {
        case .format: return "Content-Formate"
        case .category: return "Kategorien"
        case .status: return "Produktionsstatus"
        }
    }
}

struct TaxonomyManagerView: View {
    var kind: TaxonomyKind
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \ProductionStatus.sortIndex) private var statuses: [ProductionStatus]
    @State private var showsArchived = false

    var body: some View {
        List {
            Section {
                switch kind {
                case .format:
                    ForEach(formats.filter { $0.isArchived == showsArchived }) { item in
                        NavigationLink { TaxonomyEditor(name: Binding(get: { item.name }, set: { item.name = $0 }),
                                                        symbol: Binding(get: { item.symbolName }, set: { item.symbolName = $0 }),
                                                        color: Binding(get: { item.colorHex }, set: { item.colorHex = $0 }),
                                                        isArchived: Binding(get: { item.isArchived }, set: { item.isArchived = $0 }),
                                                        usage: item.posts?.count ?? 0) { context.delete(item) }
                        } label: { row(item.name, item.symbolName, item.colorHex, item.posts?.count ?? 0) }
                    }
                    .onMove { move(formats.filter { $0.isArchived == showsArchived }, $0, $1) { $0.sortIndex = $1 } }
                case .category:
                    ForEach(categories.filter { $0.isArchived == showsArchived }) { item in
                        NavigationLink { TaxonomyEditor(name: Binding(get: { item.name }, set: { item.name = $0 }),
                                                        symbol: Binding(get: { item.symbolName }, set: { item.symbolName = $0 }),
                                                        color: Binding(get: { item.colorHex }, set: { item.colorHex = $0 }),
                                                        isArchived: Binding(get: { item.isArchived }, set: { item.isArchived = $0 }),
                                                        usage: item.posts?.count ?? 0) { context.delete(item) }
                        } label: { row(item.name, item.symbolName, item.colorHex, item.posts?.count ?? 0) }
                    }
                    .onMove { move(categories.filter { $0.isArchived == showsArchived }, $0, $1) { $0.sortIndex = $1 } }
                case .status:
                    ForEach(statuses.filter { $0.isArchived == showsArchived }) { item in
                        NavigationLink { TaxonomyEditor(name: Binding(get: { item.name }, set: { item.name = $0 }),
                                                        symbol: Binding(get: { item.symbolName }, set: { item.symbolName = $0 }),
                                                        color: Binding(get: { item.colorHex }, set: { item.colorHex = $0 }),
                                                        isArchived: Binding(get: { item.isArchived }, set: { item.isArchived = $0 }),
                                                        usage: item.posts?.count ?? 0,
                                                        role: Binding(get: { item.role }, set: { item.role = $0 })) { context.delete(item) }
                        } label: { row(item.name, item.symbolName, item.colorHex, item.posts?.count ?? 0, detail: item.role.displayName) }
                    }
                    .onMove { move(statuses.filter { $0.isArchived == showsArchived }, $0, $1) { $0.sortIndex = $1 } }
                }
            } footer: {
                Text(kind == .status ? "Die Rolle legt fest, wie die App den Status versteht (z. B. „Uploadbereit“, „Veröffentlicht“). Namen, Farben und Symbole sind frei wählbar." : "Ziehen zum Sortieren. Archivierte Einträge bleiben an bestehenden Beiträgen erhalten.")
            }
            Section {
                Button("Neu hinzufügen", systemImage: "plus") { add() }
                Toggle("Archivierte anzeigen", isOn: $showsArchived)
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
    }

    private func row(_ name: String, _ symbol: String, _ hex: String, _ usage: Int, detail: String? = nil) -> some View {
        HStack {
            SymbolTile(symbol: symbol, colorHex: hex, size: 30)
            VStack(alignment: .leading) {
                Text(name)
                if let detail { Text("Rolle: \(detail)").font(.caption).foregroundStyle(Theme.sub) }
            }
            Spacer()
            Text("\(usage)").font(.caption.monospacedDigit()).foregroundStyle(Theme.micro)
        }
    }

    private func move<T>(_ items: [T], _ source: IndexSet, _ destination: Int, apply: (T, Int) -> Void) {
        var list = items
        list.move(fromOffsets: source, toOffset: destination)
        for (index, item) in list.enumerated() { apply(item, index) }
    }

    private func add() {
        switch kind {
        case .format: context.insert(ContentFormat(name: "Neues Format", symbolName: "film", colorHex: "#2D6CDF", sortIndex: formats.count))
        case .category: context.insert(ContentCategory(name: "Neue Kategorie", symbolName: "tag", colorHex: "#7A5AC8", sortIndex: categories.count))
        case .status: context.insert(ProductionStatus(name: "Neuer Status", symbolName: "circle", colorHex: "#8A9A91", role: .other, sortIndex: statuses.count))
        }
    }
}

struct TaxonomyEditor: View {
    @Binding var name: String
    @Binding var symbol: String
    @Binding var color: String
    @Binding var isArchived: Bool
    var usage: Int
    var role: Binding<StatusRole>? = nil
    var delete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section("Name") { TextField("Name", text: $name) }
            Section("Darstellung") { AppearanceEditor(symbolName: $symbol, colorHex: $color) }
            if let role {
                Section("Rolle") {
                    Picker("Bedeutung", selection: role) { ForEach(StatusRole.allCases) { Text($0.displayName).tag($0) } }
                }
            }
            Section {
                Toggle("Archiviert", isOn: $isArchived)
                Button("Löschen", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Wird von \(usage) Beiträgen verwendet. Beim Löschen verlieren diese Beiträge die Zuordnung – Archivieren ist meist die bessere Wahl.")
            }
        }
        .navigationTitle(name)
        .confirmationDialog("Wirklich löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen (\(usage) Beiträge verlieren die Zuordnung)", role: .destructive) { delete(); dismiss() }
        }
    }
}

// MARK: - API keys

struct APISettingsView: View {
    @Bindable var settings: AppSettings
    @State private var youtubeKey = ""
    @State private var hasYouTubeKey = KeychainStore.has(KeychainStore.youtubeAPIKey)

    var body: some View {
        Form {
            Section {
                if hasYouTubeKey {
                    Label("YouTube API-Key hinterlegt", systemImage: "checkmark.seal").foregroundStyle(Theme.success)
                    Button("Key entfernen", role: .destructive) { KeychainStore.delete(KeychainStore.youtubeAPIKey); hasYouTubeKey = false }
                } else {
                    SecureField("YouTube Data API v3 Key", text: $youtubeKey)
                    Button("Im Schlüsselbund speichern") {
                        KeychainStore.set(youtubeKey.trimmingCharacters(in: .whitespaces), for: KeychainStore.youtubeAPIKey)
                        youtubeKey = ""
                        hasYouTubeKey = true
                    }
                    .disabled(youtubeKey.isEmpty)
                }
            } header: { Text("YouTube") } footer: {
                Text("Kostenloser Key aus der Google Cloud Console (YouTube Data API v3 aktivieren, Key auf diese API beschränken). Wird nur im iOS-Schlüsselbund gespeichert – nie in Backups oder im Code.")
            }
            Section {
                TextField("Graph-API-Version", text: $settings.instagramAPIVersion).textInputAutocapitalization(.never)
            } header: { Text("Instagram") } footer: {
                Text("Token werden pro Account im Schlüsselbund gespeichert (Account → Offizielle Verbindung).")
            }
            Section("TikTok") {
                Text("Die TikTok-Anmeldung läuft über den Mac-Media-Service, weil das Client-Secret nicht in die App gehört. Einrichtung: docs/API_SETUP.md.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
        }
        .navigationTitle("Plattform-APIs")
    }
}

// MARK: - Mac media service

struct MediaServiceSettingsView: View {
    @Bindable var settings: AppSettings
    @Environment(DownloadManager.self) private var downloads
    @State private var token = ""
    @State private var hasToken = KeychainStore.has(KeychainStore.mediaServiceToken)

    var body: some View {
        Form {
            Section {
                TextField("Adresse, z. B. 192.168.1.20:8787 oder https://mac.tailnet.ts.net", text: $settings.mediaServiceURLString)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if hasToken {
                    Label("Zugriffstoken gespeichert", systemImage: "key.fill").foregroundStyle(Theme.success)
                    Button("Token ersetzen", role: .destructive) { KeychainStore.delete(KeychainStore.mediaServiceToken); hasToken = false }
                } else {
                    SecureField("Zugriffstoken (aus Backend/.env)", text: $token)
                    Button("Token speichern") {
                        KeychainStore.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: KeychainStore.mediaServiceToken)
                        token = ""
                        hasToken = true
                    }
                    .disabled(token.isEmpty)
                }
            } header: {
                Text("Verbindung")
            } footer: {
                Text("Der Service läuft optional auf deinem Mac (Backend/README.md). Nur im privaten Netz oder über Tailscale betreiben – nie öffentlich.")
            }
            Section("Status") {
                ServiceStatusRow(status: downloads.serviceStatus)
                Button("Verbindung testen") { Task { await downloads.checkService() } }
                if case .online(let health) = downloads.serviceStatus {
                    LabeledContent("Service-Version", value: health.version)
                    LabeledContent("yt-dlp", value: health.ytDlpVersion ?? "nicht gefunden")
                    LabeledContent("FFmpeg / FFprobe", value: health.ffmpegAvailable && health.ffprobeAvailable ? "verfügbar" : "fehlt")
                    LabeledContent("JavaScript-Runtime", value: health.javascriptRuntime ?? "keine (YouTube eingeschränkt)")
                    LabeledContent("Plattformen", value: health.supportedPlatforms.joined(separator: ", "))
                    LabeledContent("Aktive Aufträge", value: "\(health.activeJobs)")
                }
            }
            Section {
                Toggle("Mac-Service für Plattformlinks verwenden", isOn: $settings.preferMediaService)
            } footer: {
                Text("Direkte Mediendateien lädt immer die native iOS-Engine. Plattformlinks laufen bevorzugt über den Cloud-Media-Service; der Mac dient als Ausweichweg.")
            }
        }
        .navigationTitle("Mac-Media-Service")
        .task { await downloads.checkService() }
    }
}

struct ServiceStatusRow: View {
    var status: DownloadManager.ServiceStatus

    var body: some View {
        HStack {
            StatusDot(color: color)
            Text(status.label)
            Spacer()
            if case .offline(let reason) = status {
                Text(reason).font(.caption).foregroundStyle(Theme.sub).lineLimit(2)
            }
        }
    }

    private var color: Color {
        switch status {
        case .online: return Theme.success
        case .checking: return Theme.info
        case .offline: return Theme.danger
        case .notConfigured: return Theme.sub
        }
    }
}

// MARK: - Backup

struct BackupView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppServices.self) private var services
    @State private var shareURL: URL?
    @State private var showsImporter = false
    @State private var pendingRestore: BackupDocument?
    @State private var message: String?
    @State private var errorText: String?
    @State private var localBackups: [BackupService.LocalBackup] = []

    var body: some View {
        Form {
            Section {
                Button("Vollständiges Backup exportieren (JSON)", systemImage: "square.and.arrow.up") { exportBackup() }
                Button("Lokales Backup jetzt anlegen", systemImage: "externaldrive.badge.plus") {
                    do {
                        try BackupService.writeAutomaticBackup(context: context)
                        AppSettings.current(in: context).lastBackupAt = Date()
                        message = "Lokales Backup gespeichert."
                        reload()
                    } catch { errorText = error.localizedDescription }
                }
                Button("Backup wiederherstellen …", systemImage: "arrow.counterclockwise") { showsImporter = true }
            } header: {
                Text("Backup")
            } footer: {
                Text("Enthält Accounts, Beiträge, Ideen, Serien, Prompts inkl. Versionen, Statistiken, Einstellungen und Medien-Metadaten. Mediendateien selbst und Zugangsdaten (Schlüsselbund) sind nicht enthalten.")
            }
            Section("CSV-Export") {
                Button("Beiträge als CSV", systemImage: "tablecells") {
                    share(MetricsService.postsCSV((try? context.fetch(FetchDescriptor<ContentPost>())) ?? []), name: "Beitraege.csv")
                }
                Button("Account-Statistiken als CSV", systemImage: "chart.bar.doc.horizontal") {
                    share(MetricsService.accountMetricsCSV((try? context.fetch(FetchDescriptor<AccountMetricSnapshot>())) ?? []), name: "Accountwerte.csv")
                }
            }
            Section("Lokale Backups (\(localBackups.count))") {
                if localBackups.isEmpty { Text("Noch keine lokalen Backups.").foregroundStyle(Theme.sub) }
                ForEach(localBackups) { backup in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(backup.date.formatted(date: .abbreviated, time: .shortened))
                            Text(CoreFormat.bytes(backup.size)).font(.caption).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        Menu {
                            Button("Teilen / in Dateien sichern", systemImage: "square.and.arrow.up") { shareURL = backup.url }
                            Button("Wiederherstellen …", systemImage: "arrow.counterclockwise") { prepareRestore(from: backup.url) }
                            Button("Löschen", systemImage: "trash", role: .destructive) { try? FileManager.default.removeItem(at: backup.url); reload() }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
            }
            if let message { Section { Text(message).foregroundStyle(Theme.success) } }
            if let errorText { Section { Text(errorText).foregroundStyle(Theme.danger) } }
        }
        .navigationTitle("Backup")
        .onAppear(perform: reload)
        .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { shareURL = $0?.url })) { ShareSheet(items: [$0.url]) }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { prepareRestore(from: url) }
        }
        .alert("Backup wiederherstellen?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("Ersetzen", role: .destructive) { restore() }
            Button("Abbrechen", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("Alle aktuellen Daten werden durch das Backup ersetzt (\(pendingRestore?.summary ?? "")). Vorher wird automatisch ein Sicherheits-Backup angelegt.")
        }
    }

    private func reload() { localBackups = BackupService.localBackups() }

    private func exportBackup() {
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(BackupService.fileName())
            try BackupService.exportData(context: context).write(to: url, options: .atomic)
            AppSettings.current(in: context).lastBackupAt = Date()
            shareURL = url
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func share(_ text: String, name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        shareURL = url
    }

    private func prepareRestore(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            pendingRestore = try BackupService.decode(try Data(contentsOf: url))
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func restore() {
        guard let doc = pendingRestore else { return }
        do {
            try BackupService.restore(doc, context: context)
            message = "Wiederhergestellt: \(doc.summary)"
            Task {
                let posts = (try? context.fetch(FetchDescriptor<ContentPost>())) ?? []
                await services.reminders.resync(posts: posts)
            }
        } catch {
            errorText = error.localizedDescription
        }
        pendingRestore = nil
        reload()
    }
}

// MARK: - System status

struct SystemStatusView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppServices.self) private var services
    @Environment(MediaStore.self) private var store
    @Environment(DownloadManager.self) private var downloads
    @Environment(NetworkMonitor.self) private var network
    @Query private var assets: [MediaAsset]
    @State private var pending = 0
    @State private var freed: Int64?
    @State private var orphanCount = 0

    var body: some View {
        let summary = store.storageSummary(assets: assets)
        Form {
            Section("Verbindungen") {
                HStack { StatusDot(color: network.isConnected ? Theme.success : Theme.danger); Text("Netzwerk: \(network.interfaceDescription)") }
                HStack { Text("Mac-Media-Service"); Spacer(); ServiceStatusRow(status: downloads.serviceStatus).fixedSize() }
                Button("Service prüfen") { Task { await downloads.checkService() } }
            }
            Section("Berechtigungen") {
                LabeledContent("Mitteilungen", value: notificationLabel)
                LabeledContent("Geplante Erinnerungen", value: "\(pending)")
                LabeledContent("Fotos (Hinzufügen)", value: PhotoLibraryExporter.authorizationLabel)
            }
            Section("Datenbank") {
                LabeledContent("Accounts", value: "\(count(SocialAccount.self))")
                LabeledContent("Beiträge", value: "\(count(ContentPost.self))")
                LabeledContent("Ideen", value: "\(count(ContentIdea.self))")
                LabeledContent("Serien", value: "\(count(ContentSeries.self))")
                LabeledContent("Prompt-Vorlagen", value: "\(count(PromptTemplate.self))")
                LabeledContent("Messwerte", value: "\(count(AccountMetricSnapshot.self) + count(PostMetricSnapshot.self))")
                LabeledContent("Schema-Version", value: "\(CreatorStudioSchemaV1.versionIdentifier)")
            }
            Section("Speicher") {
                LabeledContent("Medienbibliothek", value: CoreFormat.bytes(summary.totalBytes))
                ForEach(MediaKind.allCases) { kind in
                    if let bytes = summary.bytesByKind[kind], bytes > 0 { LabeledContent(kind.displayName, value: CoreFormat.bytes(bytes)) }
                }
                LabeledContent("Temporäre Dateien", value: CoreFormat.bytes(summary.temporaryBytes))
                LabeledContent("Fehlende Dateien", value: "\(summary.missingFiles)")
                LabeledContent("Verwaiste Dateien", value: "\(orphanCount)")
                Button("Temporäre Dateien bereinigen") { freed = store.cleanTemporaryFiles() }
                if let freed { Text("\(CoreFormat.bytes(freed)) freigegeben.").font(.caption).foregroundStyle(Theme.success) }
            }
        }
        .navigationTitle("Systemstatus")
        .task {
            await services.reminders.refreshAuthorizationStatus()
            pending = await services.reminders.pendingCount()
            orphanCount = store.orphanedFiles(knownPaths: Set(assets.map(\.relativePath))).count
            await downloads.checkService()
        }
    }

    private var notificationLabel: String {
        switch services.reminders.authorizationStatus {
        case .authorized: return "Erlaubt"
        case .denied: return "Verweigert"
        case .provisional, .ephemeral: return "Vorläufig"
        case .notDetermined: return "Nicht angefragt"
        @unknown default: return "Unbekannt"
        }
    }

    private func count<T: PersistentModel>(_ type: T.Type) -> Int {
        (try? context.fetchCount(FetchDescriptor<T>())) ?? 0
    }
}
