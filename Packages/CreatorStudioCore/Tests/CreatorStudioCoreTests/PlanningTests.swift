import XCTest
@testable import CreatorStudioCore

final class CompressionPlannerTests: XCTestCase {
    func testPlanFitsTargetWithMargin() throws {
        let plan = try CompressionPlanner.plan(durationSeconds: 60, targetBytes: CompressionPlanner.bytes(megabytes: 25),
                                               sourceBytes: 120_000_000, sourceWidth: 1080, sourceHeight: 1920,
                                               frameRate: 30, hasAudio: true)
        XCTAssertLessThan(plan.expectedBytes, plan.targetBytes)
        XCTAssertGreaterThan(plan.videoBitrate, 2_500_000)
        XCTAssertEqual(plan.outputWidth, 1080)
        XCTAssertEqual(plan.outputHeight, 1920)
    }

    func testLongVideoGetsDownscaled() throws {
        let plan = try CompressionPlanner.plan(durationSeconds: 600, targetBytes: CompressionPlanner.bytes(megabytes: 25),
                                               sourceBytes: 900_000_000, sourceWidth: 3840, sourceHeight: 2160,
                                               frameRate: 30, hasAudio: true)
        XCTAssertLessThan(plan.outputHeight, 2160)
        XCTAssertEqual(plan.outputWidth % 2, 0)
        XCTAssertEqual(plan.outputHeight % 2, 0)
        XCTAssertNotNil(plan.note)
    }

    func testInfeasibleAndAlreadySmaller() {
        XCTAssertThrowsError(try CompressionPlanner.plan(durationSeconds: 7200, targetBytes: 5_000_000, sourceBytes: 4_000_000_000,
                                                         sourceWidth: 1920, sourceHeight: 1080, hasAudio: true)) { error in
            guard case CompressionPlanningError.targetTooSmall = error else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try CompressionPlanner.plan(durationSeconds: 10, targetBytes: 25_000_000, sourceBytes: 3_000_000,
                                                         sourceWidth: 1920, sourceHeight: 1080, hasAudio: true)) { error in
            XCTAssertEqual(error as? CompressionPlanningError, .alreadySmaller(sourceBytes: 3_000_000))
        }
    }

    func testCorrectivePassReducesResolutionOnlyOnStrongOvershoot() {
        let first = CompressionPlanner.PassSettings(width: 1280, height: 720, videoBitrate: 5_000_000)
        let mild = CompressionPlanner.correctivePass(after: first, actualBytes: 2_200_000, targetBytes: 2_000_000)
        XCTAssertEqual(mild.width, 1280)
        XCTAssertLessThan(mild.videoBitrate, 5_000_000)
        let strong = CompressionPlanner.correctivePass(after: first, actualBytes: 11_000_000, targetBytes: 2_000_000)
        XCTAssertLessThan(strong.width, 1280)
        XCTAssertEqual(strong.width % 2, 0)
        XCTAssertEqual(Double(strong.width) / Double(strong.height), 16.0 / 9.0, accuracy: 0.02)
        let tiny = CompressionPlanner.correctivePass(after: CompressionPlanner.PassSettings(width: 426, height: 240, videoBitrate: 300_000),
                                                    actualBytes: 50_000_000, targetBytes: 1_000_000)
        XCTAssertEqual(tiny.height, 240, "never below 240 px short side")
        XCTAssertEqual(tiny.videoBitrate, CompressionPlanner.minimumVideoBitrate)
    }

    func testEvaluationSuggestsCorrectivePass() {
        let over = CompressionPlanner.evaluate(actualBytes: 27_500_000, targetBytes: 25_000_000, usedVideoBitrate: 3_000_000)
        XCTAssertFalse(over.meetsTarget)
        XCTAssertEqual(over.deviationPercent, 10, accuracy: 0.001)
        XCTAssertLessThan(over.suggestedVideoBitrate ?? .max, 3_000_000)
        let ok = CompressionPlanner.evaluate(actualBytes: 24_000_000, targetBytes: 25_000_000, usedVideoBitrate: 3_000_000)
        XCTAssertTrue(ok.meetsTarget)
        XCTAssertNil(ok.suggestedVideoBitrate)
    }
}

final class SlotPlannerTests: XCTestCase {
    let berlin = TimeZone(identifier: "Europe/Berlin")!

    func date(_ string: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = berlin
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: string)!
    }

    func testSlotsExpandAndMatchItems() {
        let account = UUID()
        let other = UUID()
        // Monday 2026-11-30 is weekday 2.
        let templates = [
            PostingSlotTemplate(accountID: account, weekday: 2, minuteOfDay: 12 * 60, timeZoneID: "Europe/Berlin", label: "Mittag"),
            PostingSlotTemplate(accountID: account, weekday: 2, minuteOfDay: 18 * 60, timeZoneID: "Europe/Berlin", label: "Abend"),
            PostingSlotTemplate(accountID: other, weekday: 2, minuteOfDay: 18 * 60, timeZoneID: "Europe/Berlin")
        ]
        let ready = PlannedItem(id: UUID(), accountID: account, date: date("2026-11-30 18:10"), isReady: true, isPublished: false)
        let wrongAccount = PlannedItem(id: UUID(), accountID: other, date: date("2026-11-30 12:00"), isReady: true, isPublished: false)
        let interval = DateInterval(start: date("2026-11-30 00:00"), end: date("2026-12-01 00:00"))
        let result = SlotPlanner.plan(interval: interval, templates: templates, items: [ready, wrongAccount], now: date("2026-11-29 10:00"))
        XCTAssertEqual(result.slots.count, 3)
        XCTAssertEqual(result.slots.filter { $0.state == .free }.count, 2)
        XCTAssertEqual(result.slots.first { $0.itemIDs == [ready.id] }?.label, "Abend")
        XCTAssertEqual(result.unmatchedItemIDs, [wrongAccount.id])
    }

    func testMissedSlotsInThePast() {
        let account = UUID()
        let templates = [PostingSlotTemplate(accountID: account, weekday: 2, minuteOfDay: 9 * 60, timeZoneID: "Europe/Berlin")]
        let interval = DateInterval(start: date("2026-11-30 00:00"), end: date("2026-12-01 00:00"))
        let result = SlotPlanner.plan(interval: interval, templates: templates, items: [], now: date("2026-11-30 20:00"))
        XCTAssertEqual(result.slots.first?.state, .missed)
        XCTAssertNil(SlotPlanner.nextFreeSlot(after: date("2026-11-30 20:00"), accountID: UUID(), templates: templates, items: []))
        XCTAssertNotNil(SlotPlanner.nextFreeSlot(after: date("2026-11-30 20:00"), accountID: account, templates: templates, items: []))
    }
}

final class AnalyticsMathTests: XCTestCase {
    func testGrowthAndEngagement() {
        let base = Date(timeIntervalSince1970: 0)
        let points = [MetricPoint(date: base, value: 1000), MetricPoint(date: base.addingTimeInterval(86_400 * 7), value: 1250)]
        let growth = AnalyticsMath.growth(points)
        XCTAssertEqual(growth?.absolute, 250)
        XCTAssertEqual(growth?.percent, 25)
        XCTAssertEqual(AnalyticsMath.engagementRate(views: 1000, likes: 80, comments: 10, shares: 10), 10)
        XCTAssertNil(AnalyticsMath.engagementRate(views: 0, likes: 1, comments: 0, shares: 0))
        XCTAssertEqual(AnalyticsMath.costPerFollower(spend: 50, followerGain: 25), 2)
        XCTAssertNil(AnalyticsMath.costPerFollower(spend: 50, followerGain: 0))
    }

    func testAgeNormalisedValueDoesNotExtrapolate() {
        let published = Date(timeIntervalSince1970: 0)
        let snapshots = [MetricPoint(date: published.addingTimeInterval(86_400 * 2), value: 200),
                         MetricPoint(date: published.addingTimeInterval(86_400 * 10), value: 1000)]
        XCTAssertEqual(AnalyticsMath.value(atAgeDays: 6, publishedAt: published, snapshots: snapshots)!, 600, accuracy: 0.001)
        XCTAssertEqual(AnalyticsMath.value(atAgeDays: 1, publishedAt: published, snapshots: snapshots)!, 100, accuracy: 0.001)
        XCTAssertNil(AnalyticsMath.value(atAgeDays: 14, publishedAt: published, snapshots: snapshots))
    }

    func testBucketsAndPeriods() {
        let stats = AnalyticsMath.buckets([("18 Uhr", 100), ("18 Uhr", 300), ("09 Uhr", 50)])
        XCTAssertEqual(stats.first?.key, "18 Uhr")
        XCTAssertEqual(stats.first?.median, 200)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let day = 86_400.0
        let points = (0..<10).map { MetricPoint(date: Date(timeIntervalSince1970: day * Double($0)), value: Double($0 * 10)) }
        let daily = AnalyticsMath.periodValues(points, period: .day, calendar: calendar)
        XCTAssertEqual(daily.count, 10)
        XCTAssertEqual(daily[1].change, 10)
    }
}

final class ContentFilterTests: XCTestCase {
    func testAccountFirstFilteringAndPersistence() {
        let a = UUID(), b = UUID(), c = UUID(), reel = UUID(), slideshow = UUID()
        var filter = ContentFilter.all
        XCTAssertTrue(filter.matches(accountID: a, formatID: reel, categoryID: nil, statusID: nil, priority: 1, platform: "tiktok"))
        filter.toggle(account: c, allAccountIDs: [a, b, c])
        XCTAssertEqual(filter.accountIDs, [a, b])
        filter.formatIDs = [reel]
        XCTAssertTrue(filter.matches(accountID: a, formatID: reel, categoryID: nil, statusID: nil, priority: 1, platform: nil))
        XCTAssertFalse(filter.matches(accountID: a, formatID: slideshow, categoryID: nil, statusID: nil, priority: 1, platform: nil))
        XCTAssertFalse(filter.matches(accountID: c, formatID: reel, categoryID: nil, statusID: nil, priority: 1, platform: nil))
        filter.showOnly(account: b)
        XCTAssertEqual(filter.accountIDs, [b])
        let restored = ContentFilter.decoded(filter.encoded())
        XCTAssertEqual(restored, filter)
        filter.toggle(account: a, allAccountIDs: [a, b, c])
        filter.toggle(account: c, allAccountIDs: [a, b, c])
        XCTAssertTrue(filter.showsAllAccounts)
    }
}
