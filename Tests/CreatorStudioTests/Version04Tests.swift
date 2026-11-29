import XCTest
import AVFoundation
import CoreGraphics
import UIKit
@testable import CreatorStudio
import CreatorStudioCore

/// Real media processing for the 0.4 pro tools (TEST 27, 28 and stabilisation).
@MainActor
final class Version04Tests: XCTestCase {
    var root: URL!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("v04-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes an H.264 video; `draw` fills the BGRA buffer of every frame.
    func writeVideo(name: String, width: Int, height: Int, frames: Int, fps: Int = 30,
                    draw: @escaping (Int, CGContext) -> Void) async throws -> URL {
        let url = root.appendingPathComponent(name)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixel = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixel, [])
            let context = try XCTUnwrap(CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: width, height: height, bitsPerComponent: 8,
                                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pixel), space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
            draw(frame, context)
            CVPixelBufferUnlockBaseAddress(pixel, [])
            adaptor.append(pixel, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, writer.error?.localizedDescription ?? "")
        return url
    }

    /// Grayscale values of a frame (row-major, top-left origin).
    func luma(of url: URL, at seconds: Double) async throws -> (values: [UInt8], width: Int, height: Int) {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (pixels, width, height)
    }

    /// Mean absolute difference between horizontal neighbours inside a region (detail / noise energy).
    func detail(_ frame: (values: [UInt8], width: Int, height: Int), x: ClosedRange<Double>, y: ClosedRange<Double>) -> Double {
        let x0 = Int(Double(frame.width) * x.lowerBound), x1 = Int(Double(frame.width) * x.upperBound) - 2
        let y0 = Int(Double(frame.height) * y.lowerBound), y1 = Int(Double(frame.height) * y.upperBound) - 1
        var sum = 0.0, count = 0.0
        for row in y0...y1 {
            for column in x0...x1 {
                sum += abs(Double(frame.values[row * frame.width + column]) - Double(frame.values[row * frame.width + column + 1]))
                count += 1
            }
        }
        return sum / max(count, 1)
    }

    // TEST 27 – anonymisation really changes the exported file in the chosen region only.
    func testFaceAnonymizationPixelatesRegionInExportedVideo() async throws {
        var generator = SystemRandomNumberGenerator()
        let noise = (0..<(256 * 256)).map { _ in UInt8.random(in: 0...255, using: &generator) }
        let source = try await writeVideo(name: "noise.mp4", width: 256, height: 256, frames: 30) { _, context in
            for row in 0..<256 {
                for column in 0..<256 {
                    let v = CGFloat(noise[row * 256 + column]) / 255
                    context.setFillColor(red: v, green: v, blue: v, alpha: 1)
                    context.fill(CGRect(x: column, y: row, width: 1, height: 1))
                }
            }
        }
        let tracks = try await FaceAnonymizer.analyze(source, interval: 0.5) { _ in }
        XCTAssertTrue(tracks.isEmpty, "noise contains no faces")
        let output = root.appendingPathComponent("anon.mp4")
        var options = FaceAnonymizer.Options()
        options.mode = .pixelate
        options.strength = 1
        options.padding = 0
        options.manualRegions = [CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)]
        try await FaceAnonymizer.export(input: source, output: output, tracks: tracks, options: options) { _ in }
        let verification = await MediaInspector.verify(output)
        XCTAssertNil(verification)
        let before = try await luma(of: source, at: 0.5)
        let after = try await luma(of: output, at: 0.5)
        let centerBefore = detail(before, x: 0.35...0.65, y: 0.35...0.65)
        let centerAfter = detail(after, x: 0.35...0.65, y: 0.35...0.65)
        let cornerAfter = detail(after, x: 0.02...0.18, y: 0.02...0.18)
        print("PERF/TEST anonymize detail center before \(centerBefore) after \(centerAfter), corner after \(cornerAfter)")
        XCTAssertLessThan(centerAfter, centerBefore * 0.35, "pixelated region must lose its fine detail")
        XCTAssertGreaterThan(cornerAfter, centerAfter * 2, "outside the region the image stays detailed")
    }

    // Stabilisation – measured motion of the exported clip is lower than the original's.
    func testStabilizationReducesMeasuredJitter() async throws {
        // Deterministic texture larger than the frame, shaken by ±10 px per frame plus a slow pan.
        var state: UInt64 = 0x9E3779B97F4A7C15
        func next() -> CGFloat { state = state &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(state >> 56) / 255 }
        let textureSize = CGSize(width: 480, height: 360)
        let texture = UIGraphicsImageRenderer(size: textureSize, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { ctx in
            for y in stride(from: 0, to: 360, by: 12) {
                for x in stride(from: 0, to: 480, by: 12) {
                    UIColor(white: next(), alpha: 1).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 12, height: 12))
                }
            }
        }.cgImage!
        var shake: [CGPoint] = []
        for i in 0..<60 {
            let jitterX: Double = i % 2 == 0 ? 10 : -10
            let jitterY: Double = i % 3 == 0 ? 8 : -6
            shake.append(CGPoint(x: jitterX + Double(i) * 0.5, y: jitterY))
        }
        let offsets = shake
        let source = try await writeVideo(name: "shaky.mp4", width: 320, height: 240, frames: 60) { frame, context in
            let origin = CGPoint(x: offsets[frame].x - 80, y: offsets[frame].y - 60)
            context.draw(texture, in: CGRect(origin: origin, size: textureSize))
        }
        let before = try await VideoStabilizer.analyze(source) { _ in }
        XCTAssertGreaterThan(before.jitter, 5, "the synthetic clip must be shaky")
        let output = root.appendingPathComponent("stable.mp4")
        try await VideoStabilizer.export(input: source, output: output, analysis: before, strength: 0.8) { _ in }
        let verification = await MediaInspector.verify(output)
        XCTAssertNil(verification)
        let after = try await VideoStabilizer.analyze(output) { _ in }
        print("PERF/TEST stabilize jitter before \(before.jitter) after \(after.jitter)")
        XCTAssertLessThan(after.jitter, before.jitter * 0.6, "stabilised clip must move clearly less")
    }

    // TEST 28 (partly) – subtitles are really burned into the exported video.
    func testSubtitleBurnInChangesFrames() async throws {
        let source = try await writeVideo(name: "plain.mp4", width: 360, height: 640, frames: 60) { _, context in
            context.setFillColor(red: 0.2, green: 0.4, blue: 0.35, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 360, height: 640))
        }
        let cues = [SubtitleCue(id: 1, start: 0, end: 2, text: "Willkommen in Frankfurt")]
        let output = root.appendingPathComponent("subs.mp4")
        try await SubtitleBurner.export(input: source, output: output, cues: cues) { _ in }
        let verification = await MediaInspector.verify(output)
        XCTAssertNil(verification)
        let before = try await luma(of: source, at: 1)
        let after = try await luma(of: output, at: 1)
        let textBand = detail(after, x: 0.1...0.9, y: 0.6...0.78)
        let plainBand = detail(before, x: 0.1...0.9, y: 0.6...0.78)
        print("PERF/TEST subtitles detail band before \(plainBand) after \(textBand)")
        XCTAssertGreaterThan(textBand, plainBand + 2, "text must appear in the lower third")
        let srt = SubtitleBuilder.srt(cues)
        XCTAssertTrue(srt.contains("00:00:00,000 --> 00:00:02,000"))
    }
}
