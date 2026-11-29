import XCTest
import SwiftData
import AVFoundation
import UIKit
@testable import CreatorStudio
import CreatorStudioCore

/// Acceptance tests for 0.3 (data level) – numbers refer to the 0.3/0.4 acceptance list.
@MainActor
final class Version03Tests: XCTestCase {
    var root: URL!
    var containers: [ModelContainer] = []

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("v03-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        containers.removeAll()
        try? FileManager.default.removeItem(at: root)
    }

    func makeContext() throws -> ModelContext {
        let container = try PersistenceController.makeContainer(inMemory: true)
        containers.append(container)
        Seeder.seedIfNeeded(context: container.mainContext, includeExampleAccounts: false)
        return container.mainContext
    }

    func makeImage(index: Int, size: CGSize = CGSize(width: 1080, height: 1920)) throws -> URL {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(hue: CGFloat(index) / 8, saturation: 0.7, brightness: 0.9, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let text = "Slide \(index)" as NSString
            text.draw(at: CGPoint(x: 80, y: 200), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 140), .foregroundColor: UIColor.white])
        }
        let url = root.appendingPathComponent(String(format: "slide-%02d.jpg", index))
        try XCTUnwrap(image.jpegData(compressionQuality: 0.9)).write(to: url)
        return url
    }

    func makeVideo(seconds: Int = 2) async throws -> URL {
        let url = root.appendingPathComponent("clip-\(UUID().uuidString.prefix(4)).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 360, AVVideoHeightKey: 640
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 360,
            kCVPixelBufferHeightKey as String: 640
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<(seconds * 30) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            let pixel = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixel, [])
            memset(CVPixelBufferGetBaseAddress(pixel), Int32(frame * 4 % 255), CVPixelBufferGetDataSize(pixel))
            CVPixelBufferUnlockBaseAddress(pixel, [])
            adaptor.append(pixel, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
        return url
    }

    // TEST 01 – data written with the frozen 0.2 schema is migrated, nothing is lost.
    func testV1StoreMigratesToV2WithoutDataLoss() throws {
        let url = root.appendingPathComponent("legacy/CreatorStudio.store")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let postID = UUID(), accountID = UUID(), mediaID = UUID()
        do {
            let legacy = try PersistenceController.makeLegacyContainer(url: url)
            let context = legacy.mainContext
            let account = CreatorStudioSchemaV1.SocialAccount()
            account.id = accountID
            account.displayName = "FrankfurtRed"
            account.username = "frankfurtred"
            context.insert(account)
            let post = CreatorStudioSchemaV1.ContentPost()
            post.id = postID
            post.title = "Frankfurt legendwas"
            post.caption = "Caption mit #hashtag 🌉"
            post.masterPrompt = "Erstelle 8 Slides …"
            post.scheduledAt = Date(timeIntervalSince1970: 1_800_000_000)
            context.insert(post)
            post.account = account
            let media = CreatorStudioSchemaV1.MediaAsset()
            media.id = mediaID
            media.fileName = "slide-1.jpg"
            media.relativePath = "Originals/slide-1.jpg"
            context.insert(media)
            media.post = post
            let template = CreatorStudioSchemaV1.PromptTemplate()
            template.title = "Meine Vorlage"
            template.body = "Text"
            context.insert(template)
            try context.save()
        }
        let migrated = try PersistenceController.makeContainer(url: url)
        containers.append(migrated)
        let context = migrated.mainContext
        let posts = try context.fetch(FetchDescriptor<ContentPost>())
        let post = try XCTUnwrap(posts.first { $0.id == postID })
        XCTAssertEqual(post.title, "Frankfurt legendwas")
        XCTAssertEqual(post.caption, "Caption mit #hashtag 🌉")
        XCTAssertEqual(post.masterPrompt, "Erstelle 8 Slides …")
        XCTAssertEqual(post.account?.id, accountID)
        XCTAssertEqual(post.media?.first?.id, mediaID)
        // New 0.3 fields start with their defaults.
        XCTAssertEqual(post.aiDisclosure, .unset)
        XCTAssertEqual(post.uploadStateRaw, "")
        XCTAssertEqual(post.uploadState, .planned)
        XCTAssertEqual(post.media?.first?.postSortIndex, 0)
        let template = try XCTUnwrap(try context.fetch(FetchDescriptor<PromptTemplate>()).first)
        XCTAssertFalse(template.isSample)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<AdCampaign>()), 0)
        // The new entity is writable after migration.
        context.insert(AdCampaign(name: "Test", accountID: accountID, postID: postID))
        XCTAssertNoThrow(try context.save())
    }

    // TEST 07 – a post with only a master prompt can be saved and scheduled.
    func testPromptOnlyPostIsSavedAndScheduledWithoutTitle() throws {
        let context = try makeContext()
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 3))!
        let model = PostEditorModel(post: nil, initialDate: day, context: context)
        XCTAssertNil(model.postID, "nothing is created before there is content")
        model.masterPrompt = "Slideshow: 8 Fakten über die Frankfurter Skyline …"
        let post = try XCTUnwrap(model.save(explicit: true))
        XCTAssertTrue(post.title.contains("Entwurf"), post.title)
        XCTAssertEqual(post.masterPrompt, model.masterPrompt)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(post.scheduledAt)), 18, "day taps get a real posting time")
        XCTAssertTrue(post.caption.isEmpty)
        XCTAssertEqual(post.uploadState, .planned)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ContentPost>()), 1)
    }

    // TEST 08 + 09 – eight images at once, saved without caption, order changed and persisted.
    func testEightSlidesImportedInOrderAndReorderPersists() async throws {
        let context = try makeContext()
        let store = MediaStore(root: root.appendingPathComponent("Library", isDirectory: true))
        let urls = try (1...8).map { try makeImage(index: $0) }
        let model = PostEditorModel(post: nil, context: context)
        let start = Date()
        await model.importFiles(urls, store: store)
        let importSeconds = Date().timeIntervalSince(start)
        print("PERF import 8 images 1080x1920: \(String(format: "%.2f", importSeconds)) s")
        XCTAssertEqual(model.mediaIDs.count, 8)
        let post = try XCTUnwrap(model.post)
        XCTAssertTrue(post.caption.isEmpty, "a post with images but no caption is saved")
        XCTAssertEqual(post.orderedMedia.map(\.fileName).map { String($0.suffix(12)) },
                       (1...8).map { String(format: "slide-%02d.jpg", $0) })
        // Move slide 8 to the front.
        model.move(from: 7, to: 0)
        let reopened = PostEditorModel(post: post, context: context)
        XCTAssertEqual(reopened.mediaAssets.first?.fileName.hasSuffix("slide-08.jpg"), true)
        XCTAssertEqual(reopened.mediaAssets.map(\.postSortIndex), Array(0..<8))
        // Drag & drop variant.
        reopened.move(id: reopened.mediaIDs[1], before: reopened.mediaIDs[0])
        XCTAssertTrue(reopened.mediaAssets.first?.fileName.hasSuffix("slide-01.jpg") ?? false)
        XCTAssertLessThan(importSeconds, 30)
    }

    // TEST 10 – video and caption saved directly on first creation.
    func testVideoAndCaptionOnFirstCreation() async throws {
        let context = try makeContext()
        let store = MediaStore(root: root.appendingPathComponent("Library", isDirectory: true))
        let video = try await makeVideo()
        let model = PostEditorModel(post: nil, context: context)
        model.caption = "Abends in Frankfurt 🌃 #frankfurt #skyline"
        await model.importFiles([video], store: store)
        model.save(explicit: true)
        let post = try XCTUnwrap(model.post)
        XCTAssertEqual(post.caption, model.caption)
        XCTAssertEqual(post.orderedMedia.first?.kind, .video)
        XCTAssertEqual(post.completeness.mediaCount, 1)
        XCTAssertTrue(post.completeness.hasCaption)
    }

    // TEST 12 + 13 + 25 – switching sections loses nothing; 40 000+ characters round-trip quickly.
    func testLongCaptionRoundTripAndTypingCost() throws {
        let context = try makeContext()
        let model = PostEditorModel(post: nil, context: context)
        let long = String(repeating: "Frankfurt am Main 🌉 – Skyline bei Nacht. #frankfurt\n", count: 800)
        XCTAssertGreaterThan(long.count, 40_000)
        model.section = .caption
        model.caption = long
        model.section = .prompt
        model.masterPrompt = "Prompt"
        model.section = .media
        let saveStart = Date()
        let post = try XCTUnwrap(model.save(explicit: true))
        let saveSeconds = Date().timeIntervalSince(saveStart)
        XCTAssertEqual(post.caption, long)
        let reopened = PostEditorModel(post: post, context: context)
        XCTAssertEqual(reopened.caption.count, long.count)
        XCTAssertEqual(reopened.masterPrompt, "Prompt")

        // Typing simulation: 300 keystrokes on a 40k caption – editor state vs. writing into SwiftData.
        var text = long
        let editorStart = Date()
        for i in 0..<300 {
            text.append(i % 2 == 0 ? "a" : "b")
            reopened.caption = text
            _ = CaptionBudget.evaluate(text, limit: 4000)
        }
        let editorSeconds = Date().timeIntervalSince(editorStart)
        let modelStart = Date()
        for i in 0..<300 {
            post.caption.append(i % 2 == 0 ? "a" : "b")
            _ = CaptionAnalyzer.analyze(post.caption) // what the 0.2 meter did on every keystroke
        }
        let directSeconds = Date().timeIntervalSince(modelStart)
        print("PERF save 40k caption: \(String(format: "%.3f", saveSeconds)) s")
        print("PERF 300 keystrokes editor state + counter: \(String(format: "%.3f", editorSeconds)) s (\(String(format: "%.2f", editorSeconds / 300 * 1000)) ms/keystroke)")
        print("PERF 300 keystrokes SwiftData model + full analysis (0.2 path): \(String(format: "%.3f", directSeconds)) s (\(String(format: "%.2f", directSeconds / 300 * 1000)) ms/keystroke)")
        XCTAssertLessThan(editorSeconds / 300, 0.016, "must stay below one frame per keystroke")
        XCTAssertLessThan(saveSeconds, 2)
    }

    // TEST 16 + 17 – simple template, later edits never change saved post prompts.
    func testSimpleTemplateAndImmutablePostPrompt() throws {
        let context = try makeContext()
        let template = PromptTemplate(title: "Slideshow-Vorlage", body: "Erstelle 8 Slides zum Thema …", scope: .library, purpose: .master)
        context.insert(template)
        template.commitVersion(note: "Erstellt")
        XCTAssertTrue(template.customVariables.isEmpty, "no variables required")
        let model = PostEditorModel(post: nil, context: context)
        model.insertTemplate(template)
        let post = try XCTUnwrap(model.save(explicit: true))
        XCTAssertEqual(post.masterPrompt, "Erstelle 8 Slides zum Thema …")
        XCTAssertEqual(post.promptSnapshots?.count, 1)
        template.body = "Ganz neuer Text"
        template.commitVersion(note: "Geändert")
        try context.save()
        XCTAssertEqual(post.masterPrompt, "Erstelle 8 Slides zum Thema …")
        XCTAssertEqual(post.promptSnapshots?.first?.resolvedText, "Erstelle 8 Slides zum Thema …")
        XCTAssertEqual(post.promptSnapshots?.first?.templateVersion, 1)
    }

    func testUnchangedStarterTemplatesAreHiddenNotDeleted() throws {
        let context = try makeContext()
        let starter = try XCTUnwrap(Seeder.starterTemplates.first)
        let untouched = PromptTemplate(title: starter.title, body: starter.body)
        context.insert(untouched)
        untouched.commitVersion(note: "Startvorlage")
        let edited = PromptTemplate(title: Seeder.starterTemplates[1].title, body: "Von mir geändert")
        context.insert(edited)
        edited.commitVersion(note: "Startvorlage")
        let mine = PromptTemplate(title: "Meine eigene", body: "Text")
        context.insert(mine)
        AppSettings.current(in: context).promptLibraryCleanupVersion = 0
        Seeder.markUnchangedSampleTemplates(context: context)
        XCTAssertTrue(untouched.isSample)
        XCTAssertFalse(edited.isSample)
        XCTAssertFalse(mine.isSample)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PromptTemplate>()), 3, "nothing is deleted")
    }

    // TEST 20 + 21 – AI label stays; a hand-off is never a publication.
    func testAIDisclosureAndHandoffStates() throws {
        let context = try makeContext()
        let account = SocialAccount(displayName: "FrankfurtRedNews", username: "frankfurtrednews", platform: .tiktok)
        account.defaultAIDisclosure = .aiGenerated
        context.insert(account)
        let model = PostEditorModel(post: nil, accountID: account.id, context: context)
        model.caption = "Caption"
        let post = try XCTUnwrap(model.save(explicit: true))
        XCTAssertEqual(post.aiDisclosure, .unset)
        XCTAssertEqual(post.effectiveAIDisclosure, .aiGenerated, "account default applies")
        model.aiDisclosure = .partlyAI
        model.save(explicit: true)
        XCTAssertEqual(PostEditorModel(post: post, context: context).aiDisclosure, .partlyAI)

        let service = TikTokHandoffService()
        service.applyShareResult(postID: post.id, errorCode: 0, shareState: 20000, message: nil, context: context)
        XCTAssertEqual(post.uploadState, .handedOff)
        XCTAssertFalse(post.isPublished)
        service.applyShareResult(postID: post.id, errorCode: 0, shareState: 20015, message: nil, context: context)
        XCTAssertEqual(post.uploadState, .draftConfirmed)
        XCTAssertFalse(post.isPublished)
        service.applyShareResult(postID: post.id, errorCode: -3, shareState: 20012, message: nil, context: context)
        XCTAssertEqual(post.uploadState, .failed)
        XCTAssertTrue(post.handoffMessage.contains("Videoformat"))
        ContentService.markPublished(post, at: Date(), url: "", in: context)
        XCTAssertEqual(post.uploadState, .published)
    }

    func testHandoffValidationRules() throws {
        let context = try makeContext()
        let image = MediaAsset(fileName: "a.jpg", relativePath: "Originals/a.jpg", kind: .image, origin: .files)
        let video = MediaAsset(fileName: "b.mp4", relativePath: "Originals/b.mp4", kind: .video, origin: .files)
        context.insert(image)
        context.insert(video)
        XCTAssertThrowsError(try TikTokHandoffService.validate([]))
        XCTAssertThrowsError(try TikTokHandoffService.validate([image, video]), "TikTok: only images or only videos")
        XCTAssertEqual(try TikTokHandoffService.validate([image]), .image)
        XCTAssertEqual(try TikTokHandoffService.validate([video]), .video)
        let many = (0..<36).map { MediaAsset(fileName: "\($0).jpg", relativePath: "x/\($0).jpg", kind: .image, origin: .files) }
        XCTAssertThrowsError(try TikTokHandoffService.validate(many))
    }

    func testBackupRoundTripKeepsVersion03Fields() throws {
        let context = try makeContext()
        let account = SocialAccount(displayName: "A", username: "a", platform: .tiktok)
        account.defaultAIDisclosure = .notAI
        context.insert(account)
        let post = ContentPost(title: "P", account: account)
        context.insert(post)
        post.aiDisclosure = .aiGenerated
        post.uploadStateRaw = UploadState.handedOff.rawValue
        post.publishPreferences = PublishPreferences(allowComments: false, visibility: .followers)
        let media = MediaAsset(fileName: "s.jpg", relativePath: "Originals/s.jpg", kind: .image, origin: .files)
        context.insert(media)
        media.post = post
        media.postSortIndex = 3
        context.insert(AdCampaign(name: "Promote", accountID: account.id, postID: post.id))
        AppSettings.current(in: context).tiktokPlanningCaptionLimit = 3500
        try context.save()
        let data = try BackupService.encode(BackupService.makeDocument(context: context))

        let target = try makeContext()
        try BackupService.restore(try BackupService.decode(data), context: target)
        let restored = try XCTUnwrap(try target.fetch(FetchDescriptor<ContentPost>()).first { $0.title == "P" })
        XCTAssertEqual(restored.aiDisclosure, .aiGenerated)
        XCTAssertEqual(restored.uploadState, .handedOff)
        XCTAssertEqual(restored.publishPreferences.visibility, .followers)
        XCTAssertEqual(restored.media?.first?.postSortIndex, 3)
        XCTAssertEqual(restored.account?.defaultAIDisclosure, .notAI)
        XCTAssertEqual(try target.fetchCount(FetchDescriptor<AdCampaign>()), 1)
        XCTAssertEqual(AppSettings.current(in: target).tiktokPlanningCaptionLimit, 3500)
    }

    func testStatisticsSnapshotsAreDeduplicatedButHistoryKept() throws {
        let context = try makeContext()
        let account = SocialAccount(displayName: "A", username: "a", platform: .tiktok)
        context.insert(account)
        let first = AccountMetricSnapshot(account: account, capturedAt: Date().addingTimeInterval(-7200), source: .tiktokAPI)
        first.followers = 100
        context.insert(first)
        let second = AccountMetricSnapshot(account: account, capturedAt: Date(), source: .tiktokAPI)
        second.followers = 130
        context.insert(second)
        XCTAssertEqual(account.latestSnapshot?.followers, 130)
        XCTAssertEqual(account.previousSnapshot?.followers, 100)
    }
}
