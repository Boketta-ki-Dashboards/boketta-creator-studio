import SwiftUI
import SwiftData
import Charts
import CreatorStudioCore

// MARK: - Upload time recommendations

/// Recommendations per account, derived only from real values at a fixed post age.
/// Paid (promoted) posts are excluded; groups with fewer than three posts are not shown.
struct UploadTimeRecommendationsCard: View {
    var accounts: [SocialAccount]
    var posts: [ContentPost]
    var campaignPostIDs: Set<UUID>
    var ageDays: Int

    var body: some View {
        SectionCard("Empfohlene Uploadzeiten", symbol: "clock.badge.checkmark",
                    subtitle: "Aufrufe nach \(ageDays) Tagen · ohne beworbene Beiträge · mind. 3 Beiträge je Gruppe") {
            if accounts.isEmpty {
                Text("Kein Account ausgewählt.").font(.footnote).foregroundStyle(Theme.sub)
            }
            ForEach(accounts) { account in
                let samples = samples(for: account)
                let windows = PostingTimeAdvisor.recommend(samples, grouping: .timeWindow, timeZone: account.timeZone)
                let weekdays = PostingTimeAdvisor.recommend(samples, grouping: .weekday, timeZone: account.timeZone)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        AccountAvatar(account: account, size: 26)
                        Text(account.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(samples.filter { $0.normalizedViews != nil && !$0.isPaid }.count) auswertbare Beiträge").font(.caption2).foregroundStyle(Theme.micro)
                    }
                    if windows.isEmpty && weekdays.isEmpty {
                        Text("Noch zu wenige Daten für eine belastbare Empfehlung.").font(.caption).foregroundStyle(Theme.sub)
                    } else {
                        FlowLayout(spacing: 6) {
                            ForEach(windows.prefix(3)) { item in
                                Badge(text: "\(item.label) · ×\(String(format: "%.1f", item.relativeToMedian)) · n=\(item.sampleCount)",
                                      symbol: "clock", color: item.relativeToMedian >= 1 ? Theme.success : Theme.sub)
                            }
                            ForEach(weekdays.prefix(2)) { item in
                                Badge(text: "\(item.label) · ×\(String(format: "%.1f", item.relativeToMedian)) · n=\(item.sampleCount)",
                                      symbol: "calendar", color: item.relativeToMedian >= 1 ? Theme.success : Theme.sub)
                            }
                        }
                        if let best = windows.first {
                            Text("Beste Zeit bisher: \(best.label) (\(best.confidence.displayName)). Faktor = Median-Aufrufe im Vergleich zum Account-Median.")
                                .font(.caption2).foregroundStyle(Theme.micro)
                        }
                    }
                }
                .padding(10)
                .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func samples(for account: SocialAccount) -> [PerformanceSample] {
        posts.filter { $0.account?.id == account.id }.compactMap { post in
            guard let published = post.publishedAt else { return nil }
            let points = (post.metricSnapshots ?? []).compactMap { s in s.views.map { MetricPoint(date: s.capturedAt, value: Double($0)) } }
            let value = AnalyticsMath.value(atAgeDays: Double(ageDays), publishedAt: published, snapshots: points)
            let paid = campaignPostIDs.contains(post.id) || (post.metricSnapshots ?? []).contains { ($0.adSpend ?? 0) > 0 }
            return PerformanceSample(publishedAt: published, normalizedViews: value, isPaid: paid)
        }
    }
}

// MARK: - Video performance (official TikTok values)

struct VideoPerformanceCard: View {
    var snapshots: [PostMetricSnapshot]
    var interval: DateInterval

    private var latestPerVideo: [PostMetricSnapshot] {
        let grouped = Dictionary(grouping: snapshots.filter { !$0.externalID.isEmpty }, by: \.externalID)
        return grouped.values.compactMap { $0.max { $0.capturedAt < $1.capturedAt } }
            .filter { interval.contains($0.externalPublishedAt ?? $0.capturedAt) }
            .sorted { ($0.views ?? 0) > ($1.views ?? 0) }
    }

    var body: some View {
        let videos = latestPerVideo
        SectionCard("Beitragsperformance", symbol: "play.rectangle.on.rectangle",
                    subtitle: videos.isEmpty ? "Werte kommen per TikTok-Verbindung oder CSV" : "\(videos.count) Videos · Quelle und Stand je Wert") {
            if videos.isEmpty {
                Text("Noch keine Videowerte. Verbinde TikTok (Account → „Mit TikTok verbinden“) oder importiere eine CSV.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            } else {
                Chart(videos.prefix(10), id: \.externalID) { video in
                    BarMark(x: .value("Aufrufe", video.views ?? 0), y: .value("Video", String((video.externalTitle.isEmpty ? video.externalID : video.externalTitle).prefix(24))))
                        .foregroundStyle(Theme.mint.gradient)
                }
                .frame(height: CGFloat(min(videos.count, 10)) * 28 + 20)
                .accessibilityLabel("Aufrufe der Top-Videos")
                ForEach(videos.prefix(10), id: \.externalID) { video in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(video.externalTitle.isEmpty ? "Video \(video.externalID)" : video.externalTitle)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                        HStack(spacing: 10) {
                            metric("eye", video.views)
                            metric("heart", video.likes)
                            metric("bubble.right", video.comments)
                            metric("arrowshape.turn.up.right", video.shares)
                            if let rate = AnalyticsMath.engagementRate(views: video.views, likes: video.likes, comments: video.comments, shares: video.shares) {
                                Text("\(CoreFormat.decimal(rate, digits: 1)) % Eng.").font(.caption2.weight(.semibold)).foregroundStyle(Theme.mint)
                            }
                            Spacer()
                            Text(video.source.displayName).font(.caption2).foregroundStyle(Theme.micro)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func metric(_ symbol: String, _ value: Int?) -> some View {
        Label(value.map { CoreFormat.compact(Double($0)) } ?? "–", systemImage: symbol).font(.caption2.monospacedDigit()).foregroundStyle(Theme.sub)
    }
}

// MARK: - Campaigns

struct CampaignsCard: View {
    var accounts: [SocialAccount]
    @Environment(\.modelContext) private var context
    @Query(sort: \AdCampaign.startDate, order: .reverse) private var campaigns: [AdCampaign]
    @State private var editing: AdCampaign?

    var body: some View {
        SectionCard("Werbekampagnen", symbol: "megaphone", subtitle: "Manuell erfasst – für private Creator-Accounts gibt es keine offizielle Kampagnen-API", trailing: {
            Button { createCampaign() } label: { Image(systemName: "plus") }
                .buttonStyle(IconCircleButtonStyle(size: 32))
                .accessibilityLabel("Kampagne hinzufügen")
        }) {
            if campaigns.isEmpty {
                Text("Noch keine Kampagnen. Erfasse Budget, Ausgaben, Aufrufe und neue Follower, um Kosten pro Aufruf und pro Follower zu vergleichen.")
                    .font(.footnote).foregroundStyle(Theme.sub)
            } else {
                let comparable = campaigns.filter { $0.figures.costPerFollower != nil }
                if comparable.count >= 2 {
                    Chart(comparable) { campaign in
                        BarMark(x: .value("Kampagne", String(campaign.name.prefix(14))), y: .value("€ pro Follower", campaign.figures.costPerFollower ?? 0))
                            .foregroundStyle(Theme.mint.gradient)
                    }
                    .frame(height: 160)
                    .accessibilityLabel("Kosten pro gewonnenem Follower je Kampagne")
                }
                ForEach(campaigns) { campaign in
                    Button { editing = campaign } label: { CampaignRow(campaign: campaign, account: accounts.first { $0.id == campaign.accountID }) }
                        .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $editing) { CampaignEditorSheet(campaign: $0, accounts: accounts) }
    }

    private func createCampaign() {
        let campaign = AdCampaign(name: "Neue Kampagne", accountID: accounts.first?.id, postID: nil)
        context.insert(campaign)
        editing = campaign
    }
}

struct CampaignRow: View {
    var campaign: AdCampaign
    var account: SocialAccount?

    var body: some View {
        let figures = campaign.figures
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                AccountAvatar(account: account, size: 24)
                Text(campaign.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer()
                if campaign.isRunning { Badge(text: "Läuft", color: Theme.success) }
            }
            HStack(spacing: 12) {
                value(figures.spend.map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–", "Ausgaben")
                value(figures.views.map { CoreFormat.compact(Double($0)) } ?? "–", "Aufrufe")
                value(figures.newFollowers.map(CoreFormat.integer) ?? "–", "Follower")
                value(figures.costPerThousandViews.map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–", "pro 1.000")
                value(figures.costPerFollower.map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–", "pro Follower")
            }
            if let used = figures.budgetUsed { BokettaProgressBar(value: used, tint: used > 1 ? Theme.danger : Theme.mint) }
        }
        .padding(10)
        .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 14))
    }

    private func value(_ text: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(text).font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Theme.ink)
            Text(label).font(.caption2).foregroundStyle(Theme.micro)
        }
    }
}

struct CampaignEditorSheet: View {
    @Bindable var campaign: AdCampaign
    var accounts: [SocialAccount]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \ContentPost.updatedAt, order: .reverse) private var posts: [ContentPost]

    var body: some View {
        NavigationStack {
            Form {
                Section("Kampagne") {
                    TextField("Name", text: $campaign.name)
                    TextField("Werbeziel (z. B. Follower, Aufrufe)", text: $campaign.objective)
                    Picker("Account", selection: $campaign.accountID) {
                        Text("Kein Account").tag(UUID?.none)
                        ForEach(accounts) { Text($0.displayName).tag(Optional($0.id)) }
                    }
                    Picker("Beworbener Beitrag", selection: $campaign.postID) {
                        Text("Kein Beitrag").tag(UUID?.none)
                        ForEach(posts.filter { $0.account?.id == campaign.accountID || campaign.accountID == nil }.prefix(60)) {
                            Text($0.displayTitle).tag(Optional($0.id))
                        }
                    }
                }
                Section("Zeitraum") {
                    DatePicker("Start", selection: $campaign.startDate, displayedComponents: .date)
                    DatePicker("Ende", selection: Binding(get: { campaign.endDate ?? campaign.startDate }, set: { campaign.endDate = $0 }),
                               displayedComponents: .date)
                }
                Section("Zahlen") {
                    number("Budget (€)", value: $campaign.budget)
                    number("Tatsächliche Ausgaben (€)", value: $campaign.spend)
                    integer("Aufrufe", value: $campaign.views)
                    integer("Neue Follower", value: $campaign.newFollowers)
                }
                Section("Ergebnis") {
                    let figures = campaign.figures
                    LabeledContent("Kosten pro Aufruf", value: figures.costPerView.map { CoreFormat.decimal($0, digits: 4) + " €" } ?? "–")
                    LabeledContent("Kosten pro 1.000 Aufrufe", value: figures.costPerThousandViews.map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–")
                    LabeledContent("Kosten pro Follower", value: figures.costPerFollower.map { CoreFormat.decimal($0, digits: 2) + " €" } ?? "–")
                }
                Section("Notizen") { TextField("Notizen", text: $campaign.notes, axis: .vertical).lineLimit(3...8) }
                Section {
                    Button("Kampagne löschen", role: .destructive) {
                        context.delete(campaign)
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Kampagne")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        campaign.updatedAt = Date()
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func number(_ title: String, value: Binding<Double?>) -> some View {
        TextField(title, value: value, format: .number.precision(.fractionLength(0...2))).keyboardType(.decimalPad)
    }

    private func integer(_ title: String, value: Binding<Int?>) -> some View {
        TextField(title, value: value, format: .number).keyboardType(.numberPad)
    }
}
