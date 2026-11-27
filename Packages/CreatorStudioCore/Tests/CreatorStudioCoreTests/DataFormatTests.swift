import XCTest
@testable import CreatorStudioCore

final class CSVTests: XCTestCase {
    func testParsesQuotedFieldsWithDelimitersAndNewlines() {
        let text = "title,notes\n\"A, B\",\"Zeile 1\nZeile 2\"\n\"Er sagte \"\"Hi\"\"\",x\n"
        let rows = CSV.parse(text)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[1], ["A, B", "Zeile 1\nZeile 2"])
        XCTAssertEqual(rows[2], ["Er sagte \"Hi\"", "x"])
    }

    func testDetectsSemicolonAndBOMAndCRLF() {
        let text = "\u{FEFF}datum;follower\r\n2026-11-01;1.200\r\n"
        XCTAssertEqual(CSV.detectDelimiter(text), ";")
        XCTAssertEqual(CSV.parse(text), [["datum", "follower"], ["2026-11-01", "1.200"]])
    }

    func testWriteRoundTrip() {
        let rows = [["a", "b,c"], ["\"q\"", "multi\nline"]]
        XCTAssertEqual(CSV.parse(CSV.write(rows)), rows)
    }

    func testNumberParsing() {
        XCTAssertEqual(NumberParsing.parseInt("1.200"), 1200)
        XCTAssertEqual(NumberParsing.parseInt("1,200"), 1200)
        XCTAssertEqual(NumberParsing.parseDouble("12,5"), 12.5)
        XCTAssertEqual(NumberParsing.parseInt("1,2K"), 1200)
        XCTAssertEqual(NumberParsing.parseInt("3.4M"), 3_400_000)
        XCTAssertEqual(NumberParsing.parseDouble("1.234,56"), 1234.56)
        XCTAssertEqual(NumberParsing.parseInt("1 234 567"), 1_234_567)
        XCTAssertNil(NumberParsing.parseInt("abc"))
    }

    func testImportsReferenceTestdataAsPostMetrics() throws {
        let csv = """
        title,platform,category,format,country,date,views,likes,spend,url
        Demo App Clip,TikTok,Apps,Video,DE,2026-10-20,1200,80,25,https://example.com/demo-app
        Demo Produkt,Instagram,Produkte,Carousel,DE,2026-10-19,800,50,18,https://example.com/demo-produkt
        """
        let result = MetricsCSVImporter.importCSV(csv, timeZone: TimeZone(identifier: "Europe/Berlin")!)
        XCTAssertEqual(result.kind, .post)
        XCTAssertEqual(result.postMetrics.count, 2)
        XCTAssertTrue(result.issues.isEmpty)
        XCTAssertEqual(result.postMetrics[0].views, 1200)
        XCTAssertEqual(result.postMetrics[0].adSpend, 25)
        XCTAssertEqual(result.postMetrics[1].platform, "Instagram")
    }

    func testAccountImportReportsInvalidRows() {
        let csv = "datum;account;follower;likes\n01.11.2026;frankfurtred;1.500;20.000\n02.11.2026;frankfurtred;-5;1\nkaputt;x;1;1\n"
        let result = MetricsCSVImporter.importCSV(csv)
        XCTAssertEqual(result.kind, .account)
        XCTAssertEqual(result.accountMetrics.count, 1)
        XCTAssertEqual(result.accountMetrics[0].followers, 1500)
        XCTAssertEqual(result.accountMetrics[0].likes, 20000)
        XCTAssertEqual(result.issues.count, 2)
    }
}

final class ICSTests: XCTestCase {
    func testCalendarStructureEscapingAndFolding() {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let event = ICSEvent(uid: "abc@creatorstudio", start: start, durationMinutes: 15,
                             summary: "Upload; FrankfurtRed, Folge 3",
                             description: String(repeating: "Ä", count: 60) + "\nZweite Zeile", alarmMinutesBefore: 30)
        let ics = ICSCalendarWriter.makeCalendar(events: [event], now: start)
        XCTAssertTrue(ics.hasPrefix("BEGIN:VCALENDAR\r\n"))
        XCTAssertTrue(ics.contains("SUMMARY:Upload\\; FrankfurtRed\\, Folge 3"))
        XCTAssertTrue(ics.contains("TRIGGER:-PT30M"))
        XCTAssertTrue(ics.hasSuffix("END:VCALENDAR\r\n"))
        for line in ics.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(line.utf8.count, 75, line)
        }
    }
}

final class LinkAnalyzerTests: XCTestCase {
    func testTikTokLinks() {
        let a = LinkAnalyzer.analyze("Schau mal https://www.tiktok.com/@frankfurtred/video/7312345678901234567?lang=de !")
        XCTAssertEqual(a.kind, .tiktokVideo)
        XCTAssertEqual(a.contentID, "7312345678901234567")
        XCTAssertEqual(a.normalizedURL?.absoluteString, "https://www.tiktok.com/@frankfurtred/video/7312345678901234567")
        XCTAssertEqual(LinkAnalyzer.analyze("https://vm.tiktok.com/ZMabc123/").kind, .tiktokShortLink)
        XCTAssertEqual(LinkAnalyzer.analyze("https://www.tiktok.com/@frankfurtred").kind, .unsupported)
    }

    func testInstagramLinks() {
        XCTAssertEqual(LinkAnalyzer.analyze("https://www.instagram.com/reel/C1aBcD2eF3g/?igsh=xyz").kind, .instagramReel)
        XCTAssertEqual(LinkAnalyzer.analyze("https://www.instagram.com/frankfurtred/reel/C1aBcD2eF3g/").contentID, "C1aBcD2eF3g")
        XCTAssertEqual(LinkAnalyzer.analyze("https://instagram.com/p/C1aBcD2eF3g/").kind, .instagramPost)
        XCTAssertEqual(LinkAnalyzer.analyze("https://www.instagram.com/stories/someone/123/").kind, .unsupported)
    }

    func testYouTubeLinks() {
        XCTAssertEqual(LinkAnalyzer.analyze("https://youtube.com/shorts/dQw4w9WgXcQ?feature=share").kind, .youtubeShort)
        let watch = LinkAnalyzer.analyze("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123")
        XCTAssertEqual(watch.kind, .youtubeVideo)
        XCTAssertEqual(watch.normalizedURL?.absoluteString, "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        XCTAssertEqual(LinkAnalyzer.analyze("https://youtu.be/dQw4w9WgXcQ").contentID, "dQw4w9WgXcQ")
        XCTAssertEqual(LinkAnalyzer.analyze("https://www.youtube.com/playlist?list=PL123").kind, .unsupported)
    }

    func testDirectAndRejectedLinks() {
        XCTAssertEqual(LinkAnalyzer.analyze("https://example.com/files/clip.MP4").kind, .directMedia)
        XCTAssertEqual(LinkAnalyzer.analyze("https://example.com/page").kind, .possiblyDirect)
        XCTAssertEqual(LinkAnalyzer.analyze("ftp://example.com/a.mp4").kind, .unsupported)
        XCTAssertEqual(LinkAnalyzer.analyze("https://user:pw@example.com/a.mp4").kind, .unsupported)
        XCTAssertEqual(LinkAnalyzer.analyze("kein link").kind, .unsupported)
    }
}
