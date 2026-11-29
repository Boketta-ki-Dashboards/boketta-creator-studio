import Foundation

/// Character statistics for captions. `characters` counts grapheme clusters
/// (what users perceive as characters) including spaces, hashtags and line
/// breaks – the measure platforms use for their caption limits.
public struct CaptionStatistics: Equatable, Sendable {
    public var characters: Int
    public var charactersWithoutSpaces: Int
    public var utf16Units: Int
    public var words: Int
    public var lineBreaks: Int
    public var hashtags: [String]
    public var mentions: [String]

    public var hashtagCount: Int { hashtags.count }
}

public enum CaptionLimitState: Equatable, Sendable {
    case ok(remaining: Int)
    case nearLimit(remaining: Int)
    case exceeded(by: Int)

    public var isExceeded: Bool {
        if case .exceeded = self { return true }
        return false
    }
}

public enum CaptionAnalyzer {
    private static let hashtagRegex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}_])#([\\p{L}\\p{N}_]+)", options: [])
    private static let mentionRegex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}_])@([\\p{L}\\p{N}_.]+)", options: [])

    /// Normalises Windows / old Mac line endings so a line break counts once.
    public static func normalizeLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    public static func analyze(_ raw: String) -> CaptionStatistics {
        let text = normalizeLineEndings(raw)
        let characters = text.count
        let withoutSpaces = text.filter { !$0.isWhitespace }.count
        let lineBreaks = text.filter { $0 == "\n" }.count
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        return CaptionStatistics(
            characters: characters,
            charactersWithoutSpaces: withoutSpaces,
            utf16Units: text.utf16.count,
            words: words,
            lineBreaks: lineBreaks,
            hashtags: matches(hashtagRegex, in: text, prefix: "#"),
            mentions: matches(mentionRegex, in: text, prefix: "@")
        )
    }

    public static func limitState(characters: Int, limit: Int, warningRatio: Double = 0.9) -> CaptionLimitState {
        guard limit > 0 else { return .ok(remaining: Int.max) }
        if characters > limit { return .exceeded(by: characters - limit) }
        let remaining = limit - characters
        if Double(characters) >= Double(limit) * warningRatio { return .nearLimit(remaining: remaining) }
        return .ok(remaining: remaining)
    }

    /// Final post text: caption followed by hashtags that are not yet part of the caption.
    public static func composePostText(caption: String, hashtags: String) -> String {
        let cleanCaption = normalizeLineEndings(caption).trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = Set(analyze(cleanCaption).hashtags.map { $0.lowercased() })
        let tags = parseHashtags(hashtags).filter { !existing.contains($0.lowercased()) }
        guard !tags.isEmpty else { return cleanCaption }
        let tagLine = tags.joined(separator: " ")
        return cleanCaption.isEmpty ? tagLine : cleanCaption + "\n\n" + tagLine
    }

    /// Accepts "#a #b", "a, b", "a b" or one tag per line and returns `#`-prefixed unique tags.
    public static func parseHashtags(_ input: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;"))
        var seen = Set<String>()
        var result: [String] = []
        for token in input.components(separatedBy: separators) {
            var tag = token.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            tag = tag.filter { $0.isLetter || $0.isNumber || $0 == "_" }
            guard !tag.isEmpty else { continue }
            let normalized = "#" + tag
            if seen.insert(normalized.lowercased()).inserted { result.append(normalized) }
        }
        return result
    }

    private static func matches(_ regex: NSRegularExpression?, in text: String, prefix: String) -> [String] {
        guard let regex else { return [] }
        let ns = text as NSString
        var seen = Set<String>()
        var result: [String] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let value = prefix + ns.substring(with: match.range(at: 1))
            if seen.insert(value.lowercased()).inserted { result.append(value) }
        }
        return result
    }
}
