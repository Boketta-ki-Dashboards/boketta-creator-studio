import Foundation
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Vision
import Speech
import UIKit
import CreatorStudioCore

// MARK: - Face anonymisation (Apple Vision, fully on device)

/// Detects faces at regular intervals, links detections to tracks (IoU) and pixelates/blurs
/// them in the exported video. Only rectangles in memory are kept – no face images, no
/// biometric templates. Detection can miss faces (profile, small, occluded); the UI therefore
/// shows every track for visual review and allows manual regions.
enum FaceAnonymizer {
    enum Mode: String, CaseIterable, Identifiable, Sendable {
        case pixelate, blur
        var id: String { rawValue }
        var displayName: String { self == .pixelate ? "Verpixeln" : "Weichzeichnen" }
    }

    struct Sample: Sendable { var time: Double; var rect: CGRect }

    struct FaceTrack: Identifiable, Sendable {
        var id: Int
        var samples: [Sample]
        var firstTime: Double { samples.first?.time ?? 0 }
        var lastTime: Double { samples.last?.time ?? 0 }

        /// Normalised rect (origin bottom-left, Vision/CI convention) at a time, linearly interpolated.
        func rect(at time: Double, tolerance: Double) -> CGRect? {
            guard let first = samples.first, let last = samples.last,
                  time >= first.time - tolerance, time <= last.time + tolerance else { return nil }
            if time <= first.time { return first.rect }
            if time >= last.time { return last.rect }
            guard let upper = samples.firstIndex(where: { $0.time >= time }), upper > 0 else { return first.rect }
            let a = samples[upper - 1], b = samples[upper]
            let t = (time - a.time) / max(b.time - a.time, 0.001)
            return CGRect(x: a.rect.minX + (b.rect.minX - a.rect.minX) * t, y: a.rect.minY + (b.rect.minY - a.rect.minY) * t,
                          width: a.rect.width + (b.rect.width - a.rect.width) * t, height: a.rect.height + (b.rect.height - a.rect.height) * t)
        }
    }

    struct Options: Sendable {
        var mode: Mode = .pixelate
        /// 0…1 → block size / blur radius.
        var strength: Double = 0.6
        var excludedTrackIDs: Set<Int> = []
        /// Manual regions (normalised, origin bottom-left) applied for the whole clip.
        var manualRegions: [CGRect] = []
        /// Extra margin around detected faces (hair, ears).
        var padding: Double = 0.25
    }

    static func iou(_ a: CGRect, _ b: CGRect) -> Double {
        let intersection = a.intersection(b)
        guard !intersection.isNull, intersection.width > 0 else { return 0 }
        let i = Double(intersection.width * intersection.height)
        return i / Double(a.width * a.height + b.width * b.height - CGFloat(i))
    }

    /// Samples the video every `interval` seconds and builds face tracks.
    static func analyze(_ url: URL, interval: Double = 0.2, progress: @escaping ProgressHandler) async throws -> [FaceTrack] {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw VideoEngineError.unsupported("Videodauer unbekannt.") }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        var tracks: [FaceTrack] = []
        var nextID = 1
        var time = 0.0
        while time < duration {
            try Task.checkCancellation()
            let cgImage = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
            let request = VNDetectFaceRectanglesRequest()
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
            let faces = (request.results ?? []).map(\.boundingBox)
            var used = Set<Int>()
            for face in faces {
                // Associate with the best overlapping track that was seen recently.
                let candidate = tracks.indices
                    .filter { !used.contains($0) && time - tracks[$0].lastTime <= interval * 3 }
                    .max { iou(tracks[$0].samples.last!.rect, face) < iou(tracks[$1].samples.last!.rect, face) }
                if let index = candidate, iou(tracks[index].samples.last!.rect, face) > 0.15 {
                    tracks[index].samples.append(Sample(time: time, rect: face))
                    used.insert(index)
                } else {
                    tracks.append(FaceTrack(id: nextID, samples: [Sample(time: time, rect: face)]))
                    used.insert(tracks.count - 1)
                    nextID += 1
                }
            }
            progress(min(time / duration, 1))
            time += interval
        }
        progress(1)
        return tracks
    }

    /// Exports a new file (original untouched). Video is re-encoded at the highest quality preset.
    static func export(input: URL, output: URL, tracks: [FaceTrack], options: Options, interval: Double = 0.2,
                       progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        let activeTracks = tracks.filter { !options.excludedTrackIDs.contains($0.id) }
        guard !activeTracks.isEmpty || !options.manualRegions.isEmpty else {
            throw VideoEngineError.unsupported("Keine Gesichter ausgewählt und keine manuellen Bereiche – es gibt nichts zu anonymisieren.")
        }
        let strength = min(max(options.strength, 0.05), 1)
        let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            let source = request.sourceImage.clampedToExtent()
            let extent = request.sourceImage.extent
            let time = request.compositionTime.seconds
            var regions = options.manualRegions
            for track in activeTracks {
                if let rect = track.rect(at: time, tolerance: interval * 1.5) { regions.append(rect) }
            }
            guard !regions.isEmpty else { request.finish(with: request.sourceImage, context: nil); return }
            let effect: CIImage
            switch options.mode {
            case .pixelate:
                let filter = CIFilter.pixellate()
                filter.inputImage = source
                filter.scale = Float(max(8, extent.width * 0.06 * strength))
                filter.center = CGPoint(x: extent.midX, y: extent.midY)
                effect = filter.outputImage ?? source
            case .blur:
                let filter = CIFilter.gaussianBlur()
                filter.inputImage = source
                filter.radius = Float(max(6, extent.width * 0.04 * strength))
                effect = filter.outputImage ?? source
            }
            var mask = CIImage(color: .black).cropped(to: extent)
            for region in regions {
                let padX = region.width * options.padding, padY = region.height * options.padding
                let rect = CGRect(x: extent.minX + (region.minX - padX) * extent.width, y: extent.minY + (region.minY - padY) * extent.height,
                                  width: (region.width + 2 * padX) * extent.width, height: (region.height + 2 * padY) * extent.height)
                let white = CIImage(color: .white).cropped(to: rect.intersection(extent))
                mask = white.composited(over: mask)
            }
            let blend = CIFilter.blendWithMask()
            blend.inputImage = effect.cropped(to: extent)
            blend.backgroundImage = request.sourceImage
            blend.maskImage = mask
            request.finish(with: (blend.outputImage ?? request.sourceImage).cropped(to: extent), context: nil)
        }
        try await VideoEngine.export(asset, preset: AVAssetExportPresetHighestQuality, to: output,
                                     fileType: VideoEngine.preferredFileType(for: output), videoComposition: composition, progress: progress)
    }
}

// MARK: - Post-hoc stabilisation (existing files, not the camera's capture stabilisation)

enum VideoStabilizer {
    struct Analysis: Sendable {
        var deltas: [MotionVector]
        var frameTimes: [Double]
        var size: CGSize
        var fps: Double
        var jitter: Double { StabilizationMath.jitter(deltas) }
    }

    /// Frame-to-frame translation with Vision image registration on downscaled frames.
    static func analyze(_ url: URL, maxFrames: Int = 1800, progress: @escaping ProgressHandler) async throws -> Analysis {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
        let (natural, transform, fps) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let size = natural.applying(transform)
        let displaySize = CGSize(width: abs(size.width), height: abs(size.height))
        let duration = try await asset.load(.duration).seconds
        let reader = try AVAssetReader(asset: asset)
        let scale = min(1, 480 / max(displaySize.width, displaySize.height))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw VideoEngineError.cannotRead(reader.error?.localizedDescription ?? "") }
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        var previous: CGImage?
        var deltas: [MotionVector] = []
        var times: [Double] = []
        var count = 0
        while let sample = output.copyNextSampleBuffer(), count < maxFrames {
            try Task.checkCancellation()
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let image = CIImage(cvPixelBuffer: buffer).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            guard let current = context.createCGImage(image, from: image.extent) else { continue }
            if let previous {
                let request = VNTranslationalImageRegistrationRequest(targetedCGImage: current, options: [:])
                try VNImageRequestHandler(cgImage: previous, options: [:]).perform([request])
                let t = (request.results?.first as? VNImageTranslationAlignmentObservation)?.alignmentTransform ?? .identity
                // The transform aligns the current (floating) frame onto the previous (reference) frame, i.e. it is the
                // negated content motion. Store the content motion in full-resolution pixels.
                deltas.append(MotionVector(dx: -Double(t.tx) / scale, dy: -Double(t.ty) / scale))
            }
            times.append(time)
            previous = current
            count += 1
            if duration > 0 { progress(min(time / duration, 1) * 0.95) }
        }
        reader.cancelReading()
        progress(1)
        return Analysis(deltas: deltas, frameTimes: times, size: displaySize, fps: Double(fps > 0 ? fps : 30))
    }

    /// Applies smoothed corrections with a slight zoom so no black borders appear.
    static func export(input: URL, output: URL, analysis: Analysis, strength: Double, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        let parameters = StabilizationMath.parameters(strength: strength, fps: analysis.fps, width: analysis.size.width, height: analysis.size.height)
        let path = StabilizationMath.path(from: analysis.deltas)
        let smoothed = StabilizationMath.smooth(path, radius: parameters.radius)
        let corrections = StabilizationMath.corrections(path: path, smoothed: smoothed, maxShift: parameters.maxShift)
        let zoom = StabilizationMath.cropScale(maxShift: parameters.maxShift, width: analysis.size.width, height: analysis.size.height)
        let times = analysis.frameTimes
        let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            let extent = request.sourceImage.extent
            let time = request.compositionTime.seconds
            let index = min(max(times.lastIndex(where: { $0 <= time + 0.0001 }) ?? 0, 0), max(corrections.count - 1, 0))
            let correction = corrections.isEmpty ? MotionVector(dx: 0, dy: 0) : corrections[index]
            let center = CGPoint(x: extent.midX, y: extent.midY)
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: zoom, y: zoom)
                .translatedBy(x: -center.x + correction.dx, y: -center.y + correction.dy)
            let stabilized = request.sourceImage.clampedToExtent().transformed(by: transform).cropped(to: extent)
            request.finish(with: stabilized, context: nil)
        }
        try await VideoEngine.export(asset, preset: AVAssetExportPresetHighestQuality, to: output,
                                     fileType: VideoEngine.preferredFileType(for: output), videoComposition: composition, progress: progress)
    }
}

// MARK: - Subtitles burned into the video

/// Burns cues into the frames with the same Core Image pipeline as the other pro tools: every cue
/// is rendered once (UIKit text drawing) and composited per frame while it is visible.
enum SubtitleBurner {
    struct RenderedCue: @unchecked Sendable {
        var start: Double
        var end: Double
        var image: CIImage
    }

    static func renderCue(_ text: String, frameSize: CGSize, fontScale: Double) -> CIImage? {
        let fontSize = max(18, frameSize.width * 0.05 * fontScale)
        let maxWidth = frameSize.width * 0.84
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: UIColor.white,
            .strokeColor: UIColor.black,
            .strokeWidth: -3,
            .paragraphStyle: paragraph
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let bounds = string.boundingRect(with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                                         options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).integral
        let padding: CGFloat = fontSize * 0.35
        let size = CGSize(width: maxWidth + padding * 2, height: bounds.height + padding * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.black.withAlphaComponent(0.35).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: padding).fill()
            string.draw(with: CGRect(x: padding, y: padding, width: maxWidth, height: bounds.height),
                        options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            _ = context
        }
        guard let cgImage = image.cgImage else { return nil }
        // Core Image origin is bottom-left: place the block in the lower third, above TikTok's caption/buttons area.
        let x = (frameSize.width - size.width) / 2
        let y = frameSize.height * 0.22
        return CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(translationX: x, y: y))
    }

    static func export(input: URL, output: URL, cues: [SubtitleCue], fontScale: Double = 1, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
        let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
        let rotated = natural.applying(transform)
        let size = CGSize(width: abs(rotated.width), height: abs(rotated.height))
        let rendered: [RenderedCue] = cues.filter { $0.end > $0.start && !$0.text.isEmpty }.compactMap { cue in
            renderCue(cue.text, frameSize: size, fontScale: fontScale).map { RenderedCue(start: cue.start, end: cue.end, image: $0) }
        }
        guard !rendered.isEmpty else { throw VideoEngineError.unsupported("Keine Untertitel zum Einbrennen.") }
        let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            let time = request.compositionTime.seconds
            var image = request.sourceImage
            let extent = image.extent
            for cue in rendered where time >= cue.start && time < cue.end {
                image = cue.image.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY)).composited(over: image)
            }
            request.finish(with: image.cropped(to: extent), context: nil)
        }
        try await VideoEngine.export(asset, preset: AVAssetExportPresetHighestQuality, to: output,
                                     fileType: VideoEngine.preferredFileType(for: output), videoComposition: composition, progress: progress)
    }
}

// MARK: - Transcription (Apple Speech)

enum TranscriptionService {
    enum TranscriptionError: LocalizedError {
        case denied, unavailable(String), noSpeech, noAudio
        var errorDescription: String? {
            switch self {
            case .denied: return "Spracherkennung nicht erlaubt. Erlaube sie in den iOS-Einstellungen für Creator Studio."
            case .unavailable(let language): return "Spracherkennung für \(language) ist auf diesem Gerät gerade nicht verfügbar."
            case .noSpeech: return "Es wurde keine Sprache erkannt."
            case .noAudio: return "Das Video hat keine Tonspur."
            }
        }
    }

    /// Languages offered in the UI (only those the device supports are enabled).
    static let preferredLocales = ["de-DE", "en-US", "en-GB", "ru-RU", "fr-FR", "es-ES", "it-IT", "tr-TR"]

    static func availableLocales() -> [Locale] {
        let supported = Set(SFSpeechRecognizer.supportedLocales().map(\.identifier))
        return preferredLocales.filter { supported.contains($0) || supported.contains($0.replacingOccurrences(of: "-", with: "_")) }.map(Locale.init(identifier:))
    }

    static func authorize() async -> Bool {
        let status = SFSpeechRecognizer.authorizationStatus()
        if status == .authorized { return true }
        guard status == .notDetermined else { return false }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    /// Prefers on-device recognition (private, no length limit). Without on-device support Apple's
    /// server recognition is used and limited to about one minute per request.
    static func transcribe(video: URL, locale: Locale, workDirectory: URL) async throws -> (words: [TranscriptWord], onDevice: Bool) {
        guard await authorize() else { throw TranscriptionError.denied }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw TranscriptionError.unavailable(locale.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
        }
        let audio = workDirectory.appendingPathComponent("transcript-\(UUID().uuidString.prefix(6)).m4a")
        do {
            try await VideoEngine.extractAudio(input: video, output: audio) { _ in }
        } catch {
            throw TranscriptionError.noAudio
        }
        defer { try? FileManager.default.removeItem(at: audio) }
        let request = SFSpeechURLRecognitionRequest(url: audio)
        request.shouldReportPartialResults = false
        let onDevice = recognizer.supportsOnDeviceRecognition
        request.requiresOnDeviceRecognition = onDevice
        request.addsPunctuation = true
        final class TaskBox: @unchecked Sendable { var task: SFSpeechRecognitionTask? }
        let box = TaskBox()
        let words: [TranscriptWord] = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                var resumed = false
                box.task = recognizer.recognitionTask(with: request) { result, error in
                    guard !resumed else { return }
                    if let error {
                        resumed = true
                        continuation.resume(throwing: error)
                        return
                    }
                    guard let result, result.isFinal else { return }
                    resumed = true
                    let segments = result.bestTranscription.segments.map {
                        TranscriptWord(text: $0.substring, start: $0.timestamp, duration: $0.duration)
                    }
                    continuation.resume(returning: segments)
                }
            }
        } onCancel: {
            box.task?.cancel()
        }
        guard !words.isEmpty else { throw TranscriptionError.noSpeech }
        return (words, onDevice)
    }
}
