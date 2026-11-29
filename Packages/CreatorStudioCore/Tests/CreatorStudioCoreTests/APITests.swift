import XCTest
@testable import CreatorStudioCore

final class PlatformAPITests: XCTestCase {
    func testTikTokUserInfoParsing() throws {
        let json = """
        {"data":{"user":{"open_id":"abc","display_name":"FrankfurtRed","username":"frankfurtred","follower_count":1520,
        "following_count":12,"likes_count":48000,"video_count":87}},"error":{"code":"ok","message":"","log_id":"x"}}
        """
        let stats = try TikTokDisplayAPI.parseUserInfo(Data(json.utf8), fetchedAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(stats.followers, 1520)
        XCTAssertEqual(stats.likes, 48000)
        XCTAssertEqual(stats.videoCount, 87)
        XCTAssertTrue(stats.unavailableFields.isEmpty)
    }

    func testTikTokMissingScopeAndError() throws {
        let partial = #"{"data":{"user":{"open_id":"abc","display_name":"X"}},"error":{"code":"ok"}}"#
        let stats = try TikTokDisplayAPI.parseUserInfo(Data(partial.utf8))
        XCTAssertNil(stats.followers)
        XCTAssertTrue(stats.unavailableFields.contains("follower_count"))
        let failure = #"{"data":{},"error":{"code":"access_token_invalid","message":"The access token is invalid"}}"#
        XCTAssertThrowsError(try TikTokDisplayAPI.parseUserInfo(Data(failure.utf8)))
    }

    func testTikTokRequestsUseOfficialEndpoints() throws {
        let info = TikTokDisplayAPI.userInfoRequest(accessToken: "t")
        XCTAssertEqual(info.url?.host, "open.tiktokapis.com")
        XCTAssertTrue(info.url!.absoluteString.contains("follower_count"))
        let list = try TikTokDisplayAPI.videoListRequest(accessToken: "t", maxCount: 50)
        XCTAssertEqual(list.httpMethod, "POST")
        let body = try JSONDecoder().decode([String: Int].self, from: list.httpBody!)
        XCTAssertEqual(body["max_count"], 20)
    }

    func testYouTubeChannelAndVideos() throws {
        let channel = """
        {"items":[{"id":"UC123","snippet":{"title":"Kanal","customUrl":"@kanal"},
        "statistics":{"viewCount":"10000","subscriberCount":"1230","hiddenSubscriberCount":false,"videoCount":"42"},
        "contentDetails":{"relatedPlaylists":{"uploads":"UU123"}}}]}
        """
        let parsed = try YouTubeDataAPI.parseChannel(Data(channel.utf8))
        XCTAssertEqual(parsed.stats.followers, 1230)
        XCTAssertEqual(parsed.stats.totalViews, 10000)
        XCTAssertEqual(parsed.uploadsPlaylistID, "UU123")
        XCTAssertThrowsError(try YouTubeDataAPI.parseChannel(Data(#"{"items":[]}"#.utf8)))
        let videos = """
        {"items":[{"id":"dQw4w9WgXcQ","snippet":{"title":"Short","publishedAt":"2026-11-01T18:00:00Z"},
        "statistics":{"viewCount":"500","likeCount":"40","commentCount":"3"},"contentDetails":{"duration":"PT58S"}}]}
        """
        let list = try YouTubeDataAPI.parseVideos(Data(videos.utf8))
        XCTAssertEqual(list.first?.views, 500)
        XCTAssertEqual(list.first?.durationSeconds, 58)
        XCTAssertEqual(YouTubeDataAPI.parseISODuration("PT1H2M3S"), 3723)
        XCTAssertEqual(YouTubeDataAPI.channelRequest(handleOrID: "kanal", apiKey: "k").url?.query?.contains("forHandle=@kanal"), true)
    }

    func testInstagramParsing() throws {
        let me = #"{"user_id":"1789","username":"frankfurtred","followers_count":900,"follows_count":10,"media_count":55}"#
        let stats = try InstagramGraphAPI.parseMe(Data(me.utf8))
        XCTAssertEqual(stats.followers, 900)
        XCTAssertEqual(stats.videoCount, 55)
        let media = #"{"data":[{"id":"1","caption":"Hallo","permalink":"https://www.instagram.com/p/x/","timestamp":"2026-11-01T18:00:00+0000","like_count":12,"comments_count":2}]}"#
        let posts = try InstagramGraphAPI.parseMedia(Data(media.utf8))
        XCTAssertEqual(posts.first?.likes, 12)
        XCTAssertNotNil(posts.first?.publishedAt)
        XCTAssertThrowsError(try InstagramGraphAPI.checkError(Data(#"{"error":{"message":"Invalid OAuth access token","code":190}}"#.utf8), statusCode: 400))
    }
}

final class MediaServiceAPITests: XCTestCase {
    func testBaseURLNormalisation() {
        XCTAssertEqual(MediaServiceClient.normalizeBaseURL("192.168.1.20:8787/")?.absoluteString, "http://192.168.1.20:8787")
        XCTAssertEqual(MediaServiceClient.normalizeBaseURL("https://mac.tailnet.ts.net")?.absoluteString, "https://mac.tailnet.ts.net")
        XCTAssertNil(MediaServiceClient.normalizeBaseURL(""))
        XCTAssertNil(MediaServiceClient.normalizeBaseURL("http://user:pw@host"))
    }

    func testRequestsCarryBearerToken() throws {
        let client = MediaServiceClient(baseURL: URL(string: "http://mac.local:8787")!, token: "secret")
        let request = client.request("v1/health")
        XCTAssertEqual(request.url?.absoluteString, "http://mac.local:8787/v1/health")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        XCTAssertEqual(client.fileRequest(jobID: "abc").url?.path, "/v1/jobs/abc/file")
    }

    func testDecodingAndErrorMapping() throws {
        let job = #"{"id":"j1","state":"completed","progress":1.0,"file":{"name":"j1.mp4","size_bytes":1234,"sha256":"ab","mime_type":"video/mp4","duration_seconds":12.5,"width":1080,"height":1920}}"#
        let decoded: MediaServiceJob = try MediaServiceClient.decode(data: Data(job.utf8), statusCode: 200)
        XCTAssertEqual(decoded.state, .completed)
        XCTAssertEqual(decoded.file?.sizeBytes, 1234)
        XCTAssertThrowsError(try MediaServiceClient.decode(data: Data(), statusCode: 401) as MediaServiceJob) { error in
            XCTAssertEqual(error as? MediaServiceError, .unauthorized)
        }
        XCTAssertThrowsError(try MediaServiceClient.decode(data: Data(#"{"detail":"Plattform nicht erlaubt"}"#.utf8), statusCode: 422) as MediaServiceJob) { error in
            XCTAssertEqual(error as? MediaServiceError, .rejected("Plattform nicht erlaubt"))
        }
        let request = MediaServiceJobRequest(url: "https://youtu.be/dQw4w9WgXcQ", formatID: "best", container: "mp4", rightsBasis: .ownContent)
        let json = String(data: try JSONEncoder().encode(request), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"rights_basis\":\"own_content\""))
    }

    func testFormatting() {
        XCTAssertEqual(CoreFormat.bytes(25_000_000), "25 MB")
        XCTAssertEqual(CoreFormat.duration(65), "1:05")
        XCTAssertEqual(CoreFormat.duration(3723), "1:02:03")
        XCTAssertEqual(CoreFormat.integer(12345), "12.345")
    }
}
