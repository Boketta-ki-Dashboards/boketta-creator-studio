import SwiftUI
import SwiftData
import Charts
import CreatorStudioCore

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(DownloadManager.self) private var downloads
    @Environment(AppServices.self) private var services
    @Environment(MediaProcessingCenter.self) private var processing
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var settingsList: [AppSettings]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(filter: #Predicate<ContentPost> { !$0.isArchived }) private var posts: [ContentPost]
    @Query(filter: #Predicate<ContentIdea> { !$0.isArchived }, sort: \ContentIdea.createdAt, order: .reverse) private var ideas: [ContentIdea]
    @Query(DashboardView.activityDescriptor) private var activities: [ActivityEntry]
    @Query(sort: \DownloadJob.createdAt, order: .reverse) private var jobs: [DownloadJob]
    @State private var showsConfiguration = false

    static var activityDescriptor: FetchDescriptor<ActivityEntry> {
        var descriptor = FetchDescriptor<ActivityEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 12
        return descriptor
    }

    private var settings: AppSettings? { settingsList.first }
    private var filter: ContentFilter { settings?.globalFilter ?? .all }
    private var visibleAccounts: [SocialAccount] { accounts.filter { !$0.isArchived && filter.includesAccount($0.id) } }
    private var filteredPosts: [ContentPost] { posts.filter { filter.includesAccount($0.account?.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                    .pageWidth()
                if let settings {
                    ContentFilterBar(filter: settings.globalFilterBinding, showsFormats: false)
                        .frame(maxWidth: 1100 + Theme.Spacing.page * 2).frame(maxWidth: .infinity)
                }
                moduleColumns
                    .pageWidth()
            }
            .padding(.bottom, 40)
        }
        .refreshable { await services.refreshStatistics(force: true) }
        .bokettaScreen()
        .navigationTitle("Dashboard")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsConfiguration = true
                } label: {
                    Label("Dashboard anpassen", systemImage: "slider.horizontal.3")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Neuer Beitrag", systemImage: "square.and.pencil") { router.sheet = .newPost(date: nil, accountID: nil) }
                    Button("Neue Idee", systemImage: "lightbulb") { router.sheet = .quickIdea }
                    Button("Link herunterladen", systemImage: "arrow.down.circle") { router.openDownloader(with: nil) }
                } label: {
                    Label("Erstellen", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showsConfiguration) {
            if let settings { DashboardConfigurationSheet(settings: settings) }
        }
    }

    /// iPad: two independent columns (no shared row heights, so cards never stretch); iPhone: one column.
    @ViewBuilder
    private var moduleColumns: some View {
        let modules = visibleModules
        if sizeClass == .regular {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) {
                    ForEach(modules.indices.filter { $0 % 2 == 0 }, id: \.self) { index in moduleView(modules[index].kind) }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                VStack(spacing: 16) {
                    ForEach(modules.indices.filter { $0 % 2 == 1 }, id: \.self) { index in moduleView(modules[index].kind) }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        } else {
            LazyVStack(spacing: 16) {
                ForEach(modules) { module in moduleView(module.kind) }
            }
        }
    }

    private var visibleModules: [DashboardModuleConfig] {
        (settings?.dashboardModules ?? DashboardModuleConfig.defaults).filter(\.isVisible)
    }

    private var header: some View {
        HStack(alignment: .top) {
            PageHeader(eyebrow: "Dein Workspace", title: "Dashboard", subtitle: Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
            Spacer()
            Image("BrandLogo").resizable().scaledToFit().frame(height: 34).accessibilityLabel("Boketta")
                .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func moduleView(_ kind: DashboardModuleKind) -> some View {
        switch kind {
        case .quickActions: quickActions
        case .accountOverview: accountOverview
        case .followerTrend: followerTrend
        case .todayUploads: postsModule(kind, posts: todayPosts, empty: "Heute ist nichts geplant.")
        case .upcomingUploads: postsModule(kind, posts: upcomingPosts, empty: "Keine Uploads in den nächsten 7 Tagen.")
        case .pipeline: pipeline
        case .weeklyGoals: weeklyGoals
        case .openIdeas: openIdeas
        case .activeDownloads: activeDownloads
        case .mediaProcessing: mediaProcessing
        case .recentActivity: recentActivity
        }
    }

    // MARK: Modules

    private var quickActions: some View {
        SectionCard("Schnellaktionen", symbol: "bolt") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                quickButton("Neuer Beitrag", "square.and.pencil") { router.sheet = .newPost(date: nil, accountID: nil) }
                quickButton("Idee notieren", "lightbulb") { router.sheet = .quickIdea }
                quickButton("Downloader", "arrow.down.circle") { router.openDownloader(with: nil) }
                quickButton("Prompts", "text.quote") { router.open(.prompts) }
                quickButton("Kalender", "calendar") { router.open(.calendar) }
                quickButton("Statistik erfassen", "chart.line.uptrend.xyaxis") { router.open(.analytics) }
            }
        }
    }

    private func quickButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.tap(); action() }) {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity)
        }
        .buttonStyle(.boketta(.secondary, fullWidth: true))
    }

    private var accountOverview: some View {
        SectionCard("Accountübersicht", symbol: "person.2", subtitle: accountSubtitle, trailing: {
            if visibleAccounts.contains(where: { PlatformSyncService.canSync($0) }) {
                Button {
                    Task { await services.refreshStatistics(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(services.isRefreshingStatistics ? 360 : 0))
                        .animation(services.isRefreshingStatistics ? .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                                   value: services.isRefreshingStatistics)
                }
                .buttonStyle(IconCircleButtonStyle(size: 34))
                .disabled(services.isRefreshingStatistics)
                .accessibilityLabel("Alle verbundenen Accounts aktualisieren")
            }
        }) {
            if visibleAccounts.isEmpty {
                EmptyStateView(symbol: "person.crop.circle.badge.plus", title: "Noch keine Accounts", message: "Lege deinen ersten Account an.",
                               actionTitle: "Account anlegen") { router.open(.accounts) }
            } else {
                VStack(spacing: 10) {
                    ForEach(visibleAccounts) { account in
                        NavigationLink(value: account) { AccountSummaryRow(account: account) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if PlatformSyncService.canSync(account) {
                                    Button("Jetzt aktualisieren", systemImage: "arrow.clockwise") {
                                        Task { try? await PlatformSyncService.sync(account, in: context) }
                                    }
                                }
                            }
                    }
                }
                if let message = services.lastStatisticsMessage {
                    Text(message).font(.caption).foregroundStyle(Theme.sub)
                }
            }
        }
    }

    private var accountSubtitle: String {
        if services.isRefreshingStatistics { return "Aktualisiere Live-Werte …" }
        if let last = services.lastStatisticsRefresh { return "Live-Werte geprüft \(last.formatted(date: .omitted, time: .shortened))" }
        return "Letzte erfasste Werte je Account"
    }

    private var followerTrend: some View {
        SectionCard("Followerentwicklung", symbol: "chart.line.uptrend.xyaxis", subtitle: "Letzte 30 Tage · nur erfasste Werte") {
            let since = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
            let points = visibleAccounts.flatMap { account in
                account.sortedSnapshots.filter { $0.capturedAt >= since && $0.followers != nil }
                    .map { TrendPoint(series: account.displayName, date: $0.capturedAt, value: Double($0.followers ?? 0)) }
            }
            if points.count < 2 {
                Text("Noch zu wenige Messwerte. Erfasse Statistiken manuell, per CSV oder über eine offizielle Verbindung.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            } else {
                Chart(points) { point in
                    LineMark(x: .value("Datum", point.date), y: .value("Follower", point.value))
                        .foregroundStyle(by: .value("Account", point.series))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Datum", point.date), y: .value("Follower", point.value))
                        .foregroundStyle(by: .value("Account", point.series))
                        .symbolSize(20)
                }
                .chartForegroundStyleScale(domain: visibleAccounts.map(\.displayName),
                                           range: visibleAccounts.map { Color(hexString: $0.colorHex) })
                .frame(height: 190)
            }
        }
    }

    private var todayPosts: [ContentPost] {
        let calendar = Calendar.current
        return filteredPosts.filter { $0.scheduledAt.map { calendar.isDateInToday($0) } ?? false }
            .sorted { ($0.scheduledAt ?? .distantFuture) < ($1.scheduledAt ?? .distantFuture) }
    }

    private var upcomingPosts: [ContentPost] {
        let now = Date()
        let limit = Calendar.current.date(byAdding: .day, value: 7, to: now) ?? now
        return filteredPosts.filter { post in
            guard let date = post.scheduledAt, !post.isPublished else { return false }
            return date > now && date <= limit && !Calendar.current.isDateInToday(date)
        }
        .sorted { ($0.scheduledAt ?? .distantFuture) < ($1.scheduledAt ?? .distantFuture) }
    }

    private func postsModule(_ kind: DashboardModuleKind, posts: [ContentPost], empty: String) -> some View {
        SectionCard(kind.title, symbol: kind.symbolName, subtitle: posts.isEmpty ? nil : "\(posts.count) Beiträge") {
            if posts.isEmpty {
                Text(empty).font(.footnote).foregroundStyle(Theme.sub)
            } else {
                VStack(spacing: 8) {
                    ForEach(posts.prefix(6)) { post in
                        HStack(spacing: 8) {
                            NavigationLink(value: post) { PostCard(post: post, compact: true) }.buttonStyle(.plain)
                            if !post.isPublished {
                                Button {
                                    router.presentUploadAssistant(postID: post.id)
                                } label: {
                                    Image(systemName: "paperplane")
                                }
                                .buttonStyle(IconCircleButtonStyle(size: 36))
                                .accessibilityLabel("Upload-Assistent öffnen")
                            }
                        }
                    }
                }
            }
        }
    }

    private var pipeline: some View {
        let inProduction = filteredPosts.filter { $0.role.isInProduction }.count
        let ready = filteredPosts.filter { $0.role == .ready || ($0.role == .scheduled && !$0.isPublished) }.count
        let unplanned = filteredPosts.filter { $0.scheduledAt == nil && !$0.isPublished && $0.role != .archived }.count
        let overdue = filteredPosts.filter { $0.isOverdue() }.count
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let published = filteredPosts.filter { ($0.publishedAt ?? .distantPast) >= weekStart }.count
        return SectionCard("Produktion & Planung", symbol: "rectangle.split.3x1") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                Button { router.open(.kanban) } label: { StatTile(value: "\(inProduction)", label: "In Produktion", symbol: "film") }.buttonStyle(.plain)
                Button { router.open(.kanban) } label: { StatTile(value: "\(ready)", label: "Uploadbereit", symbol: "tray.full") }.buttonStyle(.plain)
                Button { router.open(.posts) } label: { StatTile(value: "\(unplanned)", label: "Ungeplant", symbol: "calendar.badge.exclamationmark") }.buttonStyle(.plain)
                Button { router.open(.calendar) } label: {
                    StatTile(value: "\(overdue)", label: "Überfällig", symbol: "exclamationmark.circle", tint: overdue > 0 ? Theme.danger : Theme.ink)
                }.buttonStyle(.plain)
                StatTile(value: "\(published)", label: "Veröffentlicht (Woche)", symbol: "paperplane")
                Button { router.open(.ideas) } label: { StatTile(value: "\(ideas.filter { !$0.isConverted && filter.includesAccount($0.account?.id) }.count)", label: "Offene Ideen", symbol: "lightbulb") }.buttonStyle(.plain)
            }
        }
    }

    private var weeklyGoals: some View {
        let interval = Calendar.current.dateInterval(of: .weekOfYear, for: Date())
        return SectionCard("Wochenziele", symbol: "target", subtitle: "Geplante oder veröffentlichte Beiträge dieser Woche") {
            if visibleAccounts.isEmpty {
                Text("Keine Accounts ausgewählt.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(visibleAccounts) { account in
                let count = (account.posts ?? []).filter { post in
                    guard let interval, !post.isArchived else { return false }
                    let date = post.publishedAt ?? post.scheduledAt
                    return date.map { interval.contains($0) } ?? false
                }.count
                let goal = max(account.weeklyPostingGoal, 1)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Circle().fill(Color(hexString: account.colorHex)).frame(width: 9, height: 9)
                        Text(account.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(count) / \(account.weeklyPostingGoal)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.sub)
                    }
                    BokettaProgressBar(value: Double(count) / Double(goal), tint: Color(hexString: account.colorHex))
                }
            }
        }
    }

    private var openIdeas: some View {
        let open = ideas.filter { !$0.isConverted && filter.includesAccount($0.account?.id) }
        return SectionCard("Offene Ideen", symbol: "lightbulb", subtitle: "\(open.count) Ideen", trailing: {
            Button("Alle") { router.open(.ideas) }.buttonStyle(.bokettaGhost)
        }) {
            if open.isEmpty {
                Text("Keine offenen Ideen. Halte spontane Einfälle über „Idee notieren“ fest.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(open.prefix(4)) { idea in
                NavigationLink(value: idea) {
                    HStack {
                        Image(systemName: idea.isFavorite ? "star.fill" : "lightbulb").foregroundStyle(idea.isFavorite ? Theme.warning : Theme.mint)
                        Text(idea.title).font(.subheadline).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        Text(idea.createdAt, format: .relative(presentation: .named)).font(.caption).foregroundStyle(Theme.micro)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var activeDownloads: some View {
        let active = jobs.filter { $0.state.isActive }
        return SectionCard("Aktive Downloads", symbol: "arrow.down.circle", trailing: {
            Button("Downloader") { router.openDownloader(with: nil) }.buttonStyle(.bokettaGhost)
        }) {
            if active.isEmpty {
                Text("Keine aktiven Downloads.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(active.prefix(4)) { job in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(job.displayTitle).font(.subheadline).lineLimit(1).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(job.state.displayName).font(.caption).foregroundStyle(Theme.sub)
                    }
                    BokettaProgressBar(value: downloads.live[job.id]?.fraction ?? job.progress)
                }
            }
        }
    }

    private var mediaProcessing: some View {
        SectionCard("Medienverarbeitung", symbol: "wand.and.rays") {
            if processing.activeOperations.isEmpty {
                Text("Keine laufenden Bearbeitungen.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(processing.activeOperations) { op in
                VStack(alignment: .leading, spacing: 6) {
                    Text(op.title).font(.subheadline).foregroundStyle(Theme.ink)
                    BokettaProgressBar(value: op.progress)
                }
            }
        }
    }

    private var recentActivity: some View {
        SectionCard("Letzte Aktivitäten", symbol: "clock.arrow.circlepath") {
            if activities.isEmpty {
                Text("Noch keine Aktivitäten.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(activities.prefix(8)) { entry in
                ActivityRow(entry: entry)
            }
        }
    }
}

struct TrendPoint: Identifiable {
    var id = UUID()
    var series: String
    var date: Date
    var value: Double
}

struct ActivityRow: View {
    var entry: ActivityEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.kind.symbolName).foregroundStyle(Theme.mint).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                if !entry.detail.isEmpty {
                    Text(entry.detail).font(.caption).foregroundStyle(Theme.sub).lineLimit(2)
                }
            }
            Spacer()
            Text(entry.date, format: .relative(presentation: .named)).font(.caption2).foregroundStyle(Theme.micro)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AccountSummaryRow: View {
    var account: SocialAccount

    var body: some View {
        let snapshot = account.latestSnapshot
        let previous = account.previousSnapshot
        // One row when there is room (iPad, landscape), otherwise metrics move below the name.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                header(snapshot)
                Spacer(minLength: 8)
                metrics(snapshot, previous: previous)
            }
            VStack(alignment: .leading, spacing: 10) {
                header(snapshot)
                metrics(snapshot, previous: previous)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 56)
            }
        }
        .padding(10)
        .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func header(_ snapshot: AccountMetricSnapshot?) -> some View {
        HStack(spacing: 12) {
            AccountAvatar(account: account, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(account.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    if account.connectionKind == .authenticated {
                        Image(systemName: "checkmark.seal.fill").font(.caption).foregroundStyle(Theme.success)
                            .accessibilityLabel("Offiziell verbunden")
                    }
                }
                HStack(spacing: 4) {
                    connectionBadge
                    if let date = snapshot?.recordedAt ?? snapshot?.capturedAt {
                        Text(date, format: .relative(presentation: .named)).font(.caption2).foregroundStyle(Theme.micro).lineLimit(1)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var connectionBadge: some View {
        if let error = account.connection?.lastError, !error.isEmpty, account.connectionKind == .authenticated {
            Badge(text: "Fehler", symbol: "exclamationmark.triangle", color: Theme.warning)
        } else {
            FreshnessBadge(freshness: MetricFreshness.evaluate(account.latestSnapshot), showsDate: false)
        }
    }

    private func metrics(_ snapshot: AccountMetricSnapshot?, previous: AccountMetricSnapshot?) -> some View {
        HStack(spacing: 18) {
            metric(snapshot?.followers, previous?.followers, "Follower")
            metric(snapshot?.likes, previous?.likes, "Likes")
            metric(snapshot?.videoCount, previous?.videoCount, "Beiträge")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func metric(_ value: Int?, _ previous: Int?, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value.map { CoreFormat.compact(Double($0)) } ?? "–").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Theme.ink)
            HStack(spacing: 3) {
                Text(label).font(.caption2).foregroundStyle(Theme.micro)
                if let value, let previous, value != previous {
                    let delta = value - previous
                    Text(delta > 0 ? "+\(CoreFormat.compact(Double(delta)))" : "−\(CoreFormat.compact(Double(-delta)))")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(delta > 0 ? Theme.success : Theme.danger)
                        .accessibilityLabel("Veränderung \(delta)")
                }
            }
        }
        .lineLimit(1)
    }
}

struct DashboardConfigurationSheet: View {
    @Bindable var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var modules: [DashboardModuleConfig] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($modules) { $module in
                        HStack {
                            Image(systemName: module.kind.symbolName).foregroundStyle(Theme.mint).frame(width: 24)
                            Toggle(module.kind.title, isOn: $module.isVisible)
                        }
                    }
                    .onMove { modules.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Module ein- oder ausblenden und per Ziehen sortieren. Der globale Accountfilter gilt für alle Module.")
                }
                Section {
                    Button("Standardanordnung wiederherstellen") { modules = DashboardModuleConfig.defaults }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Dashboard anpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        settings.dashboardModules = modules
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            .onAppear { modules = settings.dashboardModules }
        }
    }
}
