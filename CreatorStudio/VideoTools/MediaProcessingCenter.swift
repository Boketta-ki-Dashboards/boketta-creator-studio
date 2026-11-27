import Foundation
import SwiftData
import Photos
import AVFoundation
import Observation
import UIKit
import CreatorStudioCore

enum PhotoLibraryExporter {
    enum ExportError: LocalizedError {
        case denied
        case incompatible
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .denied: return "Kein Zugriff auf Fotos. Erlaube „Fotos hinzufügen“ in den iOS-Einstellungen für Creator Studio."
            case .incompatible: return "Dieses Format kann nicht in Fotos gespeichert werden (z. B. Audio). Nutze „In Dateien sichern“."
            case .failed(let text): return "Speichern in Fotos fehlgeschlagen: \(text)"
            }
        }
    }

    /// Uses the restrictive add-only permission. The original file is added without re-encoding.
    static func save(_ url: URL, kind: MediaKind) async throws {
        guard kind == .video || kind == .image || kind == .thumbnail else { throw ExportError.incompatible }
        if kind == .video, !UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) { throw ExportError.incompatible }
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .addOnly) }
        guard status == .authorized || status == .limited else { throw ExportError.denied }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: kind == .video ? .video : .photo, fileURL: url, options: nil)
            }
        } catch {
            throw ExportError.failed(error.localizedDescription)
        }
    }

    static var authorizationLabel: String {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized: return "Hinzufügen erlaubt"
        case .limited: return "Eingeschränkt"
        case .denied, .restricted: return "Verweigert"
        case .notDetermined: return "Noch nicht angefragt"
        @unknown default: return "Unbekannt"
        }
    }
}

/// Runs media operations with progress, cancellation, verification and import of the result.
@MainActor
@Observable
final class MediaProcessingCenter {
    struct ActiveOperation: Identifiable {
        var id: UUID
        var kind: MediaOperationKind
        var title: String
        var progress: Double
        var message: String
    }

    struct OperationResult {
        var asset: MediaAsset
        var summary: String
        var warning: String?
    }

    private(set) var active: [UUID: ActiveOperation] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private let container: ModelContainer
    private let mediaStore: MediaStore

    init(container: ModelContainer, mediaStore: MediaStore) {
        self.container = container
        self.mediaStore = mediaStore
    }

    private var context: ModelContext { container.mainContext }

    var activeOperations: [ActiveOperation] { active.values.sorted { $0.title < $1.title } }

    func cancel(_ id: UUID) {
        tasks[id]?.cancel()
    }

    /// Generic runner. `work` receives an output URL and must create the file there.
    /// Returns the operation id; `completion` is called on the main actor.
    @discardableResult
    func run(kind: MediaOperationKind, title: String, inputs: [MediaAsset], outputExtension: String, outputName: String,
             work: @escaping (URL, @escaping ProgressHandler) async throws -> String?,
             completion: @escaping (Result<OperationResult, Error>) -> Void) -> UUID {
        let id = UUID()
        let record = MediaOperationRecord(kind: kind, inputAssetIDs: inputs.map(\.id))
        context.insert(record)
        active[id] = ActiveOperation(id: id, kind: kind, title: title, progress: 0, message: "Läuft …")
        let output = mediaStore.makeTemporaryURL(extension: outputExtension)
        let derivedFrom = inputs.first?.id
        let account = inputs.first?.account
        let post = inputs.first?.post
        // Strong capture on purpose: the operation must always finish and report back,
        // even if the caller drops its reference. The task removes itself when done.
        tasks[id] = Task { [self] in
            do {
                let summary = try await work(output) { value in
                    Task { @MainActor in self.active[id]?.progress = value }
                }
                try Task.checkCancellation()
                if let problem = await MediaInspector.verify(output) {
                    throw VideoEngineError.cannotWrite("Ausgabedatei ungültig – \(problem)")
                }
                let result = try await self.mediaStore.importFile(at: output, displayName: outputName, origin: .toolOutput, folder: .exports,
                                                                  moveFile: true, derivedFrom: derivedFrom, isOriginal: false, context: self.context)
                let asset = result.asset
                if asset.account == nil { asset.account = account }
                if asset.post == nil { asset.post = post }
                record.outputAssetID = asset.id
                record.state = .completed
                record.summary = summary ?? ""
                record.finishedAt = Date()
                ActivityLog.add(.processed, title: kind.displayName, detail: summary ?? asset.fileName, post: post, relatedID: asset.id, in: self.context)
                try? self.context.save()
                self.active[id] = nil
                self.tasks[id] = nil
                Haptics.success()
                completion(.success(OperationResult(asset: asset, summary: summary ?? "", warning: result.wasDuplicate ? "Ergebnis war identisch mit einer vorhandenen Datei." : nil)))
            } catch {
                try? FileManager.default.removeItem(at: output)
                let cancelled = error is CancellationError || (error as? VideoEngineError).map { if case .cancelled = $0 { return true } else { return false } } ?? false
                record.state = cancelled ? .cancelled : .failed
                record.errorMessage = error.localizedDescription
                record.finishedAt = Date()
                try? self.context.save()
                self.active[id] = nil
                self.tasks[id] = nil
                if !cancelled { Haptics.error() }
                completion(.failure(cancelled ? VideoEngineError.cancelled : error))
            }
        }
        return id
    }

    // MARK: - Compress to target size (with verification and optional corrective pass)

    struct CompressionOutcome {
        var plan: CompressionPlan
        var evaluation: CompressionEvaluation
        var passes: Int
    }

    func compress(_ asset: MediaAsset, targetBytes: Int64, codec: VideoCodecChoice, allowSecondPass: Bool,
                  completion: @escaping (Result<OperationResult, Error>) -> Void) -> UUID {
        let input = mediaStore.url(for: asset)
        let sourceBytes = asset.byteSize
        let name = (asset.fileName as NSString).deletingPathExtension + "_\(targetBytes / 1_000_000)MB.mp4"
        return run(kind: .compress, title: "Komprimieren auf \(CoreFormat.bytes(targetBytes))", inputs: [asset], outputExtension: "mp4",
                   outputName: name, work: { output, progress in
            let info = try await VideoEngine.sourceInfo(input)
            let plan = try CompressionPlanner.plan(durationSeconds: info.duration, targetBytes: targetBytes, sourceBytes: sourceBytes,
                                                   sourceWidth: Int(info.displaySize.width), sourceHeight: Int(info.displaySize.height),
                                                   frameRate: info.frameRate, hasAudio: info.hasAudio, codec: codec)
            var pass = CompressionPlanner.PassSettings(width: plan.outputWidth, height: plan.outputHeight, videoBitrate: plan.videoBitrate)
            var used = pass
            var passes = 0
            let maxPasses = allowSecondPass ? 3 : 1
            var evaluation: CompressionEvaluation
            repeat {
                passes += 1
                used = pass
                let settings = TranscodeSettings(width: pass.width, height: pass.height, videoBitrate: pass.videoBitrate, codec: codec,
                                                 audioBitrate: max(plan.audioBitrate, 32_000), removeAudio: !info.hasAudio)
                let base = Double(passes - 1) / Double(maxPasses)
                try await VideoEngine.transcode(input: input, output: output, settings: settings) { value in
                    progress(base + value / Double(maxPasses))
                }
                let size = Int64((try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                evaluation = CompressionPlanner.evaluate(actualBytes: size, targetBytes: targetBytes, usedVideoBitrate: pass.videoBitrate)
                if !evaluation.meetsTarget {
                    pass = CompressionPlanner.correctivePass(after: pass, actualBytes: size, targetBytes: targetBytes)
                }
            } while !evaluation.meetsTarget && passes < maxPasses
            var summary = "Ziel \(CoreFormat.bytes(targetBytes)) · Ergebnis \(CoreFormat.bytes(evaluation.actualBytes)) (\(CoreFormat.signed(evaluation.deviationPercent, digits: 1)) %) · \(used.width)×\(used.height) · \(CoreFormat.bitrate(used.videoBitrate)) · \(passes) Durchgang/Durchgänge"
            if !evaluation.meetsTarget {
                summary += " · Ziel NICHT erreicht (sehr detailreiches Material) – kleinere Zielgröße oder kürzeren Ausschnitt wählen"
            }
            if let note = plan.note { summary += " · \(note)" }
            return summary
        }, completion: completion)
    }
}
