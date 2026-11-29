import SwiftUI
import SwiftData
import AVKit
import AVFoundation
import UIKit
import CreatorStudioCore

enum VideoTool: String, CaseIterable, Identifiable {
    case compress, convert, resize, trim, merge, removeAudio, extractAudio, volume, aspect, thumbnail, safeArea
    case anonymize, stabilize, subtitles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compress: return "Auf Zielgröße komprimieren"
        case .convert: return "Konvertieren"
        case .resize: return "Auflösung ändern"
        case .trim: return "Zuschneiden"
        case .merge: return "Zusammenfügen"
        case .removeAudio: return "Ton entfernen"
        case .extractAudio: return "Ton extrahieren"
        case .volume: return "Lautstärke"
        case .aspect: return "Seitenverhältnis"
        case .thumbnail: return "Thumbnail erstellen"
        case .safeArea: return "Safe-Area-Vorschau"
        case .anonymize: return "Gesichter verpixeln"
        case .stabilize: return "Stabilisieren"
        case .subtitles: return "Transkript & Untertitel"
        }
    }

    var symbol: String {
        switch self {
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .convert: return "arrow.triangle.2.circlepath"
        case .resize: return "aspectratio"
        case .trim: return "scissors"
        case .merge: return "rectangle.stack.badge.plus"
        case .removeAudio: return "speaker.slash"
        case .extractAudio: return "waveform"
        case .volume: return "speaker.wave.3"
        case .aspect: return "rectangle.portrait.on.rectangle.portrait"
        case .thumbnail: return "photo"
        case .safeArea: return "rectangle.dashed"
        case .anonymize: return "face.dashed"
        case .stabilize: return "camera.metering.center.weighted"
        case .subtitles: return "captions.bubble"
        }
    }

    var subtitle: String {
        switch self {
        case .compress: return "25 / 28 / 30 MB oder eigener Wert – Ergebnis wird geprüft"
        case .convert: return "MP4 ↔ MOV, H.264 oder HEVC"
        case .resize: return "2160p bis 480p, ohne Hochskalierung"
        case .trim: return "Start- und Endzeit"
        case .merge: return "Mehrere Clips hintereinander"
        case .removeAudio: return "Video ohne Tonspur, ohne Neukodierung"
        case .extractAudio: return "Tonspur als M4A"
        case .volume: return "Lauter oder leiser"
        case .aspect: return "9:16, 16:9, 1:1, 4:5 mit Farbe oder Unschärfe"
        case .thumbnail: return "Standbild als JPEG"
        case .safeArea: return "UI-Bereiche von TikTok, Reels und Shorts"
        case .anonymize: return "Automatisch erkennen, einzeln ausnehmen, lokal"
        case .stabilize: return "Wackler nachträglich glätten, Vorher/Nachher"
        case .subtitles: return "Sprache erkennen, SRT/VTT, einbrennen"
        }
    }
}

struct VideoToolsView: View {
    @Environment(\.modelContext) private var context
    @Environment(MediaStore.self) private var store
    @Environment(MediaProcessingCenter.self) private var processing
    @Environment(AppRouter.self) private var router
    @Query(sort: \MediaAsset.importedAt, order: .reverse) private var assets: [MediaAsset]
    @Query private var settingsList: [AppSettings]
    @State private var assetID: UUID?
    @State private var tool: VideoTool?
    @State private var result: MediaProcessingCenter.OperationResult?
    @State private var errorText: String?
    @State private var runningID: UUID?

    private var videos: [MediaAsset] { assets.filter { ($0.kind == .video || $0.kind == .audio) && store.fileExists($0) } }
    private var asset: MediaAsset? { videos.first { $0.id == assetID } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Video-Tools", title: "Weniger Tools.", accent: "Bessere Ergebnisse.",
                           subtitle: "Native Apple-Frameworks, lokal auf deinem Gerät. Originale werden nie überschrieben.")
                assetPicker
                if let asset {
                    toolGrid(for: asset)
                    if let tool { ToolPanel(tool: tool, asset: asset, videos: videos, run: run) }
                }
                progressSection
                if let result { resultCard(result) }
                if let errorText { ErrorBanner(title: "Bearbeitung fehlgeschlagen", message: errorText) }
                if videos.isEmpty {
                    EmptyStateView(symbol: "film", title: "Keine Videos", message: "Importiere ein Video in der Medienbibliothek oder lade eines herunter.",
                                   actionTitle: "Zur Medienbibliothek") { router.open(.mediaLibrary) }
                        .glassCard()
                }
                NoticeBanner(text: "Aus der Web-Version wurden bewusst nicht übernommen: der FFmpeg-WebAssembly-Exporter (32 MB, GPL, im Browser langsam) und der Timeline-Editor. Komplexe Schnitte erledigst du besser in CapCut oder Final Cut; Creator Studio deckt die täglichen Umwandlungen ab.", symbol: "info.circle")
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle("Video-Tools")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: consumePending)
        .onChange(of: router.pendingToolAssetID) { _, _ in consumePending() }
    }

    private func consumePending() {
        if let id = router.pendingToolAssetID {
            assetID = id
            router.pendingToolAssetID = nil
        } else if assetID == nil {
            assetID = videos.first?.id
        }
    }

    private var assetPicker: some View {
        SectionCard("Eingabedatei", symbol: "film") {
            Picker("Datei", selection: $assetID) {
                Text("Bitte wählen").tag(UUID?.none)
                ForEach(videos) { Text($0.fileName).tag(Optional($0.id)) }
            }
            if let asset {
                HStack(spacing: 12) {
                    MediaThumbnailView(asset: asset, size: 72).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(asset.fileName).font(.subheadline.weight(.semibold))
                        Text([CoreFormat.bytes(asset.byteSize), asset.resolutionLabel, asset.durationSeconds.map(CoreFormat.duration),
                              asset.videoCodec.isEmpty ? nil : asset.videoCodec].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.sub)
                    }
                }
            }
        }
    }

    private func toolGrid(for asset: MediaAsset) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
            ForEach(orderedTools.filter { asset.kind == .video || $0 == .volume || $0 == .trim || $0 == .convert }) { item in
                Button {
                    tool = item
                    result = nil
                    errorText = nil
                    Haptics.selection()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: item.symbol).font(.title3).foregroundStyle(tool == item ? Theme.onPrimary : Theme.mint)
                            Spacer()
                            if favoriteTools.contains(item.rawValue) {
                                Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow).accessibilityLabel("Bevorzugt")
                            }
                        }
                        Text(item.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Text(item.subtitle).font(.caption2).multilineTextAlignment(.leading).opacity(0.8)
                    }
                    .foregroundStyle(tool == item ? Theme.onPrimary : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                    .padding(12)
                    .background(tool == item ? AnyShapeStyle(Theme.primaryGradient) : AnyShapeStyle(Theme.fieldBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.glassBorder))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(favoriteTools.contains(item.rawValue) ? "Nicht mehr bevorzugen" : "Als bevorzugtes Tool", systemImage: "star") {
                        toggleFavorite(item)
                    }
                }
            }
        }
    }

    private var favoriteTools: [String] { settingsList.first?.favoriteToolsRaw ?? [] }

    /// Preferred tools (long-press → „Als bevorzugtes Tool“) are shown first.
    private var orderedTools: [VideoTool] {
        let favorites = favoriteTools
        return VideoTool.allCases.filter { favorites.contains($0.rawValue) } + VideoTool.allCases.filter { !favorites.contains($0.rawValue) }
    }

    private func toggleFavorite(_ tool: VideoTool) {
        guard let settings = settingsList.first else { return }
        if settings.favoriteToolsRaw.contains(tool.rawValue) {
            settings.favoriteToolsRaw.removeAll { $0 == tool.rawValue }
        } else {
            settings.favoriteToolsRaw.append(tool.rawValue)
        }
        Haptics.selection()
    }

    @ViewBuilder
    private var progressSection: some View {
        if !processing.activeOperations.isEmpty {
            SectionCard("Läuft", symbol: "hourglass") {
                ForEach(processing.activeOperations) { op in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(op.title).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(Int(op.progress * 100)) %").font(.caption.monospacedDigit())
                            Button("Abbrechen", role: .destructive) { processing.cancel(op.id) }.font(.caption.weight(.semibold))
                        }
                        BokettaProgressBar(value: op.progress)
                    }
                }
                Text("Bitte die App geöffnet lassen – iOS pausiert lange Videobearbeitungen im Hintergrund.").font(.caption2).foregroundStyle(Theme.micro)
            }
        }
    }

    private func resultCard(_ result: MediaProcessingCenter.OperationResult) -> some View {
        SectionCard("Ergebnis (geprüft)", symbol: "checkmark.seal") {
            HStack(spacing: 12) {
                MediaThumbnailView(asset: result.asset, size: 72).clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.asset.fileName).font(.subheadline.weight(.semibold))
                    Text([CoreFormat.bytes(result.asset.byteSize), result.asset.resolutionLabel, result.asset.durationSeconds.map(CoreFormat.duration)]
                        .compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.sub)
                }
            }
            if !result.summary.isEmpty { Text(result.summary).font(.footnote).foregroundStyle(Theme.ink) }
            if let warning = result.warning { NoticeBanner(text: warning) }
            HStack {
                NavigationLink(value: result.asset) { Label("Öffnen & exportieren", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.boketta(.primary, compact: true))
                Button { assetID = result.asset.id; tool = nil; self.result = nil } label: { Label("Weiterbearbeiten", systemImage: "wand.and.rays") }
                    .buttonStyle(.boketta(.secondary, compact: true))
            }
        }
    }

    private func run(_ start: (@escaping (Result<MediaProcessingCenter.OperationResult, Error>) -> Void) -> UUID) {
        result = nil
        errorText = nil
        runningID = start { outcome in
            switch outcome {
            case .success(let value): result = value
            case .failure(let error):
                if case VideoEngineError.cancelled = error { errorText = "Abgebrochen – es wurde keine Datei erzeugt." } else { errorText = error.localizedDescription }
            }
        }
    }
}

/// Parameters + start button for one tool.
struct ToolPanel: View {
    var tool: VideoTool
    var asset: MediaAsset
    var videos: [MediaAsset]
    var run: ((@escaping (Result<MediaProcessingCenter.OperationResult, Error>) -> Void) -> UUID) -> Void
    @Environment(MediaStore.self) private var store
    @Environment(MediaProcessingCenter.self) private var processing

    @State private var targetMB: Double = 25
    @State private var customMB = ""
    @State private var codec: VideoCodecChoice = .h264
    @State private var secondPass = true
    @State private var containerChoice = "mp4"
    @State private var shortSide = 1080
    @State private var trimStart: Double = 0
    @State private var trimEnd: Double = 0
    @State private var mergeIDs: [UUID] = []
    @State private var volume: Double = 1
    @State private var ratio = "9:16"
    @State private var blurBackground = true
    @State private var backgroundColor = Color.black
    @State private var thumbTime: Double = 0
    @State private var safePlatform = "TikTok"

    private var duration: Double { asset.durationSeconds ?? 0 }
    private var inputURL: URL { store.url(for: asset) }
    private var stem: String { (asset.fileName as NSString).deletingPathExtension }
    private var sourceShortSide: Int { min(asset.pixelWidth ?? 0, asset.pixelHeight ?? 0) }

    var body: some View {
        SectionCard(tool.title, symbol: tool.symbol) {
            switch tool {
            case .compress: compressPanel
            case .convert: convertPanel
            case .resize: resizePanel
            case .trim: trimPanel
            case .merge: mergePanel
            case .removeAudio: simplePanel("Entfernt alle Tonspuren. Das Video wird nicht neu kodiert.") { start(.removeAudio, ext: asset.fileExtension == "mov" ? "mov" : "mp4", suffix: "ohne-ton") { out, p in try await VideoEngine.removeAudio(input: inputURL, output: out, progress: p); return nil } }
            case .extractAudio: simplePanel("Speichert die Tonspur als M4A (AAC). MP3 kann iOS nicht nativ kodieren – nutze dafür den Mac-Service beim Download.") { start(.extractAudio, ext: "m4a", suffix: "audio") { out, p in try await VideoEngine.extractAudio(input: inputURL, output: out, progress: p); return nil } }
            case .volume: volumePanel
            case .aspect: aspectPanel
            case .thumbnail: thumbnailPanel
            case .safeArea: SafeAreaPreview(asset: asset, platform: $safePlatform)
            case .anonymize: FaceAnonymizerPanel(asset: asset, start: startPro)
            case .stabilize: StabilizerPanel(asset: asset, start: startPro)
            case .subtitles: SubtitlePanel(asset: asset, start: startPro)
            }
        }
        .onAppear {
            trimEnd = duration
            thumbTime = min(1, duration / 2)
            mergeIDs = [asset.id]
            if sourceShortSide > 0 { shortSide = [2160, 1440, 1080, 720, 480].first { $0 < sourceShortSide } ?? 480 }
        }
    }

    private func start(_ kind: MediaOperationKind, ext: String, suffix: String,
                       work: @escaping (URL, @escaping ProgressHandler) async throws -> String?) {
        run { completion in
            processing.run(kind: kind, title: "\(kind.displayName): \(asset.fileName)", inputs: [asset], outputExtension: ext,
                           outputName: "\(stem)_\(suffix).\(ext)", work: work, completion: completion)
        }
    }

    /// Hands pro tools the same processing pipeline (progress, cancel, verification, library import).
    private func startPro(_ kind: MediaOperationKind, _ ext: String, _ suffix: String,
                          _ work: @escaping (URL, @escaping ProgressHandler) async throws -> String?) {
        start(kind, ext: ext, suffix: suffix, work: work)
    }

    private func simplePanel(_ text: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.footnote).foregroundStyle(Theme.sub)
            Button("Starten", action: action).buttonStyle(.boketta(.primary, fullWidth: true))
        }
    }

    // MARK: Panels

    private var effectiveTargetBytes: Int64 {
        if let custom = NumberParsing.parseDouble(customMB), custom > 0 { return CompressionPlanner.bytes(megabytes: custom) }
        return CompressionPlanner.bytes(megabytes: targetMB)
    }

    private var compressPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Zielgröße", selection: $targetMB) {
                ForEach(CompressionPlanner.presetsMB, id: \.self) { Text("\($0) MB").tag(Double($0)) }
            }
            .pickerStyle(.segmented)
            TextField("Eigene Zielgröße in MB (optional)", text: $customMB).keyboardType(.decimalPad).bokettaField()
            Picker("Codec", selection: $codec) { ForEach(VideoCodecChoice.allCases, id: \.self) { Text($0.displayName).tag($0) } }
            Toggle("Bei Überschreitung automatisch nachbessern (bis zu 3 Durchgänge)", isOn: $secondPass)
            if let plan = try? CompressionPlanner.plan(durationSeconds: duration, targetBytes: effectiveTargetBytes, sourceBytes: asset.byteSize,
                                                       sourceWidth: asset.pixelWidth ?? 0, sourceHeight: asset.pixelHeight ?? 0, hasAudio: true, codec: codec) {
                Text("Plan: \(plan.outputWidth)×\(plan.outputHeight) · Video \(CoreFormat.bitrate(plan.videoBitrate)) · Audio \(CoreFormat.bitrate(plan.audioBitrate)) · erwartet ≈ \(CoreFormat.bytes(plan.expectedBytes))")
                    .font(.caption).foregroundStyle(Theme.sub)
                if let note = plan.note { Text(note).font(.caption).foregroundStyle(Theme.warning) }
            } else {
                planProblem
            }
            Text("1 MB = 1.000.000 Bytes. Die tatsächliche Dateigröße wird nach dem Export gemessen und mit dem Ziel verglichen.").font(.caption2).foregroundStyle(Theme.micro)
            Button("Komprimieren") {
                run { completion in processing.compress(asset, targetBytes: effectiveTargetBytes, codec: codec, allowSecondPass: secondPass, completion: completion) }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(duration <= 0)
        }
    }

    private enum PlanIssue {
        case alreadySmaller(Int64)
        case tooSmall(Int64)
        case other(String)
    }

    private var planIssue: PlanIssue? {
        do {
            _ = try CompressionPlanner.plan(durationSeconds: duration, targetBytes: effectiveTargetBytes, sourceBytes: asset.byteSize,
                                            sourceWidth: asset.pixelWidth ?? 0, sourceHeight: asset.pixelHeight ?? 0, hasAudio: true, codec: codec)
            return nil
        } catch CompressionPlanningError.alreadySmaller(let bytes) {
            return .alreadySmaller(bytes)
        } catch CompressionPlanningError.targetTooSmall(let minimum) {
            return .tooSmall(minimum)
        } catch {
            return .other(error.localizedDescription)
        }
    }

    @ViewBuilder
    private var planProblem: some View {
        switch planIssue {
        case .alreadySmaller(let bytes):
            NoticeBanner(text: "Die Datei ist mit \(CoreFormat.bytes(bytes)) bereits kleiner als das Ziel – keine Komprimierung nötig.", symbol: "checkmark.circle")
        case .tooSmall(let minimum):
            ErrorBanner(title: "Ziel nicht erreichbar", message: "Für diese Videolänge sind mindestens ca. \(CoreFormat.bytes(minimum)) nötig. Kürze das Video oder wähle eine größere Zielgröße.")
        case .other(let text):
            ErrorBanner(message: text)
        case .none:
            EmptyView()
        }
    }

    private var convertPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Container", selection: $containerChoice) {
                Text("MP4").tag("mp4"); Text("MOV").tag("mov")
            }
            .pickerStyle(.segmented)
            Picker("Video-Codec", selection: $codec) { ForEach(VideoCodecChoice.allCases, id: \.self) { Text($0.displayName).tag($0) } }
            Text("Nur Container wechseln (schnell, verlustfrei) oder neu kodieren (H.264 maximal kompatibel, HEVC ~40 % kleiner).")
                .font(.caption).foregroundStyle(Theme.sub)
            HStack {
                Button("Nur Container") {
                    let type: AVFileType = containerChoice == "mov" ? .mov : .mp4
                    start(.convert, ext: containerChoice, suffix: containerChoice) { out, p in
                        try await VideoEngine.convertContainer(input: inputURL, output: out, fileType: type, progress: p); return "Container: \(containerChoice.uppercased()), ohne Neukodierung"
                    }
                }
                .buttonStyle(.boketta(.secondary, fullWidth: true))
                Button("Neu kodieren") {
                    let type: AVFileType = containerChoice == "mov" ? .mov : .mp4
                    let chosenCodec = codec
                    start(.convert, ext: containerChoice, suffix: chosenCodec.rawValue) { out, p in
                        let info = try await VideoEngine.sourceInfo(inputURL)
                        let bitrate = max(1_500_000, info.estimatedVideoBitrate > 0 ? info.estimatedVideoBitrate : 8_000_000)
                        let settings = TranscodeSettings(width: Int(info.displaySize.width), height: Int(info.displaySize.height),
                                                         videoBitrate: chosenCodec == .hevc ? Int(Double(bitrate) * 0.65) : bitrate,
                                                         codec: chosenCodec, removeAudio: !info.hasAudio, fileType: type)
                        try await VideoEngine.transcode(input: inputURL, output: out, settings: settings, progress: p)
                        return "\(chosenCodec.displayName) · \(CoreFormat.bitrate(settings.videoBitrate))"
                    }
                }
                .buttonStyle(.boketta(.primary, fullWidth: true))
            }
        }
    }

    private var resizePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            let options = [2160, 1440, 1080, 720, 480].filter { $0 <= max(sourceShortSide, 480) }
            Picker("Kurze Seite", selection: $shortSide) { ForEach(options, id: \.self) { Text("\($0)p").tag($0) } }.pickerStyle(.segmented)
            Text("Nur Verkleinerung – eine hochskalierte Datei hätte keine bessere Qualität. Quelle: \(asset.resolutionLabel ?? "unbekannt").")
                .font(.caption).foregroundStyle(Theme.sub)
            Button("Auflösung ändern") {
                let target = shortSide
                start(.resize, ext: "mp4", suffix: "\(target)p") { out, p in
                    let info = try await VideoEngine.sourceInfo(inputURL)
                    let short = min(info.displaySize.width, info.displaySize.height)
                    let scale = min(1, Double(target) / Double(short))
                    let w = Int((info.displaySize.width * scale / 2).rounded()) * 2
                    let h = Int((info.displaySize.height * scale / 2).rounded()) * 2
                    let bitrate = max(1_000_000, Int(Double(max(info.estimatedVideoBitrate, 2_000_000)) * scale * scale))
                    try await VideoEngine.transcode(input: inputURL, output: out, settings: TranscodeSettings(width: w, height: h, videoBitrate: bitrate, removeAudio: !info.hasAudio), progress: p)
                    return "\(w)×\(h) · \(CoreFormat.bitrate(bitrate))"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
        }
    }

    private var trimPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Start: \(CoreFormat.duration(trimStart))").font(.subheadline.monospacedDigit())
            Slider(value: $trimStart, in: 0...max(duration, 0.1))
            Text("Ende: \(CoreFormat.duration(trimEnd))").font(.subheadline.monospacedDigit())
            Slider(value: $trimEnd, in: 0...max(duration, 0.1))
            Text("Neue Länge: \(CoreFormat.duration(max(0, trimEnd - trimStart)))").font(.caption).foregroundStyle(Theme.sub)
            Button("Zuschneiden") {
                let s = trimStart, e = trimEnd
                start(.trim, ext: asset.fileExtension == "mov" ? "mov" : "mp4", suffix: "schnitt") { out, p in
                    try await VideoEngine.trim(input: inputURL, output: out, start: s, end: e, progress: p)
                    return "\(CoreFormat.duration(s)) – \(CoreFormat.duration(e))"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(trimEnd - trimStart < 0.3)
        }
    }

    private var mergePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reihenfolge der Clips (der erste bestimmt Format und Ausrichtung):").font(.footnote).foregroundStyle(Theme.sub)
            ForEach(Array(mergeIDs.enumerated()), id: \.element) { index, id in
                if let item = videos.first(where: { $0.id == id }) {
                    HStack {
                        Text("\(index + 1).").monospacedDigit()
                        Text(item.fileName).lineLimit(1)
                        Spacer()
                        Button { mergeIDs.remove(at: index) } label: { Image(systemName: "minus.circle") }.foregroundStyle(Theme.danger)
                    }
                    .font(.subheadline)
                }
            }
            Menu {
                ForEach(videos.filter { $0.kind == .video }) { item in
                    Button(item.fileName) { mergeIDs.append(item.id) }
                }
            } label: { Label("Clip hinzufügen", systemImage: "plus") }
            .buttonStyle(.boketta(.secondary, compact: true))
            Button("Zusammenfügen") {
                let urls = mergeIDs.compactMap { id in videos.first { $0.id == id } }.map { store.url(for: $0) }
                start(.merge, ext: "mp4", suffix: "zusammen") { out, p in
                    try await VideoEngine.merge(inputs: urls, output: out, progress: p)
                    return "\(urls.count) Clips zusammengefügt"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(mergeIDs.count < 2)
        }
    }

    private var volumePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lautstärke: \(Int(volume * 100)) %").font(.subheadline.monospacedDigit())
            Slider(value: $volume, in: 0...2, step: 0.05)
            Text("Werte über 100 % können übersteuern. Das Video wird dabei neu kodiert (nahe Originalqualität).").font(.caption).foregroundStyle(Theme.sub)
            Button("Anwenden") {
                let factor = Float(volume)
                start(.volume, ext: "mp4", suffix: "lautstaerke-\(Int(volume * 100))") { out, p in
                    let info = try await VideoEngine.sourceInfo(inputURL)
                    let settings = TranscodeSettings(width: Int(info.displaySize.width), height: Int(info.displaySize.height),
                                                     videoBitrate: max(2_000_000, info.estimatedVideoBitrate), volume: factor)
                    try await VideoEngine.transcode(input: inputURL, output: out, settings: settings, progress: p)
                    return "Lautstärke \(Int(factor * 100)) %"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
        }
    }

    private var aspectPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Seitenverhältnis", selection: $ratio) { ForEach(["9:16", "16:9", "1:1", "4:5"], id: \.self) { Text($0).tag($0) } }
                .pickerStyle(.segmented)
            Toggle("Unscharfer Hintergrund (statt Farbe)", isOn: $blurBackground)
            if !blurBackground { ColorPicker("Hintergrundfarbe", selection: $backgroundColor, supportsOpacity: false) }
            Button("Seitenverhältnis ändern") {
                let parts = ratio.split(separator: ":").compactMap { Double($0) }
                let size = CGSize(width: parts.first ?? 9, height: parts.last ?? 16)
                let background: VideoEngine.AspectBackground = blurBackground ? .blur : .color(UIColor(backgroundColor))
                start(.aspectRatio, ext: "mp4", suffix: ratio.replacingOccurrences(of: ":", with: "x")) { out, p in
                    try await VideoEngine.changeAspectRatio(input: inputURL, output: out, ratio: size, background: background, progress: p)
                    return "Seitenverhältnis \(ratio)"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
        }
    }

    private var thumbnailPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zeitpunkt: \(CoreFormat.duration(thumbTime))").font(.subheadline.monospacedDigit())
            Slider(value: $thumbTime, in: 0...max(duration, 0.1))
            Button("Thumbnail erstellen") {
                let time = thumbTime
                start(.thumbnail, ext: "jpg", suffix: "thumbnail") { out, p in
                    try await VideoEngine.thumbnail(input: inputURL, at: time, output: out)
                    p(1)
                    return "Standbild bei \(CoreFormat.duration(time))"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
        }
    }
}

/// Overlays approximate UI zones of short-video apps (no third-party assets).
struct SafeAreaPreview: View {
    var asset: MediaAsset
    @Binding var platform: String
    @Environment(MediaStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Plattform", selection: $platform) { ForEach(["TikTok", "Reels", "Shorts"], id: \.self) { Text($0).tag($0) } }
                .pickerStyle(.segmented)
            ZStack {
                MediaThumbnailView(asset: asset)
                GeometryReader { proxy in
                    let w = proxy.size.width, h = proxy.size.height
                    let insets = zones
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(Color.red.opacity(0.28)).frame(width: w, height: h * insets.top)
                        Rectangle().fill(Color.red.opacity(0.28)).frame(width: w, height: h * insets.bottom).offset(y: h * (1 - insets.bottom))
                        Rectangle().fill(Color.red.opacity(0.22)).frame(width: w * insets.right, height: h * (1 - insets.top - insets.bottom))
                            .offset(x: w * (1 - insets.right), y: h * insets.top)
                        RoundedRectangle(cornerRadius: 6).strokeBorder(Color.green, style: StrokeStyle(lineWidth: 2, dash: [6]))
                            .frame(width: w * (1 - insets.right) - 8, height: h * (1 - insets.top - insets.bottom))
                            .offset(x: 4, y: h * insets.top)
                    }
                }
            }
            .aspectRatio(9 / 16, contentMode: .fit)
            .frame(maxHeight: 460)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            Text("Rot: von Bedienelementen verdeckte Bereiche (Näherungswerte, je nach Gerät unterschiedlich). Grün: sicherer Bereich für Text und Gesichter.")
                .font(.caption).foregroundStyle(Theme.sub)
        }
    }

    private var zones: (top: CGFloat, bottom: CGFloat, right: CGFloat) {
        switch platform {
        case "Reels": return (0.10, 0.22, 0.15)
        case "Shorts": return (0.08, 0.20, 0.16)
        default: return (0.09, 0.25, 0.15)
        }
    }
}
