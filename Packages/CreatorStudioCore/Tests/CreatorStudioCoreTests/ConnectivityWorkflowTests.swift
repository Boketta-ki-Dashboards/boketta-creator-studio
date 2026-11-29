import XCTest
@testable import CreatorStudioCore

final class ConnectivityTests: XCTestCase {
    func testTokenBundleDecodesTikTokResponseAndComputesExpiry() throws {
        let json = #"{"access_token":"act.123","refresh_token":"rft.456","expires_in":7200,"refresh_expires_in":15552000,"scope":"user.info.basic,user.info.stats,video.list","open_id":"abc","token_type":"Bearer"}"#
        let bundle = try JSONDecoder().decode(OAuthTokenBundle.self, from: Data(json.utf8))
        XCTAssertEqual(bundle.accessToken, "act.123")
        XCTAssertEqual(bundle.refreshToken, "rft.456")
        XCTAssertEqual(bundle.scopes, ["user.info.basic", "user.info.stats", "video.list"])
        let issued = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(bundle.accessExpiry(issuedAt: issued), issued.addingTimeInterval(7080))
        XCTAssertEqual(bundle.refreshExpiry(issuedAt: issued), issued.addingTimeInterval(15_552_000))
    }

    func testUserInfoFieldsFollowGrantedScopes() {
        let basicOnly = TikTokDisplayAPI.fields(forGrantedScopes: ["user.info.basic"])
        XCTAssertTrue(basicOnly.contains("display_name"))
        XCTAssertFalse(basicOnly.contains("follower_count"))
        let full = TikTokDisplayAPI.fields(forGrantedScopes: ["user.info.basic", "user.info.profile", "user.info.stats"])
        XCTAssertTrue(full.contains("follower_count"))
        XCTAssertTrue(full.contains("bio_description"))
        let request = TikTokDisplayAPI.userInfoRequest(accessToken: "x", grantedScopes: ["user.info.basic"])
        XCTAssertFalse(request.url!.absoluteString.contains("follower_count"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer x")
    }

    func testParseUserInfoWithProfileFields() throws {
        let json = #"{"data":{"user":{"open_id":"o1","display_name":"FrankfurtRed","username":"frankfurtred","bio_description":"Frankfurt","is_verified":false,"avatar_large_url":"https://p16.example/a.jpg","follower_count":1520,"following_count":12,"likes_count":23900,"video_count":46}},"error":{"code":"ok","message":""}}"#
        let stats = try TikTokDisplayAPI.parseUserInfo(Data(json.utf8))
        XCTAssertEqual(stats.followers, 1520)
        XCTAssertEqual(stats.bio, "Frankfurt")
        XCTAssertEqual(stats.isVerified, false)
        XCTAssertEqual(stats.avatarURL?.absoluteString, "https://p16.example/a.jpg")
        XCTAssertTrue(stats.unavailableFields.isEmpty)
    }

    func testParseVideoListWithAIGCAndDescription() throws {
        let json = ##"{"data":{"videos":[{"id":"7300","title":"Altstadt","video_description":"#frankfurt","create_time":1700000000,"cover_image_url":"https://c.example/1.jpg","view_count":12000,"like_count":800,"comment_count":40,"share_count":12,"is_aigc":true}],"cursor":1700000000000,"has_more":false},"error":{"code":"ok"}}"##
        let result = try TikTokDisplayAPI.parseVideoList(Data(json.utf8))
        XCTAssertEqual(result.videos.first?.isAIGC, true)
        XCTAssertEqual(result.videos.first?.description, "#frankfurt")
        XCTAssertEqual(result.videos.first?.views, 12000)
        XCTAssertFalse(result.hasMore)
    }

    func testOAuthCallbackParsing() {
        XCTAssertEqual(OAuthCallbackResult.parse(URL(string: "creatorstudio://oauth/tiktok?handoff=abc123")!), .handoff("abc123"))
        XCTAssertEqual(OAuthCallbackResult.parse(URL(string: "creatorstudio://oauth/tiktok?error=access_denied&error_description=Nope")!),
                       .failure(code: "access_denied", description: "Nope"))
        XCTAssertNil(OAuthCallbackResult.parse(URL(string: "creatorstudio://oauth/tiktok")!))
    }

    func testConnectClientRequestsAndErrors() throws {
        let client = ConnectServiceClient(baseURL: URL(string: "https://connect.example.workers.dev")!, appToken: "tok")
        let start = client.startRequest(scopes: TikTokScope.statistics)
        XCTAssertEqual(start.url?.absoluteString, "https://connect.example.workers.dev/v1/oauth/tiktok/start")
        XCTAssertEqual(start.httpMethod, "POST")
        XCTAssertEqual(start.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        let body = try JSONSerialization.jsonObject(with: start.httpBody!) as? [String: String]
        XCTAssertEqual(body?["scope"], "user.info.basic,user.info.profile,user.info.stats,video.list")
        XCTAssertThrowsError(try ConnectServiceClient.decode(OAuthTokenBundle.self, data: Data(#"{"error":"unauthorized"}"#.utf8), statusCode: 401)) {
            XCTAssertEqual($0 as? ConnectServiceError, .unauthorized)
        }
        XCTAssertThrowsError(try ConnectServiceClient.decode(OAuthTokenBundle.self, data: Data(), statusCode: 410)) {
            XCTAssertEqual($0 as? ConnectServiceError, .handoffExpired)
        }
        let ok = try ConnectServiceClient.decode(OAuthTokenBundle.self, data: Data(#"{"access_token":"a"}"#.utf8), statusCode: 200)
        XCTAssertEqual(ok.accessToken, "a")
    }

    func testRefreshPolicy() {
        let now = Date()
        XCTAssertTrue(StatsRefreshPolicy.isDue(lastSync: nil, now: now))
        XCTAssertFalse(StatsRefreshPolicy.isDue(lastSync: now.addingTimeInterval(-60), now: now))
        XCTAssertTrue(StatsRefreshPolicy.isDue(lastSync: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(StatsRefreshPolicy.needsTokenRefresh(expiresAt: now.addingTimeInterval(-1), now: now))
        XCTAssertFalse(StatsRefreshPolicy.needsTokenRefresh(expiresAt: nil, now: now))
    }

    func testOEmbedRequestsOnlyForOfficialEndpoints() {
        let tiktok = OEmbed.request(for: URL(string: "https://www.tiktok.com/@a/video/1")!, platform: .tiktok)
        XCTAssertTrue(tiktok?.url?.absoluteString.hasPrefix("https://www.tiktok.com/oembed?url=") == true)
        XCTAssertNil(OEmbed.request(for: URL(string: "https://www.instagram.com/reel/x")!, platform: .instagram))
        let info = OEmbed.parse(Data(#"{"title":"Clip","author_name":"frankfurtred","thumbnail_url":"https://t.example/x.jpg"}"#.utf8))
        XCTAssertEqual(info?.authorName, "frankfurtred")
    }

    func testProviderRoutingPrefersCloudAndKeepsDirectNative() {
        let tiktok = LinkAnalyzer.analyze("https://www.tiktok.com/@frankfurtred/video/7312345678901234567")
        XCTAssertEqual(ProviderRouting.routes(for: tiktok, cloudConfigured: true, macConfigured: true), [.cloudService, .macService])
        XCTAssertEqual(ProviderRouting.routes(for: tiktok, cloudConfigured: false, macConfigured: false), [])
        let direct = LinkAnalyzer.analyze("https://example.com/clip.mp4")
        XCTAssertEqual(ProviderRouting.routes(for: direct, cloudConfigured: true, macConfigured: false), [.native])
    }
}

final class ContentPostingTests: XCTestCase {
    func testSmallVideoIsSingleChunk() throws {
        let plan = try TikTokContentPostingAPI.chunkPlan(videoSize: 3_000_000)
        XCTAssertEqual(plan.totalChunkCount, 1)
        XCTAssertEqual(plan.chunkSize, 3_000_000)
        XCTAssertEqual(plan.ranges, [0...2_999_999])
    }

    func testChunkCountIsFloorAndLastChunkAbsorbsRemainder() throws {
        let mb: Int64 = 1024 * 1024
        let size = 47 * mb + 123
        let plan = try TikTokContentPostingAPI.chunkPlan(videoSize: size, preferredChunk: 10 * mb)
        XCTAssertEqual(plan.totalChunkCount, 4) // floor(47 / 10)
        XCTAssertEqual(plan.ranges.last?.upperBound, size - 1)
        XCTAssertEqual(plan.ranges.map { Int64($0.count) }.reduce(0, +), size)
        XCTAssertLessThanOrEqual(Int64(plan.ranges.last!.count), TikTokContentPostingAPI.maxFinalChunk)
        for range in plan.ranges.dropLast() { XCTAssertEqual(Int64(range.count), 10 * mb) }
    }

    func testRejectsEmptyAndHugeFiles() {
        XCTAssertThrowsError(try TikTokContentPostingAPI.chunkPlan(videoSize: 0))
        XCTAssertThrowsError(try TikTokContentPostingAPI.chunkPlan(videoSize: 5 * 1024 * 1024 * 1024))
    }

    func testInitAndChunkRequests() throws {
        let plan = try TikTokContentPostingAPI.chunkPlan(videoSize: 12 * 1024 * 1024, preferredChunk: 5 * 1024 * 1024)
        let initRequest = try TikTokContentPostingAPI.inboxVideoInitRequest(accessToken: "t", plan: plan)
        XCTAssertEqual(initRequest.url?.absoluteString, "https://open.tiktokapis.com/v2/post/publish/inbox/video/init/")
        let json = try JSONSerialization.jsonObject(with: initRequest.httpBody!) as? [String: [String: Any]]
        XCTAssertEqual(json?["source_info"]?["source"] as? String, "FILE_UPLOAD")
        XCTAssertEqual(json?["source_info"]?["total_chunk_count"] as? Int, 2)
        let chunk = TikTokContentPostingAPI.chunkRequest(uploadURL: URL(string: "https://upload.example/x?sig=1")!, range: plan.ranges[1],
                                                         totalSize: plan.videoSize, mimeType: "video/mp4")
        XCTAssertEqual(chunk.httpMethod, "PUT")
        XCTAssertEqual(chunk.value(forHTTPHeaderField: "Content-Range"), "bytes 5242880-12582911/12582912")
        XCTAssertEqual(chunk.url?.query, "sig=1")
    }

    func testParseInitStatusAndReadableErrors() throws {
        let result = try TikTokContentPostingAPI.parseInit(Data(#"{"data":{"publish_id":"v_inbox_file~v2.1","upload_url":"https://open-upload.example/u"},"error":{"code":"ok"}}"#.utf8))
        XCTAssertEqual(result.publishID, "v_inbox_file~v2.1")
        let status = try TikTokContentPostingAPI.parseStatus(Data(#"{"data":{"status":"SEND_TO_USER_INBOX"},"error":{"code":"ok"}}"#.utf8))
        XCTAssertEqual(status.status, .sentToInbox)
        XCTAssertThrowsError(try TikTokContentPostingAPI.parseInit(Data(#"{"error":{"code":"spam_risk_too_many_pending_share","message":"x"}}"#.utf8))) { error in
            XCTAssertTrue(error.localizedDescription.contains("5 offene Entwürfe"))
        }
    }
}

final class PostWorkflowTests: XCTestCase {
    func testUploadStateNeverTreatsHandoffAsPublication() {
        XCTAssertEqual(UploadStateResolver.effective(stored: .handedOff, isPublished: false, isProductionReady: true, isScheduled: true), .handedOff)
        XCTAssertEqual(UploadStateResolver.effective(stored: .handedOff, isPublished: true, isProductionReady: true, isScheduled: true), .published)
        XCTAssertEqual(UploadStateResolver.effective(stored: nil, isPublished: false, isProductionReady: false, isScheduled: true), .planned)
        XCTAssertEqual(UploadStateResolver.effective(stored: nil, isPublished: false, isProductionReady: true, isScheduled: false), .ready)
        XCTAssertEqual(UploadStateResolver.effective(stored: .ready, isPublished: false, isProductionReady: false, isScheduled: false), .draft)
        XCTAssertEqual(UploadStateResolver.effective(stored: .failed, isPublished: false, isProductionReady: true, isScheduled: true), .failed)
    }

    func testAIDisclosureResolutionOrder() {
        XCTAssertEqual(AIDisclosure.resolve(post: .unset, series: .unset, format: .aiGenerated, account: .notAI), .aiGenerated)
        XCTAssertEqual(AIDisclosure.resolve(post: .notAI, series: .aiGenerated, format: nil, account: nil), .notAI)
        XCTAssertEqual(AIDisclosure.resolve(post: .unset, series: nil, format: nil, account: nil), .unset)
        XCTAssertTrue(AIDisclosure.partlyAI.requiresPlatformLabel)
    }

    func testPublishPreferencesRoundTripAndSummary() {
        var prefs = PublishPreferences()
        XCTAssertTrue(prefs.isEmpty)
        prefs.allowComments = false
        prefs.visibility = .followers
        let decoded = PublishPreferences.decode(prefs.encoded())
        XCTAssertEqual(decoded, prefs)
        XCTAssertEqual(decoded.summaryLines, ["Sichtbarkeit: Follower", "Kommentare: aus"])
        XCTAssertEqual(PublishPreferences.decode(Data()), PublishPreferences())
    }

    func testCompletenessAllowsPartialPosts() {
        let promptOnly = PostCompleteness(hasPrompt: true, mediaCount: 0, hasCaption: false, isScheduled: true, isProductionReady: false, aiDisclosure: .unset)
        XCTAssertEqual(promptOnly.missingForUpload, ["Medien", "Caption", "KI-Kennzeichnung"])
        XCTAssertEqual(promptOnly.progress, 0.4, accuracy: 0.001)
        let complete = PostCompleteness(hasPrompt: false, mediaCount: 8, hasCaption: true, isScheduled: true, isProductionReady: true, aiDisclosure: .aiGenerated)
        XCTAssertTrue(complete.isUploadReady)
    }

    func testDraftTitle() {
        let date = Date(timeIntervalSince1970: 1_764_423_120) // 29.11.2025 13:32 UTC
        let utc = TimeZone(identifier: "UTC")!
        XCTAssertEqual(DraftTitle.make(formatName: "Slideshow", date: date, timeZone: utc), "Slideshow-Entwurf 29.11. 13:32")
        XCTAssertEqual(DraftTitle.make(formatName: nil, date: date, timeZone: utc), "Entwurf 29.11. 13:32")
        XCTAssertTrue(DraftTitle.isBlank("  \n"))
    }

    func testCaptionBudgetHandles40kCharactersAndUnicode() {
        let long = String(repeating: "Frankfurt am Main 🌉 #skyline\n", count: 1400) // > 40 000 characters
        let evaluation = CaptionBudget.evaluate(long, limit: CaptionBudget.defaultTikTokPlanningLimit)
        XCTAssertGreaterThan(evaluation.characters, 40_000)
        XCTAssertTrue(evaluation.state.isExceeded)
        XCTAssertTrue(evaluation.exceedsInternalCapacity)
        XCTAssertEqual(CaptionBudget.evaluate("👨‍👩‍👧 ok", limit: 4000).characters, 4) // family emoji = 1 grapheme
        let start = Date()
        for _ in 0..<20 { _ = CaptionBudget.evaluate(long, limit: 4000) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 20, 0.05, "per-keystroke evaluation must stay cheap")
    }

    func testSlideOrderMoves() {
        let items = ["1", "2", "3", "4", "5", "6", "7", "8"]
        XCTAssertEqual(SlideOrder.move(items, from: 7, to: 0), ["8", "1", "2", "3", "4", "5", "6", "7"])
        XCTAssertEqual(SlideOrder.move(items, fromOffsets: IndexSet([0, 1]), toOffset: 4), ["3", "4", "1", "2", "5", "6", "7", "8"])
        XCTAssertEqual(SlideOrder.move(items, from: 9, to: 0), items)
        struct Slide { var name: String; var position: Int; var date: Date }
        let now = Date()
        let sorted = SlideOrder.sorted([Slide(name: "b", position: 1, date: now), Slide(name: "a", position: 0, date: now)],
                                       position: \.position, fallback: \.date)
        XCTAssertEqual(sorted.map(\.name), ["a", "b"])
    }
}

final class CreatorToolsTests: XCTestCase {
    func testSubtitleCuesSplitAndExport() {
        let words = [TranscriptWord(text: "Willkommen", start: 0.0, duration: 0.5), TranscriptWord(text: "in", start: 0.55, duration: 0.2),
                     TranscriptWord(text: "Frankfurt.", start: 0.8, duration: 0.6), TranscriptWord(text: "Heute", start: 2.5, duration: 0.4),
                     TranscriptWord(text: "zeigen", start: 2.95, duration: 0.4), TranscriptWord(text: "wir", start: 3.4, duration: 0.2)]
        let cues = SubtitleBuilder.cues(from: words)
        XCTAssertEqual(cues.map(\.text), ["Willkommen in Frankfurt.", "Heute zeigen wir"])
        let srt = SubtitleBuilder.srt(cues)
        XCTAssertTrue(srt.hasPrefix("1\n00:00:00,000 --> 00:00:01,400\nWillkommen in Frankfurt.\n"))
        XCTAssertTrue(SubtitleBuilder.vtt(cues).hasPrefix("WEBVTT\n\n00:00:00.000 --> 00:00:01.400\n"))
        let parsed = SubtitleBuilder.parseSRT(srt)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[1].start, 2.5, accuracy: 0.001)
        XCTAssertEqual(SubtitleBuilder.timestamp(3725.5, separator: ","), "01:02:05,500")
    }

    func testStabilizationReducesJitter() {
        // Shaky pan: steady drift of 2 px/frame plus ±6 px alternating shake.
        let deltas = (0..<60).map { i in MotionVector(dx: 2 + (i % 2 == 0 ? 6 : -6), dy: i % 2 == 0 ? -4 : 4) }
        let path = StabilizationMath.path(from: deltas)
        let smoothed = StabilizationMath.smooth(path, radius: 5)
        let corrections = StabilizationMath.corrections(path: path, smoothed: smoothed, maxShift: MotionVector(dx: 50, dy: 50))
        let corrected = zip(path, corrections).map { MotionVector(dx: $0.dx + $1.dx, dy: $0.dy + $1.dy) }
        let correctedDeltas = zip(corrected.dropFirst(), corrected).map { MotionVector(dx: $0.dx - $1.dx, dy: $0.dy - $1.dy) }
        XCTAssertLessThan(StabilizationMath.jitter(correctedDeltas), StabilizationMath.jitter(deltas) * 0.5)
        XCTAssertEqual(StabilizationMath.cropScale(maxShift: MotionVector(dx: 96, dy: 54), width: 1920, height: 1080), 1.1, accuracy: 0.001)
        let params = StabilizationMath.parameters(strength: 0.5, fps: 30, width: 1920, height: 1080)
        XCTAssertGreaterThan(params.radius, 2)
        XCTAssertEqual(params.maxShift.dx, 1920 * 0.065, accuracy: 0.01)
    }

    func testPostingTimeAdvisorRequiresSamplesAndIgnoresPaid() {
        let tz = TimeZone(identifier: "Europe/Berlin")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))! }
        var samples: [PerformanceSample] = []
        for day in 2...6 { samples.append(PerformanceSample(publishedAt: at(day, 18), normalizedViews: 5000)) }
        for day in 2...4 { samples.append(PerformanceSample(publishedAt: at(day, 12), normalizedViews: 1000)) }
        samples.append(PerformanceSample(publishedAt: at(7, 9), normalizedViews: 90_000, isPaid: true))
        samples.append(PerformanceSample(publishedAt: at(8, 9), normalizedViews: nil))
        let result = PostingTimeAdvisor.recommend(samples, grouping: .timeWindow, timeZone: tz)
        XCTAssertEqual(result.map(\.label), ["18–21 Uhr", "12–15 Uhr"])
        XCTAssertEqual(result.first?.sampleCount, 5)
        XCTAssertEqual(result.first?.confidence, .medium)
        XCTAssertTrue(PostingTimeAdvisor.recommend(Array(samples.prefix(2)), grouping: .weekday, timeZone: tz).isEmpty)
    }

    func testCampaignFigures() {
        let figures = CampaignFigures(budget: 100, spend: 80, views: 40_000, newFollowers: 160)
        XCTAssertEqual(figures.costPerView!, 0.002, accuracy: 0.000001)
        XCTAssertEqual(figures.costPerThousandViews!, 2, accuracy: 0.0001)
        XCTAssertEqual(figures.costPerFollower!, 0.5, accuracy: 0.0001)
        XCTAssertEqual(figures.budgetUsed!, 0.8, accuracy: 0.0001)
        XCTAssertNil(CampaignFigures(budget: nil, spend: 10, views: 0, newFollowers: nil).costPerView)
    }
}
