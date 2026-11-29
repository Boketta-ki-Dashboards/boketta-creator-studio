import Foundation
import SwiftData
import AVFoundation
import UIKit
import ImageIO
import CryptoKit
import UniformTypeIdentifiers
import Observation

/// Technical metadata read from a real file.
struct MediaInfo: Sendable {
    var kind: MediaKind
    var uti: String
    var byteSize: Int64
    var durationSeconds: Double?
    var width: Int?
    var height: Int?
    var videoCodec: String
    var hasAudio: Bool
    var hasVideo: Bool
    var frameRate: Double?
    var creationDate: Date?
}

enum MediaInspector {
    static func kind(for url: URL) -> MediaKind {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return .other }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .image) { return .image }
        return .other
    }

    static func fourCC(_ code: FourCharCode) -> String {
        let chars = [24, 16, 8, 0].map { Character(UnicodeScalar(UInt8((code >> $0) & 0xFF))) }
        return String(chars).trimmingCharacters(in: .whitespaces)
    }

    static func inspect(_ url: URL) async -> MediaInfo {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
        let size = Int64(values?.fileSize ?? 0)
        let kind = kind(for: url)
        let uti = UTType(filenameExtension: url.pathExtension.lowercased())?.identifier ?? "public.data"
        var info = MediaInfo(kind: kind, uti: uti, byteSize: size, durationSeconds: nil, width: nil, height: nil, videoCodec: "",
                             hasAudio: false, hasVideo: false, frameRate: nil, creationDate: values?.creationDate)
        switch kind {
        case .video, .audio:
            let asset = AVURLAsset(url: url)
            if let duration = try? await asset.load(.duration), duration.isNumeric {
                info.durationSeconds = duration.seconds
            }
            if let video = try? await asset.loadTracks(withMediaType: .video).first {
                info.hasVideo = true
                if let loaded = try? await video.load(.naturalSize, .preferredTransform) {
                    let rect = CGRect(origin: .zero, size: loaded.0).applying(loaded.1)
                    info.width = Int(abs(rect.width).rounded())
                    info.height = Int(abs(rect.height).rounded())
                }
                if let rate = try? await video.load(.nominalFrameRate), rate > 0 { info.frameRate = Double(rate) }
                if let descriptions = try? await video.load(.formatDescriptions), let first = descriptions.first {
                    info.videoCodec = fourCC(CMFormatDescriptionGetMediaSubType(first))
                }
            }
            if let audioTracks = try? await asset.loadTracks(withMediaType: .audio), !audioTracks.isEmpty {
                info.hasAudio = true
            }
            if kind == .video && !info.hasVideo && info.hasAudio { info.kind = .audio }
        case .image, .thumbnail:
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                info.width = props[kCGImagePropertyPixelWidth] as? Int
                info.height = props[kCGImagePropertyPixelHeight] as? Int
            }
        default:
            break
        }
        return info
    }

    /// Verifies a file is real, non-empty and decodable for its kind.
    static func verify(_ url: URL, expectedBytes: Int64? = nil) async -> String? {
        let info = await inspect(url)
        if info.byteSize <= 0 { return "Die Datei ist leer." }
        if let expectedBytes, expectedBytes > 0, info.byteSize != expectedBytes {
            return "Dateigröße stimmt nicht (\(info.byteSize) statt \(expectedBytes) Bytes)."
        }
        switch info.kind {
        case .video:
            if !info.hasVideo { return "Die Datei enthält keine lesbare Videospur." }
            if (info.durationSeconds ?? 0) <= 0 { return "Die Videodauer konnte nicht gelesen werden." }
        case .audio:
            if !info.hasAudio { return "Die Datei enthält keine lesbare Audiospur." }
        case .image, .thumbnail:
            if info.width == nil { return "Das Bild konnte nicht gelesen werden." }
        default:
            break
        }
        return nil
    }

    static func sha256(of url: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while true {
                let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
                if chunk.isEmpty { break }
                hasher.update(data: chunk)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }

    static func makeThumbnail(for url: URL, kind: MediaKind, maxPixel: CGFloat = 480) async -> Data? {
        switch kind {
        case .video:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            let time = CMTime(seconds: 0.5, preferredTimescale: 600)
            guard let result = try? await generator.image(at: time) else { return nil }
            return UIImage(cgImage: result.image).jpegData(compressionQuality: 0.75)
        case .image, .thumbnail, .slideshow:
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceThumbnailMaxPixelSize: maxPixel]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: image).jpegData(compressionQuality: 0.75)
        default:
            return nil
        }
    }
}

/// File storage of the media library inside Application Support (excluded from nothing –
/// part of the regular device backup). Only relative paths are stored in SwiftData.
@MainActor
@Observable
final class MediaStore {
    enum Folder: String, CaseIterable {
        case originals = "Originals"
        case downloads = "Downloads"
        case exports = "Exports"
        case thumbnails = "Thumbnails"
    }

    struct ImportResult {
        var asset: MediaAsset
        var wasDuplicate: Bool
    }

    struct StorageSummary {
        var totalBytes: Int64
        var bytesByKind: [MediaKind: Int64]
        var temporaryBytes: Int64
        var missingFiles: Int
        var assetCount: Int
    }

    let root: URL
    let temporaryDirectory: URL
    private(set) var revision = 0

    init(root: URL? = nil) {
        let base = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CreatorStudio/Media", isDirectory: true)
        self.root = base
        self.temporaryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("CreatorStudio", isDirectory: true)
        for folder in Folder.allCases {
            try? FileManager.default.createDirectory(at: base.appendingPathComponent(folder.rawValue), withIntermediateDirectories: true)
        }
        try? FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    func url(for asset: MediaAsset) -> URL { root.appendingPathComponent(asset.relativePath) }

    func thumbnailURL(for asset: MediaAsset) -> URL? {
        asset.thumbnailRelativePath.isEmpty ? nil : root.appendingPathComponent(asset.thumbnailRelativePath)
    }

    func fileExists(_ asset: MediaAsset) -> Bool { FileManager.default.fileExists(atPath: url(for: asset).path) }

    func makeTemporaryURL(extension ext: String) -> URL {
        temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
    }

    nonisolated static func sanitizedFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_. "))
        var cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if cleaned.isEmpty { cleaned = "Datei" }
        return String(cleaned.prefix(120))
    }

    /// Copies (or moves) a real file into the library. Identical content is detected via SHA-256
    /// and not stored twice.
    func importFile(at source: URL, displayName: String? = nil, origin: MediaOrigin, folder: Folder = .originals,
                    moveFile: Bool = false, sourceURL: String = "", derivedFrom: UUID? = nil, isOriginal: Bool = true,
                    context: ModelContext) async throws -> ImportResult {
        let hash = try await MediaInspector.sha256(of: source)
        let duplicateDescriptor = FetchDescriptor<MediaAsset>(predicate: #Predicate { $0.contentHash == hash })
        if let existing = try? context.fetch(duplicateDescriptor).first, fileExists(existing) {
            if moveFile { try? FileManager.default.removeItem(at: source) }
            return ImportResult(asset: existing, wasDuplicate: true)
        }
        let info = await MediaInspector.inspect(source)
        let id = UUID()
        let baseName = Self.sanitizedFileName(displayName ?? source.lastPathComponent)
        let ext = source.pathExtension.isEmpty ? "bin" : source.pathExtension.lowercased()
        let stem = (baseName as NSString).deletingPathExtension
        let relative = "\(folder.rawValue)/\(id.uuidString.prefix(8))_\(stem).\(ext)"
        let destination = root.appendingPathComponent(relative)
        if moveFile {
            try FileManager.default.moveItem(at: source, to: destination)
        } else {
            try FileManager.default.copyItem(at: source, to: destination)
        }
        let asset = MediaAsset(fileName: "\(stem).\(ext)", relativePath: relative, kind: info.kind, origin: origin)
        asset.id = id
        asset.uniformTypeIdentifier = info.uti
        asset.byteSize = info.byteSize
        asset.durationSeconds = info.durationSeconds
        asset.pixelWidth = info.width
        asset.pixelHeight = info.height
        asset.videoCodec = info.videoCodec
        asset.sourceURLString = sourceURL
        asset.contentHash = hash
        asset.fileCreatedAt = info.creationDate
        asset.derivedFromID = derivedFrom
        asset.isOriginal = isOriginal
        if let thumb = await MediaInspector.makeThumbnail(for: destination, kind: info.kind) {
            let thumbRelative = "\(Folder.thumbnails.rawValue)/\(id.uuidString).jpg"
            try? thumb.write(to: root.appendingPathComponent(thumbRelative), options: .atomic)
            asset.thumbnailRelativePath = thumbRelative
        }
        context.insert(asset)
        revision += 1
        return ImportResult(asset: asset, wasDuplicate: false)
    }

    func delete(_ asset: MediaAsset, context: ModelContext) {
        try? FileManager.default.removeItem(at: url(for: asset))
        if let thumb = thumbnailURL(for: asset) { try? FileManager.default.removeItem(at: thumb) }
        ThumbnailCache.shared.remove(asset.id)
        context.delete(asset)
        revision += 1
    }

    func storageSummary(assets: [MediaAsset]) -> StorageSummary {
        var byKind: [MediaKind: Int64] = [:]
        var missing = 0
        for asset in assets {
            if fileExists(asset) { byKind[asset.kind, default: 0] += asset.byteSize } else { missing += 1 }
        }
        return StorageSummary(totalBytes: byKind.values.reduce(0, +), bytesByKind: byKind, temporaryBytes: directorySize(temporaryDirectory),
                              missingFiles: missing, assetCount: assets.count)
    }

    func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Removes temporary processing / download files. Returns freed bytes.
    @discardableResult
    func cleanTemporaryFiles(excluding inUse: Set<URL> = []) -> Int64 {
        let size = directorySize(temporaryDirectory)
        let items = (try? FileManager.default.contentsOfDirectory(at: temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for item in items where !inUse.contains(item) { try? FileManager.default.removeItem(at: item) }
        return size - directorySize(temporaryDirectory)
    }

    /// Files in the media folders without a SwiftData entry (e.g. after an interrupted import).
    func orphanedFiles(knownPaths: Set<String>) -> [URL] {
        var result: [URL] = []
        for folder in [Folder.originals, .downloads, .exports] {
            let dir = root.appendingPathComponent(folder.rawValue)
            for file in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                let relative = "\(folder.rawValue)/\(file.lastPathComponent)"
                if !knownPaths.contains(relative) { result.append(file) }
            }
        }
        return result
    }
}

/// Memory cache for thumbnails.
final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    init() { cache.countLimit = 300 }

    func image(for id: UUID) -> UIImage? { cache.object(forKey: id.uuidString as NSString) }
    func store(_ image: UIImage, for id: UUID) { cache.setObject(image, forKey: id.uuidString as NSString) }
    func remove(_ id: UUID) { cache.removeObject(forKey: id.uuidString as NSString) }
}
