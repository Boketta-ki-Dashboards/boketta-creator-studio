import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        Group {
            if horizontalSizeClass == .regular {
                SidebarRootView()
            } else {
                TabRootView()
            }
        }
        .sheet(item: $router.sheet) { sheet in
            AppSheetView(sheet: sheet)
        }
    }
}

/// iPhone: five tabs, each with its own navigation stack.
struct TabRootView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selectedTab) {
            Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                NavigationStack(path: $router.homePath) {
                    DashboardView().appDestinations()
                }
            }
            Tab(AppTab.calendar.title, systemImage: AppTab.calendar.symbol, value: AppTab.calendar) {
                NavigationStack(path: $router.calendarPath) {
                    CalendarScreen().appDestinations()
                }
            }
            Tab(AppTab.content.title, systemImage: AppTab.content.symbol, value: AppTab.content) {
                NavigationStack(path: $router.contentPath) {
                    ContentHubView().appDestinations()
                }
            }
            Tab(AppTab.tools.title, systemImage: AppTab.tools.symbol, value: AppTab.tools) {
                NavigationStack(path: $router.toolsPath) {
                    ToolsHubView().appDestinations()
                }
            }
            Tab(AppTab.more.title, systemImage: AppTab.more.symbol, value: AppTab.more) {
                NavigationStack(path: $router.morePath) {
                    MoreView().appDestinations()
                }
            }
        }
    }
}

/// iPad: sidebar with all modules and a detail navigation stack.
struct SidebarRootView: View {
    @Environment(AppRouter.self) private var router
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var router = router
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $router.sidebarSelection) {
                Section {
                    HStack(spacing: 10) {
                        Image("BrandMark").resizable().scaledToFit().frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Creator Studio").font(.headline).foregroundStyle(Theme.ink)
                            Eyebrow("Mein Workspace", color: Theme.micro)
                        }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(AppModule.sidebarGroups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.modules) { module in
                            Label(module.title, systemImage: module.symbol).tag(module)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
            .scrollContentBackground(.hidden)
            .background(BokettaBackground())
        } detail: {
            NavigationStack(path: $router.detailPath) {
                ModuleView(module: router.sidebarSelection ?? .dashboard)
                    .appDestinations()
            }
        }
        .onChange(of: router.sidebarSelection) { _, _ in router.detailPath = NavigationPath() }
    }
}

/// Renders a module's root screen.
struct ModuleView: View {
    var module: AppModule

    var body: some View {
        switch module {
        case .dashboard: DashboardView()
        case .calendar: CalendarScreen()
        case .posts: PostListView()
        case .kanban: KanbanBoardView()
        case .ideas: IdeasView()
        case .series: SeriesListView()
        case .prompts: PromptLibraryView()
        case .downloader: DownloaderView()
        case .mediaLibrary: MediaLibraryView()
        case .videoTools: VideoToolsView()
        case .accounts: AccountListView()
        case .analytics: AnalyticsView()
        case .settings: SettingsView()
        case .backup: BackupView()
        case .systemStatus: SystemStatusView()
        }
    }
}

/// Content tab: one level of sections via chips, no nested menus.
struct ContentHubView: View {
    @Environment(AppRouter.self) private var router
    private let sections: [AppModule] = [.posts, .kanban, .ideas, .series, .prompts]

    var body: some View {
        @Bindable var router = router
        ModuleView(module: sections.contains(router.contentSection) ? router.contentSection : .posts)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .topAccessoryBar { SectionSwitcher(sections: sections, selection: $router.contentSection) }
            .background(BokettaBackground())
    }
}

struct ToolsHubView: View {
    @Environment(AppRouter.self) private var router
    private let sections: [AppModule] = [.downloader, .mediaLibrary, .videoTools]

    var body: some View {
        @Bindable var router = router
        ModuleView(module: sections.contains(router.toolsSection) ? router.toolsSection : .downloader)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .topAccessoryBar { SectionSwitcher(sections: sections, selection: $router.toolsSection) }
            .background(BokettaBackground())
    }
}

struct SectionSwitcher: View {
    var sections: [AppModule]
    @Binding var selection: AppModule

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sections) { section in
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy) { selection = section }
                    } label: {
                        Chip(title: section.title, symbol: section.symbol, isSelected: selection == section)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == section ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.vertical, 8)
        }
        .hidesScrollEdgeEffect()
    }
}

struct MoreView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(eyebrow: "Mehr", title: "Organisation.", subtitle: "Accounts, Statistiken, Einstellungen und Datensicherung.")
                VStack(spacing: 10) {
                    ForEach([AppModule.accounts, .analytics, .settings, .backup, .systemStatus]) { module in
                        NavigationLink(value: module) {
                            HStack(spacing: 14) {
                                SymbolTile(symbol: module.symbol, colorHex: "#00674F", size: 38)
                                Text(module.title).font(.headline).foregroundStyle(Theme.ink)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Theme.micro)
                            }
                            .glassCard(cornerRadius: 18, padding: 14, elevated: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .pageWidth(700)
            .padding(.bottom, 30)
        }
        .bokettaScreen()
        .navigationTitle("Mehr")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    /// Registers all detail destinations so any stack can push models directly.
    func appDestinations() -> some View {
        self
            .navigationDestination(for: AppModule.self) { ModuleView(module: $0) }
            .navigationDestination(for: ContentPost.self) { PostDetailView(post: $0) }
            .navigationDestination(for: SocialAccount.self) { AccountDetailView(account: $0) }
            .navigationDestination(for: ContentSeries.self) { SeriesDetailView(series: $0) }
            .navigationDestination(for: PromptTemplate.self) { PromptEditorView(template: $0) }
            .navigationDestination(for: ContentIdea.self) { IdeaDetailView(idea: $0) }
            .navigationDestination(for: MediaAsset.self) { MediaDetailView(asset: $0) }
    }
}

/// Global sheets (new post, quick idea, upload assistant from notifications, deep links).
struct AppSheetView: View {
    var sheet: AppSheet
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch sheet {
        case .newPost(let date, let accountID):
            NewPostSheet(initialDate: date, accountID: accountID)
        case .quickIdea:
            QuickIdeaSheet()
        case .uploadAssistant(let id):
            ModelLookup(id: id, type: ContentPost.self) { post in
                UploadAssistantView(post: post)
            }
        case .postEditor(let id):
            ModelLookup(id: id, type: ContentPost.self) { post in
                NavigationStack {
                    PostDetailView(post: post)
                        .appDestinations()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } }
                }
            }
        }
    }
}

/// Loads a model by UUID (deep links, notifications).
struct ModelLookup<Model: PersistentModel, Content: View>: View {
    var id: UUID
    var type: Model.Type
    @ViewBuilder var content: (Model) -> Content
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let model = find() {
            content(model)
        } else {
            VStack(spacing: 16) {
                EmptyStateView(symbol: "questionmark.folder", title: "Nicht gefunden", message: "Der Eintrag wurde gelöscht oder ist nicht mehr vorhanden.")
                Button("Schließen") { dismiss() }.buttonStyle(.bokettaSecondary)
            }
            .padding()
        }
    }

    private func find() -> Model? {
        let all = (try? context.fetch(FetchDescriptor<Model>())) ?? []
        return all.first { model in
            (model as? ContentPost)?.id == id || (model as? SocialAccount)?.id == id || (model as? MediaAsset)?.id == id
        }
    }
}

extension View {
    /// Pins an accessory (e.g. section chips) below the navigation bar. On iOS 26 it joins the bar area,
    /// so the scroll edge effect sits below it instead of washing it out.
    @ViewBuilder
    func topAccessoryBar<Accessory: View>(@ViewBuilder _ accessory: () -> Accessory) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .top, spacing: 0) { accessory() }
        } else {
            safeAreaInset(edge: .top, spacing: 0) { accessory().background(.ultraThinMaterial) }
        }
    }

    /// Horizontal chip scrollers must not receive the navigation bar's edge blur.
    @ViewBuilder
    func hidesScrollEdgeEffect() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
    }
}
