import Foundation
import AVFoundation
import CoreImage
import UIKit
import CreatorStudioCore

enum VideoEngineError: LocalizedError {
    case noVideoTrack
    case cannotRead(String)
    case cannotWrite(String)
    case exportFailed(String)
    case cancelled
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .noVideoTrack: return "Die Datei enthält keine Videospur."
        case .cannotRead(let t): return "Datei konnte nicht gelesen werden: \(t)"
        case .cannotWrite(let t): return "Ausgabedatei konnte nicht geschrieben werden: \(t)"
        case .exportFailed(let t): return "Export fehlgeschlagen: \(t)"
        case .cancelled: return "Vorgang abgebrochen."
        case .unsupported(let t): return t
        }
    }
}

struct TranscodeSettings {
    /// Output size in display orientation (even numbers).
    var width: Int
    var height: Int
    var videoBitrate: Int
    var codec: VideoCodecChoice = .h264
    var audioBitrate: Int = 128_000
    var removeAudio = false
    var volume: Float = 1
    var fileType: AVFileType = .mp4
}

struct VideoSourceInfo {
    var displaySize: CGSize
    var naturalSize: CGSize
    var transform: CGAffineTransform
    var duration: Double
    var frameRate: Double
    var estimatedVideoBitrate: Int
    var hasAudio: Bool

    var isRotated: Bool { abs(transform.b) == 1 && abs(transform.c) == 1 }
}

typealias ProgressHandler = @Sendable (Double) -> Void

/// Native media operations based on AVFoundation / Core Image. All functions write to new files;
/// inputs are never modified.
enum VideoEngine {
    static func sourceInfo(_ url: URL) async throws -> VideoSourceInfo {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
        let (natural, transform, fps, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate)
        let duration = try await asset.load(.duration).seconds
        let rect = CGRect(origin: .zero, size: natural).applying(transform)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        return VideoSourceInfo(displaySize: CGSize(width: abs(rect.width), height: abs(rect.height)), naturalSize: natural, transform: transform,
                               duration: duration, frameRate: Double(fps > 0 ? fps : 30), estimatedVideoBitrate: Int(rate), hasAudio: !audio.isEmpty)
    }

    // MARK: - Transcoder (bitrate / resolution / codec / volume / audio removal)

    static func transcode(input: URL, output: URL, settings: TranscodeSettings, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
        let info = try await sourceInfo(input)
        var audioTracks: [AVAssetTrack] = []
        if !settings.removeAudio { audioTracks = try await asset.loadTracks(withMediaType: .audio) }
        try? FileManager.default.removeItem(at: output)

        let reader: AVAssetReader
        let writer: AVAssetWriter
        do {
            reader = try AVAssetReader(asset: asset)
            writer = try AVAssetWriter(outputURL: output, fileType: settings.fileType)
        } catch {
            throw VideoEngineError.cannotRead(error.localizedDescription)
        }
        writer.shouldOptimizeForNetworkUse = true

        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else { throw VideoEngineError.cannotRead("Videospur") }
        reader.add(videoOutput)

        let encodedWidth = info.isRotated ? settings.height : settings.width
        let encodedHeight = info.isRotated ? settings.width : settings.height
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: settings.videoBitrate,
            AVVideoMaxKeyFrameIntervalKey: max(1, Int(info.frameRate.rounded()) * 2),
            AVVideoExpectedSourceFrameRateKey: max(1, Int(info.frameRate.rounded()))
        ]
        if settings.codec == .h264 {
            compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
            compression[AVVideoH264EntropyModeKey] = AVVideoH264EntropyModeCABAC
        }
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: settings.codec == .hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: encodedWidth,
            AVVideoHeightKey: encodedHeight,
            AVVideoScalingModeKey: AVVideoScalingModeResizeAspect,
            AVVideoCompressionPropertiesKey: compression
        ])
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = info.transform
        guard writer.canAdd(videoInput) else { throw VideoEngineError.cannotWrite("Videokodierung wird nicht unterstützt") }
        writer.add(videoInput)

        var audioOutput: AVAssetReaderAudioMixOutput?
        var audioInput: AVAssetWriterInput?
        if !audioTracks.isEmpty {
            let mixOutput = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ])
            if settings.volume != 1 {
                let mix = AVMutableAudioMix()
                mix.inputParameters = audioTracks.map { track in
                    let params = AVMutableAudioMixInputParameters(track: track)
                    params.setVolume(settings.volume, at: .zero)
                    return params
                }
                mixOutput.audioMix = mix
            }
            let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: settings.audioBitrate
            ])
            aInput.expectsMediaDataInRealTime = false
            if reader.canAdd(mixOutput), writer.canAdd(aInput) {
                reader.add(mixOutput)
                writer.add(aInput)
                audioOutput = mixOutput
                audioInput = aInput
            }
        }

        guard writer.startWriting() else { throw VideoEngineError.cannotWrite(writer.error?.localizedDescription ?? "Start fehlgeschlagen") }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw VideoEngineError.cannotRead(reader.error?.localizedDescription ?? "Start fehlgeschlagen")
        }
        writer.startSession(atSourceTime: .zero)

        let duration = max(info.duration, 0.01)
        let cancelFlag = CancelFlag()
        let videoPump = PumpState()
        let audioPump: PumpState? = audioOutput == nil ? nil : PumpState()
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    try await pump(output: videoOutput, input: videoInput, queue: DispatchQueue(label: "transcode.video"),
                                   cancel: cancelFlag, state: videoPump) { time in
                        progress(min(0.99, time.seconds / duration))
                    }
                }
                if let audioOutput, let audioInput, let audioPump {
                    group.addTask {
                        try await pump(output: audioOutput, input: audioInput, queue: DispatchQueue(label: "transcode.audio"),
                                       cancel: cancelFlag, state: audioPump, onSample: nil)
                    }
                }
                // Watchdog: AVFoundation may stop calling the data callback when the writer or reader fails;
                // finish the pumps instead of waiting forever.
                let box = WriterBox(writer: writer, reader: reader)
                group.addTask {
                    while !videoPump.isFinished || !(audioPump?.isFinished ?? true) {
                        try? await Task.sleep(for: .milliseconds(250))
                        if box.writer.status == .failed || box.reader.status == .failed {
                            let message = box.writer.error?.localizedDescription ?? box.reader.error?.localizedDescription ?? "Kodierung fehlgeschlagen"
                            videoPump.finish(throwing: VideoEngineError.cannotWrite(message))
                            audioPump?.finish(throwing: VideoEngineError.cannotWrite(message))
                        } else if cancelFlag.isCancelled {
                            videoPump.finish(throwing: nil)
                            audioPump?.finish(throwing: nil)
                        }
                    }
                }
                try await group.waitForAll()
            }
        } onCancel: {
            cancelFlag.cancel()
        }
        if cancelFlag.isCancelled || Task.isCancelled {
            reader.cancelReading()
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: output)
            throw VideoEngineError.cancelled
        }
        if reader.status == .failed {
            writer.cancelWriting()
            throw VideoEngineError.cannotRead(reader.error?.localizedDescription ?? "Lesefehler")
        }
        await writer.finishWriting()
        if writer.status != .completed {
            throw VideoEngineError.cannotWrite(writer.error?.localizedDescription ?? "Schreibfehler")
        }
        progress(1)
    }

    final class CancelFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
        func cancel() { lock.lock(); value = true; lock.unlock() }
    }

    final class WriterBox: @unchecked Sendable {
        let writer: AVAssetWriter
        let reader: AVAssetReader
        init(writer: AVAssetWriter, reader: AVAssetReader) { self.writer = writer; self.reader = reader }
    }

    /// Resumes the pump continuation exactly once – from the data callback or the watchdog.
    final class PumpState: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Void, Error>?
        private var finished = false
        private var pendingError: Error?

        var isFinished: Bool { lock.lock(); defer { lock.unlock() }; return finished }

        func attach(_ continuation: CheckedContinuation<Void, Error>) {
            lock.lock()
            if finished {
                lock.unlock()
                if let pendingError { continuation.resume(throwing: pendingError) } else { continuation.resume() }
                return
            }
            self.continuation = continuation
            lock.unlock()
        }

        func finish(throwing error: Error?) {
            lock.lock()
            guard !finished else { lock.unlock(); return }
            finished = true
            pendingError = error
            let continuation = self.continuation
            self.continuation = nil
            lock.unlock()
            if let continuation {
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private static func pump(output: AVAssetReaderOutput, input: AVAssetWriterInput, queue: DispatchQueue, cancel: CancelFlag,
                             state: PumpState, onSample: (@Sendable (CMTime) -> Void)?) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            state.attach(continuation)
            input.requestMediaDataWhenReady(on: queue) {
                guard !state.isFinished else { return }
                while input.isReadyForMoreMediaData {
                    if cancel.isCancelled {
                        input.markAsFinished()
                        state.finish(throwing: nil)
                        return
                    }
                    if let buffer = output.copyNextSampleBuffer() {
                        onSample?(CMSampleBufferGetPresentationTimeStamp(buffer))
                        if !input.append(buffer) {
                            input.markAsFinished()
                            state.finish(throwing: VideoEngineError.cannotWrite("Frame konnte nicht geschrieben werden"))
                            return
                        }
                    } else {
                        input.markAsFinished()
                        state.finish(throwing: nil)
                        return
                    }
                }
            }
        }
    }

    // MARK: - Export session helpers

    static func export(_ asset: AVAsset, preset: String, to output: URL, fileType: AVFileType, timeRange: CMTimeRange? = nil,
                       videoComposition: AVVideoComposition? = nil, audioMix: AVAudioMix? = nil,
                       progress: @escaping ProgressHandler) async throws {
        try? FileManager.default.removeItem(at: output)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw VideoEngineError.unsupported("Export-Voreinstellung wird für diese Datei nicht unterstützt.")
        }
        guard session.supportedFileTypes.contains(fileType) else {
            throw VideoEngineError.unsupported("Dateiformat \(fileType.rawValue) wird für diese Datei nicht unterstützt.")
        }
        session.outputURL = output
        session.outputFileType = fileType
        session.shouldOptimizeForNetworkUse = true
        if let timeRange { session.timeRange = timeRange }
        if let videoComposition { session.videoComposition = videoComposition }
        if let audioMix { session.audioMix = audioMix }
        let box = ExportBox(session: session)
        let poller = Task {
            while !Task.isCancelled {
                progress(Double(box.session.progress))
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { poller.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                box.session.exportAsynchronously {
                    switch box.session.status {
                    case .completed: continuation.resume()
                    case .cancelled: continuation.resume(throwing: VideoEngineError.cancelled)
                    default: continuation.resume(throwing: VideoEngineError.exportFailed(box.session.error?.localizedDescription ?? "Unbekannt"))
                    }
                }
            }
        } onCancel: {
            box.session.cancelExport()
        }
        progress(1)
    }

    final class ExportBox: @unchecked Sendable {
        let session: AVAssetExportSession
        init(session: AVAssetExportSession) { self.session = session }
    }

    static func preferredFileType(for url: URL) -> AVFileType {
        switch url.pathExtension.lowercased() {
        case "mov": return .mov
        case "m4v": return .m4v
        default: return .mp4
        }
    }

    // MARK: - Operations

    static func trim(input: URL, output: URL, start: Double, end: Double, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
        let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        let preset = presets.contains(AVAssetExportPresetPassthrough) ? AVAssetExportPresetPassthrough : AVAssetExportPresetHighestQuality
        try await export(asset, preset: preset, to: output, fileType: preferredFileType(for: output), timeRange: range, progress: progress)
    }

    static func convertContainer(input: URL, output: URL, fileType: AVFileType, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        try await export(asset, preset: AVAssetExportPresetPassthrough, to: output, fileType: fileType, progress: progress)
    }

    static func extractAudio(input: URL, output: URL, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else {
            throw VideoEngineError.unsupported("Die Datei enthält keine Tonspur.")
        }
        try await export(asset, preset: AVAssetExportPresetAppleM4A, to: output, fileType: .m4a, progress: progress)
    }

    static func removeAudio(input: URL, output: URL, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
        let duration = try await asset.load(.duration)
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoEngineError.cannotWrite("Komposition")
        }
        try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: video, at: .zero)
        track.preferredTransform = try await video.load(.preferredTransform)
        try await export(composition, preset: AVAssetExportPresetPassthrough, to: output, fileType: preferredFileType(for: output), progress: progress)
    }

    /// Concatenates clips. Different sizes/orientations are fitted into the render size of the first clip.
    static func merge(inputs: [URL], output: URL, progress: @escaping ProgressHandler) async throws {
        guard inputs.count >= 2 else { throw VideoEngineError.unsupported("Mindestens zwei Videos auswählen.") }
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw VideoEngineError.cannotWrite("Komposition")
        }
        let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor = CMTime.zero
        var instructions: [AVMutableVideoCompositionInstruction] = []
        var renderSize = CGSize.zero
        var frameRate: Float = 30
        for (index, url) in inputs.enumerated() {
            let asset = AVURLAsset(url: url)
            guard let source = try await asset.loadTracks(withMediaType: .video).first else { throw VideoEngineError.noVideoTrack }
            let duration = try await asset.load(.duration)
            let range = CMTimeRange(start: .zero, duration: duration)
            try videoTrack.insertTimeRange(range, of: source, at: cursor)
            if let audio = try await asset.loadTracks(withMediaType: .audio).first {
                try? audioTrack?.insertTimeRange(range, of: audio, at: cursor)
            }
            let (natural, transform, fps) = try await source.load(.naturalSize, .preferredTransform, .nominalFrameRate)
            let display = CGRect(origin: .zero, size: natural).applying(transform)
            let displaySize = CGSize(width: abs(display.width), height: abs(display.height))
            if index == 0 {
                let scale = min(1, 1920 / max(displaySize.width, displaySize.height))
                renderSize = CGSize(width: (displaySize.width * scale / 2).rounded() * 2, height: (displaySize.height * scale / 2).rounded() * 2)
                frameRate = fps > 0 ? fps : 30
            }
            let fit = min(renderSize.width / displaySize.width, renderSize.height / displaySize.height)
            let normalized = transform.concatenating(CGAffineTransform(translationX: -display.minX, y: -display.minY))
            let tx = (renderSize.width - displaySize.width * fit) / 2
            let ty = (renderSize.height - displaySize.height * fit) / 2
            let finalTransform = normalized.concatenating(CGAffineTransform(scaleX: fit, y: fit)).concatenating(CGAffineTransform(translationX: tx, y: ty))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
            layer.setTransform(finalTransform, at: cursor)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: cursor, duration: duration)
            instruction.layerInstructions = [layer]
            instructions.append(instruction)
            cursor = cursor + duration
        }
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(1, frameRate.rounded())))
        videoComposition.instructions = instructions
        try await export(composition, preset: AVAssetExportPresetHighestQuality, to: output, fileType: .mp4,
                         videoComposition: videoComposition, progress: progress)
    }

    enum AspectBackground {
        case color(UIColor)
        case blur
    }

    /// Places the video into a new aspect ratio (9:16, 16:9, 1:1, 4:5) with a colour or blurred background.
    static func changeAspectRatio(input: URL, output: URL, ratio: CGSize, background: AspectBackground, progress: @escaping ProgressHandler) async throws {
        let asset = AVURLAsset(url: input)
        let info = try await sourceInfo(input)
        let longSide = min(1920, max(info.displaySize.width, info.displaySize.height))
        var render = ratio.width >= ratio.height
            ? CGSize(width: longSide, height: longSide * ratio.height / ratio.width)
            : CGSize(width: longSide * ratio.width / ratio.height, height: longSide)
        render = CGSize(width: (render.width / 2).rounded() * 2, height: (render.height / 2).rounded() * 2)
        let renderSize = render
        let displaySize = info.displaySize
        let transform = info.transform
        let ciBackground: CIImage? = {
            if case .color(let color) = background { return CIImage(color: CIColor(color: color)) }
            return nil
        }()
        let composition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            var source = request.sourceImage
            // Some sources arrive unrotated; apply the track transform when the extent is not display-oriented.
            if abs(source.extent.width - displaySize.width) > 1, abs(source.extent.width - displaySize.height) < 1 {
                source = source.transformed(by: transform)
                source = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
            }
            let extent = source.extent
            let fit = min(renderSize.width / extent.width, renderSize.height / extent.height)
            let fill = max(renderSize.width / extent.width, renderSize.height / extent.height)
            let foreground = source.transformed(by: CGAffineTransform(scaleX: fit, y: fit))
                .transformed(by: CGAffineTransform(translationX: (renderSize.width - extent.width * fit) / 2 - extent.minX * fit,
                                                   y: (renderSize.height - extent.height * fit) / 2 - extent.minY * fit))
            let backdrop: CIImage
            if let ciBackground {
                backdrop = ciBackground
            } else {
                backdrop = source.transformed(by: CGAffineTransform(scaleX: fill, y: fill))
                    .transformed(by: CGAffineTransform(translationX: (renderSize.width - extent.width * fill) / 2 - extent.minX * fill,
                                                       y: (renderSize.height - extent.height * fill) / 2 - extent.minY * fill))
                    .clampedToExtent()
                    .applyingGaussianBlur(sigma: 40)
                    .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.08])
            }
            let output = foreground.composited(over: backdrop).cropped(to: CGRect(origin: .zero, size: renderSize))
            request.finish(with: output, context: nil)
        }
        composition.renderSize = renderSize
        try await export(asset, preset: AVAssetExportPresetHighestQuality, to: output, fileType: .mp4, videoComposition: composition, progress: progress)
    }

    static func thumbnail(input: URL, at seconds: Double, output: URL) async throws {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: input))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let result = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
        guard let data = UIImage(cgImage: result.image).jpegData(compressionQuality: 0.92) else {
            throw VideoEngineError.cannotWrite("JPEG")
        }
        try data.write(to: output, options: .atomic)
    }
}
