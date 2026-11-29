import Foundation
import SwiftData
import CreatorStudioCore

@Model
final class PromptFolder {
    var id: UUID = UUID()
    var name: String = ""
    var colorHex: String = "#00674F"
    var symbolName: String = "folder"
    var sortIndex: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \PromptTemplate.folder) var templates: [PromptTemplate]? = []

    init(name: String, colorHex: String = "#00674F", symbolName: String = "folder", sortIndex: Int = 0) {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.symbolName = symbolName
        self.sortIndex = sortIndex
    }
}

/// Reusable prompt template. `scopeRaw` distinguishes library (A), account (B) and series (C)
/// templates. Edits create `PromptVersion` entries; posts keep their own `PostPromptSnapshot`.
@Model
final class PromptTemplate {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var summary: String = ""
    var categoryName: String = ""
    var purposeRaw: String = PromptPurpose.master.rawValue
    var scopeRaw: String = PromptScope.library.rawValue
    var tags: [String] = []
    var colorHex: String = "#00674F"
    var symbolName: String = "text.quote"
    var isFavorite: Bool = false
    var isArchived: Bool = false
    var modelRecommendation: String = ""
    var thinkingRecommendation: String = ""
    var variablesData: Data = Data()
    var currentVersion: Int = 1
    var usageCount: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    // Schema V2 (0.3): simple library – optional format/category, sample flag.
    var isSample: Bool = false
    var formatID: UUID?
    var categoryID: UUID?

    var folder: PromptFolder?
    var account: SocialAccount?
    var series: ContentSeries?

    @Relationship(deleteRule: .cascade, inverse: \PromptVersion.template) var versions: [PromptVersion]? = []

    init(title: String, body: String, scope: PromptScope = .library, purpose: PromptPurpose = .master) {
        self.id = UUID()
        self.title = title
        self.body = body
        self.scopeRaw = scope.rawValue
        self.purposeRaw = purpose.rawValue
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var scope: PromptScope {
        get { PromptScope(rawValue: scopeRaw) ?? .library }
        set { scopeRaw = newValue.rawValue }
    }

    var purpose: PromptPurpose {
        get { PromptPurpose(rawValue: purposeRaw) ?? .other }
        set { purposeRaw = newValue.rawValue }
    }

    var customVariables: [PromptVariableDefinition] {
        get { JSONCoding.decode([PromptVariableDefinition].self, from: variablesData, default: []) }
        set { variablesData = JSONCoding.encode(newValue) }
    }

    var placeholders: [String] { PromptEngine.placeholders(in: body) }

    var sortedVersions: [PromptVersion] {
        (versions ?? []).sorted { $0.versionNumber > $1.versionNumber }
    }

    /// Stores the current body as a new immutable version (if it changed).
    @discardableResult
    func commitVersion(note: String = "") -> PromptVersion? {
        if let latest = sortedVersions.first, latest.body == body { return nil }
        let number = (sortedVersions.first?.versionNumber ?? 0) + 1
        let version = PromptVersion(versionNumber: number, body: body, note: note)
        version.template = self
        if versions == nil { versions = [] }
        versions?.append(version)
        currentVersion = number
        updatedAt = Date()
        return version
    }
}

@Model
final class PromptVersion {
    var id: UUID = UUID()
    var versionNumber: Int = 1
    var body: String = ""
    var note: String = ""
    var createdAt: Date = Date()
    var template: PromptTemplate?

    init(versionNumber: Int, body: String, note: String = "") {
        self.id = UUID()
        self.versionNumber = versionNumber
        self.body = body
        self.note = note
        self.createdAt = Date()
    }
}

/// Level D: the prompt actually used for one post / episode. Immutable copy of the
/// resolved text, so later template changes never alter older posts.
@Model
final class PostPromptSnapshot {
    var id: UUID = UUID()
    var templateID: UUID?
    var templateTitle: String = ""
    var templateVersion: Int = 0
    var purposeRaw: String = PromptPurpose.master.rawValue
    var resolvedText: String = ""
    var valuesData: Data = Data()
    var createdAt: Date = Date()
    var post: ContentPost?

    init(templateID: UUID?, templateTitle: String, templateVersion: Int, purpose: PromptPurpose, resolvedText: String,
         values: [String: String]) {
        self.id = UUID()
        self.templateID = templateID
        self.templateTitle = templateTitle
        self.templateVersion = templateVersion
        self.purposeRaw = purpose.rawValue
        self.resolvedText = resolvedText
        self.valuesData = JSONCoding.encode(values)
        self.createdAt = Date()
    }

    var purpose: PromptPurpose { PromptPurpose(rawValue: purposeRaw) ?? .other }
    var values: [String: String] { JSONCoding.decode([String: String].self, from: valuesData, default: [:]) }
}
