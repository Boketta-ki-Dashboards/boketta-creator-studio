import Foundation
import SwiftData
import Observation
import CreatorStudioCore

/// Result of analysing a link before the user picks quality/format.
enum DownloadAnalysis {
    /// Provider A: directly reachable media file.
    case direct(DirectMediaInfo)
    /// Provider B: platform link analysed by the private Mac media service.
    case service(MediaServiceAnalysis)
}

struct DirectMediaInfo: Equatable {
    var url: URL
    var fileName: String
    var mimeType: String
    var byteSize: Int64?
    var fileExtension: String
}

enum DownloadError: LocalizedError {
    case offline
    case unsupported(String)
    case serviceRequired(String)
    case notMedia(String)
    case http(Int)
    case verification(String)

    var errorDescription: String? {
        switch self {
        case .offline: return "Keine Netzwerkverbindung."
        case .unsupported(let text): return text
        case .serviceRequired(let platform):
            return "\(platform)-Links brauchen einen Media-Service: den Cloud-Media-Service (ohne Mac, docs/CLOUD_DEPLOYMENT.md) oder den Mac-Media-Service. Einrichten unter Einstellungen → Verbindungen. Ohne Service sind nur direkte Mediendateien möglich."
        case .notMedia(let mime): return "Der Link liefert keine Mediendatei (Inhaltstyp: \(mime)). Webseiten werden nicht ausgelesen."
        case .http(let code): return "Der Server hat mit HTTP \(code) geantwortet."
        case .verification(let text): return "Prüfung fehlgeschlagen: \(text)"
        }
    }
}

@MainActor
@Observable
final class DownloadManager {
    enum ServiceStatus: Equatable {
        case notConfigured
        case checking
        case online(MediaServiceHealth)
        case offline(String)

        var label: String {
            switch self {
            case .notConfigured: return "Nicht eingerichtet"
            case .checking: return "Prüfe Verbindung …"
            case .online: return "Verbunden"
            case .offline: return "Nicht erreichbar"
            }
        }
    }

    struct LiveProgress: Equatable {
        var fraction: Double = 0
        var received: Int64 = 0
        var expected: Int64 = 0
        var bytesPerSecond: Double = 0
        var etaSeconds: Double?
        var lastSample = Date()
        var lastReceived: Int64 = 0
    }

    private(set) var live: [UUID: LiveProgress] = [:]
    private(set) var serviceStatus: ServiceStatus = .notConfigured
    private(set) var cloudStatus: ServiceStatus = .notConfigured
    /// Provider that answered the last analysis (shown discreetly, used for the job).
    private(set) var lastAnalysisProvider: DownloadProviderKind = .nativeDirect
    var network: NetworkMonitor?
    let maxConcurrent = 2

    private let container: ModelContainer
    private let mediaStore: MediaStore
    private var pollTasks: [UUID: Task<Void, Never>] = [:]
    private var transferTasks: [UUID: URLSessionDownloadTask] = [:]
    private let session: URLSession

    init(container: ModelContainer, mediaStore: MediaStore) {
        self.container = container
        self.mediaStore = mediaStore
        let configuration = URLSessionConfiguration.background(withIdentifier: BackgroundTransferBridge.sessionIdentifier)
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.allowsCellularAccess = true
        configuration.timeoutIntervalForResource = 60 * 60 * 4
        self.session = URLSession(configuration: configuration, delegate: BackgroundTransferBridge.shared, delegateQueue: nil)
        BackgroundTransferBridge.shared.manager = self
    }

    private var context: ModelContext { container.mainContext }

    // MARK: - Service

    /// Mac service (kept for compatibility).
    func serviceClient() -> MediaServiceClient? { serviceClient(for: .macService) }

    /// Cloud containers may sleep when idle (Render ~1 min, Koyeb a few seconds) → generous timeout.
    func serviceClient(for kind: DownloadProviderKind) -> MediaServiceClient? {
        let settings = AppSettings.current(in: context)
        switch kind {
        case .macService:
            guard let base = MediaServiceClient.normalizeBaseURL(settings.mediaServiceURLString),
                  let token = KeychainStore.get(KeychainStore.mediaServiceToken), !token.isEmpty else { return nil }
            return MediaServiceClient(baseURL: base, token: token, timeout: 8)
        case .cloudService:
            guard let base = MediaServiceClient.normalizeBaseURL(settings.cloudMediaServiceURLString),
                  let token = KeychainStore.get(KeychainStore.cloudMediaServiceToken), !token.isEmpty else { return nil }
            return MediaServiceClient(baseURL: base, token: token, timeout: 90)
        case .nativeDirect:
            return nil
        }
    }

    var isCloudConfigured: Bool { serviceClient(for: .cloudService) != nil }
    var isMacConfigured: Bool { serviceClient(for: .macService) != nil }
    var hasAnyService: Bool { isCloudConfigured || isMacConfigured }

    @discardableResult
    func checkService() async -> ServiceStatus { await checkService(.macService) }

    @discardableResult
    func checkService(_ kind: DownloadProviderKind) async -> ServiceStatus {
        guard let client = serviceClient(for: kind) else {
            setStatus(.notConfigured, for: kind)
            return .notConfigured
        }
        setStatus(.checking, for: kind)
        let status: ServiceStatus
        do {
            status = .online(try await client.health())
        } catch {
            status = .offline(error.localizedDescription)
        }
        setStatus(status, for: kind)
        return status
    }

    private func setStatus(_ status: ServiceStatus, for kind: DownloadProviderKind) {
        if kind == .cloudService { cloudStatus = status } else { serviceStatus = status }
    }

    // MARK: - Analysis

    func analyze(_ text: String) async throws -> (LinkAnalysis, DownloadAnalysis) {
        if let network, !network.isConnected { throw DownloadError.offline }
        let link = LinkAnalyzer.analyze(text)
        guard link.isSupported, let url = link.normalizedURL else {
            throw DownloadError.unsupported(link.problem ?? "Link wird nicht unterstützt.")
        }
        if link.kind.requiresMediaService {
            // Cloud first (works without the Mac), the Mac only as fallback.
            let routes = ProviderRouting.routes(for: link, cloudConfigured: isCloudConfigured, macConfigured: isMacConfigured)
            guard !routes.isEmpty else { throw DownloadError.serviceRequired(link.platform?.displayName ?? "Plattform") }
            var lastError: Error = DownloadError.serviceRequired(link.platform?.displayName ?? "Plattform")
            for route in routes {
                let kind: DownloadProviderKind = route == .cloudService ? .cloudService : .macService
                guard let client = serviceClient(for: kind) else { continue }
                do {
                    let analysis = try await client.analyze(url: url.absoluteString)
                    lastAnalysisProvider = kind
                    setStatus(.online(MediaServiceHealth.placeholder), for: kind)
                    return (link, .service(analysis))
                } catch let error as MediaServiceError {
                    lastError = error
                    // Only an unreachable service is a reason to try the next provider; a platform
                    // refusal (login wall, bot check, DRM) would be the same everywhere.
                    if case .unreachable(let reason) = error { setStatus(.offline(reason), for: kind); continue }
                    throw error
                }
            }
            throw lastError
        }
        lastAnalysisProvider = .nativeDirect
        return (link, .direct(try await probeDirect(url)))
    }

    /// HEAD request (falls back to a 1-byte range GET) to learn type and size of a direct file.
    func probeDirect(_ url: URL) async throws -> DirectMediaInfo {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 20
        var (_, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 405 || http.statusCode == 403 {
            var get = URLRequest(url: url)
            get.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            get.timeoutInterval = 20
            (_, response) = try await URLSession.shared.data(for: get)
        }
        guard let http = response as? HTTPURLResponse else { throw DownloadError.http(0) }
        guard (200..<300).contains(http.statusCode) else { throw DownloadError.http(http.statusCode) }
        let mime = (http.value(forHTTPHeaderField: "Content-Type") ?? "").split(separator: ";").first.map(String.init) ?? ""
        let finalURL = http.url ?? url
        var ext = finalURL.pathExtension.lowercased()
        if !LinkAnalyzer.mediaExtensions.contains(ext) {
            ext = Self.fileExtension(forMIME: mime) ?? ext
        }
        guard LinkAnalyzer.isMediaMIMEType(mime) || LinkAnalyzer.mediaExtensions.contains(finalURL.pathExtension.lowercased()) else {
            throw DownloadError.notMedia(mime.isEmpty ? "unbekannt" : mime)
        }
        var size: Int64?
        if let range = http.value(forHTTPHeaderField: "Content-Range"), let total = range.split(separator: "/").last, let value = Int64(total) {
            size = value
        } else if http.expectedContentLength > 1 {
            size = http.expectedContentLength
        }
        var name = finalURL.lastPathComponent
        if name.isEmpty || !name.contains(".") { name = "Download.\(ext.isEmpty ? "bin" : ext)" }
        return DirectMediaInfo(url: finalURL, fileName: name, mimeType: mime, byteSize: size, fileExtension: ext)
    }

    static func fileExtension(forMIME mime: String) -> String? {
        switch mime.lowercased() {
        case "video/mp4": return "mp4"
        case "video/quicktime": return "mov"
        case "video/x-m4v": return "m4v"
        case "audio/mp4", "audio/x-m4a", "audio/m4a": return "m4a"
        case "audio/mpeg", "audio/mp3": return "mp3"
        case "audio/wav", "audio/x-wav": return "wav"
        case "image/jpeg": return "jpg"
        case "image/png": return "png"
        case "image/heic": return "heic"
        case "image/webp": return "webp"
        case "image/gif": return "gif"
        default: return nil
        }
    }

    // MARK: - Queue

    var activeJobCount: Int {
        let descriptor = FetchDescriptor<DownloadJob>()
        return ((try? context.fetch(descriptor)) ?? []).filter { $0.state.isActive }.count
    }

    @discardableResult
    func enqueueDirect(_ info: DirectMediaInfo, link: LinkAnalysis, accountID: UUID?, postID: UUID?, exportToPhotos: Bool) -> DownloadJob {
        let job = DownloadJob(sourceURL: link.originalText.trimmingCharacters(in: .whitespacesAndNewlines), provider: .nativeDirect)
        job.normalizedURLString = info.url.absoluteString
        job.linkKindRaw = link.kind.rawValue
        job.title = info.fileName
        job.formatID = "original"
        job.formatLabel = "Original (\(info.fileExtension.uppercased()))"
        job.container = info.fileExtension
        job.bytesExpected = info.byteSize ?? 0
        job.targetAccountID = accountID
        job.targetPostID = postID
        job.exportToPhotosWhenDone = exportToPhotos
        context.insert(job)
        try? context.save()
        pump()
        return job
    }

    @discardableResult
    func enqueueService(_ analysis: MediaServiceAnalysis, format: MediaServiceFormat, container: String, rights: RightsBasis,
                        link: LinkAnalysis, accountID: UUID?, postID: UUID?, exportToPhotos: Bool,
                        provider: DownloadProviderKind? = nil) -> DownloadJob {
        let kind = provider ?? (lastAnalysisProvider.isService ? lastAnalysisProvider : .macService)
        let job = DownloadJob(sourceURL: link.originalText.trimmingCharacters(in: .whitespacesAndNewlines), provider: kind)
        job.normalizedURLString = analysis.webpageURL ?? analysis.url
        job.platformRaw = link.platform?.rawValue ?? analysis.platform
        job.linkKindRaw = link.kind.rawValue
        job.title = analysis.title
        job.thumbnailURLString = analysis.thumbnailURL ?? ""
        job.formatID = format.id
        job.formatLabel = format.label
        job.container = container
        job.rightsBasisRaw = rights.rawValue
        job.bytesExpected = format.estimatedBytes ?? 0
        job.targetAccountID = accountID
        job.targetPostID = postID
        job.exportToPhotosWhenDone = exportToPhotos
        context.insert(job)
        try? context.save()
        pump()
        return job
    }

    /// Starts queued jobs up to the concurrency limit.
    func pump() {
        let jobs = ((try? context.fetch(FetchDescriptor<DownloadJob>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [])
        let running = jobs.filter { [.analyzing, .waitingForService, .downloading, .transferring, .verifying].contains($0.state) }.count
        var slots = maxConcurrent - running
        for job in jobs where job.state == .queued && slots > 0 {
            slots -= 1
            start(job)
        }
    }

    private func start(_ job: DownloadJob) {
        if let network, !network.isConnected {
            fail(job, DownloadError.offline.localizedDescription)
            return
        }
        job.attempt += 1
        job.errorMessage = ""
        switch job.provider {
        case .nativeDirect:
            guard let url = URL(string: job.normalizedURLString.isEmpty ? job.sourceURLString : job.normalizedURLString) else {
                fail(job, "Ungültige URL.")
                return
            }
            job.state = .downloading
            startTransfer(job, request: URLRequest(url: url))
        case .macService, .cloudService:
            startServiceJob(job)
        }
        try? context.save()
    }

    private func startTransfer(_ job: DownloadJob, request: URLRequest) {
        let task = session.downloadTask(with: request)
        task.taskDescription = job.id.uuidString
        transferTasks[job.id] = task
        live[job.id] = LiveProgress(expected: job.bytesExpected)
        task.resume()
    }

    private func startServiceJob(_ job: DownloadJob) {
        guard let client = serviceClient(for: job.provider) else {
            fail(job, DownloadError.serviceRequired(SocialPlatform(storedValue: job.platformRaw).displayName).localizedDescription)
            return
        }
        job.state = .waitingForService
        let jobID = job.id
        pollTasks[jobID] = Task { [weak self] in
            do {
                var remoteID = job.remoteJobID
                if remoteID.isEmpty {
                    let created = try await client.createJob(MediaServiceJobRequest(url: job.normalizedURLString, formatID: job.formatID,
                                                                                     container: job.container,
                                                                                     rightsBasis: RightsBasis(rawValue: job.rightsBasisRaw) ?? .ownContent))
                    remoteID = created.id
                    job.remoteJobID = created.id
                }
                while !Task.isCancelled {
                    let status = try await client.job(id: remoteID)
                    self?.updateFromService(job, status: status)
                    switch status.state {
                    case .completed:
                        guard let file = status.file else { throw DownloadError.verification("Der Service hat keine Datei gemeldet.") }
                        job.bytesExpected = file.sizeBytes
                        job.title = status.title ?? job.title
                        job.state = .transferring
                        self?.startTransfer(job, request: client.fileRequest(jobID: remoteID))
                        return
                    case .failed:
                        throw MediaServiceError.rejected(status.error ?? "Der Mac-Service konnte die Datei nicht laden.")
                    case .cancelled:
                        self?.markCancelled(job)
                        return
                    default:
                        try await Task.sleep(for: .seconds(1.5))
                    }
                }
            } catch is CancellationError {
                // cancelled locally
            } catch {
                if case MediaServiceError.unreachable(let reason) = error { self?.serviceStatus = .offline(reason) }
                self?.fail(job, error.localizedDescription)
            }
            self?.pollTasks[jobID] = nil
        }
    }

    private func updateFromService(_ job: DownloadJob, status: MediaServiceJob) {
        job.progress = status.progress * 0.8
        var progress = live[job.id] ?? LiveProgress()
        progress.fraction = status.progress
        progress.received = status.downloadedBytes ?? 0
        progress.expected = status.totalBytes ?? 0
        progress.bytesPerSecond = status.speedBytesPerSecond ?? 0
        progress.etaSeconds = status.etaSeconds
        live[job.id] = progress
    }

    func cancel(_ job: DownloadJob) {
        pollTasks[job.id]?.cancel()
        pollTasks[job.id] = nil
        transferTasks[job.id]?.cancel()
        transferTasks[job.id] = nil
        if job.provider.isService, !job.remoteJobID.isEmpty, let client = serviceClient(for: job.provider) {
            let remote = job.remoteJobID
            Task { _ = try? await client.cancel(id: remote); try? await client.delete(id: remote) }
        }
        markCancelled(job)
    }

    private func markCancelled(_ job: DownloadJob) {
        job.state = .cancelled
        job.finishedAt = Date()
        live[job.id] = nil
        try? context.save()
        pump()
    }

    func retry(_ job: DownloadJob) {
        job.state = .queued
        job.progress = 0
        job.bytesReceived = 0
        job.errorMessage = ""
        job.remoteJobID = ""
        job.finishedAt = nil
        try? context.save()
        pump()
    }

    func remove(_ job: DownloadJob) {
        if job.state.isActive { cancel(job) }
        context.delete(job)
        try? context.save()
    }

    func clearFinished() {
        let jobs = (try? context.fetch(FetchDescriptor<DownloadJob>())) ?? []
        for job in jobs where !job.state.isActive { context.delete(job) }
        try? context.save()
    }

    private func fail(_ job: DownloadJob, _ message: String) {
        job.state = .failed
        job.errorMessage = message
        job.finishedAt = Date()
        live[job.id] = nil
        transferTasks[job.id] = nil
        try? context.save()
        Haptics.error()
        pump()
    }

    private func job(for id: UUID) -> DownloadJob? {
        try? context.fetch(FetchDescriptor<DownloadJob>(predicate: #Predicate { $0.id == id })).first
    }

    // MARK: - Launch / resume

    func restoreAfterLaunch() {
        session.getAllTasks { tasks in
            let running = Set(tasks.compactMap { $0.taskDescription })
            Task { @MainActor in
                let jobs = (try? self.context.fetch(FetchDescriptor<DownloadJob>())) ?? []
                for job in jobs where job.state.isActive {
                    if running.contains(job.id.uuidString) {
                        if let task = tasks.first(where: { $0.taskDescription == job.id.uuidString }) as? URLSessionDownloadTask {
                            self.transferTasks[job.id] = task
                        }
                        continue
                    }
                    if job.state == .waitingForService, !job.remoteJobID.isEmpty {
                        self.startServiceJob(job)
                    } else if job.state == .queued {
                        continue
                    } else {
                        self.fail(job, "Übertragung wurde unterbrochen (App beendet). Bitte erneut versuchen.")
                    }
                }
                self.pump()
            }
        }
        Task { await checkService() }
    }

    func resumePollingIfNeeded() {
        let jobs = (try? context.fetch(FetchDescriptor<DownloadJob>())) ?? []
        for job in jobs where job.state == .waitingForService && pollTasks[job.id] == nil {
            startServiceJob(job)
        }
        pump()
    }

    // MARK: - Transfer callbacks (from BackgroundTransferBridge)

    func transferProgress(jobID: UUID, written: Int64, expected: Int64) {
        guard let job = job(for: jobID) else { return }
        var progress = live[jobID] ?? LiveProgress()
        let now = Date()
        let interval = now.timeIntervalSince(progress.lastSample)
        if interval >= 0.5 {
            let speed = Double(written - progress.lastReceived) / interval
            progress.bytesPerSecond = progress.bytesPerSecond == 0 ? speed : progress.bytesPerSecond * 0.6 + speed * 0.4
            progress.lastSample = now
            progress.lastReceived = written
        }
        let total = expected > 0 ? expected : job.bytesExpected
        progress.received = written
        progress.expected = total
        progress.fraction = total > 0 ? Double(written) / Double(total) : 0
        progress.etaSeconds = progress.bytesPerSecond > 0 && total > 0 ? Double(total - written) / progress.bytesPerSecond : nil
        live[jobID] = progress
        job.bytesReceived = written
        job.speedBytesPerSecond = progress.bytesPerSecond
        job.progress = job.provider == .macService ? 0.8 + progress.fraction * 0.2 : progress.fraction
    }

    func transferFinished(jobID: UUID, fileURL: URL, statusCode: Int, mimeType: String?) {
        guard let job = job(for: jobID) else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        transferTasks[jobID] = nil
        guard (200..<300).contains(statusCode) else {
            try? FileManager.default.removeItem(at: fileURL)
            if statusCode == 401 || statusCode == 403 {
                fail(job, MediaServiceError.unauthorized.localizedDescription)
            } else {
                fail(job, DownloadError.http(statusCode).localizedDescription)
            }
            return
        }
        job.state = .verifying
        Task { await finalize(job, fileURL: fileURL) }
    }

    func transferFailed(jobID: UUID, message: String, cancelled: Bool) {
        guard let job = job(for: jobID) else { return }
        transferTasks[jobID] = nil
        if cancelled { markCancelled(job) } else { fail(job, message) }
    }

    private func finalize(_ job: DownloadJob, fileURL: URL) async {
        let ext = job.container.isEmpty ? "bin" : job.container
        let named = fileURL.deletingPathExtension().appendingPathExtension(ext)
        try? FileManager.default.moveItem(at: fileURL, to: named)
        let expected: Int64? = job.provider == .macService && job.bytesExpected > 0 ? job.bytesExpected : nil
        if let problem = await MediaInspector.verify(named, expectedBytes: expected) {
            try? FileManager.default.removeItem(at: named)
            fail(job, DownloadError.verification(problem).localizedDescription)
            return
        }
        do {
            let title = job.title.isEmpty ? "Download" : job.title
            let result = try await mediaStore.importFile(at: named, displayName: "\(title).\(ext)", origin: .download, folder: .downloads,
                                                         moveFile: true, sourceURL: job.sourceURLString, context: context)
            let asset = result.asset
            if job.provider.isService, let client = serviceClient(for: job.provider) {
                let remote = job.remoteJobID
                Task { try? await client.delete(id: remote) }
            }
            if let rights = RightsBasis(rawValue: job.rightsBasisRaw) { asset.rightsNote = rights.displayName }
            if let accountID = job.targetAccountID, asset.account == nil {
                asset.account = try? context.fetch(FetchDescriptor<SocialAccount>(predicate: #Predicate { $0.id == accountID })).first
            }
            if let postID = job.targetPostID, asset.post == nil {
                asset.post = try? context.fetch(FetchDescriptor<ContentPost>(predicate: #Predicate { $0.id == postID })).first
            }
            job.resultAssetID = asset.id
            job.bytesReceived = asset.byteSize
            job.progress = 1
            job.state = .completed
            job.finishedAt = Date()
            if result.wasDuplicate { job.errorMessage = "Identische Datei war bereits in der Medienbibliothek – kein Duplikat angelegt." }
            live[job.id] = nil
            ActivityLog.add(.downloaded, title: "Download abgeschlossen", detail: job.displayTitle, post: asset.post, relatedID: asset.id, in: context)
            try? context.save()
            Haptics.success()
            if job.exportToPhotosWhenDone {
                let url = mediaStore.url(for: asset)
                let kind = asset.kind
                Task {
                    do { try await PhotoLibraryExporter.save(url, kind: kind) } catch {
                        job.errorMessage = "Export in Fotos fehlgeschlagen: \(error.localizedDescription)"
                    }
                }
            }
        } catch {
            fail(job, "Import in die Medienbibliothek fehlgeschlagen: \(error.localizedDescription)")
        }
        pump()
    }
}

/// URLSession delegate for the background download session. Moves finished files synchronously
/// (the system deletes the temporary file when the callback returns) and forwards to the manager.
final class BackgroundTransferBridge: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = BackgroundTransferBridge()
    static let sessionIdentifier = "de.boketta.creatorstudio.downloads"

    weak var manager: DownloadManager?
    private var completionHandlers: [String: () -> Void] = [:]
    private let lock = NSLock()

    func storeCompletionHandler(_ handler: @escaping () -> Void, for identifier: String) {
        lock.lock(); completionHandlers[identifier] = handler; lock.unlock()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        Task { @MainActor in
            self.manager?.transferProgress(jobID: id, written: totalBytesWritten, expected: totalBytesExpectedToWrite)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CreatorStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("dl-\(id.uuidString)")
        try? FileManager.default.removeItem(at: target)
        do {
            try FileManager.default.moveItem(at: location, to: target)
        } catch {
            Task { @MainActor in self.manager?.transferFailed(jobID: id, message: error.localizedDescription, cancelled: false) }
            return
        }
        let http = downloadTask.response as? HTTPURLResponse
        let status = http?.statusCode ?? 200
        let mime = http?.mimeType
        Task { @MainActor in
            self.manager?.transferFinished(jobID: id, fileURL: target, statusCode: status, mimeType: mime)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let id = task.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        let cancelled = (error as? URLError)?.code == .cancelled
        let message = (error as? URLError).map { urlError -> String in
            switch urlError.code {
            case .notConnectedToInternet: return "Keine Netzwerkverbindung."
            case .timedOut: return "Zeitüberschreitung beim Download."
            case .cannotConnectToHost, .cannotFindHost: return "Server nicht erreichbar."
            default: return urlError.localizedDescription
            }
        } ?? error.localizedDescription
        Task { @MainActor in self.manager?.transferFailed(jobID: id, message: message, cancelled: cancelled) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        guard let identifier = session.configuration.identifier else { return }
        lock.lock()
        let handler = completionHandlers.removeValue(forKey: identifier)
        lock.unlock()
        DispatchQueue.main.async { handler?() }
    }
}
