import Foundation

/// Where a resolved placeholder value came from. Higher `priority` wins.
/// The layers mirror the four prompt levels of Creator Studio:
/// template defaults (A), account defaults (B), series defaults (C) and the
/// individual values of one post / episode (D). `manual` are values typed into
/// the Prompt Builder for this single generation.
public enum PromptValueSource: String, Codable, CaseIterable, Sendable, Comparable {
    case templateDefault
    case account
    case series
    case post
    case manual

    public var priority: Int {
        switch self {
        case .templateDefault: return 0
        case .account: return 1
        case .series: return 2
        case .post: return 3
        case .manual: return 4
        }
    }

    public var displayName: String {
        switch self {
        case .templateDefault: return "Vorlage"
        case .account: return "Account"
        case .series: return "Serie"
        case .post: return "Beitrag"
        case .manual: return "Manuell"
        }
    }

    public static func < (lhs: PromptValueSource, rhs: PromptValueSource) -> Bool {
        lhs.priority < rhs.priority
    }
}

public struct ResolvedPromptValue: Codable, Equatable, Sendable {
    public var value: String
    public var source: PromptValueSource

    public init(value: String, source: PromptValueSource) {
        self.value = value
        self.source = source
    }
}

/// Layered set of placeholder values. Each layer is kept separately so the UI
/// can show which level supplied a value and nothing is silently overwritten.
public struct PromptContext: Codable, Equatable, Sendable {
    public private(set) var layers: [PromptValueSource: [String: String]]

    public init(layers: [PromptValueSource: [String: String]] = [:]) {
        self.layers = [:]
        for (source, values) in layers {
            for (key, value) in values { set(value, for: key, in: source) }
        }
    }

    public mutating func set(_ value: String?, for name: String, in source: PromptValueSource) {
        let key = PromptEngine.normalize(name)
        var layer = layers[source] ?? [:]
        if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            layer[key] = value
        } else {
            layer.removeValue(forKey: key)
        }
        layers[source] = layer
    }

    public func value(for name: String, in source: PromptValueSource) -> String? {
        layers[source]?[PromptEngine.normalize(name)]
    }

    /// Highest-priority non-empty value for a placeholder.
    public func resolvedValue(for name: String) -> ResolvedPromptValue? {
        let key = PromptEngine.normalize(name)
        for source in PromptValueSource.allCases.sorted(by: >) {
            if let value = layers[source]?[key] {
                return ResolvedPromptValue(value: value, source: source)
            }
        }
        return nil
    }

    /// All candidate values for a placeholder, highest priority first.
    public func candidates(for name: String) -> [ResolvedPromptValue] {
        let key = PromptEngine.normalize(name)
        return PromptValueSource.allCases.sorted(by: >).compactMap { source in
            layers[source]?[key].map { ResolvedPromptValue(value: $0, source: source) }
        }
    }
}

public struct PromptResolution: Equatable, Sendable {
    public var text: String
    public var values: [String: ResolvedPromptValue]
    public var unresolved: [String]
    public var placeholders: [String]

    public var isComplete: Bool { unresolved.isEmpty }

    public init(text: String, values: [String: ResolvedPromptValue], unresolved: [String], placeholders: [String]) {
        self.text = text
        self.values = values
        self.unresolved = unresolved
        self.placeholders = placeholders
    }
}

/// Built-in placeholder names with German descriptions.
public enum BuiltInPlaceholder: String, CaseIterable, Sendable {
    case thema = "THEMA"
    case titel = "TITEL"
    case account = "ACCOUNT"
    case plattform = "PLATTFORM"
    case serie = "SERIE"
    case folge = "FOLGE"
    case datum = "DATUM"
    case zielgruppe = "ZIELGRUPPE"
    case quellen = "QUELLEN"
    case recherche = "RECHERCHE"
    case videolaenge = "VIDEOLÄNGE"
    case sprache = "SPRACHE"
    case cta = "CTA"
    case designrichtlinien = "DESIGNRICHTLINIEN"
    case format = "FORMAT"
    case kategorie = "KATEGORIE"
    case hashtags = "HASHTAGS"
    case notizen = "NOTIZEN"

    public var explanation: String {
        switch self {
        case .thema: return "Thema des Beitrags"
        case .titel: return "Arbeitstitel des Beitrags"
        case .account: return "Anzeigename und Benutzername des Accounts"
        case .plattform: return "Zielplattform"
        case .serie: return "Name der Content-Serie"
        case .folge: return "Fortlaufende Folgennummer"
        case .datum: return "Geplantes Uploaddatum"
        case .zielgruppe: return "Zielgruppe aus Account oder Serie"
        case .quellen: return "Quellen und URLs des Beitrags"
        case .recherche: return "Recherchenotizen des Beitrags"
        case .videolaenge: return "Standard-Videolänge der Serie"
        case .sprache: return "Sprache aus Account oder Serie"
        case .cta: return "Call-to-Action aus Account oder Serie"
        case .designrichtlinien: return "Designrichtlinien aus Account oder Serie"
        case .format: return "Content-Format"
        case .kategorie: return "Content-Kategorie"
        case .hashtags: return "Standard-Hashtags"
        case .notizen: return "Notizen des Beitrags"
        }
    }
}

public enum PromptEngine {
    /// Placeholder syntax: `[NAME]` with upper-case letters (incl. umlauts), digits, `_` and `-`.
    static let pattern = "\\[([A-ZÄÖÜẞ][A-ZÄÖÜẞ0-9_\\-]{0,47})\\]"

    private static let regex: NSRegularExpression = {
        // The pattern is a compile-time constant; failure would be a programming error.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: [])
    }()

    public static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: CharacterSet(charactersIn: "[] \n\t")).uppercased()
    }

    /// Unique placeholder names in order of first appearance.
    public static func placeholders(in template: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let ns = template as NSString
        for match in regex.matches(in: template, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: match.range(at: 1))
            if seen.insert(name).inserted { result.append(name) }
        }
        return result
    }

    /// Replaces all placeholders that have a value. Unresolved placeholders stay
    /// visible in the text (e.g. `[THEMA]`) so nothing is silently dropped.
    public static func resolve(_ template: String, context: PromptContext) -> PromptResolution {
        let names = placeholders(in: template)
        var values: [String: ResolvedPromptValue] = [:]
        var unresolved: [String] = []
        for name in names {
            if let resolved = context.resolvedValue(for: name) {
                values[name] = resolved
            } else {
                unresolved.append(name)
            }
        }
        let ns = template as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: template, range: NSRange(location: 0, length: ns.length)) {
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let name = ns.substring(with: match.range(at: 1))
            if let value = values[name]?.value {
                output += value
            } else {
                output += ns.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return PromptResolution(text: output, values: values, unresolved: unresolved, placeholders: names)
    }
}
