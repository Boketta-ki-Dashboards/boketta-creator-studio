import SwiftUI
import SwiftData
import UIKit
import CreatorStudioCore

/// Production Kanban. iPhone: one swipeable column at a time with a status strip; iPad: side-by-side columns.
/// Cards move by drag & drop or via the context menu ("Status").
struct KanbanBoardView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var settingsList: [AppSettings]
    @Query(sort: \ProductionStatus.sortIndex) private var statuses: [ProductionStatus]
    @Query(filter: #Predicate<ContentPost> { !$0.isArchived }) private var posts: [ContentPost]
    @State private var focusedStatusID: UUID?
    @State private var hideDone = false
    @State private var showsStatusManager = false

    private var filter: ContentFilter { settingsList.first?.globalFilter ?? .all }
    private var columns: [ProductionStatus] {
        statuses.filter { !$0.isArchived && !(hideDone && ($0.role == .archived || $0.role == .published)) }
    }

    var body: some View {
        VStack(spacing: 8) {
            if let settings = settingsList.first {
                ContentFilterBar(filter: settings.globalFilterBinding, showsOptional: false)
            }
            statusStrip
            GeometryReader { proxy in
                let width = sizeClass == .regular ? 300 : max(260, proxy.size.width - 48)
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            ForEach(columns) { status in
                                KanbanColumn(status: status, posts: posts(in: status), width: width, height: proxy.size.height)
                                    .id(status.id)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, Theme.Spacing.page)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .onChange(of: focusedStatusID) { _, id in
                        guard let id else { return }
                        withAnimation(.snappy) { reader.scrollTo(id, anchor: .leading) }
                    }
                }
            }
        }
        .background(BokettaBackground())
        .navigationTitle("Produktion")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Veröffentlicht & Archiv ausblenden", isOn: $hideDone)
                    Button("Status anpassen …", systemImage: "slider.horizontal.3") { showsStatusManager = true }
                    Button("Als Liste anzeigen", systemImage: "list.bullet") { router.open(.posts) }
                } label: {
                    Label("Optionen", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.sheet = .newPost(date: nil, accountID: nil) } label: { Label("Neuer Beitrag", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $showsStatusManager) {
            NavigationStack { TaxonomyManagerView(kind: .status) }
        }
    }

    private func posts(in status: ProductionStatus) -> [ContentPost] {
        posts.filter { $0.status?.id == status.id && filter.matches($0) }
            .sorted { lhs, rhs in
                if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
                return (lhs.scheduledAt ?? .distantFuture) < (rhs.scheduledAt ?? .distantFuture)
            }
    }

    private var statusStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(columns) { status in
                    let count = posts(in: status).count
                    Button {
                        focusedStatusID = status.id
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: status.symbolName)
                            Text("\(count)").monospacedDigit()
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .foregroundStyle(Color(hexString: status.colorHex))
                        .background(Color(hexString: status.colorHex).opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(status.name): \(count) Beiträge")
                }
            }
            .padding(.horizontal, Theme.Spacing.page)
        }
    }
}

struct KanbanColumn: View {
    var status: ProductionStatus
    var posts: [ContentPost]
    var width: CGFloat
    var height: CGFloat
    @Environment(\.modelContext) private var context
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SymbolTile(symbol: status.symbolName, colorHex: status.colorHex, size: 28)
                Text(status.name).font(.headline).foregroundStyle(Theme.ink)
                Text("\(posts.count)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.sub)
                Spacer()
                Button {
                    let post = ContentService.createPost(title: "Neuer Beitrag", account: nil, in: context)
                    post.status = status
                    try? context.save()
                    router.sheet = .postEditor(post.id)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(IconCircleButtonStyle(size: 30))
                .accessibilityLabel("Beitrag in \(status.name) anlegen")
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    if posts.isEmpty {
                        Text("Hierher ziehen oder über „Status“ verschieben.")
                            .font(.caption).foregroundStyle(Theme.micro)
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5])).foregroundStyle(Theme.line))
                    }
                    ForEach(posts) { post in
                        NavigationLink(value: post) { PostCard(post: post) }
                            .buttonStyle(.plain)
                            .draggable(post.id.uuidString) {
                                PostCard(post: post, compact: true).frame(width: width - 40)
                            }
                            .contextMenu { PostContextMenu(post: post) }
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .padding(12)
        .frame(width: width, height: max(200, height - 8), alignment: .top)
        .background(isTargeted ? Color(hexString: status.colorHex).opacity(0.10) : Color.clear,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .glassCard(padding: 0, elevated: false)
        .dropDestination(for: String.self) { items, _ in
            var moved = false
            for raw in items {
                guard let id = UUID(uuidString: raw),
                      let post = try? context.fetch(FetchDescriptor<ContentPost>(predicate: #Predicate { $0.id == id })).first else { continue }
                ContentService.setStatus(status, for: post, in: context)
                if status.role == .published || status.role == .archived { services.reminders.remove(postID: post.id) }
                moved = true
            }
            if moved { Haptics.success() }
            return moved
        } isTargeted: { isTargeted = $0 }
    }
}
