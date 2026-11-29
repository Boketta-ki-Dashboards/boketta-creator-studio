import Foundation

public struct ImportIssue: Equatable, Sendable {
    public var row: Int
    public var message: String
}

/// One account-level statistic row (e.g. daily follower count).
public struct ImportedAccountMetric: Equatable, Sendable {
    public var accountHandle: String?
    public var platform: String?
    public var date: Date
    public var followers: Int?
    public var following: Int?
    public var likes: Int?
    public var videos: Int?
    public var views: Int?
    public var adSpend: Double?
}

/// One post-level statistic row. Compatible with the reference CSV template
/// `title,platform,category,format,country,date,views,likes,spend,url`.
public struct ImportedPostMetric: Equatable, Sendable {
    public var title: String?
    public var url: String?
    public var accountHandle: String?
    public var platform: String?
    public var category: String?
    public var format: String?
    public var country: String?
    public var publishedDate: Date?
    public var capturedDate: Date?
    public var views: Int?
    public var likes: Int?
    public var comments: Int?
    public var shares: Int?
    public var saves: Int?
    public var adSpend: Double?
}

public enum MetricsCSVKind: String, Sendable {
    case account
    case post
}

public struct MetricsImportResult: Sendable {
    public var kind: MetricsCSVKind
    public var accountMetrics: [ImportedAccountMetric] = []
    public var postMetrics: [ImportedPostMetric] = []
    public var issues: [ImportIssue] = []
    public var rowCount: Int = 0
}

public enum NumberParsing {
    /// Parses "1200", "1.200", "1,200", "1 200", "1,2K", "3.4M", "12,5" (German decimal).
    public static func parseDouble(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "$", with: "")
        guard !s.isEmpty else { return nil }
        var multiplier = 1.0
        if let last = s.last?.lowercased().first {
            switch last {
            case "k": multiplier = 1_000; s.removeLast()
            case "m": multiplier = 1_000_000; s.removeLast()
            case "b": multiplier = 1_000_000_000; s.removeLast()
            default: break
            }
        }
        let thousandsPattern = "^-?\\d{1,3}([.,]\\d{3})+$"
        if multiplier == 1, s.range(of: thousandsPattern, options: .regularExpression) != nil {
            let separators = Set(s.filter { $0 == "." || $0 == "," })
            if separators.count == 1 {
                s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
                return Double(s)
            }
        }
        if s.contains(".") && s.contains(",") {
            // Mixed: the later separator is the decimal separator.
            if let lastDot = s.lastIndex(of: "."), let lastComma = s.lastIndex(of: ","), lastComma > lastDot {
                s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            } else {
                s = s.replacingOccurrences(of: ",", with: "")
            }
        } else {
            s = s.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(s) else { return nil }
        return value * multiplier
    }

    public static func parseInt(_ raw: String) -> Int? {
        guard let value = parseDouble(raw), value.isFinite else { return nil }
        return Int(value.rounded())
    }
}

public enum DateParsing {
    public static func parse(_ raw: String, timeZone: TimeZone = .current) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: s) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: s) { return date }
        let formats = ["yyyy-MM-dd", "yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss",
                       "dd.MM.yyyy", "dd.MM.yyyy HH:mm", "d.M.yyyy", "dd.MM.yy", "yyyy/MM/dd"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: s) { return date }
        }
        return nil
    }
}

/// Maps CSV files with flexible German/English headers to metric records.
public enum MetricsCSVImporter {
    static let dateAliases = ["date", "datum", "day", "tag", "captured_at", "erfasst_am"]
    static let publishedAliases = ["published", "published_at", "veröffentlicht", "veroeffentlicht", "publish_date", "upload_date"]
    static let handleAliases = ["account", "handle", "username", "benutzername", "kanal", "channel"]
    static let platformAliases = ["platform", "plattform", "network"]
    static let followersAliases = ["followers", "follower", "abonnenten", "subscribers", "follower_count"]
    static let followingAliases = ["following", "folgt", "following_count"]
    static let likesAliases = ["likes", "like_count", "gefällt_mir", "hearts"]
    static let videosAliases = ["videos", "video_count", "posts", "beiträge", "beitraege", "media_count"]
    static let viewsAliases = ["views", "aufrufe", "plays", "view_count", "impressions"]
    static let commentsAliases = ["comments", "kommentare", "comment_count"]
    static let sharesAliases = ["shares", "geteilt", "share_count"]
    static let savesAliases = ["saves", "gespeichert", "saved", "bookmarks"]
    static let spendAliases = ["spend", "ad_spend", "werbeausgaben", "kosten", "cost"]
    static let titleAliases = ["title", "titel", "name"]
    static let urlAliases = ["url", "link", "permalink", "share_url"]
    static let categoryAliases = ["category", "kategorie"]
    static let formatAliases = ["format", "content_format"]
    static let countryAliases = ["country", "land"]

    /// Post files contain a title or URL column; everything else is treated as account metrics.
    public static func detectKind(_ table: CSVTable) -> MetricsCSVKind {
        if table.columnIndex(titleAliases) != nil || table.columnIndex(urlAliases) != nil { return .post }
        return .account
    }

    public static func importCSV(_ text: String, forcedKind: MetricsCSVKind? = nil, timeZone: TimeZone = .current) -> MetricsImportResult {
        let table = CSVTable(text: text)
        let kind = forcedKind ?? detectKind(table)
        var result = MetricsImportResult(kind: kind)
        result.rowCount = table.rows.count
        guard !table.headers.isEmpty else {
            result.issues.append(ImportIssue(row: 0, message: "Die Datei enthält keine Kopfzeile."))
            return result
        }
        let dateIdx = table.columnIndex(dateAliases)
        for (offset, row) in table.rows.enumerated() {
            let line = offset + 2
            func int(_ aliases: [String]) -> Int?? {
                guard let raw = table.value(row, table.columnIndex(aliases)) else { return .some(nil) }
                guard let v = NumberParsing.parseInt(raw), v >= 0 else {
                    result.issues.append(ImportIssue(row: line, message: "Ungültiger Zahlenwert „\(raw)“."))
                    return nil
                }
                return .some(v)
            }
            func double(_ aliases: [String]) -> Double?? {
                guard let raw = table.value(row, table.columnIndex(aliases)) else { return .some(nil) }
                guard let v = NumberParsing.parseDouble(raw), v >= 0 else {
                    result.issues.append(ImportIssue(row: line, message: "Ungültiger Betrag „\(raw)“."))
                    return nil
                }
                return .some(v)
            }
            switch kind {
            case .account:
                guard let rawDate = table.value(row, dateIdx), let date = DateParsing.parse(rawDate, timeZone: timeZone) else {
                    result.issues.append(ImportIssue(row: line, message: "Datum fehlt oder ist ungültig."))
                    continue
                }
                guard let followers = int(followersAliases), let following = int(followingAliases), let likes = int(likesAliases),
                      let videos = int(videosAliases), let views = int(viewsAliases), let spend = double(spendAliases) else { continue }
                if followers == nil && following == nil && likes == nil && videos == nil && views == nil && spend == nil {
                    result.issues.append(ImportIssue(row: line, message: "Keine Kennzahl in dieser Zeile."))
                    continue
                }
                result.accountMetrics.append(ImportedAccountMetric(
                    accountHandle: table.value(row, table.columnIndex(handleAliases)),
                    platform: table.value(row, table.columnIndex(platformAliases)),
                    date: date, followers: followers, following: following, likes: likes,
                    videos: videos, views: views, adSpend: spend))
            case .post:
                guard let views = int(viewsAliases), let likes = int(likesAliases), let comments = int(commentsAliases),
                      let shares = int(sharesAliases), let saves = int(savesAliases), let spend = double(spendAliases) else { continue }
                let title = table.value(row, table.columnIndex(titleAliases))
                let url = table.value(row, table.columnIndex(urlAliases))
                if title == nil && url == nil {
                    result.issues.append(ImportIssue(row: line, message: "Titel oder URL fehlt."))
                    continue
                }
                let published = table.value(row, table.columnIndex(publishedAliases)).flatMap { DateParsing.parse($0, timeZone: timeZone) }
                let date = table.value(row, dateIdx).flatMap { DateParsing.parse($0, timeZone: timeZone) }
                result.postMetrics.append(ImportedPostMetric(
                    title: title, url: url,
                    accountHandle: table.value(row, table.columnIndex(handleAliases)),
                    platform: table.value(row, table.columnIndex(platformAliases)),
                    category: table.value(row, table.columnIndex(categoryAliases)),
                    format: table.value(row, table.columnIndex(formatAliases)),
                    country: table.value(row, table.columnIndex(countryAliases)),
                    publishedDate: published ?? date,
                    capturedDate: date,
                    views: views, likes: likes, comments: comments, shares: shares, saves: saves, adSpend: spend))
            }
        }
        return result
    }

    public static let accountTemplate = "date,account,platform,followers,following,likes,videos,views,spend\n"
    public static let postTemplate = "title,platform,category,format,country,date,views,likes,comments,shares,saves,spend,url\n"
}
