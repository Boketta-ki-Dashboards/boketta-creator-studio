import Foundation

public enum VideoCodecChoice: String, Codable, CaseIterable, Sendable {
    case h264
    case hevc

    public var displayName: String { self == .h264 ? "H.264 (maximal kompatibel)" : "HEVC / H.265 (effizienter)" }
    /// Minimal bits per pixel per frame for acceptable quality.
    var minimumBitsPerPixel: Double { self == .h264 ? 0.045 : 0.032 }
}

public struct CompressionPlan: Equatable, Sendable {
    public var targetBytes: Int64
    public var videoBitrate: Int
    public var audioBitrate: Int
    public var outputWidth: Int
    public var outputHeight: Int
    public var expectedBytes: Int64
    public var note: String?
}

public enum CompressionPlanningError: Error, Equatable, Sendable {
    case invalidInput(String)
    /// The target is smaller than the minimal reasonable encoding.
    case targetTooSmall(minimumBytes: Int64)
    /// Source is already smaller than the target; no compression necessary.
    case alreadySmaller(sourceBytes: Int64)
}

public struct CompressionEvaluation: Equatable, Sendable {
    public var actualBytes: Int64
    public var targetBytes: Int64
    /// Positive = larger than target.
    public var deviationPercent: Double
    public var meetsTarget: Bool
    /// Suggested video bitrate for a corrective pass when the target was missed.
    public var suggestedVideoBitrate: Int?
}

/// Calculates bitrates for "compress to target size" and verifies results.
public enum CompressionPlanner {
    public static let presetsMB: [Int] = [25, 28, 30]
    /// Container/muxing overhead and safety margin so the real file lands below the target.
    public static let overheadFraction = 0.02
    public static let safetyFraction = 0.04
    public static let minimumVideoBitrate = 150_000
    static let ladder = [2160, 1440, 1080, 720, 540, 480, 360, 240]

    public static func bytes(megabytes: Double) -> Int64 { Int64(megabytes * 1_000_000) }

    public static func plan(durationSeconds: Double, targetBytes: Int64, sourceBytes: Int64?, sourceWidth: Int, sourceHeight: Int,
                            frameRate: Double = 30, hasAudio: Bool, audioBitrate: Int = 128_000,
                            codec: VideoCodecChoice = .h264, safetyFraction: Double = CompressionPlanner.safetyFraction) throws -> CompressionPlan {
        guard durationSeconds > 0.1 else { throw CompressionPlanningError.invalidInput("Videodauer unbekannt oder zu kurz.") }
        guard targetBytes > 50_000 else { throw CompressionPlanningError.invalidInput("Zielgröße zu klein.") }
        guard sourceWidth > 0, sourceHeight > 0 else { throw CompressionPlanningError.invalidInput("Videoauflösung unbekannt.") }
        if let sourceBytes, sourceBytes <= targetBytes { throw CompressionPlanningError.alreadySmaller(sourceBytes: sourceBytes) }

        let audio = hasAudio ? audioBitrate : 0
        let usableBits = Double(targetBytes) * 8 * (1 - overheadFraction - safetyFraction)
        let totalBitrate = usableBits / durationSeconds
        var videoBitrate = Int(totalBitrate) - audio
        var effectiveAudio = audio
        if videoBitrate < minimumVideoBitrate && hasAudio && audio > 64_000 {
            effectiveAudio = 64_000
            videoBitrate = Int(totalBitrate) - effectiveAudio
        }
        guard videoBitrate >= minimumVideoBitrate else {
            let minBytes = Int64((Double(minimumVideoBitrate + effectiveAudio) * durationSeconds / 8) / (1 - overheadFraction - safetyFraction))
            throw CompressionPlanningError.targetTooSmall(minimumBytes: minBytes)
        }
        let (w, h) = outputDimensions(sourceWidth: sourceWidth, sourceHeight: sourceHeight, videoBitrate: videoBitrate,
                                      frameRate: frameRate, codec: codec)
        let expected = Int64(Double(videoBitrate + effectiveAudio) * durationSeconds / 8 * (1 + overheadFraction))
        var note: String?
        if w < sourceWidth || h < sourceHeight {
            note = "Auflösung wird für die Zielgröße auf \(w)×\(h) reduziert."
        }
        return CompressionPlan(targetBytes: targetBytes, videoBitrate: videoBitrate, audioBitrate: effectiveAudio,
                               outputWidth: w, outputHeight: h, expectedBytes: expected, note: note)
    }

    /// Highest resolution (never above the source) that keeps enough bits per pixel.
    public static func outputDimensions(sourceWidth: Int, sourceHeight: Int, videoBitrate: Int, frameRate: Double,
                                        codec: VideoCodecChoice) -> (Int, Int) {
        let shortSide = min(sourceWidth, sourceHeight)
        let aspect = Double(max(sourceWidth, sourceHeight)) / Double(shortSide)
        let fps = max(frameRate, 1)
        var chosen = ladder.last!
        for candidate in ladder where candidate <= shortSide {
            let longSide = Double(candidate) * aspect
            let bpp = Double(videoBitrate) / (Double(candidate) * longSide * fps)
            if bpp >= codec.minimumBitsPerPixel { chosen = candidate; break }
        }
        if shortSide < ladder.last! { chosen = shortSide }
        let scale = Double(chosen) / Double(shortSide)
        let w = even(Double(sourceWidth) * scale)
        let h = even(Double(sourceHeight) * scale)
        return (w, h)
    }

    public static func evaluate(actualBytes: Int64, targetBytes: Int64, usedVideoBitrate: Int, tolerance: Double = 0.0) -> CompressionEvaluation {
        let deviation = (Double(actualBytes) - Double(targetBytes)) / Double(targetBytes) * 100
        let meets = Double(actualBytes) <= Double(targetBytes) * (1 + tolerance)
        var suggestion: Int?
        if !meets {
            let factor = Double(targetBytes) / Double(actualBytes) * (1 - safetyFraction)
            suggestion = max(minimumVideoBitrate, Int(Double(usedVideoBitrate) * factor))
        }
        return CompressionEvaluation(actualBytes: actualBytes, targetBytes: targetBytes, deviationPercent: deviation,
                                     meetsTarget: meets, suggestedVideoBitrate: suggestion)
    }

    public struct PassSettings: Equatable, Sendable {
        public var width: Int
        public var height: Int
        public var videoBitrate: Int

        public init(width: Int, height: Int, videoBitrate: Int) {
            self.width = width
            self.height = height
            self.videoBitrate = videoBitrate
        }
    }

    /// Settings for a corrective pass after a measured miss. When the encoder overshot strongly
    /// (it could not follow the bitrate – typical for very detailed or noisy footage), the
    /// resolution is reduced as well, proportionally to the overshoot. Short side never below 240 px.
    public static func correctivePass(after previous: PassSettings, actualBytes: Int64, targetBytes: Int64) -> PassSettings {
        let ratio = max(Double(actualBytes) / Double(max(targetBytes, 1)), 1)
        let bitrate = max(minimumVideoBitrate, Int(Double(previous.videoBitrate) / ratio * (1 - safetyFraction)))
        guard ratio > 1.25 else { return PassSettings(width: previous.width, height: previous.height, videoBitrate: bitrate) }
        let shortSide = Double(min(previous.width, previous.height))
        let factor = max(1 / ratio.squareRoot(), 240 / max(shortSide, 1))
        guard factor < 1 else { return PassSettings(width: previous.width, height: previous.height, videoBitrate: bitrate) }
        return PassSettings(width: even(Double(previous.width) * factor), height: even(Double(previous.height) * factor),
                            videoBitrate: bitrate)
    }

    static func even(_ value: Double) -> Int {
        let v = Int(value.rounded())
        return max(2, v - v % 2)
    }
}
