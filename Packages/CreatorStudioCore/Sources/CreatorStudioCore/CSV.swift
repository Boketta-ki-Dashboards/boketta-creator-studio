import Foundation

/// RFC 4180 compatible CSV reader/writer with delimiter detection
/// (comma, semicolon as used by German Excel, tab).
public enum CSV {
    public static func detectDelimiter(_ text: String) -> Character {
        let firstLine = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true).first ?? ""
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0]
        var inQuotes = false
        for ch in firstLine {
            if ch == "\"" { inQuotes.toggle() }
            if !inQuotes, counts[ch] != nil { counts[ch, default: 0] += 1 }
        }
        let best = counts.max { a, b in a.value == b.value ? a.key != "," : a.value < b.value }
        return (best?.value ?? 0) > 0 ? best!.key : ","
    }

    public static func parse(_ input: String, delimiter: Character? = nil) -> [[String]] {
        var text = input
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let sep = delimiter ?? detectDelimiter(text)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = Array(text).makeIterator()
        var pending: Character? = nil

        func nextChar() -> Character? {
            if let p = pending { pending = nil; return p }
            return iterator.next()
        }

        while let ch = nextChar() {
            if inQuotes {
                if ch == "\"" {
                    if let following = nextChar() {
                        if following == "\"" { field.append("\"") } else { inQuotes = false; pending = following }
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(ch)
                }
                continue
            }
            switch ch {
            case "\"" where field.isEmpty:
                inQuotes = true
            case sep:
                row.append(field); field = ""
            case "\r\n", "\n", "\r":
                row.append(field); field = ""
                if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                row = []
            default:
                field.append(ch)
            }
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
        }
        return rows
    }

    public static func escape(_ value: String, delimiter: Character = ",") -> String {
        let needsQuotes = value.contains(delimiter) || value.contains("\"") || value.contains("\n") || value.contains("\r")
            || value.hasPrefix(" ") || value.hasSuffix(" ")
        guard needsQuotes else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Writes rows using `\r\n` line endings (RFC 4180). `includeBOM` helps Excel detect UTF-8.
    public static func write(_ rows: [[String]], delimiter: Character = ",", includeBOM: Bool = false) -> String {
        let body = rows.map { $0.map { escape($0, delimiter: delimiter) }.joined(separator: String(delimiter)) }
            .joined(separator: "\r\n")
        return (includeBOM ? "\u{FEFF}" : "") + body + (rows.isEmpty ? "" : "\r\n")
    }
}

/// A CSV with header row, addressed by normalised column names.
public struct CSVTable: Sendable {
    public let headers: [String]
    public let rows: [[String]]

    public init(text: String) {
        let parsed = CSV.parse(text)
        headers = (parsed.first ?? []).map(CSVTable.normalizeHeader)
        rows = Array(parsed.dropFirst())
    }

    public static func normalizeHeader(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

    public func columnIndex(_ aliases: [String]) -> Int? {
        for alias in aliases {
            if let idx = headers.firstIndex(of: CSVTable.normalizeHeader(alias)) { return idx }
        }
        return nil
    }

    public func value(_ row: [String], _ index: Int?) -> String? {
        guard let index, index < row.count else { return nil }
        let value = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
