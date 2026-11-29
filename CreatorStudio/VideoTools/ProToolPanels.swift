import SwiftUI
import SwiftData
import AVFoundation
import UIKit
import CreatorStudioCore

typealias ProToolStart = (MediaOperationKind, String, String, @escaping (URL, @escaping ProgressHandler) async throws -> String?) -> Void

/// Frame at a given time, decoded off the main thread for previews.
struct VideoFramePreview: View {
    var url: URL
    var time: Double
    var overlays: [(id: Int, rect: CGRect, color: Color, label: String)]
    var onTap: ((CGPoint) -> Void)?
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    ProgressView()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay {
                if let image {
                    let fitted = AVMakeRect(aspectRatio: image.size, insideRect: CGRect(origin: .zero, size: proxy.size))
                    ForEach(overlays, id: \.id) { overlay in
                        // Vision rects: origin bottom-left → flip for SwiftUI.
                        let rect = CGRect(x: fitted.minX + overlay.rect.minX * fitted.width,
                                          y: fitted.minY + (1 - overlay.rect.maxY) * fitted.height,
                                          width: overlay.rect.width * fitted.width, height: overlay.rect.height * fitted.height)
                        RoundedRectangle(cornerRadius: 6).strokeBorder(overlay.color, lineWidth: 2)
                            .frame(width: rect.width, height: rect.height)
                            .overlay(alignment: .topLeading) {
                                Text(overlay.label).font(.caption2.bold()).foregroundStyle(.white).padding(3).background(overlay.color)
                            }
                            .position(x: rect.midX, y: rect.midY)
                    }
                    if let onTap {
                        Color.clear.contentShape(Rectangle()).onTapGesture { location in
                            guard fitted.contains(location) else { return }
                            onTap(CGPoint(x: (location.x - fitted.minX) / fitted.width, y: 1 - (location.y - fitted.minY) / fitted.height))
                        }
                    }
                }
            }
        }
        .task(id: "\(url.path)-\(Int(time * 10))") {
            let source = url, at = time
            image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 900, height: 900)
                guard let frame = try? await generator.image(at: CMTime(seconds: at, preferredTimescale: 600)).image else { return nil }
                return UIImage(cgImage: frame)
            }.value
        }
    }
}

// MARK: - Faces

struct FaceAnonymizerPanel: View {
    var asset: MediaAsset
    var start: ProToolStart
    @Environment(MediaStore.self) private var store
    @State private var tracks: [FaceAnonymizer.FaceTrack] = []
    @State private var analyzing = false
    @State private var progress = 0.0
    @State private var analyzed = false
    @State private var options = FaceAnonymizer.Options()
    @State private var previewTime = 0.0
    @State private var errorText: String?

    private var duration: Double { asset.durationSeconds ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Erkennung und Verpixelung laufen vollständig auf diesem Gerät. Es werden keine Gesichtsbilder oder biometrischen Merkmale gespeichert – nur Rechtecke für den Export.")
                .font(.caption).foregroundStyle(Theme.sub)
            VideoFramePreview(url: store.url(for: asset), time: previewTime, overlays: overlays) { point in
                // Manual correction: tap to add a region (e.g. a missed face).
                options.manualRegions.append(CGRect(x: point.x - 0.08, y: point.y - 0.06, width: 0.16, height: 0.12))
            }
            .frame(height: 260)
            .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
            if duration > 0 {
                Slider(value: $previewTime, in: 0...max(duration - 0.05, 0.1)) { Text("Zeitpunkt") }
                Text("Vorschau bei \(CoreFormat.duration(previewTime)) · Tippe ins Bild, um einen Bereich manuell hinzuzufügen")
                    .font(.caption2).foregroundStyle(Theme.micro)
            }
            if analyzing {
                ProgressView(value: progress) { Text("Analysiere Gesichter …").font(.caption) }
            } else {
                Button(analyzed ? "Erneut analysieren" : "Gesichter erkennen") { Task { await analyze() } }
                    .buttonStyle(.boketta(analyzed ? .secondary : .primary, fullWidth: true))
            }
            if analyzed {
                Text(tracks.isEmpty ? "Keine Gesichter erkannt – bei Bedarf Bereiche manuell hinzufügen." : "\(tracks.count) Gesicht(er) erkannt. Antippen zum Ausnehmen:")
                    .font(.footnote.weight(.semibold)).foregroundStyle(tracks.isEmpty ? Theme.warning : Theme.ink)
                FlowLayout(spacing: 6) {
                    ForEach(tracks) { track in
                        let excluded = options.excludedTrackIDs.contains(track.id)
                        Button {
                            if excluded { options.excludedTrackIDs.remove(track.id) } else { options.excludedTrackIDs.insert(track.id) }
                            previewTime = track.firstTime
                        } label: {
                            Chip(title: "Gesicht \(track.id) · \(CoreFormat.duration(track.firstTime))–\(CoreFormat.duration(track.lastTime))",
                                 symbol: excluded ? "eye" : "face.dashed", isSelected: !excluded)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if !options.manualRegions.isEmpty {
                HStack {
                    Text("\(options.manualRegions.count) manuelle(r) Bereich(e)").font(.caption)
                    Spacer()
                    Button("Entfernen") { options.manualRegions.removeAll() }.font(.caption)
                }
            }
            Picker("Modus", selection: $options.mode) {
                ForEach(FaceAnonymizer.Mode.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            VStack(alignment: .leading) {
                Text("Stärke: \(Int(options.strength * 100)) %").font(.caption)
                Slider(value: $options.strength, in: 0.1...1)
            }
            Text("Hinweis: Automatische Erkennung kann Gesichter übersehen (Profil, sehr klein, verdeckt). Prüfe das Ergebnis vor dem Veröffentlichen gründlich.")
                .font(.caption2).foregroundStyle(Theme.warning)
            Button("Anonymisiertes Video exportieren") {
                let input = store.url(for: asset), tracks = tracks, options = options
                start(.anonymize, "mp4", "anonymisiert") { output, progress in
                    try await FaceAnonymizer.export(input: input, output: output, tracks: tracks, options: options, progress: progress)
                    let active = tracks.filter { !options.excludedTrackIDs.contains($0.id) }.count
                    return "\(active) Gesicht(er) + \(options.manualRegions.count) manuelle Bereiche · \(options.mode.displayName)"
                }
            }
            .buttonStyle(.boketta(.primary, fullWidth: true))
            .disabled(!analyzed && options.manualRegions.isEmpty)
            if let errorText { ErrorBanner(message: errorText) }
        }
    }

    private var overlays: [(id: Int, rect: CGRect, color: Color, label: String)] {
        var result: [(id: Int, rect: CGRect, color: Color, label: String)] = []
        for track in tracks {
            if let rect = track.rect(at: previewTime, tolerance: 0.3) {
                let excluded = options.excludedTrackIDs.contains(track.id)
                result.append((track.id, rect, excluded ? .gray : Theme.mint, excluded ? "\(track.id) aus" : "\(track.id)"))
            }
        }
        for (index, rect) in options.manualRegions.enumerated() {
            result.append((10_000 + index, rect, Theme.warning, "M\(index + 1)"))
        }
        return result
    }

    private func analyze() async {
        analyzing = true
        errorText = nil
        defer { analyzing = false }
        do {
            tracks = try await FaceAnonymizer.analyze(store.url(for: asset)) { value in Task { @MainActor in progress = value } }
            analyzed = true
            if let first = tracks.first { previewTime = first.firstTime }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - Stabilisation

struct StabilizerPanel: View {
    var asset: MediaAsset
    var start: ProToolStart
    @Environment(MediaStore.self) private var store
    @State private var analysis: VideoStabilizer.Analysis?
    @State private var analyzing = false
    @State private var progress = 0.0
    @State private var strength = 0.6
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Glättet Wackler in vorhandenen Videos: Die Kamerabewegung wird Bild für Bild gemessen (Apple Vision), geglättet und mit leichtem Zoom ausgeglichen. Das ist keine Aufnahme-Stabilisierung der Kamera.")
                .font(.caption).foregroundStyle(Theme.sub)
            if analyzing {
                ProgressView(value: progress) { Text("Analysiere Bewegung …").font(.caption) }
            } else {
                Button(analysis == nil ? "Bewegung analysieren" : "Erneut analysieren") { Task { await analyze() } }
                    .buttonStyle(.boketta(analysis == nil ? .primary : .secondary, fullWidth: true))
            }
            if let analysis {
                let parameters = StabilizationMath.parameters(strength: strength, fps: analysis.fps, width: analysis.size.width, height: analysis.size.height)
                let after = estimatedJitter(analysis, parameters: parameters)
                let zoom = StabilizationMath.cropScale(maxShift: parameters.maxShift, width: analysis.size.width, height: analysis.size.height)
                HStack(spacing: 10) {
                    StatTile(value: String(format: "%.1f px", analysis.jitter), label: "Vorher (Ø Bewegung/Bild)")
                    StatTile(value: String(format: "%.1f px", after), label: "Nachher (berechnet)")
                }
                Text("\(analysis.deltas.count + 1) Bilder analysiert · Bildbeschnitt durch Zoom: \(Int((zoom - 1) * 100)) %")
                    .font(.caption).foregroundStyle(Theme.sub)
                VStack(alignment: .leading) {
                    Text("Stärke: \(Int(strength * 100)) % (mehr Glättung = mehr Beschnitt)").font(.caption)
                    Slider(value: $strength, in: 0.1...1)
                }
                Button("Stabilisiertes Video exportieren") {
                    let input = store.url(for: asset), analysis = analysis, strength = strength
                    start(.stabilize, "mp4", "stabilisiert") { output, progress in
                        try await VideoStabilizer.export(input: input, output: output, analysis: analysis, strength: strength, progress: progress)
                        return String(format: "Stärke %d %% · Ø Bewegung vorher %.1f px/Bild", Int(strength * 100), analysis.jitter)
                    }
                }
                .buttonStyle(.boketta(.primary, fullWidth: true))
                Text("Vergleich: Original und Ergebnis liegen danach nebeneinander in der Medienbibliothek.").font(.caption2).foregroundStyle(Theme.micro)
            }
            if let errorText { ErrorBanner(message: errorText) }
        }
    }

    private func estimatedJitter(_ analysis: VideoStabilizer.Analysis, parameters: (radius: Int, maxShift: MotionVector)) -> Double {
        let path = StabilizationMath.path(from: analysis.deltas)
        let smoothed = StabilizationMath.smooth(path, radius: parameters.radius)
        let corrections = StabilizationMath.corrections(path: path, smoothed: smoothed, maxShift: parameters.maxShift)
        let corrected = zip(path, corrections).map { MotionVector(dx: $0.dx + $1.dx, dy: $0.dy + $1.dy) }
        let deltas = zip(corrected.dropFirst(), corrected).map { MotionVector(dx: $0.dx - $1.dx, dy: $0.dy - $1.dy) }
        return StabilizationMath.jitter(deltas)
    }

    private func analyze() async {
        analyzing = true
        errorText = nil
        defer { analyzing = false }
        do {
            analysis = try await VideoStabilizer.analyze(store.url(for: asset)) { value in Task { @MainActor in progress = value } }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - Transcript & subtitles

struct SubtitlePanel: View {
    var asset: MediaAsset
    var start: ProToolStart
    @Environment(MediaStore.self) private var store
    @Environment(\.modelContext) private var context
    @State private var localeID = Locale.current.language.languageCode?.identifier == "en" ? "en-US" : "de-DE"
    @State private var cues: [SubtitleCue] = []
    @State private var working = false
    @State private var onDevice: Bool?
    @State private var errorText: String?
    @State private var shareURL: URL?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let locales = TranscriptionService.availableLocales()
            Picker("Sprache", selection: $localeID) {
                ForEach(locales.isEmpty ? [Locale(identifier: "de-DE")] : locales, id: \.identifier) { locale in
                    Text(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier).tag(locale.identifier)
                }
            }
            Button(working ? "Erkenne Sprache …" : (cues.isEmpty ? "Transkribieren" : "Neu transkribieren")) { Task { await transcribe() } }
                .buttonStyle(.boketta(cues.isEmpty ? .primary : .secondary, fullWidth: true))
                .disabled(working)
            if working { ProgressView().frame(maxWidth: .infinity) }
            if let onDevice {
                Label(onDevice ? "Auf dem Gerät erkannt (privat, ohne Längenbegrenzung)" : "Über Apples Server erkannt (ca. 1 Minute pro Anfrage)",
                      systemImage: onDevice ? "lock.iphone" : "icloud")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
            if !cues.isEmpty {
                HStack(spacing: 8) {
                    CopyButton(text: SubtitleBuilder.plainText(cues), label: "Text kopieren")
                    Button("SRT") { export(SubtitleBuilder.srt(cues), ext: "srt") }.buttonStyle(.boketta(.secondary, compact: true))
                    Button("VTT") { export(SubtitleBuilder.vtt(cues), ext: "vtt") }.buttonStyle(.boketta(.secondary, compact: true))
                }
                if let post = asset.post {
                    Button("Als Sprechertext in „\(post.displayTitle)“ übernehmen") {
                        post.voiceoverText = SubtitleBuilder.plainText(cues)
                        post.touch()
                        try? context.save()
                        message = "Sprechertext übernommen."
                    }
                    .font(.footnote)
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach($cues) { $cue in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(SubtitleBuilder.timestamp(cue.start, separator: ",").prefix(8))").font(.caption2.monospacedDigit()).foregroundStyle(Theme.micro)
                                .frame(width: 62, alignment: .leading)
                            TextField("Untertitel", text: $cue.text, axis: .vertical).font(.footnote).lineLimit(1...3)
                        }
                    }
                }
                .padding(10)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
                Button("Untertitel ins Video einbrennen") {
                    let input = store.url(for: asset), cues = cues
                    start(.subtitles, "mp4", "untertitel") { output, progress in
                        try await SubtitleBurner.export(input: input, output: output, cues: cues, progress: progress)
                        return "\(cues.count) Untertitel eingebrannt"
                    }
                }
                .buttonStyle(.boketta(.primary, fullWidth: true))
            }
            if let message { NoticeBanner(text: message, symbol: "checkmark.circle") }
            if let errorText { ErrorBanner(message: errorText) }
        }
        .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { shareURL = $0?.url })) { ShareSheet(items: [$0.url]) }
    }

    private func transcribe() async {
        working = true
        errorText = nil
        defer { working = false }
        do {
            let result = try await TranscriptionService.transcribe(video: store.url(for: asset), locale: Locale(identifier: localeID),
                                                                   workDirectory: FileManager.default.temporaryDirectory)
            cues = SubtitleBuilder.cues(from: result.words)
            onDevice = result.onDevice
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func export(_ text: String, ext: String) {
        let stem = (asset.fileName as NSString).deletingPathExtension
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(stem).\(ext)")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            shareURL = url
        } catch {
            errorText = error.localizedDescription
        }
    }
}
