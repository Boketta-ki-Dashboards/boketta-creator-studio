import SwiftUI
import SwiftData
import UIKit
import CreatorStudioCore

enum CalendarMode: String, CaseIterable, Identifiable {
    case day, week, month, agenda
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "Tag"
        case .week: return "Woche"
        case .month: return "Monat"
        case .agenda: return "Agenda"
        }
    }
}

/// Content calendar. Filter order: accounts → formats → optional filters (persisted).
/// Colour = account (or format / category), symbol = format.
struct CalendarScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var settingsList: [AppSettings]
    @Query(filter: #Predicate<ContentPost> { !$0.isArchived }) private var posts: [ContentPost]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @State private var anchor = Date()
    @State private var exportURL: URL?
    @State private var showsMoveFor: ContentPost?
    @State private var selectedDay: DaySelection?
    @State private var swipeDirection: Int = 1

    struct DaySelection: Identifiable { var date: Date; var id: Date { date } }

    private var settings: AppSettings? { settingsList.first }
    private var filter: ContentFilter { settings?.globalFilter ?? .all }
    private var mode: CalendarMode { CalendarMode(rawValue: settings?.calendarModeRaw ?? "month") ?? .month }
    private var colorMode: CalendarColorMode { settings?.calendarColorMode ?? .account }
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: settings?.defaultTimeZoneID ?? "") ?? .current
        return c
    }

    private var filteredPosts: [ContentPost] { posts.filter { filter.matches($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let settings {
                    ContentFilterBar(filter: settings.globalFilterBinding)
                }
                controls.pageWidth()
                Group {
                    switch mode {
                    case .day: CalendarDayView(day: anchor, posts: filteredPosts, slots: slots(for: dayInterval(anchor)), colorMode: colorMode, calendar: calendar)
                    case .week: CalendarWeekView(anchor: anchor, posts: filteredPosts, slots: slots(for: weekInterval(anchor)), colorMode: colorMode,
                                                 calendar: calendar, isWide: sizeClass == .regular) { day in setMode(.day); anchor = day }
                    case .month: CalendarMonthView(anchor: anchor, posts: filteredPosts, colorMode: colorMode, calendar: calendar,
                                                   slots: slots(for: monthGridInterval(anchor))) { day in selectedDay = DaySelection(date: day) }
                    case .agenda: CalendarAgendaView(posts: filteredPosts, colorMode: colorMode)
                    }
                }
                .id(mode == .agenda ? Date.distantPast : periodKey)
                .transition(.asymmetric(insertion: .move(edge: swipeDirection > 0 ? .trailing : .leading).combined(with: .opacity),
                                        removal: .opacity))
                // Horizontal swipe = previous/next period. Requires a clearly horizontal movement so
                // vertical scrolling and drag-and-drop of posts keep working.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24)
                        .onEnded { value in
                            guard mode != .agenda else { return }
                            let dx = value.translation.width, dy = value.translation.height
                            guard abs(dx) > 70, abs(dx) > abs(dy) * 1.8 else { return }
                            step(dx < 0 ? 1 : -1)
                        }
                )
                .pageWidth()
                legend.pageWidth()
            }
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle("Kalender")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Farbe nach", selection: Binding(get: { colorMode }, set: { settings?.calendarColorMode = $0 })) {
                        ForEach(CalendarColorMode.allCases) { Text("Farbe nach \($0.displayName)").tag($0) }
                    }
                    Button("Woche aus Zeitfenstern befüllen …", systemImage: "wand.and.stars") { fillWeekFromSlots() }
                    Button("Als Kalenderdatei (ICS) exportieren", systemImage: "calendar.badge.plus") { exportICS() }
                } label: {
                    Label("Optionen", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.sheet = .newPost(date: defaultNewDate, accountID: filter.accountIDs.count == 1 ? filter.accountIDs.first : nil) } label: {
                    Label("Neuer Beitrag", systemImage: "plus")
                }
            }
        }
        .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(item: $selectedDay) { selection in
            CalendarDaySheet(day: selection.date, posts: filteredPosts, slots: slots(for: dayInterval(selection.date)),
                             colorMode: colorMode, calendar: calendar,
                             defaultAccountID: filter.accountIDs.count == 1 ? filter.accountIDs.first : nil) {
                selectedDay = nil
                setMode(.day)
                anchor = selection.date
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    /// Identity of the visible period – drives the slide transition when swiping.
    private var periodKey: Date {
        switch mode {
        case .day: return dayInterval(anchor).start
        case .week: return weekInterval(anchor).start
        default: return calendar.dateInterval(of: .month, for: anchor)?.start ?? anchor
        }
    }

    private var defaultNewDate: Date {
        let base = mode == .day ? anchor : Date()
        return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: base) ?? base
    }

    private func setMode(_ mode: CalendarMode) { settings?.calendarModeRaw = mode.rawValue }

    private var controls: some View {
        VStack(spacing: 10) {
            Picker("Ansicht", selection: Binding(get: { mode }, set: { setMode($0) })) {
                ForEach(CalendarMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if mode != .agenda {
                HStack {
                    Button { step(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(IconCircleButtonStyle(size: 36))
                        .accessibilityLabel("Zurück")
                    Spacer()
                    VStack(spacing: 2) {
                        Text(title).font(.headline).foregroundStyle(Theme.ink)
                        let overdue = filteredPosts.filter { $0.isOverdue() }.count
                        if overdue > 0 { Text("\(overdue) überfällig").font(.caption).foregroundStyle(Theme.danger) }
                    }
                    Spacer()
                    Button("Heute") { anchor = Date() }.buttonStyle(.boketta(.secondary, compact: true))
                    Button { step(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(IconCircleButtonStyle(size: 36))
                        .accessibilityLabel("Weiter")
                }
            }
        }
    }

    private var title: String {
        switch mode {
        case .day: return anchor.formatted(.dateTime.weekday(.wide).day().month(.wide))
        case .week:
            let interval = weekInterval(anchor)
            let end = interval.end.addingTimeInterval(-1)
            return "KW \(calendar.component(.weekOfYear, from: anchor)) · \(interval.start.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
        case .month: return anchor.formatted(.dateTime.month(.wide).year())
        case .agenda: return "Agenda"
        }
    }

    private func step(_ direction: Int) {
        let component: Calendar.Component = mode == .day ? .day : mode == .week ? .weekOfYear : .month
        swipeDirection = direction
        withAnimation(.snappy(duration: 0.28)) {
            anchor = calendar.date(byAdding: component, value: direction, to: anchor) ?? anchor
        }
        Haptics.selection()
    }

    private func dayInterval(_ date: Date) -> DateInterval { calendar.dateInterval(of: .day, for: date) ?? DateInterval(start: date, duration: 86_400) }
    private func weekInterval(_ date: Date) -> DateInterval { calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 604_800) }
    private func monthGridInterval(_ date: Date) -> DateInterval {
        let month = calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 2_678_400)
        let start = calendar.dateInterval(of: .weekOfYear, for: month.start)?.start ?? month.start
        let end = calendar.dateInterval(of: .weekOfYear, for: month.end.addingTimeInterval(-1))?.end ?? month.end
        return DateInterval(start: start, end: end)
    }

    /// Posting-time slots of the filtered accounts.
    private func slots(for interval: DateInterval) -> [PlanningSlot] {
        let visibleAccounts = accounts.filter { !$0.isArchived && filter.includesAccount($0.id) }
        let templates = visibleAccounts.flatMap { account in
            account.activePostingTimes.map {
                PostingSlotTemplate(id: $0.id, accountID: account.id, weekday: $0.weekday, minuteOfDay: $0.minuteOfDay,
                                    timeZoneID: account.timeZoneID, label: $0.label)
            }
        }
        let items = posts.compactMap { post -> PlannedItem? in
            guard let date = post.scheduledAt else { return nil }
            return PlannedItem(id: post.id, accountID: post.account?.id, date: date, isReady: post.isReady, isPublished: post.isPublished)
        }
        return SlotPlanner.plan(interval: interval, templates: templates, items: items).slots
    }

    /// "Wochenvorlage": creates an idea-stage post for every free future slot of the shown week.
    private func fillWeekFromSlots() {
        let free = slots(for: weekInterval(anchor)).filter { $0.state == .free && $0.date > Date() }
        for slot in free {
            guard let account = accounts.first(where: { $0.id == slot.accountID }) else { continue }
            let preset = account.postingTimes?.first { $0.id == slot.templateID }
            let format = preset?.defaultFormatID.flatMap { id in try? context.fetch(FetchDescriptor<ContentFormat>(predicate: #Predicate { $0.id == id })).first }
            let title = "Slot \(slot.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
            ContentService.createPost(title: title, account: account, format: format ?? nil, scheduledAt: slot.date, in: context)
        }
        Haptics.success()
    }

    private func exportICS() {
        let events = filteredPosts.compactMap { post -> ICSEvent? in
            guard let date = post.scheduledAt else { return nil }
            var description = [post.account.map { "Account: \($0.displayName)" }, post.format.map { "Format: \($0.name)" },
                               post.status.map { "Status: \($0.name)" }].compactMap { $0 }.joined(separator: "\n")
            if !post.caption.isEmpty { description += "\n\n" + post.caption }
            return ICSEvent(uid: "\(post.id.uuidString)@creatorstudio", start: date, durationMinutes: 15,
                            summary: "\(post.account?.displayName ?? "Upload"): \(post.displayTitle)", description: description,
                            url: post.publishedURL, alarmMinutesBefore: post.reminderMinutesBefore,
                            categories: [post.format?.name, post.category?.name].compactMap { $0 })
        }
        let text = ICSCalendarWriter.makeCalendar(events: events)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("CreatorStudio-Uploads.ics")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
        } catch {
            Haptics.error()
        }
    }

    private var legend: some View {
        let visible = accounts.filter { !$0.isArchived && filter.includesAccount($0.id) }
        return VStack(alignment: .leading, spacing: 6) {
            Eyebrow("Legende · Farbe nach \(colorMode.displayName)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(visible) { account in
                        HStack(spacing: 5) {
                            Circle().fill(Color(hexString: account.colorHex)).frame(width: 9, height: 9)
                            Text(account.displayName).font(.caption)
                        }
                    }
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3])).frame(width: 14, height: 10)
                        Text("Freies Zeitfenster").font(.caption)
                    }
                }
                .foregroundStyle(Theme.sub)
            }
        }
    }
}

struct ShareItem: Identifiable {
    var url: URL
    var id: URL { url }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

enum CalendarColoring {
    static func hex(for post: ContentPost, mode: CalendarColorMode) -> String {
        switch mode {
        case .account: return post.account?.colorHex ?? "#8A9A91"
        case .format: return post.format?.colorHex ?? "#8A9A91"
        case .category: return post.category?.colorHex ?? "#8A9A91"
        }
    }
}

/// Compact pill: colour bar + format symbol + time + title.
struct CalendarPostChip: View {
    var post: ContentPost
    var colorMode: CalendarColorMode
    var showsTime = true

    var body: some View {
        let hex = CalendarColoring.hex(for: post, mode: colorMode)
        HStack(spacing: 5) {
            Image(systemName: post.format?.symbolName ?? "circle.fill").font(.caption2.weight(.bold))
            if showsTime, let date = post.scheduledAt {
                Text(date.formatted(.dateTime.hour().minute())).font(.caption2.monospacedDigit())
            }
            Text(post.displayTitle).font(.caption2.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if post.isPublished { Image(systemName: "checkmark").font(.caption2.bold()) }
            else if post.isOverdue() { Image(systemName: "exclamationmark").font(.caption2.bold()) }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .foregroundStyle(Theme.ink)
        .background(Color(hexString: hex).opacity(post.isPublished ? 0.12 : 0.22), in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(Color(hexString: hex)).frame(width: 3) }
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(post.isOverdue() ? Theme.danger : .clear))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Month

struct CalendarMonthView: View {
    var anchor: Date
    var posts: [ContentPost]
    var colorMode: CalendarColorMode
    var calendar: Calendar
    var slots: [PlanningSlot]
    var openDay: (Date) -> Void
    @Environment(\.modelContext) private var context

    private var days: [Date] {
        guard let month = calendar.dateInterval(of: .month, for: anchor),
              let start = calendar.dateInterval(of: .weekOfYear, for: month.start)?.start else { return [] }
        let end = calendar.dateInterval(of: .weekOfYear, for: month.end.addingTimeInterval(-1))?.end ?? month.end
        var result: [Date] = []
        var day = start
        while day < end {
            result.append(day)
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? end
        }
        return result
    }

    var body: some View {
        let byDay = Dictionary(grouping: posts.filter { $0.scheduledAt != nil }) { calendar.startOfDay(for: $0.scheduledAt!) }
        let freeByDay = Dictionary(grouping: slots.filter { $0.state == .free }) { calendar.startOfDay(for: $0.date) }
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"], id: \.self) { name in
                    Text(name).font(.caption2.weight(.semibold)).foregroundStyle(Theme.micro).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(days, id: \.self) { day in
                    MonthCell(day: day, isCurrentMonth: calendar.isDate(day, equalTo: anchor, toGranularity: .month),
                              isToday: calendar.isDateInToday(day), posts: (byDay[day] ?? []).sorted { $0.scheduledAt! < $1.scheduledAt! },
                              freeSlots: freeByDay[day]?.count ?? 0, colorMode: colorMode)
                        .onTapGesture { openDay(day) }
                        .dropDestination(for: String.self) { items, _ in
                            var moved = false
                            for raw in items {
                                guard let id = UUID(uuidString: raw),
                                      let post = posts.first(where: { $0.id == id }) else { continue }
                                ContentService.move(post, toDay: day, in: context)
                                moved = true
                            }
                            if moved { Haptics.success() }
                            return moved
                        }
                }
            }
        }
        .glassCard(padding: 10)
    }
}

struct MonthCell: View {
    var day: Date
    var isCurrentMonth: Bool
    var isToday: Bool
    var posts: [ContentPost]
    var freeSlots: Int
    var colorMode: CalendarColorMode

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Text(day.formatted(.dateTime.day()))
                    .font(.caption.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Theme.onPrimary : (isCurrentMonth ? Theme.ink : Theme.micro))
                    .frame(width: 22, height: 22)
                    .background(isToday ? Theme.mint : Color.clear, in: Circle())
                Spacer(minLength: 0)
                if freeSlots > 0 {
                    Text("\(freeSlots)").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.warning)
                        .padding(.horizontal, 3)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [2])).foregroundStyle(Theme.warning))
                        .accessibilityLabel("\(freeSlots) freie Zeitfenster")
                }
            }
            // Compact: max. 3 markers, then "+n" to keep cells readable with many posts.
            ForEach(posts.prefix(3)) { post in
                let hex = CalendarColoring.hex(for: post, mode: colorMode)
                HStack(spacing: 2) {
                    Image(systemName: post.format?.symbolName ?? "circle.fill").font(.system(size: 8, weight: .bold))
                    RoundedRectangle(cornerRadius: 2).fill(Color(hexString: hex)).frame(height: 4)
                }
                .foregroundStyle(Color(hexString: hex))
                .opacity(post.isPublished ? 0.45 : 1)
                .draggable(post.id.uuidString)
            }
            if posts.count > 3 {
                Text("+\(posts.count - 3)").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.sub)
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(minHeight: 70, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCurrentMonth ? Theme.fieldBackground : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(posts.count) Beiträge")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Week

struct CalendarWeekView: View {
    var anchor: Date
    var posts: [ContentPost]
    var slots: [PlanningSlot]
    var colorMode: CalendarColorMode
    var calendar: Calendar
    var isWide: Bool
    var openDay: (Date) -> Void

    private var days: [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: anchor)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 8)) : AnyLayout(VStackLayout(spacing: 10))
        layout {
            ForEach(days, id: \.self) { day in
                DayColumn(day: day, posts: posts.filter { $0.scheduledAt.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
                    .sorted { $0.scheduledAt! < $1.scheduledAt! },
                          slots: slots.filter { calendar.isDate($0.date, inSameDayAs: day) }, colorMode: colorMode, calendar: calendar, compact: isWide)
                    .onTapGesture(count: 2) { openDay(day) }
            }
        }
    }
}

struct DayColumn: View {
    var day: Date
    var posts: [ContentPost]
    var slots: [PlanningSlot]
    var colorMode: CalendarColorMode
    var calendar: Calendar
    var compact: Bool
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(day.formatted(.dateTime.weekday(compact ? .abbreviated : .wide).day().month(.abbreviated)))
                    .font(.subheadline.weight(calendar.isDateInToday(day) ? .bold : .semibold))
                    .foregroundStyle(calendar.isDateInToday(day) ? Theme.mint : Theme.ink)
                Spacer()
                Button { router.sheet = .newPost(date: calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day), accountID: nil) } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(IconCircleButtonStyle(size: 26))
                .accessibilityLabel("Beitrag am \(day.formatted(date: .abbreviated, time: .omitted)) anlegen")
            }
            ForEach(posts) { post in
                NavigationLink(value: post) { CalendarPostChip(post: post, colorMode: colorMode) }
                    .buttonStyle(.plain)
                    .draggable(post.id.uuidString)
                    .contextMenu { PostContextMenu(post: post) }
            }
            ForEach(slots.filter { $0.state == .free || $0.state == .missed }) { slot in
                let account = accounts.first { $0.id == slot.accountID }
                Button {
                    router.sheet = .newPost(date: slot.date, accountID: slot.accountID)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: slot.state == .missed ? "exclamationmark.circle" : "plus.circle.dashed")
                        Text("\(slot.date.formatted(.dateTime.hour().minute())) \(account?.displayName ?? "")").lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.caption2)
                    .foregroundStyle(slot.state == .missed ? Theme.danger : Theme.sub)
                    .padding(.horizontal, 6).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3]))
                        .foregroundStyle(Color(hexString: account?.colorHex ?? "#8A9A91")))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(slot.state == .missed ? "Verpasstes Zeitfenster \(slot.date.formatted(date: .omitted, time: .shortened))" : "Freies Zeitfenster \(slot.date.formatted(date: .omitted, time: .shortened)), Beitrag anlegen")
            }
            if posts.isEmpty && slots.isEmpty {
                Text("—").font(.caption).foregroundStyle(Theme.micro)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassCard(cornerRadius: 16, padding: 0, elevated: false)
        .dropDestination(for: String.self) { items, _ in
            var moved = false
            for raw in items {
                guard let id = UUID(uuidString: raw),
                      let post = try? context.fetch(FetchDescriptor<ContentPost>(predicate: #Predicate { $0.id == id })).first else { continue }
                ContentService.move(post, toDay: day, in: context)
                moved = true
            }
            if moved { Haptics.success() }
            return moved
        }
    }
}

// MARK: - Day

struct CalendarDayView: View {
    var day: Date
    var posts: [ContentPost]
    var slots: [PlanningSlot]
    var colorMode: CalendarColorMode
    var calendar: Calendar
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Environment(AppRouter.self) private var router

    private struct Entry: Identifiable {
        var id: String
        var date: Date
        var post: ContentPost?
        var slot: PlanningSlot?
    }

    var body: some View {
        let dayPosts = posts.filter { $0.scheduledAt.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
        let entries = (dayPosts.map { Entry(id: $0.id.uuidString, date: $0.scheduledAt!, post: $0, slot: nil) }
            + slots.filter { $0.state == .free || $0.state == .missed }.map { Entry(id: $0.id, date: $0.date, post: nil, slot: $0) })
            .sorted { $0.date < $1.date }
        VStack(alignment: .leading, spacing: 10) {
            if entries.isEmpty {
                EmptyStateView(symbol: "calendar", title: "Nichts geplant", message: "Für diesen Tag sind weder Beiträge noch Zeitfenster eingetragen.",
                               actionTitle: "Beitrag planen") {
                    router.sheet = .newPost(date: calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day), accountID: nil)
                }
            }
            ForEach(entries) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Text(entry.date.formatted(.dateTime.hour().minute())).font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.sub).frame(width: 52, alignment: .leading)
                    if let post = entry.post {
                        NavigationLink(value: post) { PostCard(post: post, showsDate: false) }
                            .buttonStyle(.plain)
                            .contextMenu { PostContextMenu(post: post) }
                    } else if let slot = entry.slot {
                        let account = accounts.first { $0.id == slot.accountID }
                        Button { router.sheet = .newPost(date: slot.date, accountID: slot.accountID) } label: {
                            HStack {
                                Image(systemName: slot.state == .missed ? "exclamationmark.circle" : "plus.circle.dashed")
                                VStack(alignment: .leading) {
                                    Text(slot.state == .missed ? "Zeitfenster verpasst" : "Freies Zeitfenster").font(.subheadline.weight(.semibold))
                                    Text([account?.displayName, slot.label.isEmpty ? nil : slot.label].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                                }
                                Spacer()
                                Text("Content fehlt").font(.caption2).foregroundStyle(Theme.warning)
                            }
                            .padding(12)
                            .foregroundStyle(slot.state == .missed ? Theme.danger : Theme.sub)
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
                                .foregroundStyle(Color(hexString: account?.colorHex ?? "#8A9A91")))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - Agenda

struct CalendarAgendaView: View {
    var posts: [ContentPost]
    var colorMode: CalendarColorMode

    var body: some View {
        let now = Date()
        let overdue = posts.filter { $0.isOverdue(now: now) }.sorted { $0.scheduledAt! < $1.scheduledAt! }
        let upcoming = posts.filter { ($0.scheduledAt ?? .distantPast) >= now && !$0.isPublished }.sorted { $0.scheduledAt! < $1.scheduledAt! }
        let unplanned = posts.filter { $0.scheduledAt == nil && !$0.isPublished }
        let notReady = upcoming.filter { !$0.isReady }
        let grouped = Dictionary(grouping: upcoming) { Calendar.current.startOfDay(for: $0.scheduledAt!) }
        VStack(alignment: .leading, spacing: 14) {
            if !notReady.isEmpty {
                NoticeBanner(text: "\(notReady.count) geplante Beiträge sind noch nicht uploadbereit.", symbol: "exclamationmark.triangle")
            }
            if !overdue.isEmpty {
                SectionCard("Überfällig", symbol: "exclamationmark.circle") {
                    ForEach(overdue) { post in NavigationLink(value: post) { PostCard(post: post) }.buttonStyle(.plain) }
                }
            }
            ForEach(grouped.keys.sorted(), id: \.self) { day in
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    ForEach(grouped[day] ?? []) { post in
                        NavigationLink(value: post) { PostCard(post: post) }.buttonStyle(.plain).contextMenu { PostContextMenu(post: post) }
                    }
                }
            }
            if !unplanned.isEmpty {
                SectionCard("Ungeplant (\(unplanned.count))", symbol: "calendar.badge.exclamationmark") {
                    ForEach(unplanned) { post in NavigationLink(value: post) { PostCard(post: post) }.buttonStyle(.plain) }
                }
            }
            if overdue.isEmpty && upcoming.isEmpty && unplanned.isEmpty {
                EmptyStateView(symbol: "calendar", title: "Keine Beiträge", message: "Für den aktuellen Filter gibt es keine offenen Beiträge.")
            }
        }
    }
}


// MARK: - Day sheet (month tap)

/// All posts of one day plus quick creation with the date pre-filled. Uses its own navigation
/// stack, so the editor opens inside the sheet – no second sheet on top.
struct CalendarDaySheet: View {
    var day: Date
    var posts: [ContentPost]
    var slots: [PlanningSlot]
    var colorMode: CalendarColorMode
    var calendar: Calendar
    var defaultAccountID: UUID?
    var openDayView: () -> Void
    @State private var path = NavigationPath()
    @State private var newPostDate: NewPostRoute?

    struct NewPostRoute: Hashable { var date: Date; var accountID: UUID? }

    private var dayPosts: [ContentPost] {
        posts.filter { $0.scheduledAt.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
            .sorted { ($0.scheduledAt ?? .distantPast) < ($1.scheduledAt ?? .distantPast) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        path.append(NewPostRoute(date: calendar.startOfDay(for: day), accountID: defaultAccountID))
                    } label: {
                        Label("Neuer Beitrag an diesem Tag", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.boketta(.primary, fullWidth: true))
                    ForEach(slots.filter { $0.state == .free }, id: \.id) { slot in
                        Button {
                            path.append(NewPostRoute(date: slot.date, accountID: slot.accountID))
                        } label: {
                            HStack {
                                Image(systemName: "clock.badge.questionmark").foregroundStyle(Theme.warning)
                                Text("Freies Zeitfenster \(slot.date.formatted(date: .omitted, time: .shortened))").font(.subheadline)
                                Spacer()
                                Image(systemName: "plus").foregroundStyle(Theme.mint)
                            }
                            .padding(12)
                            .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    if dayPosts.isEmpty {
                        Text("Für diesen Tag ist noch nichts geplant.").font(.footnote).foregroundStyle(Theme.sub)
                    }
                    ForEach(dayPosts) { post in
                        NavigationLink(value: post) {
                            VStack(alignment: .leading, spacing: 6) {
                                PostCard(post: post)
                                CompletenessChips(completeness: post.completeness)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .scrollIndicators(.hidden)
            .background(BokettaBackground())
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Tagesansicht", action: openDayView)
                }
            }
            .navigationDestination(for: ContentPost.self) { PostEditorView(post: $0, presentedAsSheet: false) }
            .navigationDestination(for: NewPostRoute.self) { route in
                PostEditorView(post: nil, initialDate: route.date, accountID: route.accountID, presentedAsSheet: false)
            }
            .navigationDestination(for: MediaAsset.self) { MediaDetailView(asset: $0) }
        }
    }
}
