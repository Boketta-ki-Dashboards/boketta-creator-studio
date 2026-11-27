import XCTest
@testable import CreatorStudioCore

final class PromptEngineTests: XCTestCase {
    func testPlaceholdersAreUniqueAndOrdered() {
        let template = "Erstelle ein Video über [THEMA] für [ACCOUNT]. Länge: [VIDEOLÄNGE]. Nochmal [THEMA]. [kein Platzhalter]"
        XCTAssertEqual(PromptEngine.placeholders(in: template), ["THEMA", "ACCOUNT", "VIDEOLÄNGE"])
    }

    func testLayerPriorityManualBeatsPostBeatsSeriesBeatsAccount() {
        var context = PromptContext()
        context.set("Account-CTA", for: "CTA", in: .account)
        context.set("Serien-CTA", for: "CTA", in: .series)
        context.set("Deutsch", for: "SPRACHE", in: .account)
        context.set("Junge Erwachsene", for: "ZIELGRUPPE", in: .templateDefault)
        let resolution = PromptEngine.resolve("[CTA] | [SPRACHE] | [ZIELGRUPPE]", context: context)
        XCTAssertEqual(resolution.text, "Serien-CTA | Deutsch | Junge Erwachsene")
        XCTAssertEqual(resolution.values["CTA"]?.source, .series)
        XCTAssertEqual(resolution.values["SPRACHE"]?.source, .account)

        context.set("Folgen-CTA", for: "CTA", in: .post)
        XCTAssertEqual(PromptEngine.resolve("[CTA]", context: context).text, "Folgen-CTA")
        context.set("Manuell", for: "cta", in: .manual)
        XCTAssertEqual(PromptEngine.resolve("[CTA]", context: context).values["CTA"]?.source, .manual)
        // Lower layers are kept, not overwritten.
        XCTAssertEqual(context.candidates(for: "CTA").map(\.source), [.manual, .post, .series, .account])
    }

    func testEmptyValuesFallThroughAndUnresolvedStayVisible() {
        var context = PromptContext()
        context.set("Frankfurt", for: "THEMA", in: .series)
        context.set("   ", for: "THEMA", in: .post)
        let resolution = PromptEngine.resolve("Thema: [THEMA], Quellen: [QUELLEN]", context: context)
        XCTAssertEqual(resolution.text, "Thema: Frankfurt, Quellen: [QUELLEN]")
        XCTAssertEqual(resolution.unresolved, ["QUELLEN"])
        XCTAssertFalse(resolution.isComplete)
    }

    func testValuesContainingBracketsAreNotReprocessed() {
        var context = PromptContext()
        context.set("[ACCOUNT]", for: "THEMA", in: .post)
        context.set("FrankfurtRed", for: "ACCOUNT", in: .account)
        XCTAssertEqual(PromptEngine.resolve("[THEMA] / [ACCOUNT]", context: context).text, "[ACCOUNT] / FrankfurtRed")
    }

    func testUnicodeAndMultilineTemplate() {
        var context = PromptContext()
        context.set("60 Sekunden", for: "VIDEOLÄNGE", in: .series)
        let resolution = PromptEngine.resolve("Zeile 1 🎬\nDauer: [VIDEOLÄNGE]\n", context: context)
        XCTAssertEqual(resolution.text, "Zeile 1 🎬\nDauer: 60 Sekunden\n")
    }
}

final class CaptionAnalyzerTests: XCTestCase {
    func testCountsSpacesHashtagsLineBreaksAndEmoji() {
        let caption = "Frankfurt 🌇 bei Nacht\r\nMehr dazu morgen!\n#frankfurt #Main @frankfurtred"
        let stats = CaptionAnalyzer.analyze(caption)
        // \r\n normalised to one line break; emoji counts as one character.
        XCTAssertEqual(stats.lineBreaks, 2)
        XCTAssertEqual(stats.characters, CaptionAnalyzer.normalizeLineEndings(caption).count)
        XCTAssertEqual(stats.characters, 70)
        XCTAssertEqual(stats.hashtags, ["#frankfurt", "#Main"])
        XCTAssertEqual(stats.mentions, ["@frankfurtred"])
    }

    func testLimitStates() {
        XCTAssertEqual(CaptionAnalyzer.limitState(characters: 100, limit: 2200), .ok(remaining: 2100))
        XCTAssertEqual(CaptionAnalyzer.limitState(characters: 2000, limit: 2200), .nearLimit(remaining: 200))
        XCTAssertEqual(CaptionAnalyzer.limitState(characters: 2210, limit: 2200), .exceeded(by: 10))
    }

    func testComposeAvoidsDuplicateHashtags() {
        let text = CaptionAnalyzer.composePostText(caption: "Hallo #frankfurt", hashtags: "#Frankfurt, news main")
        XCTAssertEqual(text, "Hallo #frankfurt\n\n#news #main")
        XCTAssertEqual(CaptionAnalyzer.parseHashtags("#a #b,c\nd #a"), ["#a", "#b", "#c", "#d"])
    }
}
