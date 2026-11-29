import SwiftUI
import SwiftData
import CreatorStudioCore

// MARK: - AI disclosure

struct AIDisclosureCard: View {
    @Bindable var model: PostEditorModel
    var accounts: [SocialAccount]
    var formats: [ContentFormat]

    private var inherited: AIDisclosure {
        let account = accounts.first { $0.id == model.accountID }
        let format = formats.first { $0.id == model.formatID }
        return AIDisclosure.resolve(post: .unset, series: model.post?.series?.defaultAIDisclosure, format: format?.defaultAIDisclosure,
                                    account: account?.defaultAIDisclosure)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("KI-Kennzeichnung", systemImage: "sparkles").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                if model.aiDisclosure == .unset, inherited != .unset {
                    Badge(text: "Standard: \(inherited.shortName)", symbol: "arrow.down.circle", color: Theme.info)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(AIDisclosure.allCases, id: \.self) { value in
                        Button {
                            Haptics.selection()
                            model.aiDisclosure = value
                        } label: {
                            Chip(title: value.displayName, symbol: value.symbolName, isSelected: model.aiDisclosure == value)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            let effective = model.aiDisclosure == .unset ? inherited : model.aiDisclosure
            if effective.requiresPlatformLabel {
                Text("Beim Veröffentlichen in TikTok die KI-Kennzeichnung („KI-generierter Inhalt“) aktivieren – Creator Studio erinnert dich im Upload-Assistenten daran.")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
        }
        .glassCard()
    }
}

// MARK: - Upload preferences

struct UploadPreferencesCard: View {
    @Bindable var model: PostEditorModel
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Lokale Wünsche für die Veröffentlichung. Sie werden im Upload-Assistenten als Checkliste angezeigt – Creator Studio kann nicht nachweisen, dass TikTok sie übernimmt.")
                    .font(.caption).foregroundStyle(Theme.sub)
                Picker("Sichtbarkeit", selection: Binding(get: { model.preferences.visibility }, set: { model.preferences.visibility = $0 })) {
                    Text("Nicht festgelegt").tag(PublishPreferences.Visibility?.none)
                    ForEach(PublishPreferences.Visibility.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                }
                triState("Kommentare", value: Binding(get: { model.preferences.allowComments }, set: { model.preferences.allowComments = $0 }))
                triState("Duett", value: Binding(get: { model.preferences.allowDuet }, set: { model.preferences.allowDuet = $0 }))
                triState("Stitch", value: Binding(get: { model.preferences.allowStitch }, set: { model.preferences.allowStitch = $0 }))
                TextField("Musik / Sound (optional)", text: Binding(get: { model.preferences.sound }, set: { model.preferences.sound = $0 }))
                    .bokettaField()
                TextField("Veröffentlichungsnotizen (optional)", text: Binding(get: { model.preferences.notes }, set: { model.preferences.notes = $0 }), axis: .vertical)
                    .lineLimit(2...5)
                    .bokettaField()
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Label("Upload-Einstellungen", systemImage: "slider.horizontal.3").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                if !model.preferences.isEmpty { Badge(text: "\(model.preferences.summaryLines.count) festgelegt", color: Theme.mint) }
            }
        }
        .tint(Theme.mint)
        .glassCard()
    }

    private func triState(_ title: String, value: Binding<Bool?>) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(Theme.ink)
            Spacer()
            Picker(title, selection: value) {
                Text("Offen").tag(Bool?.none)
                Text("Erlaubt").tag(Bool?.some(true))
                Text("Aus").tag(Bool?.some(false))
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
        }
    }
}

// MARK: - More options (collapsed by default, nothing removed)

struct MoreOptionsCard: View {
    @Bindable var model: PostEditorModel
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]
    @State private var expanded = false
    @State private var showsVoiceoverFullscreen = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Menu {
                        Picker("Kategorie", selection: $model.categoryID) {
                            Text("Keine Kategorie").tag(UUID?.none)
                            ForEach(categories.filter { !$0.isArchived }) { Label($0.name, systemImage: $0.symbolName).tag(Optional($0.id)) }
                        }
                    } label: {
                        let category = categories.first { $0.id == model.categoryID }
                        Chip(title: category?.name ?? "Kategorie", symbol: category?.symbolName ?? "tag", colorHex: category?.colorHex)
                    }
                    Menu {
                        Picker("Serie", selection: $model.seriesID) {
                            Text("Keine Serie").tag(UUID?.none)
                            ForEach(seriesList.filter { !$0.isArchived }) { Text($0.name).tag(Optional($0.id)) }
                        }
                    } label: {
                        let series = seriesList.first { $0.id == model.seriesID }
                        Chip(title: series?.name ?? "Serie", symbol: "square.stack.3d.up", colorHex: series?.colorHex)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Sprechertext").font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
                        Spacer()
                        CopyButton(text: model.voiceover, label: "Sprechertext kopieren", compact: true)
                        Button { showsVoiceoverFullscreen = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                            .buttonStyle(.boketta(.secondary, compact: true)).accessibilityLabel("Vollbild")
                    }
                    TextEditor(text: $model.voiceover).frame(minHeight: 90).scrollContentBackground(.hidden).bokettaField()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Notizen").font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
                    TextEditor(text: $model.notes).frame(minHeight: 70).scrollContentBackground(.hidden).bokettaField()
                }
                Text("Recherche, Quellen, Checkliste, Priorität, Statistiken und Änderungsverlauf: Menü ⋯ → „Alle Details & Verlauf“.")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
            .padding(.top, 8)
        } label: {
            Label("Weitere Optionen", systemImage: "ellipsis.rectangle").font(.headline).foregroundStyle(Theme.ink)
        }
        .tint(Theme.mint)
        .glassCard()
        .fullScreenCover(isPresented: $showsVoiceoverFullscreen) {
            FullscreenTextEditor(title: "Sprechertext", text: $model.voiceover, limit: nil)
        }
    }
}

// MARK: - Progress

struct ProgressOverviewCard: View {
    @Bindable var model: PostEditorModel

    var body: some View {
        let completeness = model.completeness
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Produktionsstand", systemImage: "checklist").font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Text(completeness.isUploadReady ? "Uploadbereit" : "\(Int(completeness.progress * 100)) %")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(completeness.isUploadReady ? Theme.success : Theme.sub)
            }
            BokettaProgressBar(value: completeness.progress, tint: completeness.isUploadReady ? Theme.success : Theme.mint)
            CompletenessChips(completeness: completeness)
        }
        .glassCard()
    }
}

/// "Prompt ✓ · 8 Bilder · Caption ✓ · Geplant · KI" – reused in lists and the upload assistant.
struct CompletenessChips: View {
    var completeness: PostCompleteness

    var body: some View {
        FlowLayout(spacing: 6) {
            item("Prompt", ok: completeness.hasPrompt, symbol: "text.quote")
            item(completeness.hasMedia ? "\(completeness.mediaCount) Medien" : "Medien", ok: completeness.hasMedia, symbol: "photo.stack")
            item("Caption", ok: completeness.hasCaption, symbol: "text.bubble")
            item(completeness.isScheduled ? "Geplant" : "Kein Termin", ok: completeness.isScheduled, symbol: "calendar")
            item(completeness.aiDisclosure == .unset ? "KI offen" : completeness.aiDisclosure.shortName, ok: completeness.aiDisclosure != .unset, symbol: "sparkles")
        }
    }

    private func item(_ title: String, ok: Bool, symbol: String) -> some View {
        Badge(text: title, symbol: ok ? "checkmark.circle.fill" : symbol, color: ok ? Theme.success : Theme.sub)
    }
}

/// Simple wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
