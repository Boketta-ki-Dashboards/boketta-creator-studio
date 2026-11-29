import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers
import CreatorStudioCore

enum AnalyticsRange: String, CaseIterable, Identifiable {
    case week, month, quarter, year, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: return "7 Tage"
        case .month: return "30 Tage"
        case .quarter: return "90 Tage"
        case .year: return "12 Monate"
        case .custom: return "Eigener Zeitraum"
        }
    }
}

enum PerformanceDimension: String, CaseIterable, Identifiable {
    case hour, weekday, format, category, series
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hour: return "Uploadzeit"
        case .weekday: return "Wochentag"
        case .format: return "Format"
        case .category: return "Kategorie"
        case .series: return "Serie"
        }
    }
}

struct AnalyticsView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [AppSettings]
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query private var postSnapshots: [PostMetricSnapshot]
    @Query(filter: #Predicate<ContentPost> { $0.publishedAt != nil }) private var publishedPosts: [ContentPost]
    @Query private var campaigns: [AdCampaign]
    @State private var range: AnalyticsRange = .month
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var period: ComparisonPeriod = .week
    @State private var dimension: PerformanceDimension = .hour
    @State private var ageDays = 7
    @State private var showsImporter = false
    @State private var importAccount: SocialAccount?
    @State private var importMessage: String?
    @State private var exportURL: URL?
    @State private var metricAccount: SocialAccount?

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }
    private var selectedAccounts: [SocialAccount] { accounts.filter { !$0.isArchived && filter.includesAccount($0.id) } }

    private var interval: DateInterval {
        let now = Date()
        switch range {
        case .week: return DateInterval(start: now.addingTimeInterval(-7 * 86_400), end: now)
        case .month: return DateInterval(start: now.addingTimeInterval(-30 * 86_400), end: now)
        case .quarter: return DateInterval(start: now.addingTimeInterval(-90 * 86_400), end: now)
        case .year: return DateInterval(start: now.addingTimeInterval(-365 * 86_400), end: now)
        case .custom: return DateInterval(start: min(customStart, customEnd), end: max(customStart, customEnd).addingTimeInterval(86_399))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(eyebrow: "Analytics", title: "Was wirkt.", subtitle: "Nur erfasste Werte – nichts wird geschätzt oder hochgerechnet.")
                    .pageWidth()
                if let settings = settingsList.first { ContentFilterBar(filter: settings.globalFilterBinding, showsFormats: false) }
                VStack(alignment: .leading, spacing: 16) {
                    rangePicker
                    kpis
                    followerChart
                    periodComparison
                    performance
                    UploadTimeRecommendationsCard(accounts: selectedAccounts, posts: publishedPosts,
                                                  campaignPostIDs: Set(campaigns.compactMap(\.postID)), ageDays: ageDays)
                    VideoPerformanceCard(snapshots: postSnapshots.filter { filter.includesAccount($0.account?.id) }, interval: interval)
                    CampaignsCard(accounts: selectedAccounts)
                    dataManagement
                }
                .pageWidth()
            }
            .padding(.bottom, 40)
        }
        .bokettaScreen()
        .navigationTitle("Analytics")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .tabSeparatedText]) { result in
            handleImport(result)
        }
        .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { ShareSheet(items: [$0.url]) }
        .sheet(item: $metricAccount) { AccountMetricEntrySheet(account: $0) }
    }

    private var rangePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Zeitraum", selection: $range) { ForEach(AnalyticsRange.allCases) { Text($0.title).tag($0) } }
                .pickerStyle(.menu)
            if range == .custom {
                HStack {
                    DatePicker("Von", selection: $customStart, displayedComponents: .date)
                    DatePicker("Bis", selection: $customEnd, displayedComponents: .date)
                }
            }
        }
        .glassCard(padding: 12, elevated: false)
    }

    // MARK: KPIs

    private func points(_ account: SocialAccount, _ keyPath: KeyPath<AccountMetricSnapshot, Int?>) -> [MetricPoint] {
        account.sortedSnapshots.compactMap { snap in snap[keyPath: keyPath].map { MetricPoint(date: snap.capturedAt, value: Double($0)) } }
    }

    private var kpis: some View {
        let followerGrowth = selectedAccounts.compactMap { AnalyticsMath.growth(points($0, \.followers), in: interval) }
        let likesGrowth = selectedAccounts.compactMap { AnalyticsMath.growth(points($0, \.likes), in: interval) }
        let latestFollowers = selectedAccounts.compactMap { account in account.sortedSnapshots.last(where: { $0.followers != nil })?.followers }.reduce(0, +)
        let spend = totalSpend
        let gained = followerGrowth.map(\.absolute).reduce(0, +)
        let published = publishedPosts.filter { filter.includesAccount($0.account?.id) && interval.contains($0.publishedAt ?? .distantPast) }.count
        let latestPerPost = latestPostMetrics
        let views = latestPerPost.compactMap(\.views).reduce(0, +)
        let interactions = latestPerPost.map(Self.interactions).reduce(0, +)
        let engagement = views > 0 ? Double(interactions) / Double(views) * 100 : nil
        return SectionCard("Kennzahlen", symbol: "gauge.with.dots.needle.33percent", subtitle: "\(selectedAccounts.count) Accounts · \(range.title)") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                StatTile(value: latestFollowers > 0 ? CoreFormat.integer(latestFollowers) : "–", label: "Follower (letzter Stand)")
                StatTile(value: followerGrowth.isEmpty ? "–" : CoreFormat.signed(gained), label: "Followerwachstum",
                         footnote: followerGrowth.isEmpty ? "Mind. 2 Messwerte im Zeitraum nötig" : nil,
                         tint: gained < 0 ? Theme.danger : Theme.ink)
                StatTile(value: likesGrowth.isEmpty ? "–" : CoreFormat.signed(likesGrowth.map(\.absolute).reduce(0, +)), label: "Neue Likes")
                StatTile(value: "\(published)", label: "Veröffentlichte Beiträge")
                StatTile(value: views > 0 ? CoreFormat.compact(Double(views)) : "–", label: "Views (Beiträge im Zeitraum)")
                StatTile(value: engagement.map { CoreFormat.decimal($0, digits: 1) + " %" } ?? "–", label: "Engagement-Rate")
                StatTile(value: spend > 0 ? CoreFormat.decimal(spend, digits: 2) + " €" : "–", label: "Werbeausgaben")
                StatTile(value: AnalyticsMath.costPerFollower(spend: spend, followerGain: gained).map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–",
                         label: "Kosten pro Follower", footnote: "Nur bei Ausgaben und Zuwachs")
            }
        }
    }

    private static func interactions(_ snapshot: PostMetricSnapshot) -> Int {
        let likes: Int = snapshot.likes ?? 0
        let comments: Int = snapshot.comments ?? 0
        let shares: Int = snapshot.shares ?? 0
        let saves: Int = snapshot.saves ?? 0
        return likes + comments + shares + saves
    }

    private var totalSpend: Double {
        let range = interval
        let accountSnapshots: [AccountMetricSnapshot] = selectedAccounts.flatMap { $0.sortedSnapshots }
        let accountSpend: Double = accountSnapshots.filter { range.contains($0.capturedAt) }.compactMap { $0.adSpend }.reduce(0, +)
        let postSpend: Double = relevantPostSnapshots.filter { range.contains($0.capturedAt) }.compactMap { $0.adSpend }.reduce(0, +)
        return accountSpend + postSpend
    }

    private var relevantPostSnapshots: [PostMetricSnapshot] {
        postSnapshots.filter { filter.includesAccount(($0.account ?? $0.post?.account)?.id) }
    }

    /// Latest snapshot per post/external video published in the interval.
    private var latestPostMetrics: [PostMetricSnapshot] {
        let relevant = relevantPostSnapshots.filter { snap in
            guard let published = snap.publishedAt else { return interval.contains(snap.capturedAt) }
            return interval.contains(published)
        }
        let grouped = Dictionary(grouping: relevant) { snap in snap.post?.id.uuidString ?? (snap.externalID.isEmpty ? snap.externalURLString + snap.externalTitle : snap.externalID) }
        return grouped.values.compactMap { $0.max { $0.capturedAt < $1.capturedAt } }
    }

    // MARK: Charts

    private var followerChart: some View {
        let series = selectedAccounts.flatMap { account in
            points(account, \.followers).filter { interval.contains($0.date) }
                .map { TrendPoint(series: account.displayName, date: $0.date, value: $0.value) }
        }
        return SectionCard("Followerentwicklung", symbol: "chart.line.uptrend.xyaxis") {
            if series.count < 2 {
                Text("Zu wenige Messwerte im Zeitraum.").font(.footnote).foregroundStyle(Theme.sub)
            } else {
                Chart(series) { point in
                    LineMark(x: .value("Datum", point.date), y: .value("Follower", point.value))
                        .foregroundStyle(by: .value("Account", point.series))
                    PointMark(x: .value("Datum", point.date), y: .value("Follower", point.value))
                        .foregroundStyle(by: .value("Account", point.series)).symbolSize(18)
                }
                .chartForegroundStyleScale(domain: selectedAccounts.map(\.displayName), range: selectedAccounts.map { Color(hexString: $0.colorHex) })
                .frame(height: 220)
                .accessibilityLabel("Followerentwicklung pro Account")
            }
        }
    }

    private var periodComparison: some View {
        SectionCard("Vergleich nach \(period.displayName)", symbol: "calendar", trailing: {
            Picker("Periode", selection: $period) { ForEach(ComparisonPeriod.allCases, id: \.self) { Text($0.displayName).tag($0) } }
                .pickerStyle(.segmented).frame(maxWidth: 220)
        }) {
            let rows = selectedAccounts.flatMap { account in
                AnalyticsMath.periodValues(points(account, \.followers).filter { interval.contains($0.date) }, period: period)
                    .compactMap { value in value.change.map { PeriodBar(account: account.displayName, start: value.start, change: $0) } }
            }
            if rows.isEmpty {
                Text("Für Periodenvergleiche werden Messwerte aus mindestens zwei Perioden benötigt.").font(.footnote).foregroundStyle(Theme.sub)
            } else {
                Chart(rows) { row in
                    BarMark(x: .value("Periode", row.start, unit: period == .day ? .day : period == .week ? .weekOfYear : .month),
                            y: .value("Δ Follower", row.change))
                        .foregroundStyle(by: .value("Account", row.account))
                        .position(by: .value("Account", row.account))
                }
                .chartForegroundStyleScale(domain: selectedAccounts.map(\.displayName), range: selectedAccounts.map { Color(hexString: $0.colorHex) })
                .frame(height: 200)
            }
        }
    }

    private var performance: some View {
        let samples = performanceSamples
        let stats = AnalyticsMath.buckets(samples.map { (key: $0.key, value: $0.value) })
        let excluded = performanceExcludedCount
        return SectionCard("Performance nach \(dimension.title)", symbol: "chart.bar.xaxis",
                           subtitle: "Views \(ageDays) Tage nach Veröffentlichung (Median) – faire Vergleichbarkeit unabhängig vom Beitragsalter") {
            Picker("Dimension", selection: $dimension) { ForEach(PerformanceDimension.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            Stepper("Vergleichsalter: \(ageDays) Tage", value: $ageDays, in: 1...90)
            if stats.isEmpty {
                Text("Noch keine vergleichbaren Beiträge. Benötigt: veröffentlichte Beiträge mit Views-Messwerten mindestens \(ageDays) Tage nach Veröffentlichung.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            } else {
                Chart(stats) { stat in
                    BarMark(x: .value("Median-Views", stat.median), y: .value(dimension.title, stat.key))
                        .foregroundStyle(Theme.mint.gradient)
                        .annotation(position: .trailing) { Text("n=\(stat.count)").font(.caption2).foregroundStyle(Theme.sub) }
                }
                .frame(height: max(140, CGFloat(stats.count) * 34))
                if let best = stats.first {
                    Text("Bester Wert: \(best.key) mit Median \(CoreFormat.compact(best.median)) Views (\(best.count) Beiträge). Kleine Stichproben (n < 3) sind wenig aussagekräftig.")
                        .font(.caption).foregroundStyle(Theme.sub)
                }
            }
            if excluded > 0 {
                Text("\(excluded) Beiträge sind jünger als \(ageDays) Tage oder ohne ausreichende Messwerte und wurden nicht verglichen.")
                    .font(.caption2).foregroundStyle(Theme.micro)
            }
        }
    }

    private struct Sample { var key: String; var value: Double }

    private var comparablePosts: [ContentPost] {
        publishedPosts.filter { filter.includesAccount($0.account?.id) && interval.contains($0.publishedAt ?? .distantPast) }
    }

    private var performanceSamples: [Sample] {
        comparablePosts.compactMap { post -> Sample? in
            guard let published = post.publishedAt else { return nil }
            let snaps = (post.metricSnapshots ?? []).compactMap { s in s.views.map { MetricPoint(date: s.capturedAt, value: Double($0)) } }
            guard let value = AnalyticsMath.value(atAgeDays: Double(ageDays), publishedAt: published, snapshots: snaps) else { return nil }
            let tz = post.timeZone
            let key: String
            switch dimension {
            case .hour: key = AnalyticsMath.hourBucket(published, timeZone: tz)
            case .weekday: key = AnalyticsMath.weekdayBucket(published, timeZone: tz)
            case .format: key = post.format?.name ?? "Ohne Format"
            case .category: key = post.category?.name ?? "Ohne Kategorie"
            case .series: key = post.series?.name ?? "Ohne Serie"
            }
            return Sample(key: key, value: value)
        }
    }

    private var performanceExcludedCount: Int { comparablePosts.count - performanceSamples.count }

    // MARK: Data management

    private var dataManagement: some View {
        SectionCard("Daten erfassen & importieren", symbol: "tray.and.arrow.down") {
            Text("Werte manuell eintragen, CSV importieren (z. B. Export aus Plattform-Insights) oder Accounts offiziell verbinden.")
                .font(.footnote).foregroundStyle(Theme.sub)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(selectedAccounts) { account in
                        Button { metricAccount = account } label: { Chip(title: "Werte: \(account.displayName)", symbol: "plus", colorHex: account.colorHex) }
                            .buttonStyle(.plain)
                    }
                }
            }
            Picker("CSV-Zeilen ohne Account-Spalte zuordnen zu", selection: $importAccount) {
                Text("Nicht zuordnen").tag(SocialAccount?.none)
                ForEach(accounts) { Text($0.displayName).tag(Optional($0)) }
            }
            HStack {
                Button { showsImporter = true } label: { Label("CSV importieren", systemImage: "square.and.arrow.down") }
                    .buttonStyle(.boketta(.primary, compact: true))
                Menu {
                    Button("Vorlage Account-Werte") { share(MetricsCSVImporter.accountTemplate, name: "Vorlage-Accountwerte.csv") }
                    Button("Vorlage Beitragswerte") { share(MetricsCSVImporter.postTemplate, name: "Vorlage-Beitragswerte.csv") }
                    Button("Export Account-Werte") {
                        share(MetricsService.accountMetricsCSV(selectedAccounts.flatMap { $0.metricSnapshots ?? [] }), name: "Accountwerte.csv")
                    }
                    Button("Export Beiträge") {
                        share(MetricsService.postsCSV((try? context.fetch(FetchDescriptor<ContentPost>())) ?? []), name: "Beitraege.csv")
                    }
                } label: { Label("CSV-Vorlagen & Export", systemImage: "square.and.arrow.up") }
                .buttonStyle(.boketta(.secondary, compact: true))
            }
            if let importMessage { NoticeBanner(text: importMessage) }
        }
    }

    private func share(_ text: String, name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        exportURL = url
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error): importMessage = error.localizedDescription
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                importMessage = "Datei konnte nicht gelesen werden."
                return
            }
            let parsed = MetricsCSVImporter.importCSV(text)
            let summary = MetricsService.apply(parsed, targetAccount: importAccount, in: context)
            var message = summary.text
            if !summary.issues.isEmpty {
                message += "\n" + summary.issues.prefix(5).map { "Zeile \($0.row): \($0.message)" }.joined(separator: "\n")
            }
            importMessage = message
            try? context.save()
        }
    }
}

struct PeriodBar: Identifiable {
    var id = UUID()
    var account: String
    var start: Date
    var change: Double
}
