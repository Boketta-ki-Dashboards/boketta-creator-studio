import XCTest
import SwiftData
import AVFoundation
import UIKit
@testable import CreatorStudio
import CreatorStudioCore

/// Generates real media files and runs real AVFoundation operations (TEST 16, 19, 20 on data level).
@MainActor
final class MediaTests: XCTestCase {
    var root: URL!
    /// ModelContext only references its container weakly – keep it alive for the whole test.
    var container: ModelContainer?

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("media-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        container = nil
        try? FileManager.default.removeItem(at: root)
    }

    func makeImage(_ color: UIColor, name: String) throws -> URL {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48), format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        }
        let url = root.appendingPathComponent(name)
        try XCTUnwrap(image.pngData()).write(to: url)
        return url
    }

    /// Writes an H.264 video: moving gradient with a band of random noise (detailed, but compressible like real footage).
    func makeNoiseVideo(seconds: Int, width: Int, height: Int, bitrate: Int) async throws -> URL {
        let url = root.appendingPathComponent("noise-\(UUID().uuidString.prefix(4)).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let fps = 30
        for frame in 0..<(seconds * fps) {
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { XCTFail("writer failed: \(String(describing: writer.error))"); return url }
                try await Task.sleep(for: .milliseconds(5))
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixel = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixel, [])
            let base = CVPixelBufferGetBaseAddress(pixel)!.assumingMemoryBound(to: UInt8.self)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixel)
            for row in 0..<height {
                let line = base.advanced(by: row * rowBytes)
                if row < height / 8 {
                    arc4random_buf(line, width * 4)
                } else {
                    memset(line, Int32((row / 4 + frame * 3) % 255), width * 4)
                }
            }
            CVPixelBufferUnlockBaseAddress(pixel, [])
            adaptor.append(pixel, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, writer.error?.localizedDescription ?? "")
        return url
    }

    func makeServices() throws -> (ModelContainer, ModelContext, MediaStore) {
        let container = try PersistenceController.makeContainer(inMemory: true)
        self.container = container
        let store = MediaStore(root: root.appendingPathComponent("Library", isDirectory: true))
        return (container, container.mainContext, store)
    }

    func testImportDetectsDuplicatesAndKeepsRelativePaths() async throws {
        let (_, context, store) = try makeServices()
        let red = try makeImage(.red, name: "rot.png")
        let first = try await store.importFile(at: red, origin: .files, context: context)
        XCTAssertFalse(first.wasDuplicate)
        XCTAssertEqual(first.asset.kind, .image)
        XCTAssertEqual(first.asset.pixelWidth, 64)
        XCTAssertTrue(first.asset.relativePath.hasPrefix("Originals/"))
        XCTAssertTrue(store.fileExists(first.asset))
        XCTAssertFalse(first.asset.thumbnailRelativePath.isEmpty)
        let copy = root.appendingPathComponent("kopie.png")
        try FileManager.default.copyItem(at: red, to: copy)
        let second = try await store.importFile(at: copy, origin: .files, context: context)
        XCTAssertTrue(second.wasDuplicate)
        XCTAssertEqual(second.asset.id, first.asset.id)
        let blue = try await store.importFile(at: try makeImage(.blue, name: "blau.png"), origin: .photos, context: context)
        XCTAssertFalse(blue.wasDuplicate)
        // Assign to a post (TEST 16 on data level).
        let post = ContentPost(title: "Mit Medien")
        context.insert(post)
        blue.asset.post = post
        XCTAssertEqual(post.media?.count, 1)
        // Missing-file detection.
        try FileManager.default.removeItem(at: store.url(for: blue.asset))
        XCTAssertFalse(store.fileExists(blue.asset))
        XCTAssertEqual(store.storageSummary(assets: [first.asset, blue.asset]).missingFiles, 1)
    }

    func testVerificationRejectsEmptyAndFakeFiles() async throws {
        let empty = root.appendingPathComponent("leer.mp4")
        FileManager.default.createFile(atPath: empty.path, contents: Data())
        let problemEmpty = await MediaInspector.verify(empty)
        XCTAssertNotNil(problemEmpty)
        let fake = root.appendingPathComponent("fake.mp4")
        try Data("<html>kein video</html>".utf8).write(to: fake)
        let problemFake = await MediaInspector.verify(fake)
        XCTAssertNotNil(problemFake)
    }

    // TEST 19: compress a real video to a target size and verify the produced file.
    func testCompressToTargetSizeProducesVerifiedSmallerFile() async throws {
        let source = try await makeNoiseVideo(seconds: 3, width: 1280, height: 720, bitrate: 25_000_000)
        let (_, context, store) = try makeServices()
        let imported = try await store.importFile(at: source, origin: .files, context: context).asset
        XCTAssertGreaterThan(imported.byteSize, 2_500_000, "source must be larger than the target")
        let target: Int64 = 2_000_000
        let center = MediaProcessingCenter(container: context.container, mediaStore: store)
        let result: MediaProcessingCenter.OperationResult = try await withCheckedThrowingContinuation { continuation in
            _ = center.compress(imported, targetBytes: target, codec: .h264, allowSecondPass: true) { continuation.resume(with: $0) }
        }
        withExtendedLifetime(center) {}
        let output = result.asset
        XCTAssertTrue(store.fileExists(output))
        XCTAssertFalse(output.isOriginal)
        XCTAssertEqual(output.derivedFromID, imported.id)
        XCTAssertLessThanOrEqual(output.byteSize, target, result.summary)
        XCTAssertGreaterThan(output.byteSize, 0)
        let verification = await MediaInspector.verify(store.url(for: output))
        XCTAssertNil(verification)
        XCTAssertTrue(store.fileExists(imported), "original must stay untouched")
        let records = try context.fetch(FetchDescriptor<MediaOperationRecord>())
        XCTAssertEqual(records.first?.state, .completed)
    }

    // TEST 20: real edit operations with verified output.
    func testTrimResizeAndAspectRatio() async throws {
        let source = try await makeNoiseVideo(seconds: 2, width: 640, height: 360, bitrate: 4_000_000)
        let trimmed = root.appendingPathComponent("trim.mp4")
        try await VideoEngine.trim(input: source, output: trimmed, start: 0.5, end: 1.5) { _ in }
        let trimmedInfo = await MediaInspector.inspect(trimmed)
        XCTAssertEqual(trimmedInfo.durationSeconds ?? 0, 1.0, accuracy: 0.2)

        let resized = root.appendingPathComponent("resized.mp4")
        try await VideoEngine.transcode(input: source, output: resized,
                                        settings: TranscodeSettings(width: 320, height: 180, videoBitrate: 500_000, removeAudio: true)) { _ in }
        let resizedInfo = await MediaInspector.inspect(resized)
        XCTAssertEqual(resizedInfo.width, 320)
        XCTAssertEqual(resizedInfo.height, 180)

        let vertical = root.appendingPathComponent("vertical.mp4")
        try await VideoEngine.changeAspectRatio(input: source, output: vertical, ratio: CGSize(width: 9, height: 16), background: .color(.black)) { _ in }
        let verticalInfo = await MediaInspector.inspect(vertical)
        let w = try XCTUnwrap(verticalInfo.width), h = try XCTUnwrap(verticalInfo.height)
        XCTAssertEqual(Double(w) / Double(h), 9.0 / 16.0, accuracy: 0.02)

        let thumb = root.appendingPathComponent("thumb.jpg")
        try await VideoEngine.thumbnail(input: source, at: 1, output: thumb)
        let thumbProblem = await MediaInspector.verify(thumb)
        XCTAssertNil(thumbProblem)

        let noAudio = root.appendingPathComponent("silent.m4a")
        do {
            try await VideoEngine.extractAudio(input: source, output: noAudio) { _ in }
            XCTFail("Extracting audio from a video without audio must fail with a clear error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Tonspur"))
        }
    }

    // TEST 21 (partly): unreachable provider and invalid links are reported, nothing is enqueued.
    func testDownloaderReportsUnsupportedAndMissingService() async throws {
        let (container, _, store) = try makeServices()
        let manager = DownloadManager(container: container, mediaStore: store)
        do {
            _ = try await manager.analyze("https://www.tiktok.com/@frankfurtred/video/7312345678901234567")
            XCTFail("Platform link without configured service must fail")
        } catch let error as DownloadError {
            guard case .serviceRequired = error else { return XCTFail("\(error)") }
        }
        do {
            _ = try await manager.analyze("https://www.youtube.com/playlist?list=PL123")
            XCTFail("Playlists are unsupported")
        } catch let error as DownloadError {
            guard case .unsupported = error else { return XCTFail("\(error)") }
        }
        let jobs = try container.mainContext.fetch(FetchDescriptor<DownloadJob>())
        XCTAssertTrue(jobs.isEmpty)
    }
}
