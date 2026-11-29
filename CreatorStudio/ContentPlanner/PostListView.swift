import SwiftUI
import UIKit
import SwiftData
import CreatorStudioCore

struct PostListView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var settingsList: [AppSettings]
    @Query(sort: \ContentPost.updatedAt, order: .reverse) private var posts: [ContentPost]
    @State private var search = ""
    @State private var grouping: Grouping = .schedule
    @State private var showsArchived = false

    enum Grouping: String, CaseIterable, Identifiable {
        case schedule, status, account
        var id: String { rawValue }
        var title: String {
            switch self {
            case .schedule: return "Termin"
            case .status: return "Status"
            case .account: return "Account"
            }
        }
    }

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }

    private var visiblePosts: [ContentPost] {
        posts.filter { post in
            post.isArchived == showsArchived && filter.matches(post) && (search.isEmpty
                || post.title.localizedCaseInsensitiveContains(search)
                || post.topic.localizedCaseInsensitiveContains(search)
                || post.caption.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        List {
            if let settings = settingsList.first {
                Section {
                    ContentFilterBar(filter: settings.globalFilterBinding)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    Picker("Gruppieren nach", selection: $grouping) {
                        ForEach(Grouping.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
            }
            if visiblePosts.isEmpty {
                EmptyStateView(symbol: "square.and.pencil", title: "Keine Beiträge", message: filter.isActive ? "Keine Beiträge für diesen Filter." : "Erstelle deinen ersten Beitrag.",
                               actionTitle: "Neuer Beitrag") { router.sheet = .newPost(date: nil, accountID: nil) }
                    .listRowBackground(Color.clear)
            }
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.posts) { post in
                        NavigationLink(value: post) { PostCard(post: post) }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .swipeActions(edge: .leading) {
                                Button("Duplizieren", systemImage: "plus.square.on.square") { ContentService.duplicate(post, in: context) }.tint(Theme.info)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(post.isArchived ? "Wiederherstellen" : "Archivieren", systemImage: "archivebox") { post.isArchived.toggle() }.tint(Theme.warning)
                            }
                            .contextMenu { PostContextMenu(post: post) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .bokettaScreen()
        .searchable(text: $search, prompt: "Beiträge durchsuchen")
        .navigationTitle("Beiträge")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.sheet = .newPost(date: nil, accountID: nil) } label: { Label("Neuer Beitrag", systemImage: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Toggle(isOn: $showsArchived) { Label("Archiv", systemImage: "archivebox") }.toggleStyle(.button)
            }
        }
    }

    private struct PostGroup { var title: String; var posts: [ContentPost] }

    private var groups: [PostGroup] {
        let list = visiblePosts
        switch grouping {
        case .schedule:
            let now = Date()
            let overdue = list.filter { $0.isOverdue(now: now) }.sorted { ($0.scheduledAt ?? now) < ($1.scheduledAt ?? now) }
            let upcoming = list.filter { ($0.scheduledAt ?? .distantPast) >= now && !$0.isPublished }.sorted { $0.scheduledAt! < $1.scheduledAt! }
            let unplanned = list.filter { $0.scheduledAt == nil && !$0.isPublished }
            let published = list.filter(\.isPublished).sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
            return [PostGroup(title: "Überfällig", posts: overdue), PostGroup(title: "Geplant", posts: upcoming),
                    PostGroup(title: "Ungeplant", posts: unplanned), PostGroup(title: "Veröffentlicht", posts: published)].filter { !$0.posts.isEmpty }
        case .status:
            let grouped = Dictionary(grouping: list) { $0.status?.id }
            let statuses = ContentService.statuses(in: context)
            var result = statuses.compactMap { status in grouped[status.id].map { PostGroup(title: status.name, posts: $0) } }
            if let none = grouped[nil] { result.append(PostGroup(title: "Ohne Status", posts: none)) }
            return result
        case .account:
            let grouped = Dictionary(grouping: list) { $0.account?.displayName ?? "Ohne Account" }
            return grouped.keys.sorted().map { PostGroup(title: $0, posts: grouped[$0] ?? []) }
        }
    }
}

/// Shared context menu for posts (lists, calendar, Kanban).
struct PostContextMenu: View {
    var post: ContentPost
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button("Upload-Assistent", systemImage: "paperplane") { router.presentUploadAssistant(postID: post.id) }
        Button("Duplizieren", systemImage: "plus.square.on.square") { ContentService.duplicate(post, in: context) }
        Menu("Status") {
            ForEach(ContentService.statuses(in: context)) { status in
                Button(status.name, systemImage: status.symbolName) { ContentService.setStatus(status, for: post, in: context) }
            }
        }
        CopyMenuItems(post: post)
        Button(post.isArchived ? "Wiederherstellen" : "Archivieren", systemImage: "archivebox") { post.isArchived.toggle() }
    }
}

struct CopyMenuItems: View {
    var post: ContentPost

    var body: some View {
        Menu("Kopieren") {
            Button("Caption + Hashtags") { UIPasteboard.general.string = CaptionAnalyzer.composePostText(caption: post.caption, hashtags: post.hashtags) }
            Button("Caption") { UIPasteboard.general.string = post.caption }
            Button("Hashtags") { UIPasteboard.general.string = post.hashtags }
            Button("Masterprompt") { UIPasteboard.general.string = post.masterPrompt }
            Button("Sprechertext") { UIPasteboard.general.string = post.voiceoverText }
        }
    }
}

