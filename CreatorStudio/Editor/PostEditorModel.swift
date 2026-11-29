import Foundation
import SwiftData
import SwiftUI
import PhotosUI
import Observation
import CreatorStudioCore

/// State of the integrated post editor (create and edit use the same model).
///
/// Performance design (see docs/PERFORMANCE_AUDIT.md): every text field is a separate stored
/// property, so typing in the caption only invalidates the caption views. Nothing is written
/// to SwiftData per keystroke – changes are applied in one batch after a 1.5 s pause, on
/// "Speichern", when the editor closes and when the app goes to the background.
@MainActor
@Observable
final class PostEditorModel {
    enum Section: String, CaseIterable, Identifiable {
        case prompt, media, caption
        var id: String { rawValue }
        var title: String {
            switch self {
            case .prompt: return "Masterprompt"
            case .media: return "Medien"
            case .caption: return "Caption"
            }
        }
        var symbol: String {
            switch self {
            case .prompt: return "text.quote"
            case .media: return "photo.stack"
            case .caption: return "text.bubble"
            }
        }
    }

    // MARK: Fields
    // Explicit observation accessors: each field is tracked on its own and every change
    // schedules the autosave (no per-keystroke database writes).
    @ObservationIgnored private var _title: String = ""
    var title: String {
        get { access(keyPath: \.title); return _title }
        set { withMutation(keyPath: \.title) { _title = newValue }; changed() }
    }
    @ObservationIgnored private var _accountID: UUID? = nil
    var accountID: UUID? {
        get { access(keyPath: \.accountID); return _accountID }
        set { withMutation(keyPath: \.accountID) { _accountID = newValue }; changed() }
    }
    @ObservationIgnored private var _formatID: UUID? = nil
    var formatID: UUID? {
        get { access(keyPath: \.formatID); return _formatID }
        set { withMutation(keyPath: \.formatID) { _formatID = newValue }; changed() }
    }
    @ObservationIgnored private var _statusID: UUID? = nil
    var statusID: UUID? {
        get { access(keyPath: \.statusID); return _statusID }
        set { withMutation(keyPath: \.statusID) { _statusID = newValue }; changed() }
    }
    @ObservationIgnored private var _categoryID: UUID? = nil
    var categoryID: UUID? {
        get { access(keyPath: \.categoryID); return _categoryID }
        set { withMutation(keyPath: \.categoryID) { _categoryID = newValue }; changed() }
    }
    @ObservationIgnored private var _seriesID: UUID? = nil
    var seriesID: UUID? {
        get { access(keyPath: \.seriesID); return _seriesID }
        set { withMutation(keyPath: \.seriesID) { _seriesID = newValue }; changed() }
    }
    @ObservationIgnored private var _hasSchedule: Bool = false
    var hasSchedule: Bool {
        get { access(keyPath: \.hasSchedule); return _hasSchedule }
        set { withMutation(keyPath: \.hasSchedule) { _hasSchedule = newValue }; changed() }
    }
    @ObservationIgnored private var _scheduledAt: Date = Date()
    var scheduledAt: Date {
        get { access(keyPath: \.scheduledAt); return _scheduledAt }
        set { withMutation(keyPath: \.scheduledAt) { _scheduledAt = newValue }; changed() }
    }
    @ObservationIgnored private var _masterPrompt: String = ""
    var masterPrompt: String {
        get { access(keyPath: \.masterPrompt); return _masterPrompt }
        set { withMutation(keyPath: \.masterPrompt) { _masterPrompt = newValue }; changed() }
    }
    @ObservationIgnored private var _caption: String = ""
    var caption: String {
        get { access(keyPath: \.caption); return _caption }
        set { withMutation(keyPath: \.caption) { _caption = newValue }; changed() }
    }
    @ObservationIgnored private var _voiceover: String = ""
    var voiceover: String {
        get { access(keyPath: \.voiceover); return _voiceover }
        set { withMutation(keyPath: \.voiceover) { _voiceover = newValue }; changed() }
    }
    @ObservationIgnored private var _notes: String = ""
    var notes: String {
        get { access(keyPath: \.notes); return _notes }
        set { withMutation(keyPath: \.notes) { _notes = newValue }; changed() }
    }
    @ObservationIgnored private var _aiDisclosure: AIDisclosure = .unset
    var aiDisclosure: AIDisclosure {
        get { access(keyPath: \.aiDisclosure); return _aiDisclosure }
        set { withMutation(keyPath: \.aiDisclosure) { _aiDisclosure = newValue }; changed() }
    }
    @ObservationIgnored private var _preferences: PublishPreferences = PublishPreferences()
    var preferences: PublishPreferences {
        get { access(keyPath: \.preferences); return _preferences }
        set { withMutation(keyPath: \.preferences) { _preferences = newValue }; changed() }
    }
    var section: Section = .prompt

    // MARK: State
    private(set) var postID: UUID?
    private(set) var mediaIDs: [UUID] = []
    private(set) var isDirty = false
    private(set) var lastSavedAt: Date?
    private(set) var saveError: String?
    private(set) var isImporting = false
    var toast: String?

    @ObservationIgnored private var loading = true
    @ObservationIgnored private var autosaveTask: Task<Void, Never>?
    @ObservationIgnored private var usedTemplate: (id: UUID, title: String, version: Int, purpose: PromptPurpose)?
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored let isNew: Bool
    @ObservationIgnored var onSaved: ((ContentPost) -> Void)?

    static let autosaveDelay: Duration = .milliseconds(1500)

    init(post: ContentPost?, initialDate: Date? = nil, accountID: UUID? = nil, context: ModelContext) {
        self.context = context
        self.isNew = post == nil
        if let post {
            load(post)
        } else {
            self.accountID = accountID
            if let initialDate {
                hasSchedule = true
                scheduledAt = Self.defaultTime(on: initialDate, accountID: accountID, context: context)
            }
            statusID = ContentService.firstStatus(role: .idea, in: context)?.id
            section = .prompt
        }
        loading = false
    }

    private func load(_ post: ContentPost) {
        postID = post.id
        title = post.title
        accountID = post.account?.id
        formatID = post.format?.id
        statusID = post.status?.id
        categoryID = post.category?.id
        seriesID = post.series?.id
        hasSchedule = post.scheduledAt != nil
        scheduledAt = post.scheduledAt ?? Date()
        masterPrompt = post.masterPrompt
        caption = post.caption
        voiceover = post.voiceoverText
        notes = post.notes
        aiDisclosure = post.aiDisclosure
        preferences = post.publishPreferences
        mediaIDs = post.orderedMedia.map(\.id)
        lastSavedAt = post.updatedAt
        section = post.masterPrompt.isEmpty && !(post.media ?? []).isEmpty ? .media : (post.masterPrompt.isEmpty && !post.caption.isEmpty ? .caption : .prompt)
    }

    /// Day taps in the calendar arrive at midnight – use the account's posting time for that weekday or 18:00.
    static func defaultTime(on date: Date, accountID: UUID?, context: ModelContext) -> Date {
        var calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: date)
        guard components.hour == 0, components.minute == 0 else { return date }
        var minutes = 18 * 60
        if let accountID, let account = fetchAccount(accountID, context: context) {
            calendar.timeZone = account.timeZone
            let weekday = calendar.component(.weekday, from: date)
            if let preset = account.activePostingTimes.first(where: { $0.weekday == weekday }) { minutes = preset.minuteOfDay }
        }
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date) ?? date
    }

    // MARK: Change tracking & saving

    private func changed() {
        guard !loading else { return }
        if !isDirty { isDirty = true }
        scheduleAutosave()
    }

    func scheduleAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.autosaveDelay)
            guard !Task.isCancelled else { return }
            self?.save(explicit: false)
        }
    }

    var hasMeaningfulContent: Bool {
        !DraftTitle.isBlank(title) || !masterPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !mediaIDs.isEmpty || hasSchedule
            || !voiceover.isEmpty || !notes.isEmpty
    }

    var post: ContentPost? {
        guard let postID else { return nil }
        return Self.fetchPost(postID, context: context)
    }

    /// Writes all fields in one batch. Unfinished posts are always allowed – nothing is required.
    @discardableResult
    func save(explicit: Bool) -> ContentPost? {
        autosaveTask?.cancel()
        guard isDirty || explicit || postID == nil else { return post }
        guard postID != nil || hasMeaningfulContent || explicit else { return nil }
        let account = accountID.flatMap { Self.fetchAccount($0, context: context) }
        let format = formatID.flatMap { id in (try? context.fetch(FetchDescriptor<ContentFormat>(predicate: #Predicate { $0.id == id })))?.first }
        let target: ContentPost
        if let existing = post {
            target = existing
        } else {
            target = ContentService.createPost(title: effectiveTitle(formatName: format?.name), account: account, format: format,
                                               scheduledAt: hasSchedule ? scheduledAt : nil, in: context)
            target.hashtags = "" // hashtags belong into the caption in the 0.3 workflow
            postID = target.id
        }
        apply(to: target, account: account, format: format)
        if let template = usedTemplate {
            let snapshot = PostPromptSnapshot(templateID: template.id, templateTitle: template.title, templateVersion: template.version,
                                              purpose: template.purpose, resolvedText: masterPrompt, values: [:])
            context.insert(snapshot)
            snapshot.post = target
            usedTemplate = nil
        }
        do {
            try context.save()
            isDirty = false
            saveError = nil
            lastSavedAt = Date()
            onSaved?(target)
        } catch {
            saveError = "Speichern fehlgeschlagen: \(error.localizedDescription)"
        }
        return target
    }

    func effectiveTitle(formatName: String?) -> String {
        DraftTitle.isBlank(title) ? DraftTitle.make(formatName: formatName, date: Date()) : title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func apply(to post: ContentPost, account: SocialAccount?, format: ContentFormat?) {
        let formatName = format?.name
        let newTitle = effectiveTitle(formatName: formatName)
        if post.title != newTitle { post.title = newTitle }
        if DraftTitle.isBlank(title) { loadingSilently { title = newTitle } }
        if post.account?.id != account?.id {
            post.account = account
            if let account { post.platformRaw = account.platformRaw; post.timeZoneID = account.timeZoneID }
            for asset in post.media ?? [] where asset.account == nil { asset.account = account }
        }
        if post.format?.id != format?.id { post.format = format }
        if post.status?.id != statusID {
            post.status = statusID.flatMap { id in (try? context.fetch(FetchDescriptor<ProductionStatus>(predicate: #Predicate { $0.id == id })))?.first }
        }
        if post.category?.id != categoryID {
            post.category = categoryID.flatMap { id in (try? context.fetch(FetchDescriptor<ContentCategory>(predicate: #Predicate { $0.id == id })))?.first }
        }
        if post.series?.id != seriesID {
            post.series = seriesID.flatMap { id in (try? context.fetch(FetchDescriptor<ContentSeries>(predicate: #Predicate { $0.id == id })))?.first }
        }
        let newDate: Date? = hasSchedule ? scheduledAt : nil
        if post.scheduledAt != newDate {
            post.scheduledAt = newDate
            if newDate != nil, post.reminderMinutesBefore == nil {
                post.reminderMinutesBefore = AppSettings.current(in: context).defaultReminderMinutes
            }
        }
        if post.masterPrompt != masterPrompt { post.masterPrompt = masterPrompt; post.masterPromptUpdatedAt = Date() }
        if post.caption != caption { post.caption = caption }
        if post.voiceoverText != voiceover { post.voiceoverText = voiceover }
        if post.notes != notes { post.notes = notes }
        if post.aiDisclosure != aiDisclosure { post.aiDisclosure = aiDisclosure }
        if post.publishPreferences != preferences { post.publishPreferences = preferences }
        post.touch()
    }

    private func loadingSilently(_ change: () -> Void) {
        loading = true
        change()
        loading = false
    }

    // MARK: Prompt templates

    func insertTemplate(_ template: PromptTemplate) {
        let body = template.body
        masterPrompt = masterPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? body : masterPrompt + "\n\n" + body
        usedTemplate = (template.id, template.title, template.currentVersion, template.purpose)
        template.usageCount += 1
        toast = "Vorlage „\(template.title)“ eingefügt"
    }

    // MARK: Media

    var mediaAssets: [MediaAsset] {
        guard let post else { return [] }
        let byID = Dictionary((post.media ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return mediaIDs.compactMap { byID[$0] }
    }

    /// Media needs a post to belong to – create the draft on the fly (no extra step for the user).
    private func ensurePost() -> ContentPost? {
        if let post { return post }
        return save(explicit: true)
    }

    func importPhotos(_ items: [PhotosPickerItem], store: MediaStore) async {
        guard !items.isEmpty, let post = ensurePost() else { return }
        isImporting = true
        defer { isImporting = false }
        let outcome = await MediaImporter.importPhotos(items, store: store, context: context, account: post.account, post: post)
        attach(outcome.imported, to: post)
        toast = outcome.message
    }

    func importFiles(_ urls: [URL], store: MediaStore) async {
        guard !urls.isEmpty, let post = ensurePost() else { return }
        isImporting = true
        defer { isImporting = false }
        let outcome = await MediaImporter.importFiles(urls, store: store, context: context, account: post.account, post: post)
        attach(outcome.imported, to: post)
        toast = outcome.message
    }

    func attachLibraryAssets(_ assets: [MediaAsset]) {
        guard !assets.isEmpty, let post = ensurePost() else { return }
        attach(assets, to: post)
        toast = "\(assets.count) Datei(en) zugeordnet"
    }

    private func attach(_ assets: [MediaAsset], to post: ContentPost) {
        var ids = mediaIDs
        for asset in assets {
            if asset.post?.id != post.id { asset.post = post }
            if asset.account == nil { asset.account = post.account }
            if !ids.contains(asset.id) { ids.append(asset.id) }
        }
        mediaIDs = ids
        persistOrder()
    }

    func move(from source: Int, to destination: Int) {
        mediaIDs = SlideOrder.move(mediaIDs, from: source, to: destination)
        persistOrder()
        Haptics.selection()
    }

    func move(id: UUID, before target: UUID) {
        guard let from = mediaIDs.firstIndex(of: id), let to = mediaIDs.firstIndex(of: target), from != to else { return }
        move(from: from, to: to)
    }

    /// Detaches from the post; the file stays in the media library (originals are never deleted here).
    func remove(_ id: UUID) {
        guard let asset = mediaAssets.first(where: { $0.id == id }) else { return }
        asset.post = nil
        mediaIDs.removeAll { $0 == id }
        persistOrder()
        toast = "Vom Beitrag entfernt (bleibt in der Medienbibliothek)"
    }

    func replace(_ id: UUID, with items: [PhotosPickerItem], store: MediaStore) async {
        guard mediaIDs.contains(id), let post else { return }
        isImporting = true
        defer { isImporting = false }
        let outcome = await MediaImporter.importPhotos(items, store: store, context: context, account: post.account, post: post)
        guard let newAsset = outcome.imported.first else { toast = outcome.message; return }
        if let old = mediaAssets.first(where: { $0.id == id }) { old.post = nil }
        newAsset.post = post
        var ids = mediaIDs
        ids.removeAll { $0 == newAsset.id }
        if let slot = ids.firstIndex(of: id) { ids[slot] = newAsset.id } else { ids.append(newAsset.id) }
        mediaIDs = ids
        persistOrder()
        toast = "Ersetzt"
    }

    func reloadMedia() {
        guard let post else { return }
        let ordered = post.orderedMedia.map(\.id)
        if ordered != mediaIDs { mediaIDs = ordered }
    }

    private func persistOrder() {
        for (index, asset) in mediaAssets.enumerated() where asset.postSortIndex != index { asset.postSortIndex = index }
        post?.touch()
        try? context.save()
    }

    // MARK: Lookups

    static func fetchPost(_ id: UUID, context: ModelContext) -> ContentPost? {
        (try? context.fetch(FetchDescriptor<ContentPost>(predicate: #Predicate { $0.id == id })))?.first
    }

    static func fetchAccount(_ id: UUID, context: ModelContext) -> SocialAccount? {
        (try? context.fetch(FetchDescriptor<SocialAccount>(predicate: #Predicate { $0.id == id })))?.first
    }

    var completeness: PostCompleteness {
        let account = accountID.flatMap { Self.fetchAccount($0, context: context) }
        let post = self.post
        let effectiveAI = AIDisclosure.resolve(post: aiDisclosure, series: post?.series?.defaultAIDisclosure,
                                               format: post?.format?.defaultAIDisclosure, account: account?.defaultAIDisclosure)
        return PostCompleteness(hasPrompt: !masterPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, mediaCount: mediaIDs.count,
                                hasCaption: !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, isScheduled: hasSchedule,
                                isProductionReady: post?.isReady ?? false, aiDisclosure: effectiveAI)
    }
}
