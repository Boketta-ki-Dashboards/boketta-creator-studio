import SwiftUI
import UIKit
import SwiftData
import PhotosUI
import CreatorStudioCore

struct AccountListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @State private var editorAccount: SocialAccount?
    @State private var showsNew = false
    @State private var accountToDelete: SocialAccount?
    @State private var connecting = false
    @State private var connectError: String?
    @State private var connectedAccount: SocialAccount?

    var body: some View {
        List {
            Section {
                PageHeader(eyebrow: "Social Keyring", title: "Deine Accounts.", subtitle: "Beliebig viele Accounts auf TikTok, Instagram, YouTube und eigenen Plattformen.")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            let active = accounts.filter { !$0.isArchived }
            Section("Aktiv (\(active.count))") {
                if active.isEmpty {
                    EmptyStateView(symbol: "person.crop.circle.badge.plus", title: "Noch keine Accounts",
                                   message: "Lege deinen ersten Account an.", actionTitle: "Account anlegen") { showsNew = true }
                }
                ForEach(active) { account in
                    NavigationLink(value: account) { AccountRow(account: account) }
                        .swipeActions(edge: .trailing) {
                            Button("Löschen", systemImage: "trash", role: .destructive) { accountToDelete = account }
                            Button("Archivieren", systemImage: "archivebox") { account.isArchived = true }.tint(Theme.warning)
                        }
                        .contextMenu {
                            Button("Bearbeiten", systemImage: "pencil") { editorAccount = account }
                            Button("Archivieren", systemImage: "archivebox") { account.isArchived = true }
                            Button("Löschen …", systemImage: "trash", role: .destructive) { accountToDelete = account }
                        }
                }
                .onMove(perform: move)
            }
            Section {
                Button {
                    Task { await addTikTokAccount() }
                } label: {
                    HStack(spacing: 12) {
                        SymbolTile(symbol: "music.note", colorHex: "#111111", size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(connecting ? "Anmeldung läuft …" : "TikTok-Account verbinden").font(.headline).foregroundStyle(Theme.ink)
                            Text("Offizielle Anmeldung · Profil und Live-Statistiken werden übernommen").font(.caption).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        if connecting { ProgressView() } else { Image(systemName: "chevron.right").foregroundStyle(Theme.micro) }
                    }
                }
                .disabled(connecting)
                if let connectError { ErrorBanner(message: connectError) }
            }
            let archived = accounts.filter(\.isArchived)
            if !archived.isEmpty {
                Section("Archiviert") {
                    ForEach(archived) { account in
                        NavigationLink(value: account) { AccountRow(account: account).opacity(0.6) }
                            .swipeActions {
                                Button("Reaktivieren", systemImage: "arrow.uturn.backward") { account.isArchived = false }.tint(Theme.mint)
                                Button("Löschen", systemImage: "trash", role: .destructive) { accountToDelete = account }
                            }
                    }
                }
            }
        }
        .bokettaScreen()
        .navigationTitle("Accounts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsNew = true } label: { Label("Account hinzufügen", systemImage: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .sheet(isPresented: $showsNew) { AccountEditorView(account: nil) }
        .sheet(item: $editorAccount) { AccountEditorView(account: $0) }
        .sheet(item: $accountToDelete) { AccountDeleteSheet(account: $0) }
        .navigationDestination(item: $connectedAccount) { AccountDetailView(account: $0) }
    }

    /// Account hinzufügen → TikTok → offizielle Anmeldung → Profil übernehmen → Statistiken laden.
    /// Nothing remains if the login is cancelled.
    private func addTikTokAccount() async {
        connecting = true
        connectError = nil
        defer { connecting = false }
        let nextIndex = (accounts.map(\.sortIndex).max() ?? -1) + 1
        let account = SocialAccount(displayName: "TikTok-Account", username: "", platform: .tiktok, colorHex: "#111111",
                                    symbolName: "music.note", sortIndex: nextIndex)
        account.timeZoneID = TimeZone.current.identifier
        context.insert(account)
        do {
            try await PlatformAuthCoordinator.shared.connectTikTok(account: account, context: context)
            _ = try? await PlatformSyncService.sync(account, in: context)
            if let name = account.connection?.profileDisplayName, !name.isEmpty { account.displayName = name }
            if let username = account.connection?.profileUsername, !username.isEmpty { account.username = username }
            try? context.save()
            Haptics.success()
            connectedAccount = account
        } catch {
            if let connection = account.connection { context.delete(connection) }
            context.delete(account)
            try? context.save()
            if case PlatformAuthCoordinator.AuthError.cancelled = error { return }
            connectError = error.localizedDescription
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var active = accounts.filter { !$0.isArchived }
        active.move(fromOffsets: source, toOffset: destination)
        for (index, account) in active.enumerated() { account.sortIndex = index }
    }
}

struct AccountRow: View {
    var account: SocialAccount

    var body: some View {
        HStack(spacing: 12) {
            AccountAvatar(account: account, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(account.displayName).font(.headline).foregroundStyle(Theme.ink).lineLimit(1)
                Text(account.handle.isEmpty ? account.platformName : "\(account.handle) · \(account.platformName)")
                    .font(.caption).foregroundStyle(Theme.sub).lineLimit(1)
                Badge(text: account.connectionKind.displayName,
                      symbol: account.connectionKind == .authenticated ? "checkmark.seal" : "iphone",
                      color: account.connectionKind == .authenticated ? Theme.success : Theme.sub)
            }
            Spacer()
            if let followers = account.latestSnapshot?.followers {
                VStack(alignment: .trailing) {
                    Text(CoreFormat.compact(Double(followers))).font(.subheadline.bold().monospacedDigit())
                    Text("Follower").font(.caption2).foregroundStyle(Theme.micro)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Detail

struct AccountDetailView: View {
    @Bindable var account: SocialAccount
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var showsEditor = false
    @State private var showsMetricEntry = false
    @State private var showsDelete = false
    @State private var syncMessage: String?
    @State private var syncError: String?
    @State private var isSyncing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                statistics
                PostingTimesEditor(account: account)
                defaults
                PlatformConnectionSection(account: account)
                relatedContent
                if !account.notes.isEmpty {
                    SectionCard("Notizen", symbol: "note.text") { Text(account.notes).font(.body).foregroundStyle(Theme.ink) }
                }
            }
            .pageWidth(900)
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle(account.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Bearbeiten", systemImage: "pencil") { showsEditor = true }
                    Button("Neuer Beitrag", systemImage: "square.and.pencil") { router.sheet = .newPost(date: nil, accountID: account.id) }
                    Button(account.isArchived ? "Reaktivieren" : "Archivieren", systemImage: "archivebox") { account.isArchived.toggle() }
                    Divider()
                    Button("Löschen …", systemImage: "trash", role: .destructive) { showsDelete = true }
                } label: {
                    Label("Aktionen", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showsEditor) { AccountEditorView(account: account) }
        .sheet(isPresented: $showsMetricEntry) { AccountMetricEntrySheet(account: account) }
        .sheet(isPresented: $showsDelete) { AccountDeleteSheet(account: account) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            AccountAvatar(account: account, size: 72)
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(account.platformName)
                Text(account.displayName).font(.system(.title, weight: .heavy)).tracking(-0.8).foregroundStyle(Theme.headline)
                HStack(spacing: 8) {
                    if !account.handle.isEmpty { Text(account.handle).font(.subheadline).foregroundStyle(Theme.sub) }
                    Badge(text: account.connectionKind.displayName, symbol: account.connectionKind == .authenticated ? "checkmark.seal" : "iphone",
                          color: account.connectionKind == .authenticated ? Theme.success : Theme.sub)
                    if account.isArchived { Badge(text: "Archiviert", symbol: "archivebox", color: Theme.warning) }
                }
                if let url = account.profileURL {
                    Link(destination: url) { Label("Profil öffnen", systemImage: "arrow.up.right.square").font(.footnote.weight(.semibold)) }
                }
            }
            Spacer()
        }
        .glassCard()
    }

    private var statistics: some View {
        let snapshot = account.latestSnapshot
        return SectionCard("Statistiken", symbol: "chart.bar", trailing: {
            FreshnessBadge(freshness: MetricFreshness.evaluate(snapshot))
        }) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 10)], spacing: 10) {
                StatTile(value: snapshot?.followers.map { CoreFormat.integer($0) } ?? "–", label: "Follower")
                StatTile(value: snapshot?.likes.map { CoreFormat.compact(Double($0)) } ?? "–", label: "Erhaltene Likes")
                StatTile(value: snapshot?.videoCount.map(String.init) ?? "–", label: "Veröffentlichte Videos")
                StatTile(value: snapshot?.following.map(String.init) ?? "–", label: "Following")
            }
            if let snapshot {
                Text("Quelle: \(snapshot.source.displayName) · Stand \(snapshot.capturedAt.formatted(date: .abbreviated, time: .shortened)) · gespeichert \(snapshot.recordedAt.formatted(date: .abbreviated, time: .shortened))\(snapshot.note.isEmpty ? "" : " · \(snapshot.note)")")
                    .font(.caption).foregroundStyle(Theme.sub)
            } else {
                Text("Noch keine Werte. Trage Zahlen manuell ein, importiere eine CSV oder verbinde eine offizielle Schnittstelle.")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
            if let syncMessage { NoticeBanner(text: syncMessage, symbol: "checkmark.circle") }
            if let syncError { ErrorBanner(title: "Aktualisierung fehlgeschlagen", message: syncError) }
            HStack {
                Button { showsMetricEntry = true } label: { Label("Werte erfassen", systemImage: "square.and.pencil") }
                    .buttonStyle(.boketta(.secondary, compact: true))
                if PlatformSyncService.canSync(account) {
                    Button {
                        Task { await sync() }
                    } label: {
                        Label(isSyncing ? "Aktualisiere …" : "Live aktualisieren", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.boketta(.primary, compact: true))
                    .disabled(isSyncing)
                }
                NavigationLink(value: AppModule.analytics) { Label("Analytics", systemImage: "chart.xyaxis.line") }
                    .buttonStyle(.boketta(.ghost, compact: true))
            }
            let history = account.sortedSnapshots.suffix(8).reversed()
            if !history.isEmpty {
                Divider()
                Eyebrow("Verlauf")
                ForEach(Array(history)) { item in
                    HStack {
                        Text(item.capturedAt.formatted(date: .abbreviated, time: .omitted)).font(.caption.monospacedDigit())
                        Spacer()
                        Text(item.followers.map { "\(CoreFormat.integer($0)) Follower" } ?? "–").font(.caption)
                        Badge(text: item.source.displayName, color: item.source.isLive ? Theme.success : Theme.info)
                    }
                    .contextMenu {
                        Button("Messwert löschen", systemImage: "trash", role: .destructive) { context.delete(item) }
                    }
                }
            }
        }
    }

    private var defaults: some View {
        SectionCard("Standards & Richtlinien", symbol: "slider.horizontal.3", trailing: {
            Button("Bearbeiten") { showsEditor = true }.buttonStyle(.bokettaGhost)
        }) {
            defaultRow("Sprache", account.language)
            defaultRow("Zielgruppe", account.audience)
            defaultRow("Zeitzone", account.timeZoneID)
            defaultRow("Postingziel", "\(account.weeklyPostingGoal) Beiträge pro Woche")
            defaultRow("Caption-Limit", "\(account.effectiveCaptionLimit) Zeichen\(account.captionLimit == 0 ? " (Plattformstandard)" : "")")
            defaultRow("Standard-Hashtags", account.defaultHashtags, copy: true)
            defaultRow("Standard-CTA", account.defaultCTA, copy: true)
            defaultRow("Caption-Vorlage", account.captionTemplate, copy: true)
            defaultRow("Designrichtlinien", account.designGuidelines, copy: true)
        }
    }

    @ViewBuilder
    private func defaultRow(_ label: String, _ value: String, copy: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label).frame(width: 120, alignment: .leading)
            Text(value.isEmpty ? "–" : value).font(.subheadline).foregroundStyle(value.isEmpty ? Theme.micro : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copy && !value.isEmpty { CopyButton(text: value, compact: true) }
        }
    }

    private var relatedContent: some View {
        SectionCard("Verknüpfte Inhalte", symbol: "link") {
            let posts = (account.posts ?? []).filter { !$0.isArchived }
            HStack(spacing: 10) {
                StatTile(value: "\(posts.count)", label: "Beiträge")
                StatTile(value: "\(account.series?.count ?? 0)", label: "Serien")
                StatTile(value: "\(account.mediaAssets?.count ?? 0)", label: "Medien")
                StatTile(value: "\(account.promptTemplates?.count ?? 0)", label: "Prompts")
            }
            ForEach((account.series ?? []).filter { !$0.isArchived }) { series in
                NavigationLink(value: series) {
                    Label(series.name, systemImage: series.symbolName).font(.subheadline)
                }
            }
            ForEach((account.promptTemplates ?? []).filter { $0.scope == .account }) { template in
                NavigationLink(value: template) {
                    Label("\(template.title) · Account-Standard", systemImage: "text.quote").font(.subheadline)
                }
            }
        }
    }

    private func sync() async {
        isSyncing = true
        syncError = nil
        syncMessage = nil
        do {
            syncMessage = try await PlatformSyncService.sync(account, in: context)
            Haptics.success()
        } catch {
            syncError = error.localizedDescription
        }
        isSyncing = false
    }
}

// MARK: - Editor

struct AccountEditorView: View {
    var account: SocialAccount?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SocialAccount.sortIndex) private var allAccounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]

    @State private var displayName = ""
    @State private var username = ""
    @State private var platform: SocialPlatform = .tiktok
    @State private var customPlatformName = ""
    @State private var profileURL = ""
    @State private var bio = ""
    @State private var colorHex = "#00674F"
    @State private var symbolName = "person.crop.circle"
    @State private var language = "Deutsch"
    @State private var audience = ""
    @State private var timeZoneID = TimeZone.current.identifier
    @State private var weeklyGoal = 7
    @State private var captionLimit = 0
    @State private var hashtags = ""
    @State private var cta = ""
    @State private var captionTemplate = ""
    @State private var designGuidelines = ""
    @State private var notes = ""
    @State private var formatIDs: Set<UUID> = []
    @State private var categoryIDs: Set<UUID> = []
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil") {
                    HStack(spacing: 14) {
                        ZStack {
                            if let imageData, let image = UIImage(data: imageData) {
                                Image(uiImage: image).resizable().scaledToFill()
                            } else {
                                SymbolTile(symbol: symbolName, colorHex: colorHex, size: 64)
                            }
                        }
                        .frame(width: 64, height: 64).clipShape(Circle())
                        VStack(alignment: .leading) {
                            PhotosPicker(selection: $photoItem, matching: .images) { Label("Profilbild wählen", systemImage: "photo") }
                            if imageData != nil { Button("Profilbild entfernen", role: .destructive) { imageData = nil } }
                        }
                    }
                    TextField("Anzeigename", text: $displayName)
                    TextField("Benutzername (ohne @)", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Picker("Plattform", selection: $platform) {
                        ForEach(SocialPlatform.allCases) { Label($0.displayName, systemImage: $0.symbolName).tag($0) }
                    }
                    if platform == .custom { TextField("Name der Plattform", text: $customPlatformName) }
                    TextField("Profil-URL (optional)", text: $profileURL).keyboardType(.URL).textInputAutocapitalization(.never)
                    TextField("Beschreibung", text: $bio, axis: .vertical).lineLimit(2...5)
                }
                Section("Darstellung") {
                    AppearanceEditor(symbolName: $symbolName, colorHex: $colorHex)
                }
                Section("Zielgruppe & Planung") {
                    TextField("Sprache", text: $language)
                    TextField("Zielgruppe", text: $audience, axis: .vertical).lineLimit(1...4)
                    TimeZonePicker(identifier: $timeZoneID)
                    Stepper("Postingziel: \(weeklyGoal) pro Woche", value: $weeklyGoal, in: 0...70)
                    Stepper(captionLimit == 0 ? "Caption-Limit: Plattformstandard (\(platform.defaultCaptionLimit))" : "Caption-Limit: \(captionLimit) Zeichen",
                            value: $captionLimit, in: 0...10_000, step: 100)
                }
                Section("Content-Formate") {
                    ForEach(formats.filter { !$0.isArchived }) { format in
                        MultiSelectRow(title: format.name, symbol: format.symbolName, hex: format.colorHex, isSelected: formatIDs.contains(format.id)) {
                            if formatIDs.contains(format.id) { formatIDs.remove(format.id) } else { formatIDs.insert(format.id) }
                        }
                    }
                }
                Section("Content-Kategorien") {
                    ForEach(categories.filter { !$0.isArchived }) { category in
                        MultiSelectRow(title: category.name, symbol: category.symbolName, hex: category.colorHex, isSelected: categoryIDs.contains(category.id)) {
                            if categoryIDs.contains(category.id) { categoryIDs.remove(category.id) } else { categoryIDs.insert(category.id) }
                        }
                    }
                }
                Section("Standards") {
                    TextField("Standard-Hashtags", text: $hashtags, axis: .vertical).lineLimit(1...4).textInputAutocapitalization(.never)
                    TextField("Standard-CTA", text: $cta, axis: .vertical).lineLimit(1...3)
                    TextField("Caption-Vorlage", text: $captionTemplate, axis: .vertical).lineLimit(2...8)
                    TextField("Designrichtlinien", text: $designGuidelines, axis: .vertical).lineLimit(2...8)
                }
                Section("Notizen") {
                    TextField("Notizen", text: $notes, axis: .vertical).lineLimit(2...10)
                }
            }
            .navigationTitle(account == nil ? "Neuer Account" : "Account bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { save() }.disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        imageData = image.preparingThumbnail(of: CGSize(width: 400, height: 400))?.jpegData(compressionQuality: 0.85)
                    }
                }
            }
        }
    }

    private func load() {
        guard let account else { return }
        displayName = account.displayName; username = account.username; platform = account.platform
        customPlatformName = account.customPlatformName; profileURL = account.profileURLString; bio = account.bio
        colorHex = account.colorHex; symbolName = account.symbolName; language = account.language; audience = account.audience
        timeZoneID = account.timeZoneID; weeklyGoal = account.weeklyPostingGoal; captionLimit = account.captionLimit
        hashtags = account.defaultHashtags; cta = account.defaultCTA; captionTemplate = account.captionTemplate
        designGuidelines = account.designGuidelines; notes = account.notes; formatIDs = Set(account.preferredFormatIDs)
        categoryIDs = Set(account.preferredCategoryIDs); imageData = account.profileImageData
    }

    private func save() {
        let target: SocialAccount
        if let account {
            target = account
        } else {
            target = SocialAccount(displayName: displayName, username: username, platform: platform, sortIndex: allAccounts.count)
            context.insert(target)
            ActivityLog.add(.created, title: "Account angelegt", detail: displayName, relatedID: target.id, in: context)
        }
        target.displayName = displayName.trimmingCharacters(in: .whitespaces)
        target.username = username.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "@", with: "")
        target.platform = platform
        target.customPlatformName = customPlatformName
        target.profileURLString = profileURL
        target.bio = bio
        target.colorHex = colorHex
        target.symbolName = symbolName
        target.language = language
        target.audience = audience
        target.timeZoneID = timeZoneID
        target.weeklyPostingGoal = weeklyGoal
        target.captionLimit = captionLimit
        target.defaultHashtags = hashtags
        target.defaultCTA = cta
        target.captionTemplate = captionTemplate
        target.designGuidelines = designGuidelines
        target.notes = notes
        target.preferredFormatIDs = Array(formatIDs)
        target.preferredCategoryIDs = Array(categoryIDs)
        target.profileImageData = imageData
        target.touch()
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

struct MultiSelectRow: View {
    var title: String
    var symbol: String
    var hex: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                SymbolTile(symbol: symbol, colorHex: hex, size: 26)
                Text(title).foregroundStyle(Theme.ink)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle").foregroundStyle(isSelected ? Theme.mint : Theme.micro)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct TimeZonePicker: View {
    @Binding var identifier: String
    @State private var showsAll = false
    static let common = ["Europe/Berlin", "Europe/London", "Europe/Moscow", "America/New_York", "America/Los_Angeles", "Asia/Dubai", "Asia/Tokyo", "UTC"]

    var body: some View {
        Picker("Zeitzone", selection: $identifier) {
            ForEach(options, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) }
        }
        Toggle("Alle Zeitzonen anzeigen", isOn: $showsAll)
    }

    private var options: [String] {
        var list = showsAll ? TimeZone.knownTimeZoneIdentifiers : Self.common
        if !list.contains(identifier) { list.insert(identifier, at: 0) }
        if !list.contains(TimeZone.current.identifier) { list.insert(TimeZone.current.identifier, at: 0) }
        return list
    }
}

// MARK: - Posting times

struct PostingTimesEditor: View {
    @Bindable var account: SocialAccount
    @Environment(\.modelContext) private var context
    @State private var showsAdd = false

    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]
    static func weekdayName(_ weekday: Int) -> String {
        ["", "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"][max(0, min(7, weekday))]
    }

    var body: some View {
        SectionCard("Standard-Uploadzeiten", symbol: "clock", subtitle: "Zeitfenster pro Wochentag (\(account.timeZoneID))", trailing: {
            Button { showsAdd = true } label: { Label("Hinzufügen", systemImage: "plus") }.buttonStyle(.boketta(.secondary, compact: true))
        }) {
            let times = account.postingTimes ?? []
            if times.isEmpty {
                Text("Noch keine Zeitfenster. Lege fest, wann dieser Account typischerweise postet – der Kalender zeigt dann freie und belegte Slots.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(Self.weekdayOrder, id: \.self) { weekday in
                let slots = times.filter { $0.weekday == weekday }.sorted { $0.minuteOfDay < $1.minuteOfDay }
                if !slots.isEmpty {
                    HStack(alignment: .top) {
                        Text(Self.weekdayName(weekday)).font(.subheadline.weight(.semibold)).frame(width: 96, alignment: .leading)
                        FlowChips(slots: slots) { slot in
                            context.delete(slot)
                        } toggle: { slot in
                            slot.isEnabled.toggle()
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showsAdd) { AddPostingTimeSheet(account: account) }
    }
}

struct FlowChips: View {
    var slots: [PostingTimePreset]
    var remove: (PostingTimePreset) -> Void
    var toggle: (PostingTimePreset) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(slots) { slot in
                    Menu {
                        Button(slot.isEnabled ? "Deaktivieren" : "Aktivieren", systemImage: "power") { toggle(slot) }
                        Button("Entfernen", systemImage: "trash", role: .destructive) { remove(slot) }
                    } label: {
                        Chip(title: slot.label.isEmpty ? slot.timeLabel : "\(slot.timeLabel) · \(slot.label)", symbol: "clock", isSelected: slot.isEnabled)
                            .opacity(slot.isEnabled ? 1 : 0.5)
                    }
                }
            }
        }
    }
}

struct AddPostingTimeSheet: View {
    var account: SocialAccount
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @State private var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    @State private var time = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var label = ""
    @State private var formatID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section("Wochentage") {
                    ForEach(PostingTimesEditor.weekdayOrder, id: \.self) { day in
                        MultiSelectRow(title: PostingTimesEditor.weekdayName(day), symbol: "calendar", hex: account.colorHex, isSelected: weekdays.contains(day)) {
                            if weekdays.contains(day) { weekdays.remove(day) } else { weekdays.insert(day) }
                        }
                    }
                    HStack {
                        Button("Alle") { weekdays = Set(1...7) }
                        Spacer()
                        Button("Werktage") { weekdays = [2, 3, 4, 5, 6] }
                        Spacer()
                        Button("Wochenende") { weekdays = [1, 7] }
                    }
                    .buttonStyle(.borderless)
                }
                Section("Uhrzeit (\(account.timeZoneID))") {
                    DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
                        .environment(\.timeZone, account.timeZone)
                    TextField("Bezeichnung (optional, z. B. Mittag)", text: $label)
                    Picker("Standardformat", selection: $formatID) {
                        Text("Keins").tag(UUID?.none)
                        ForEach(formats) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
            }
            .navigationTitle("Zeitfenster hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen") { add() }.disabled(weekdays.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func add() {
        var calendar = Calendar.current
        calendar.timeZone = account.timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        let minute = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
        for day in weekdays {
            let exists = (account.postingTimes ?? []).contains { $0.weekday == day && $0.minuteOfDay == minute }
            guard !exists else { continue }
            let preset = PostingTimePreset(account: account, weekday: day, minuteOfDay: minute, label: label)
            preset.defaultFormatID = formatID
            context.insert(preset)
        }
        Haptics.success()
        dismiss()
    }
}

// MARK: - Delete

struct AccountDeleteSheet: View {
    var account: SocialAccount
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var deletePosts = false
    @State private var confirmation = ""

    var body: some View {
        let impact = ContentService.deletionImpact(of: account)
        NavigationStack {
            Form {
                Section {
                    HStack { AccountAvatar(account: account, size: 44); Text(account.displayName).font(.headline) }
                } footer: {
                    Text("Tipp: Archivieren blendet den Account aus, ohne Daten zu verlieren.")
                }
                Section("Auswirkungen") {
                    impactRow("Beiträge", impact.posts, detail: impact.publishedPosts > 0 ? "davon \(impact.publishedPosts) veröffentlicht" : nil)
                    impactRow("Account-Statistiken (werden gelöscht)", impact.accountSnapshots)
                    impactRow("Beitragsstatistiken (bleiben ohne Accountzuordnung erhalten)", impact.postSnapshots)
                    impactRow("Uploadzeiten (werden gelöscht)", impact.postingTimes)
                    impactRow("Medien (bleiben in der Bibliothek, ohne Zuordnung)", impact.media)
                    impactRow("Serien (bleiben, ohne Account)", impact.series)
                    impactRow("Ideen (bleiben, ohne Account)", impact.ideas)
                    impactRow("Account-Prompts (werden zu Bibliotheksvorlagen)", impact.templates)
                }
                Section {
                    Picker("Beiträge", selection: $deletePosts) {
                        Text("Behalten (ohne Account)").tag(false)
                        Text("Ebenfalls löschen").tag(true)
                    }
                    .pickerStyle(.inline)
                }
                Section {
                    TextField("Zur Bestätigung „\(account.displayName)“ eingeben", text: $confirmation)
                        .autocorrectionDisabled()
                    Button("Account endgültig löschen", role: .destructive) {
                        ContentService.delete(account, deletePosts: deletePosts, reminders: services.reminders, in: context)
                        try? context.save()
                        dismiss()
                    }
                    .disabled(confirmation != account.displayName)
                }
            }
            .navigationTitle("Account löschen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }

    private func impactRow(_ title: String, _ count: Int, detail: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title).font(.subheadline)
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.sub) }
            }
            Spacer()
            Text("\(count)").font(.headline.monospacedDigit()).foregroundStyle(count > 0 ? Theme.ink : Theme.micro)
        }
    }
}

// MARK: - Manual metrics

struct AccountMetricEntrySheet: View {
    var account: SocialAccount
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var followers = ""
    @State private var following = ""
    @State private var likes = ""
    @State private var videos = ""
    @State private var views = ""
    @State private var spend = ""
    @State private var note = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Stand vom", selection: $date)
                } footer: {
                    Text("Trage die Werte so ein, wie sie in der Plattform-App angezeigt werden. Leere Felder bleiben „nicht verfügbar“ – es wird nichts geschätzt.")
                }
                Section("Kennzahlen") {
                    numberField("Follower", $followers)
                    numberField("Following", $following)
                    numberField("Erhaltene Likes (gesamt)", $likes)
                    numberField("Veröffentlichte Videos", $videos)
                    numberField("Aufrufe (gesamt, optional)", $views)
                    numberField("Werbeausgaben in € (optional)", $spend)
                }
                Section("Notiz") { TextField("z. B. Quelle oder Besonderheit", text: $note) }
                if let error { Section { Text(error).foregroundStyle(Theme.danger) } }
            }
            .navigationTitle("Werte erfassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { save() } }
            }
        }
    }

    private func numberField(_ title: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("–", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 140)
        }
    }

    private func parse(_ text: String) -> (Int?, Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return (nil, true) }
        guard let value = NumberParsing.parseInt(trimmed), value >= 0 else { return (nil, false) }
        return (value, true)
    }

    private func save() {
        let values = [followers, following, likes, videos, views].map(parse)
        guard values.allSatisfy(\.1) else { error = "Bitte nur nichtnegative Zahlen eingeben."; return }
        let spendValue = spend.isEmpty ? nil : NumberParsing.parseDouble(spend)
        if !spend.isEmpty && (spendValue ?? -1) < 0 { error = "Ungültiger Betrag."; return }
        guard values.contains(where: { $0.0 != nil }) || spendValue != nil else { error = "Mindestens einen Wert eintragen."; return }
        let snapshot = AccountMetricSnapshot(account: account, capturedAt: date, source: .manual)
        snapshot.followers = values[0].0
        snapshot.following = values[1].0
        snapshot.likes = values[2].0
        snapshot.videoCount = values[3].0
        snapshot.views = values[4].0
        snapshot.adSpend = spendValue
        snapshot.note = note
        context.insert(snapshot)
        ActivityLog.add(.metricsAdded, title: "Statistik erfasst", detail: account.displayName, in: context)
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
