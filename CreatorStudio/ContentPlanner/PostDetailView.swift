import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit
import CreatorStudioCore

/// Full post editor. Every field binds directly to SwiftData (automatic saving).
struct PostDetailView: View {
    @Bindable var post: ContentPost
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Environment(AppServices.self) private var services
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \ProductionStatus.sortIndex) private var statuses: [ProductionStatus]
    @Query(sort: \ContentSeries.name) private var seriesList: [ContentSeries]
    @State private var showsPromptBuilder = false
    @State private var showsMetricEntry = false
    @State private var showsMediaPicker = false
    @State private var reminderProblem: String?
    @State private var fingerprintAtAppear = ""
    @State private var newChecklistItem = ""
    @State private var showsDeleteConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                titleCard
                basics
                planning
                contentSection
                checklist
                PostMediaSection(post: post, showsPicker: $showsMediaPicker)
                promptHistory
                analytics
                history
            }
            .pageWidth(900)
            .padding(.bottom, 50)
        }
        .scrollDismissesKeyboard(.interactively)
        .bokettaScreen()
        .navigationTitle(post.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.presentUploadAssistant(postID: post.id) } label: { Label("Upload-Assistent", systemImage: "paperplane") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Prompt Builder", systemImage: "wand.and.stars") { showsPromptBuilder = true }
                    Button("Duplizieren", systemImage: "plus.square.on.square") {
                        let copy = ContentService.duplicate(post, in: context)
                        router.sheet = .postEditor(copy.id)
                    }
                    CopyMenuItems(post: post)
                    Button(post.isArchived ? "Wiederherstellen" : "Archivieren", systemImage: "archivebox") { post.isArchived.toggle() }
                    Divider()
                    Button("Löschen", systemImage: "trash", role: .destructive) { showsDeleteConfirmation = true }
                } label: {
                    Label("Mehr", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .sheet(isPresented: $showsPromptBuilder) {
            PromptBuilderView(post: post, initialTemplate: nil)
        }
        .sheet(isPresented: $showsMetricEntry) { PostMetricEntrySheet(post: post) }
        .sheet(isPresented: $showsMediaPicker) { MediaPickerSheet(post: post) }
        .confirmationDialog("Beitrag löschen?", isPresented: $showsDeleteConfirmation, titleVisibility: .visible) {
            Button("Endgültig löschen", role: .destructive) {
                services.reminders.remove(postID: post.id)
                let title = post.displayTitle
                context.delete(post)
                ActivityLog.add(.deleted, title: "Beitrag gelöscht", detail: title, in: context)
                dismiss()
            }
        } message: {
            Text("Prompt-Snapshots, Statistiken und Verlauf dieses Beitrags werden ebenfalls gelöscht. Medien bleiben in der Bibliothek.")
        }
        .onAppear { fingerprintAtAppear = fingerprint }
        .onDisappear {
            if fingerprint != fingerprintAtAppear, !post.isDeleted {
                post.touch()
                ActivityLog.add(.updated, title: "Beitrag bearbeitet", detail: post.displayTitle, post: post, in: context)
            }
        }
        .onChange(of: post.scheduledAt) { _, _ in syncReminder() }
        .onChange(of: post.reminderMinutesBefore) { _, _ in syncReminder() }
    }

    private var fingerprint: String {
        [post.title, post.topic, post.summary, post.research, post.sourcesText, post.masterPrompt, post.voiceoverText, post.caption,
         post.hashtags, post.notes, post.publishedURLString, post.status?.name ?? "", post.account?.displayName ?? "",
         post.format?.name ?? "", "\(post.priorityRaw)"].joined(separator: "|")
    }

    private func syncReminder() {
        Task { reminderProblem = await services.reminders.sync(post: post) }
    }

    // MARK: Sections

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let series = post.series {
                    Badge(text: series.name + (post.episodeNumber.map { " · Folge \($0)" } ?? ""), symbol: series.symbolName, color: Color(hexString: series.colorHex))
                }
                if post.isOverdue() { Badge(text: "Überfällig", symbol: "exclamationmark.circle", color: Theme.danger) }
                if post.isPublished { Badge(text: "Veröffentlicht", symbol: "paperplane", color: Theme.success) }
                Spacer()
            }
            TextField("Titel", text: $post.title, axis: .vertical)
                .font(.system(.title2, weight: .bold))
                .foregroundStyle(Theme.headline)
            HStack(spacing: 10) {
                Menu {
                    ForEach(statuses.filter { !$0.isArchived }) { status in
                        Button(status.name, systemImage: status.symbolName) { ContentService.setStatus(status, for: post, in: context) }
                    }
                } label: {
                    StatusBadge(status: post.status).font(.subheadline)
                }
                Menu {
                    Picker("Priorität", selection: $post.priorityRaw) {
                        ForEach(Priority.allCases) { Label($0.displayName, systemImage: $0.symbolName).tag($0.rawValue) }
                    }
                } label: {
                    Badge(text: "Priorität: \(post.priority.displayName)", symbol: post.priority.symbolName,
                          color: post.priority.rawValue >= 2 ? Theme.danger : Theme.sub)
                }
                Spacer()
            }
            HStack {
                Button { showsPromptBuilder = true } label: { Label("Prompt Builder", systemImage: "wand.and.stars") }
                    .buttonStyle(.boketta(.primary, compact: true))
                Button { router.presentUploadAssistant(postID: post.id) } label: { Label("Upload", systemImage: "paperplane") }
                    .buttonStyle(.boketta(.secondary, compact: true))
            }
        }
        .glassCard()
    }

    private var basics: some View {
        SectionCard("Grunddaten", symbol: "info.circle") {
            LabeledField("Thema") { TextField("Worum geht es?", text: $post.topic, axis: .vertical).bokettaField() }
            pickerRow("Account") {
                Picker("Account", selection: Binding(get: { post.account }, set: { newValue in
                    post.account = newValue
                    if post.platformRaw.isEmpty, let p = newValue?.platformRaw { post.platformRaw = p }
                    if let tz = newValue?.timeZoneID { post.timeZoneID = tz }
                })) {
                    Text("Ohne Account").tag(SocialAccount?.none)
                    ForEach(accounts.filter { !$0.isArchived || $0.id == post.account?.id }) { Text($0.displayName).tag(Optional($0)) }
                }
            }
            pickerRow("Plattform") {
                Picker("Plattform", selection: Binding(get: { post.platform ?? .tiktok }, set: { post.platform = $0 })) {
                    ForEach(SocialPlatform.allCases) { Text($0.displayName).tag($0) }
                }
            }
            pickerRow("Format") {
                Picker("Format", selection: $post.format) {
                    Text("Kein Format").tag(ContentFormat?.none)
                    ForEach(formats.filter { !$0.isArchived || $0.id == post.format?.id }) { Label($0.name, systemImage: $0.symbolName).tag(Optional($0)) }
                }
            }
            pickerRow("Kategorie") {
                Picker("Kategorie", selection: $post.category) {
                    Text("Keine").tag(ContentCategory?.none)
                    ForEach(categories.filter { !$0.isArchived || $0.id == post.category?.id }) { Text($0.name).tag(Optional($0)) }
                }
            }
            pickerRow("Serie") {
                Picker("Serie", selection: $post.series) {
                    Text("Keine Serie").tag(ContentSeries?.none)
                    ForEach(seriesList.filter { !$0.isArchived || $0.id == post.series?.id }) { Text($0.name).tag(Optional($0)) }
                }
            }
            if post.series != nil {
                Stepper("Folge \(post.episodeNumber ?? 0)", value: Binding(get: { post.episodeNumber ?? 0 }, set: { post.episodeNumber = $0 }), in: 0...9999)
            }
        }
    }

    private func pickerRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(Theme.label)
            Spacer()
            content().pickerStyle(.menu).tint(Theme.ink)
        }
    }

    private var planning: some View {
        SectionCard("Uploadplanung", symbol: "calendar.badge.clock", subtitle: "Zeitzone: \(post.timeZoneID)") {
            Toggle("Uploadtermin", isOn: Binding(get: { post.scheduledAt != nil }, set: { on in
                ContentService.reschedule(post, to: on ? (post.scheduledAt ?? defaultDate) : nil, in: context)
            }))
            if post.scheduledAt != nil {
                DatePicker("Geplant für", selection: Binding(get: { post.scheduledAt ?? Date() }, set: { post.scheduledAt = $0 }))
                    .environment(\.timeZone, post.timeZone)
                HStack {
                    Button("+1 Tag") { shift(days: 1) }
                    Button("+1 Woche") { shift(days: 7) }
                    if let slot = nextFreeSlot() {
                        Button("Nächster freier Slot") { ContentService.reschedule(post, to: slot, in: context) }
                    }
                }
                .buttonStyle(.boketta(.secondary, compact: true))
                Picker("Erinnerung", selection: $post.reminderMinutesBefore) {
                    Text("Keine").tag(Int?.none)
                    Text("Zum Termin").tag(Optional(0))
                    ForEach([5, 15, 30, 60, 120, 1440], id: \.self) { minutes in
                        Text(minutes >= 1440 ? "1 Tag vorher" : minutes >= 60 ? "\(minutes / 60) Std. vorher" : "\(minutes) Min. vorher").tag(Optional(minutes))
                    }
                }
                if let reminderProblem { Text(reminderProblem).font(.caption).foregroundStyle(Theme.warning) }
            }
            Divider()
            Toggle("Veröffentlicht", isOn: Binding(get: { post.publishedAt != nil }, set: { on in
                if on { ContentService.markPublished(post, at: Date(), url: post.publishedURLString, in: context); services.reminders.remove(postID: post.id) }
                else { post.publishedAt = nil }
            }))
            if post.publishedAt != nil {
                DatePicker("Tatsächlich veröffentlicht", selection: Binding(get: { post.publishedAt ?? Date() }, set: { post.publishedAt = $0 }))
                if let scheduled = post.scheduledAt, let published = post.publishedAt {
                    let delta = Int(published.timeIntervalSince(scheduled) / 60)
                    Text(delta == 0 ? "Pünktlich veröffentlicht" : "Abweichung zum Plan: \(delta > 0 ? "+" : "")\(delta) Min.")
                        .font(.caption).foregroundStyle(Theme.sub)
                }
            }
            LabeledField("Veröffentlichungslink") {
                HStack {
                    TextField("https://…", text: $post.publishedURLString).keyboardType(.URL).textInputAutocapitalization(.never).bokettaField()
                    if let url = post.publishedURL, url.scheme != nil { Link(destination: url) { Image(systemName: "arrow.up.right.square") } }
                }
            }
        }
    }

    private var defaultDate: Date {
        Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date().addingTimeInterval(86_400)) ?? Date()
    }

    private func shift(days: Int) {
        guard let date = post.scheduledAt else { return }
        ContentService.reschedule(post, to: Calendar.current.date(byAdding: .day, value: days, to: date), in: context)
    }

    private func nextFreeSlot() -> Date? {
        guard let account = post.account else { return nil }
        let templates = account.activePostingTimes.map {
            PostingSlotTemplate(id: $0.id, accountID: account.id, weekday: $0.weekday, minuteOfDay: $0.minuteOfDay, timeZoneID: account.timeZoneID, label: $0.label)
        }
        guard !templates.isEmpty else { return nil }
        let items = (account.posts ?? []).filter { $0.id != post.id }.compactMap { p in
            p.scheduledAt.map { PlannedItem(id: p.id, accountID: account.id, date: $0, isReady: p.isReady, isPublished: p.isPublished) }
        }
        return SlotPlanner.nextFreeSlot(after: Date(), accountID: account.id, templates: templates, items: items)?.date
    }

    private var contentSection: some View {
        SectionCard("Inhalt", symbol: "doc.text") {
            BokettaTextEditor(label: "Beschreibung", text: $post.summary, minHeight: 70)
            BokettaTextEditor(label: "Recherche", text: $post.research, minHeight: 90)
            BokettaTextEditor(label: "Quellen & URLs (eine pro Zeile)", text: $post.sourcesText, minHeight: 60)
            if !post.sources.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(post.sources, id: \.self) { source in
                            if let url = URL(string: source), url.scheme?.hasPrefix("http") == true {
                                Link(destination: url) { Chip(title: url.host ?? source, symbol: "link") }
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                BokettaTextEditor(label: "Masterprompt", text: $post.masterPrompt, minHeight: 110)
                Button { showsPromptBuilder = true } label: { Label("Aus Vorlage generieren", systemImage: "wand.and.stars") }
                    .buttonStyle(.boketta(.ghost, compact: true))
            }
            BokettaTextEditor(label: "Sprechertext", text: $post.voiceoverText, minHeight: 90)
            BokettaTextEditor(label: "Caption", text: $post.caption, minHeight: 110)
            CaptionMeter(caption: post.caption, hashtags: post.hashtags, limit: post.captionLimit)
            BokettaTextEditor(label: "Hashtags", text: $post.hashtags, minHeight: 50)
            BokettaTextEditor(label: "Notizen", text: $post.notes, minHeight: 60)
        }
    }

    private var checklist: some View {
        SectionCard("Checkliste", symbol: "checklist", subtitle: checklistSubtitle) {
            ForEach(post.checklist) { item in
                HStack {
                    Button {
                        var list = post.checklist
                        if let index = list.firstIndex(where: { $0.id == item.id }) { list[index].isDone.toggle() }
                        post.checklist = list
                        Haptics.selection()
                    } label: {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(item.isDone ? Theme.mint : Theme.micro)
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.isDone ? "Erledigt" : "Offen")
                    Text(item.title).strikethrough(item.isDone).foregroundStyle(item.isDone ? Theme.sub : Theme.ink)
                    Spacer()
                    Button {
                        post.checklist = post.checklist.filter { $0.id != item.id }
                    } label: {
                        Image(systemName: "xmark").font(.caption).foregroundStyle(Theme.micro)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Eintrag entfernen")
                }
            }
            HStack {
                TextField("Neuer Eintrag", text: $newChecklistItem).bokettaField().onSubmit(addChecklistItem)
                Button("Hinzufügen", action: addChecklistItem).buttonStyle(.boketta(.secondary, compact: true)).disabled(newChecklistItem.isEmpty)
            }
            if post.checklist.isEmpty {
                Button("Standard-Upload-Checkliste übernehmen") {
                    post.checklist = AppSettings.current(in: context).uploadChecklist.map { ChecklistItem(title: $0) }
                }
                .buttonStyle(.boketta(.ghost, compact: true))
            }
        }
    }

    private var checklistSubtitle: String? {
        let list = post.checklist
        return list.isEmpty ? nil : "\(list.filter(\.isDone).count) von \(list.count) erledigt"
    }

    private func addChecklistItem() {
        let title = newChecklistItem.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        post.checklist = post.checklist + [ChecklistItem(title: title)]
        newChecklistItem = ""
    }

    private var promptHistory: some View {
        SectionCard("Gespeicherte Prompts", symbol: "text.quote", subtitle: "Unveränderliche Snapshots – spätere Vorlagenänderungen wirken sich nicht aus") {
            if post.sortedPromptSnapshots.isEmpty {
                Text("Noch kein Prompt gespeichert. Nutze den Prompt Builder.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(post.sortedPromptSnapshots) { snapshot in
                DisclosureGroup {
                    Text(snapshot.resolvedText).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        CopyButton(text: snapshot.resolvedText)
                        Button("Als Masterprompt setzen") { post.masterPrompt = snapshot.resolvedText }.buttonStyle(.boketta(.ghost, compact: true))
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(snapshot.purpose.displayName): \(snapshot.templateTitle)").font(.subheadline.weight(.semibold))
                        Text("Vorlage v\(snapshot.templateVersion) · \(snapshot.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(Theme.sub)
                    }
                }
            }
        }
    }

    private var analytics: some View {
        let snapshots = (post.metricSnapshots ?? []).sorted { $0.capturedAt < $1.capturedAt }
        return SectionCard("Analytics", symbol: "chart.line.uptrend.xyaxis", trailing: {
            Button { showsMetricEntry = true } label: { Label("Werte", systemImage: "plus") }.buttonStyle(.boketta(.secondary, compact: true))
        }) {
            if let latest = snapshots.last {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                    StatTile(value: latest.views.map { CoreFormat.compact(Double($0)) } ?? "–", label: "Aufrufe")
                    StatTile(value: latest.likes.map { CoreFormat.compact(Double($0)) } ?? "–", label: "Likes")
                    StatTile(value: latest.comments.map(String.init) ?? "–", label: "Kommentare")
                    StatTile(value: latest.shares.map(String.init) ?? "–", label: "Shares")
                }
                if let rate = AnalyticsMath.engagementRate(views: latest.views, likes: latest.likes, comments: latest.comments, shares: latest.shares, saves: latest.saves) {
                    Text("Engagement: \(CoreFormat.decimal(rate, digits: 1)) % · Quelle \(latest.source.displayName) · Stand \(latest.capturedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(Theme.sub)
                }
                if snapshots.filter({ $0.views != nil }).count >= 2 {
                    Chart(snapshots.filter { $0.views != nil }) { snap in
                        LineMark(x: .value("Zeit", snap.capturedAt), y: .value("Aufrufe", snap.views ?? 0)).foregroundStyle(Theme.mint)
                        PointMark(x: .value("Zeit", snap.capturedAt), y: .value("Aufrufe", snap.views ?? 0)).foregroundStyle(Theme.mint)
                    }
                    .frame(height: 150)
                }
            } else {
                Text("Noch keine Statistiken für diesen Beitrag.").font(.footnote).foregroundStyle(Theme.sub)
            }
        }
    }

    private var history: some View {
        let entries = (post.history ?? []).sorted { $0.date > $1.date }
        return SectionCard("Änderungsverlauf", symbol: "clock.arrow.circlepath") {
            if entries.isEmpty { Text("Noch keine Einträge.").font(.footnote).foregroundStyle(Theme.sub) }
            ForEach(entries.prefix(15)) { ActivityRow(entry: $0) }
            Text("Erstellt \(post.createdAt.formatted(date: .abbreviated, time: .shortened)) · zuletzt geändert \(post.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption2).foregroundStyle(Theme.micro)
        }
    }
}

/// Live character count including spaces, hashtags and line breaks, against the account/platform limit.
struct CaptionMeter: View {
    var caption: String
    var hashtags: String
    var limit: Int

    var body: some View {
        let combined = CaptionAnalyzer.composePostText(caption: caption, hashtags: hashtags)
        let stats = CaptionAnalyzer.analyze(combined)
        let state = CaptionAnalyzer.limitState(characters: stats.characters, limit: limit)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(stats.characters) / \(limit) Zeichen").font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(color(state))
                Spacer()
                CopyButton(text: combined, label: "Caption + Hashtags")
            }
            BokettaProgressBar(value: limit > 0 ? Double(stats.characters) / Double(limit) : 0, tint: color(state))
            Text("Inkl. Leerzeichen, Hashtags und Zeilenumbrüchen · \(stats.hashtagCount) Hashtags · \(stats.lineBreaks) Zeilenumbrüche · \(stats.words) Wörter")
                .font(.caption).foregroundStyle(Theme.sub)
            if case .exceeded(let by) = state {
                Text("Limit um \(by) Zeichen überschritten.").font(.caption.weight(.semibold)).foregroundStyle(Theme.danger)
            }
        }
        .padding(10)
        .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func color(_ state: CaptionLimitState) -> Color {
        switch state {
        case .ok: return Theme.mint
        case .nearLimit: return Theme.warning
        case .exceeded: return Theme.danger
        }
    }
}

struct PostMetricEntrySheet: View {
    var post: ContentPost
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var values = ["", "", "", "", "", ""]
    @State private var error: String?
    private let labels = ["Aufrufe", "Likes", "Kommentare", "Shares", "Gespeichert", "Werbeausgaben (€)"]

    var body: some View {
        NavigationStack {
            Form {
                Section { DatePicker("Stand vom", selection: $date) }
                Section("Kennzahlen") {
                    ForEach(0..<labels.count, id: \.self) { index in
                        HStack {
                            Text(labels[index])
                            Spacer()
                            TextField("–", text: $values[index]).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 140)
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(Theme.danger) }
            }
            .navigationTitle("Beitragswerte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern", action: save) }
            }
        }
    }

    private func save() {
        var parsed: [Int?] = []
        for raw in values.prefix(5) {
            if raw.isEmpty { parsed.append(nil); continue }
            guard let v = NumberParsing.parseInt(raw), v >= 0 else { error = "Ungültige Zahl: \(raw)"; return }
            parsed.append(v)
        }
        let spend = values[5].isEmpty ? nil : NumberParsing.parseDouble(values[5])
        guard parsed.contains(where: { $0 != nil }) || spend != nil else { error = "Mindestens einen Wert eintragen."; return }
        let snapshot = PostMetricSnapshot(post: post, account: post.account, capturedAt: date, source: .manual)
        snapshot.views = parsed[0]; snapshot.likes = parsed[1]; snapshot.comments = parsed[2]; snapshot.shares = parsed[3]; snapshot.saves = parsed[4]
        snapshot.adSpend = spend
        context.insert(snapshot)
        ActivityLog.add(.metricsAdded, title: "Beitragswerte erfasst", detail: post.displayTitle, post: post, in: context)
        Haptics.success()
        dismiss()
    }
}
