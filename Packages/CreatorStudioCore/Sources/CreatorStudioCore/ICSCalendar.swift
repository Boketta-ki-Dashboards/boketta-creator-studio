import Foundation

public struct ICSEvent: Equatable, Sendable {
    public var uid: String
    public var start: Date
    public var durationMinutes: Int
    public var summary: String
    public var description: String?
    public var url: URL?
    public var alarmMinutesBefore: Int?
    public var categories: [String]

    public init(uid: String, start: Date, durationMinutes: Int = 15, summary: String, description: String? = nil,
                url: URL? = nil, alarmMinutesBefore: Int? = nil, categories: [String] = []) {
        self.uid = uid
        self.start = start
        self.durationMinutes = durationMinutes
        self.summary = summary
        self.description = description
        self.url = url
        self.alarmMinutesBefore = alarmMinutesBefore
        self.categories = categories
    }
}

/// RFC 5545 calendar writer (UTC timestamps, escaping, 75-octet line folding, CRLF).
public enum ICSCalendarWriter {
    public static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
    }

    public static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    /// Folds a content line to max. 75 octets per physical line without splitting UTF-8 sequences.
    public static func fold(_ line: String) -> String {
        var result: [String] = []
        var current = ""
        var currentBytes = 0
        var limit = 75
        for ch in line {
            let bytes = String(ch).utf8.count
            if currentBytes + bytes > limit {
                result.append(current)
                current = ""
                currentBytes = 0
                limit = 74 // continuation lines start with a space
            }
            current.append(ch)
            currentBytes += bytes
        }
        result.append(current)
        return result.joined(separator: "\r\n ")
    }

    public static func makeCalendar(events: [ICSEvent], name: String = "Creator Studio", now: Date = Date()) -> String {
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Boketta//Creator Studio//DE", "CALSCALE:GREGORIAN",
                     "METHOD:PUBLISH", "X-WR-CALNAME:\(escape(name))"]
        for event in events {
            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(escape(event.uid))")
            lines.append("DTSTAMP:\(timestamp(now))")
            lines.append("DTSTART:\(timestamp(event.start))")
            lines.append("DTEND:\(timestamp(event.start.addingTimeInterval(TimeInterval(max(1, event.durationMinutes) * 60))))")
            lines.append("SUMMARY:\(escape(event.summary))")
            if let description = event.description, !description.isEmpty {
                lines.append("DESCRIPTION:\(escape(description))")
            }
            if let url = event.url { lines.append("URL:\(url.absoluteString)") }
            if !event.categories.isEmpty {
                lines.append("CATEGORIES:\(event.categories.map(escape).joined(separator: ","))")
            }
            if let alarm = event.alarmMinutesBefore, alarm >= 0 {
                lines.append("BEGIN:VALARM")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:\(escape(event.summary))")
                lines.append("TRIGGER:-PT\(alarm)M")
                lines.append("END:VALARM")
            }
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }
}
