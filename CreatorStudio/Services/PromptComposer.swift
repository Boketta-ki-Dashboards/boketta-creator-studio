import Foundation
import SwiftData
import CreatorStudioCore

/// Builds the layered placeholder context (A template → B account → C series → D post → manual)
/// and stores immutable prompt snapshots on posts.
@MainActor
enum PromptComposer {
    static func context(template: PromptTemplate?, account: SocialAccount?, series: ContentSeries?, post: ContentPost?,
                        manual: [String: String] = [:]) -> PromptContext {
        var ctx = PromptContext()
        for variable in template?.customVariables ?? [] {
            ctx.set(variable.defaultValue, for: variable.name, in: .templateDefault)
        }
        if let account {
            let handle = account.handle.isEmpty ? "" : " (\(account.handle))"
            ctx.set(account.displayName + handle, for: BuiltInPlaceholder.account.rawValue, in: .account)
            ctx.set(account.platformName, for: BuiltInPlaceholder.plattform.rawValue, in: .account)
            ctx.set(account.audience, for: BuiltInPlaceholder.zielgruppe.rawValue, in: .account)
            ctx.set(account.language, for: BuiltInPlaceholder.sprache.rawValue, in: .account)
            ctx.set(account.defaultCTA, for: BuiltInPlaceholder.cta.rawValue, in: .account)
            ctx.set(account.designGuidelines, for: BuiltInPlaceholder.designrichtlinien.rawValue, in: .account)
            ctx.set(account.defaultHashtags, for: BuiltInPlaceholder.hashtags.rawValue, in: .account)
        }
        if let series {
            ctx.set(series.name, for: BuiltInPlaceholder.serie.rawValue, in: .series)
            ctx.set(series.audience, for: BuiltInPlaceholder.zielgruppe.rawValue, in: .series)
            ctx.set(series.language, for: BuiltInPlaceholder.sprache.rawValue, in: .series)
            ctx.set(series.defaultCTA, for: BuiltInPlaceholder.cta.rawValue, in: .series)
            ctx.set(series.designGuidelines, for: BuiltInPlaceholder.designrichtlinien.rawValue, in: .series)
            ctx.set(series.videoLengthLabel, for: BuiltInPlaceholder.videolaenge.rawValue, in: .series)
            ctx.set(series.defaultHashtags, for: BuiltInPlaceholder.hashtags.rawValue, in: .series)
            ctx.set(series.format?.name, for: BuiltInPlaceholder.format.rawValue, in: .series)
            ctx.set(series.platform?.displayName, for: BuiltInPlaceholder.plattform.rawValue, in: .series)
        }
        if let post {
            ctx.set(post.topic.isEmpty ? post.title : post.topic, for: BuiltInPlaceholder.thema.rawValue, in: .post)
            ctx.set(post.title, for: BuiltInPlaceholder.titel.rawValue, in: .post)
            ctx.set(post.episodeNumber.map(String.init), for: BuiltInPlaceholder.folge.rawValue, in: .post)
            if let date = post.scheduledAt {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "de_DE")
                formatter.timeZone = post.timeZone
                formatter.dateStyle = .long
                ctx.set(formatter.string(from: date), for: BuiltInPlaceholder.datum.rawValue, in: .post)
            }
            ctx.set(post.sourcesText, for: BuiltInPlaceholder.quellen.rawValue, in: .post)
            ctx.set(post.research, for: BuiltInPlaceholder.recherche.rawValue, in: .post)
            ctx.set(post.format?.name, for: BuiltInPlaceholder.format.rawValue, in: .post)
            ctx.set(post.category?.name, for: BuiltInPlaceholder.kategorie.rawValue, in: .post)
            ctx.set(post.notes, for: BuiltInPlaceholder.notizen.rawValue, in: .post)
            if !post.platformRaw.isEmpty {
                ctx.set(post.platform?.displayName, for: BuiltInPlaceholder.plattform.rawValue, in: .post)
            }
            if !post.hashtags.isEmpty { ctx.set(post.hashtags, for: BuiltInPlaceholder.hashtags.rawValue, in: .post) }
        }
        for (key, value) in manual {
            ctx.set(value, for: key, in: .manual)
        }
        return ctx
    }

    /// Saves the generated prompt permanently on the post (level D). Template edits later never touch it.
    @discardableResult
    static func saveSnapshot(text: String, template: PromptTemplate?, purpose: PromptPurpose, values: [String: ResolvedPromptValue],
                             to post: ContentPost, in context: ModelContext) -> PostPromptSnapshot {
        let snapshot = PostPromptSnapshot(templateID: template?.id, templateTitle: template?.title ?? "Individueller Prompt",
                                          templateVersion: template?.currentVersion ?? 0, purpose: purpose,
                                          resolvedText: text, values: values.mapValues(\.value))
        snapshot.post = post
        context.insert(snapshot)
        if purpose == .master { post.masterPrompt = text }
        template?.usageCount += 1
        if purpose == .master, let promptStatus = firstStatus(.prompt, context), [.idea, .research].contains(post.role) {
            post.status = promptStatus
        }
        post.touch()
        ActivityLog.add(.promptSaved, title: "Prompt gespeichert", detail: snapshot.templateTitle, post: post, in: context)
        return snapshot
    }

    private static func firstStatus(_ role: StatusRole, _ context: ModelContext) -> ProductionStatus? {
        ContentService.firstStatus(role: role, in: context)
    }

    /// Exports templates as portable JSON (no account/series bindings).
    struct TemplateExport: Codable {
        var title: String
        var body: String
        var summary: String
        var categoryName: String
        var purpose: String
        var tags: [String]
        var colorHex: String
        var symbolName: String
        var modelRecommendation: String
        var thinkingRecommendation: String
        var variables: [PromptVariableDefinition]
    }

    static func exportJSON(_ templates: [PromptTemplate]) throws -> Data {
        let items = templates.map {
            TemplateExport(title: $0.title, body: $0.body, summary: $0.summary, categoryName: $0.categoryName, purpose: $0.purposeRaw,
                           tags: $0.tags, colorHex: $0.colorHex, symbolName: $0.symbolName, modelRecommendation: $0.modelRecommendation,
                           thinkingRecommendation: $0.thinkingRecommendation, variables: $0.customVariables)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(items)
    }

    @discardableResult
    static func importJSON(_ data: Data, in context: ModelContext) throws -> Int {
        let items = try JSONDecoder().decode([TemplateExport].self, from: data)
        for item in items {
            let template = PromptTemplate(title: item.title, body: item.body, scope: .library,
                                          purpose: PromptPurpose(rawValue: item.purpose) ?? .other)
            template.summary = item.summary
            template.categoryName = item.categoryName
            template.tags = item.tags
            template.colorHex = item.colorHex
            template.symbolName = item.symbolName
            template.modelRecommendation = item.modelRecommendation
            template.thinkingRecommendation = item.thinkingRecommendation
            template.customVariables = item.variables
            context.insert(template)
            template.commitVersion(note: "Import")
        }
        return items.count
    }

    @discardableResult
    static func duplicate(_ template: PromptTemplate, scope: PromptScope? = nil, account: SocialAccount? = nil,
                          series: ContentSeries? = nil, in context: ModelContext) -> PromptTemplate {
        let copy = PromptTemplate(title: template.title + (scope == nil ? " (Kopie)" : ""), body: template.body,
                                  scope: scope ?? template.scope, purpose: template.purpose)
        copy.summary = template.summary
        copy.categoryName = template.categoryName
        copy.tags = template.tags
        copy.colorHex = template.colorHex
        copy.symbolName = template.symbolName
        copy.modelRecommendation = template.modelRecommendation
        copy.thinkingRecommendation = template.thinkingRecommendation
        copy.customVariables = template.customVariables
        copy.folder = template.folder
        copy.account = account ?? (scope == nil ? template.account : nil)
        copy.series = series ?? (scope == nil ? template.series : nil)
        context.insert(copy)
        copy.commitVersion(note: "Kopie von „\(template.title)“ v\(template.currentVersion)")
        return copy
    }
}
