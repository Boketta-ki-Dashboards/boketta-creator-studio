import SwiftUI
import SwiftData
import UIKit
import CreatorStudioCore

struct DownloaderView: View {
    @Environment(\.modelContext) private var context
    @Environment(DownloadManager.self) private var downloads
    @Environment(AppRouter.self) private var router
    @Environment(NetworkMonitor.self) private var network
    @Query private var settingsList: [AppSettings]
    @Query(sort: \DownloadJob.createdAt, order: .reverse) private var jobs: [DownloadJob]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentPost.updatedAt, order: .reverse) private var posts: [ContentPost]

    @State private var input = ""
    @State private var batchMode = false
    @State private var batchInput = ""
    @State private var isAnalyzing = false
    @State private var analysisError: String?
    @State private var link: LinkAnalysis?
    @State private var analysis: DownloadAnalysis?
    @State private var selectedFormat: MediaServiceFormat?
    @State private var container = "mp4"
    @State private var rights: RightsBasis?
    @State private var account: SocialAccount?
    @State private var post: ContentPost?
    @State private var exportToPhotos = false
    @State private var batchMessage: String?

    private var liveDetection: LinkAnalysis? { input.isEmpty ? nil : LinkAnalyzer.analyze(input) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Universal Downloader", title: "Link rein.", accent: "Datei raus.",
                           subtitle: "Nur rechtmäßig herunterladbare Inhalte. Kein Umgehen von Login, DRM oder deaktivierten Downloads.")
                providerStatus
                if batchMode { batchCard } else { inputCard }
                if let analysis, let link { resultCard(analysis, link: link) }
                queue
                history
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .bokettaScreen()
        .navigationTitle("Downloader")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Toggle(isOn: $batchMode) { Label("Mehrere Links", systemImage: "list.bullet") }.toggleStyle(.button)
            }
        }
        .onAppear {
            exportToPhotos = settingsList.first?.autoExportDownloadsToPhotos ?? false
            consumePendingLink()
        }
        .onChange(of: router.pendingDownloadLink) { _, _ in consumePendingLink() }
        .task {
            if downloads.isCloudConfigured { await downloads.checkService(.cloudService) }
            if downloads.isMacConfigured { await downloads.checkService(.macService) }
        }
    }

    private func consumePendingLink() {
        if let pending = router.pendingDownloadLink, !pending.isEmpty {
            input = pending
            router.pendingDownloadLink = nil
            Task { await analyze() }
        }
    }

    // MARK: Provider status

    /// Compact status line – the technical provider details live in Einstellungen → Verbindungen.
    private var providerStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !network.isConnected {
                ErrorBanner(title: "Offline", message: "Keine Netzwerkverbindung. Downloads starten, sobald du wieder online bist (über „Erneut versuchen“).")
            } else if !downloads.hasAnyService {
                Button { router.open(.settings) } label: {
                    NoticeBanner(text: "Für TikTok-, Instagram- und YouTube-Links einmalig den Cloud-Media-Service einrichten (Einstellungen → Verbindungen). Direkte Mediendateien lädt die App selbst.",
                                 symbol: "cloud")
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 6) {
                    StatusDot(color: serviceColor)
                    Text(serviceLine).font(.caption).foregroundStyle(Theme.sub)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var activeStatus: DownloadManager.ServiceStatus {
        downloads.isCloudConfigured ? downloads.cloudStatus : downloads.serviceStatus
    }

    private var serviceLine: String {
        let name = downloads.isCloudConfigured ? "Cloud-Dienst" : "Mac-Dienst"
        switch activeStatus {
        case .online: return "\(name) bereit"
        case .checking: return "\(name) wird geprüft … (ein schlafender Cloud-Dienst braucht bis zu einer Minute)"
        case .offline(let reason): return downloads.isCloudConfigured && downloads.isMacConfigured
            ? "Cloud-Dienst nicht erreichbar (\(reason)) – Mac als Ausweichweg aktiv"
            : "\(name) nicht erreichbar (\(reason))"
        case .notConfigured: return "Kein Media-Service eingerichtet"
        }
    }

    private var serviceColor: Color {
        switch activeStatus {
        case .online: return Theme.success
        case .checking: return Theme.info
        case .offline: return Theme.danger
        case .notConfigured: return Theme.sub
        }
    }

    private func providerChip(title: String, symbol: String, detail: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.mint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink)
                HStack(spacing: 4) { StatusDot(color: color); Text(detail).font(.caption2).foregroundStyle(Theme.sub) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 16, padding: 10, elevated: false)
    }

    // MARK: Input

    private var inputCard: some View {
        SectionCard("Link", symbol: "link") {
            HStack {
                TextField("Videolink einfügen (TikTok, Instagram, YouTube oder direkte Datei)", text: $input, axis: .vertical)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .bokettaField()
                    .onSubmit { Task { await analyze() } }
                Button {
                    if let text = UIPasteboard.general.string { input = text; Task { await analyze() } }
                } label: { Image(systemName: "doc.on.clipboard") }
                .buttonStyle(IconCircleButtonStyle(size: 44))
                .accessibilityLabel("Aus Zwischenablage einfügen")
            }
            if let detection = liveDetection {
                HStack(spacing: 8) {
                    Image(systemName: detection.platform?.symbolName ?? (detection.kind == .directMedia ? "doc" : "questionmark.circle"))
                    Text(detection.isSupported ? "\(detection.kind.displayName) erkannt" : (detection.problem ?? "Nicht unterstützt"))
                    Spacer()
                    if detection.isSupported {
                        Badge(text: detection.kind.requiresMediaService ? "via Mac-Service" : "nativ", symbol: detection.kind.requiresMediaService ? "laptopcomputer" : "iphone",
                              color: detection.kind.requiresMediaService ? Theme.info : Theme.success)
                    }
                }
                .font(.caption)
                .foregroundStyle(detection.isSupported ? Theme.ink : Theme.danger)
            }
            Button {
                Task { await analyze() }
            } label: {
                Label(isAnalyzing ? "Analysiere …" : "Medieninformationen abrufen", systemImage: "magnifyingglass")
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(isAnalyzing || input.trimmingCharacters(in: .whitespaces).isEmpty)
            if let analysisError {
                ErrorBanner(title: "Analyse fehlgeschlagen", message: analysisError) { Task { await analyze() } }
            }
        }
    }

    private func analyze() async {
        isAnalyzing = true
        analysisError = nil
        analysis = nil
        selectedFormat = nil
        defer { isAnalyzing = false }
        do {
            let (link, result) = try await downloads.analyze(input)
            self.link = link
            self.analysis = result
            if case .service(let service) = result {
                selectedFormat = service.formats.first
                container = service.formats.first?.containers.first ?? "mp4"
            } else if case .direct(let info) = result {
                container = info.fileExtension
            }
            Haptics.success()
        } catch {
            analysisError = error.localizedDescription
            Haptics.error()
        }
    }

    // MARK: Result

    @ViewBuilder
    private func resultCard(_ analysis: DownloadAnalysis, link: LinkAnalysis) -> some View {
        switch analysis {
        case .direct(let info):
            SectionCard("Direkte Mediendatei", symbol: "doc", subtitle: "Provider: Native iOS-Engine (Background URLSession)") {
                infoRow("Datei", info.fileName)
                infoRow("Typ", info.mimeType.isEmpty ? info.fileExtension.uppercased() : info.mimeType)
                infoRow("Größe", info.byteSize.map { CoreFormat.bytes($0) } ?? "vom Server nicht angegeben")
                infoRow("Qualität", "Original – die Datei wird unverändert gespeichert")
                destinationOptions
                Button {
                    downloads.enqueueDirect(info, link: link, accountID: account?.id, postID: post?.id, exportToPhotos: exportToPhotos)
                    reset()
                } label: { Label("Download starten", systemImage: "arrow.down.circle") }
                .buttonStyle(.boketta(.primary, fullWidth: true))
            }
        case .service(let service):
            SectionCard(service.title, symbol: "film", subtitle: "Provider: Mac-Media-Service · \(service.extractor)") {
                HStack(alignment: .top, spacing: 12) {
                    if let thumb = service.thumbnailURL.flatMap(URL.init(string:)) {
                        AsyncImage(url: thumb) { image in image.resizable().scaledToFill() } placeholder: { Theme.fieldBackground }
                            .frame(width: 96, height: 128).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if let uploader = service.uploader { infoRow("Kanal", uploader) }
                        if let duration = service.durationSeconds { infoRow("Dauer", CoreFormat.duration(duration)) }
                        infoRow("Plattform", SocialPlatform(storedValue: service.platform).displayName)
                    }
                }
                Eyebrow("Verfügbare Qualität (vom Service gemeldet)")
                if service.formats.isEmpty {
                    ErrorBanner(message: "Für diesen Link wurden keine herunterladbaren Formate gemeldet.")
                }
                ForEach(service.formats) { format in
                    Button {
                        selectedFormat = format
                        if !format.containers.contains(container) { container = format.containers.first ?? "mp4" }
                    } label: { FormatRow(format: format, isSelected: selectedFormat?.id == format.id) }
                    .buttonStyle(.plain)
                }
                if let selectedFormat {
                    Picker("Dateiformat", selection: $container) {
                        ForEach(selectedFormat.containers, id: \.self) { Text($0.uppercased()).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Rechtegrundlage (erforderlich)", selection: $rights) {
                    Text("Bitte wählen").tag(RightsBasis?.none)
                    ForEach(RightsBasis.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                }
                Text("Lade nur eigene, lizenzierte oder frei lizenzierte Inhalte. Die Angabe wird beim Download gespeichert.")
                    .font(.caption).foregroundStyle(Theme.sub)
                destinationOptions
                Button {
                    guard let selectedFormat, let rights else { return }
                    downloads.enqueueService(service, format: selectedFormat, container: container, rights: rights, link: link,
                                             accountID: account?.id, postID: post?.id, exportToPhotos: exportToPhotos)
                    reset()
                } label: { Label("Download starten", systemImage: "arrow.down.circle") }
                .buttonStyle(.boketta(.primary, fullWidth: true))
                .disabled(selectedFormat == nil || rights == nil)
            }
        }
    }

    private var destinationOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Account zuordnen", selection: $account) {
                Text("Kein Account").tag(SocialAccount?.none)
                ForEach(accounts.filter { !$0.isArchived }) { Text($0.displayName).tag(Optional($0)) }
            }
            Picker("Beitrag zuordnen", selection: $post) {
                Text("Kein Beitrag").tag(ContentPost?.none)
                ForEach(posts.filter { !$0.isArchived && !$0.isPublished }.prefix(60)) { Text($0.displayTitle).tag(Optional($0)) }
            }
            Toggle("Nach Abschluss in Fotos speichern", isOn: $exportToPhotos)
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label).frame(width: 80, alignment: .leading)
            Text(value).font(.subheadline).foregroundStyle(Theme.ink)
            Spacer()
        }
    }

    private func reset() {
        input = ""
        analysis = nil
        link = nil
        selectedFormat = nil
        rights = nil
        Haptics.success()
    }

    // MARK: Batch

    private var batchCard: some View {
        SectionCard("Mehrere Links", symbol: "list.bullet", subtitle: "Ein Link pro Zeile · beste verfügbare Qualität bzw. Original") {
            TextEditor(text: $batchInput).frame(minHeight: 120).scrollContentBackground(.hidden).bokettaField()
            Picker("Rechtegrundlage (für Plattformlinks)", selection: $rights) {
                Text("Bitte wählen").tag(RightsBasis?.none)
                ForEach(RightsBasis.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
            }
            destinationOptions
            Button {
                Task { await enqueueBatch() }
            } label: { Label(isAnalyzing ? "Analysiere …" : "Alle in die Warteschlange", systemImage: "tray.and.arrow.down") }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(isAnalyzing || batchInput.isEmpty)
            if let batchMessage { NoticeBanner(text: batchMessage) }
        }
    }

    private func enqueueBatch() async {
        isAnalyzing = true
        defer { isAnalyzing = false }
        let lines = batchInput.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var queued = 0
        var problems: [String] = []
        for line in lines {
            do {
                let (link, result) = try await downloads.analyze(line)
                switch result {
                case .direct(let info):
                    downloads.enqueueDirect(info, link: link, accountID: account?.id, postID: post?.id, exportToPhotos: exportToPhotos)
                    queued += 1
                case .service(let service):
                    guard let rights else { problems.append("\(line): Rechtegrundlage fehlt"); continue }
                    guard let best = service.formats.first else { problems.append("\(line): keine Formate"); continue }
                    downloads.enqueueService(service, format: best, container: best.containers.first ?? "mp4", rights: rights, link: link,
                                             accountID: account?.id, postID: post?.id, exportToPhotos: exportToPhotos)
                    queued += 1
                }
            } catch {
                problems.append("\(line.prefix(40)): \(error.localizedDescription)")
            }
        }
        batchMessage = "\(queued) Downloads eingereiht." + (problems.isEmpty ? "" : "\n" + problems.joined(separator: "\n"))
        if problems.isEmpty { batchInput = "" }
    }

    // MARK: Queue & history

    private var queue: some View {
        let active = jobs.filter { $0.state.isActive }
        return SectionCard("Warteschlange", symbol: "arrow.down.circle", subtitle: active.isEmpty ? "Keine aktiven Downloads" : "\(active.count) aktiv") {
            ForEach(active) { job in DownloadJobRow(job: job, live: downloads.live[job.id]) }
            if !active.isEmpty {
                Text("iOS setzt Hintergrund-Transfers fort, wenn die App pausiert. Die Verarbeitung auf dem Mac wird beim nächsten Öffnen weiter abgefragt.")
                    .font(.caption2).foregroundStyle(Theme.micro)
            }
        }
    }

    private var history: some View {
        let finished = jobs.filter { !$0.state.isActive }
        return SectionCard("Verlauf", symbol: "clock.arrow.circlepath", trailing: {
            if !finished.isEmpty { Button("Leeren") { downloads.clearFinished() }.buttonStyle(.bokettaGhost) }
        }) {
            if finished.isEmpty { Text("Noch keine abgeschlossenen Downloads.").font(.footnote).foregroundStyle(Theme.sub) }
            ForEach(finished.prefix(30)) { job in DownloadJobRow(job: job, live: nil) }
        }
    }
}

struct FormatRow: View {
    var format: MediaServiceFormat
    var isSelected: Bool

    var body: some View {
        HStack {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle").foregroundStyle(isSelected ? Theme.mint : Theme.micro)
            VStack(alignment: .leading, spacing: 2) {
                Text(format.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text([format.width.flatMap { w in format.height.map { "\(w)×\($0)" } }, format.fps.map { "\(Int($0)) fps" },
                      format.videoCodec, format.audioCodec, format.note].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.sub)
            }
            Spacer()
            if let bytes = format.estimatedBytes {
                Text((format.estimateIsApproximate ? "≈ " : "") + CoreFormat.bytes(bytes)).font(.caption.monospacedDigit()).foregroundStyle(Theme.sub)
            }
        }
        .padding(10)
        .background(isSelected ? Theme.mintSoft : Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct DownloadJobRow: View {
    var job: DownloadJob
    var live: DownloadManager.LiveProgress?
    @Environment(DownloadManager.self) private var downloads
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var showsError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: job.provider.symbolName).foregroundStyle(Theme.mint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(job.formatLabel) · \(job.container.uppercased()) · \(job.provider.displayName)").font(.caption2).foregroundStyle(Theme.sub).lineLimit(1)
                }
                Spacer()
                Badge(text: job.state.displayName, color: stateColor)
            }
            if job.state.isActive {
                BokettaProgressBar(value: live?.fraction ?? job.progress)
                HStack {
                    if let live, live.expected > 0 {
                        Text("\(CoreFormat.bytes(live.received)) / \(CoreFormat.bytes(live.expected))")
                    }
                    if let speed = live?.bytesPerSecond, speed > 0 { Text("· \(CoreFormat.bytes(Int64(speed)))/s") }
                    if let eta = live?.etaSeconds { Text("· noch \(CoreFormat.duration(eta))") }
                    Spacer()
                    Button("Abbrechen", role: .destructive) { downloads.cancel(job) }.font(.caption.weight(.semibold))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.sub)
            } else {
                HStack(spacing: 10) {
                    if job.state == .completed, let id = job.resultAssetID,
                       let asset = try? context.fetch(FetchDescriptor<MediaAsset>(predicate: #Predicate { $0.id == id })).first {
                        NavigationLink(value: asset) { Label("Datei anzeigen", systemImage: "eye") }.font(.caption.weight(.semibold))
                        Text(CoreFormat.bytes(asset.byteSize)).font(.caption2).foregroundStyle(Theme.sub)
                    }
                    if job.state == .failed || job.state == .cancelled {
                        Button("Erneut versuchen") { downloads.retry(job) }.font(.caption.weight(.semibold))
                    }
                    if !job.errorMessage.isEmpty {
                        Button("Details") { showsError.toggle() }.font(.caption)
                    }
                    Spacer()
                    Button { downloads.remove(job) } label: { Image(systemName: "xmark") }.font(.caption).foregroundStyle(Theme.micro)
                        .accessibilityLabel("Aus Verlauf entfernen")
                }
                if showsError || job.state == .failed {
                    if !job.errorMessage.isEmpty { Text(job.errorMessage).font(.caption).foregroundStyle(job.state == .failed ? Theme.danger : Theme.sub) }
                }
            }
        }
        .padding(10)
        .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private var stateColor: Color {
        switch job.state {
        case .completed: return Theme.success
        case .failed: return Theme.danger
        case .cancelled: return Theme.sub
        default: return Theme.info
        }
    }
}
