import SwiftUI
import SwiftData
import UIKit
import CreatorStudioCore

/// Builds a master prompt from a template plus account (B), series (C) and post (D) values.
/// Every value shows its source; manual values only apply to this generation.
struct PromptBuilderView: View {
    var post: ContentPost?
    var initialTemplate: PromptTemplate?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query(sort: \PromptTemplate.title) private var templates: [PromptTemplate]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]
    @Query(sort: \ContentPost.updatedAt, order: .reverse) private var posts: [ContentPost]
    @State private var template: PromptTemplate?
    @State private var account: SocialAccount?
    @State private var series: ContentSeries?
    @State private var targetPost: ContentPost?
    @State private var manual: [String: String] = [:]
    @State private var savedMessage: String?
    @State private var didLoad = false

    private var resolution: PromptResolution {
        guard let template else { return PromptResolution(text: "", values: [:], unresolved: [], placeholders: []) }
        let ctx = PromptComposer.context(template: template, account: account, series: series, post: targetPost, manual: manual)
        return PromptEngine.resolve(template.body, context: ctx)
    }

    /// Series templates (C) first, then account templates (B), then the library (A).
    private var orderedTemplates: [PromptTemplate] {
        let active = templates.filter { !$0.isArchived }
        let c = active.filter { $0.scope == .series && $0.series?.id == series?.id && series != nil }
        let b = active.filter { $0.scope == .account && $0.account?.id == account?.id && account != nil }
        let a = active.filter { $0.scope == .library }
        return c + b + a
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    contextCard
                    templateCard
                    if template != nil {
                        variablesCard
                        previewCard
                    }
                }
                .pageWidth(900)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .bokettaScreen()
            .navigationTitle("Prompt Builder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        targetPost = post
        account = post?.account
        series = post?.series
        if let initialTemplate {
            template = initialTemplate
            if account == nil { account = initialTemplate.account }
            if series == nil { series = initialTemplate.series }
        } else if let series = post?.series, let id = series.defaultPromptTemplateID {
            template = templates.first { $0.id == id }
        }
        if template == nil { template = orderedTemplates.first { $0.purpose == .master } ?? orderedTemplates.first }
    }

    private var contextCard: some View {
        SectionCard("1 · Kontext", symbol: "person.crop.rectangle.stack") {
            Picker("Beitrag / Folge (Ebene D)", selection: Binding(get: { targetPost }, set: { newValue in
                targetPost = newValue
                if let newValue {
                    account = newValue.account ?? account
                    series = newValue.series ?? series
                }
            })) {
                Text("Ohne Beitrag").tag(ContentPost?.none)
                ForEach(posts.filter { !$0.isArchived }.prefix(80)) { Text($0.displayTitle).tag(Optional($0)) }
            }
            Picker("Account (Ebene B)", selection: $account) {
                Text("Kein Account").tag(SocialAccount?.none)
                ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
            }
            Picker("Serie (Ebene C)", selection: $series) {
                Text("Keine Serie").tag(ContentSeries?.none)
                ForEach(seriesList) { Text($0.name).tag(Optional($0)) }
            }
            if let targetPost {
                Text("Thema: \(targetPost.topic.isEmpty ? targetPost.title : targetPost.topic)").font(.caption).foregroundStyle(Theme.sub)
            }
        }
    }

    private var templateCard: some View {
        SectionCard("2 · Vorlage", symbol: "text.quote") {
            if orderedTemplates.isEmpty {
                Text("Keine Vorlagen vorhanden. Lege im Prompt Manager eine Vorlage an.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(orderedTemplates) { item in
                        Button {
                            template = item
                            Haptics.selection()
                        } label: {
                            Chip(title: "\(item.scope.levelLetter) · \(item.title)", symbol: item.purpose.symbolName, isSelected: template?.id == item.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let template {
                if !template.modelRecommendation.isEmpty || !template.thinkingRecommendation.isEmpty {
                    Text("Empfehlung: \([template.modelRecommendation, template.thinkingRecommendation].filter { !$0.isEmpty }.joined(separator: " · "))")
                        .font(.caption).foregroundStyle(Theme.sub)
                }
                Text("Version \(template.currentVersion) · \(template.purpose.displayName)").font(.caption2).foregroundStyle(Theme.micro)
            }
        }
    }

    private var variablesCard: some View {
        let result = resolution
        return SectionCard("3 · Platzhalter", symbol: "curlybraces",
                           subtitle: result.unresolved.isEmpty ? "Alle Platzhalter gefüllt" : "\(result.unresolved.count) noch offen") {
            ForEach(result.placeholders, id: \.self) { name in
                VariableRow(name: name, resolved: result.values[name], manual: Binding(
                    get: { manual[name] ?? "" },
                    set: { manual[name] = $0.isEmpty ? nil : $0 }))
            }
            if result.placeholders.isEmpty { Text("Diese Vorlage enthält keine Platzhalter.").font(.caption).foregroundStyle(Theme.sub) }
        }
    }

    private var previewCard: some View {
        let result = resolution
        return SectionCard("4 · Fertiger Prompt", symbol: "doc.text.magnifyingglass", subtitle: "\(result.text.count) Zeichen") {
            Text(result.text)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
            if !result.unresolved.isEmpty {
                NoticeBanner(text: "Offene Platzhalter bleiben sichtbar: \(result.unresolved.map { "[\($0)]" }.joined(separator: ", "))", symbol: "exclamationmark.triangle")
            }
            HStack {
                CopyButton(text: result.text)
                Button {
                    UIPasteboard.general.string = result.text
                    if let url = URL(string: "https://claude.ai/new") { openURL(url) }
                } label: { Label("Claude", systemImage: "arrow.up.right.square") }
                .buttonStyle(.boketta(.secondary, compact: true))
                Button {
                    UIPasteboard.general.string = result.text
                    if let url = URL(string: "https://chatgpt.com/") { openURL(url) }
                } label: { Label("ChatGPT", systemImage: "arrow.up.right.square") }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            Text("Claude/ChatGPT öffnen kopiert den Prompt vorher in die Zwischenablage – dort einfach einfügen.").font(.caption2).foregroundStyle(Theme.micro)
            if let targetPost {
                Button {
                    PromptComposer.saveSnapshot(text: result.text, template: template, purpose: template?.purpose ?? .master,
                                                values: result.values, to: targetPost, in: context)
                    try? context.save()
                    savedMessage = "Dauerhaft bei „\(targetPost.displayTitle)“ gespeichert (Snapshot, Vorlage v\(template?.currentVersion ?? 0))."
                    Haptics.success()
                } label: {
                    Label("Beim Beitrag speichern", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.boketta(.primary, fullWidth: true))
            } else {
                Text("Wähle oben einen Beitrag, um den Prompt dauerhaft zu speichern.").font(.caption).foregroundStyle(Theme.sub)
            }
            if let savedMessage { NoticeBanner(text: savedMessage, symbol: "checkmark.circle") }
        }
    }
}

struct VariableRow: View {
    var name: String
    var resolved: ResolvedPromptValue?
    @Binding var manual: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("[\(name)]").font(.caption.monospaced().weight(.bold)).foregroundStyle(Theme.ink)
                Spacer()
                if let resolved {
                    Badge(text: resolved.source.displayName, color: resolved.source == .manual ? Theme.info : Theme.mint)
                } else {
                    Badge(text: "Offen", color: Theme.warning)
                }
            }
            if let resolved, resolved.source != .manual {
                Text(resolved.value).font(.caption).foregroundStyle(Theme.sub).lineLimit(3)
            }
            TextField(resolved == nil ? "Wert eingeben" : "Manuell überschreiben (nur für diesen Prompt)", text: $manual, axis: .vertical)
                .font(.subheadline)
                .bokettaField()
            if let explanation = BuiltInPlaceholder(rawValue: name)?.explanation {
                Text(explanation).font(.caption2).foregroundStyle(Theme.micro)
            }
        }
        .padding(.vertical, 4)
    }
}
