import SwiftUI
import SwiftData
import CreatorStudioCore

/// Global filter persisted in `AppSettings` (survives restarts) shared by dashboard, calendar,
/// content and analytics.
extension AppSettings {
    var globalFilterBinding: Binding<ContentFilter> {
        Binding(get: { self.globalFilter }, set: { self.globalFilter = $0 })
    }
}

/// Filter levels: 1. Accounts → 2. Formate → 3. optionale Filter.
struct ContentFilterBar: View {
    @Binding var filter: ContentFilter
    var showsFormats = true
    var showsOptional = true
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \SavedFilter.sortIndex) private var savedFilters: [SavedFilter]
    @Environment(\.modelContext) private var context
    @State private var showsOptionalSheet = false
    @State private var showsSaveAlert = false
    @State private var newFilterName = ""

    private var activeAccounts: [SocialAccount] { accounts.filter { !$0.isArchived } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        Haptics.selection()
                        filter.accountIDs = []
                    } label: {
                        Chip(title: "Alle Accounts", symbol: "person.2", isSelected: filter.showsAllAccounts)
                    }
                    .buttonStyle(.plain)
                    ForEach(activeAccounts) { account in
                        Button {
                            Haptics.selection()
                            filter.toggle(account: account.id, allAccountIDs: activeAccounts.map(\.id))
                        } label: {
                            Chip(title: account.displayName, colorHex: account.colorHex,
                                 isSelected: !filter.showsAllAccounts && filter.accountIDs.contains(account.id))
                                .opacity(filter.includesAccount(account.id) ? 1 : 0.55)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Nur dieser Account", systemImage: "scope") { filter.showOnly(account: account.id) }
                            Button(filter.includesAccount(account.id) ? "Ausblenden" : "Einblenden", systemImage: "eye") {
                                filter.toggle(account: account.id, allAccountIDs: activeAccounts.map(\.id))
                            }
                        }
                        .accessibilityHint("Tippen zum Ein- oder Ausblenden, gedrückt halten für „Nur dieser Account“")
                    }
                    savedFilterMenu
                }
                .padding(.horizontal, Theme.Spacing.page)
            }
            if showsFormats {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            filter.formatIDs = []
                        } label: {
                            Chip(title: "Alle Formate", symbol: "square.grid.2x2", isSelected: filter.formatIDs.isEmpty)
                        }
                        .buttonStyle(.plain)
                        ForEach(formats.filter { !$0.isArchived }) { format in
                            Button {
                                Haptics.selection()
                                if filter.formatIDs.contains(format.id) { filter.formatIDs.remove(format.id) } else { filter.formatIDs.insert(format.id) }
                            } label: {
                                Chip(title: format.name, symbol: format.symbolName, isSelected: filter.formatIDs.contains(format.id))
                            }
                            .buttonStyle(.plain)
                        }
                        if showsOptional {
                            Button {
                                showsOptionalSheet = true
                            } label: {
                                Chip(title: filter.optionalFilterCount > 0 ? "Weitere (\(filter.optionalFilterCount))" : "Weitere Filter",
                                     symbol: "line.3.horizontal.decrease.circle", isSelected: filter.optionalFilterCount > 0)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.page)
                }
            }
        }
        .sheet(isPresented: $showsOptionalSheet) {
            OptionalFilterSheet(filter: $filter)
        }
        .alert("Filter speichern", isPresented: $showsSaveAlert) {
            TextField("Name", text: $newFilterName)
            Button("Speichern") {
                let name = newFilterName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                context.insert(SavedFilter(name: name, filter: filter, sortIndex: savedFilters.count))
                newFilterName = ""
                Haptics.success()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Speichert die aktuelle Account-, Format- und Zusatzfilter-Kombination.")
        }
    }

    private var savedFilterMenu: some View {
        Menu {
            Section("Gespeicherte Filter") {
                ForEach(savedFilters) { saved in
                    Button(saved.name) { filter = saved.filter }
                }
                if savedFilters.isEmpty { Text("Noch keine gespeicherten Filter") }
            }
            Button("Aktuellen Filter speichern …", systemImage: "square.and.arrow.down") { showsSaveAlert = true }
            if !savedFilters.isEmpty {
                Menu("Filter löschen") {
                    ForEach(savedFilters) { saved in
                        Button(saved.name, role: .destructive) { context.delete(saved) }
                    }
                }
            }
            Button("Alle Filter zurücksetzen", systemImage: "arrow.counterclockwise") { filter = .all }
        } label: {
            Chip(title: "Filter", symbol: "bookmark", isSelected: false)
        }
    }
}

struct OptionalFilterSheet: View {
    @Binding var filter: ContentFilter
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ContentCategory.sortIndex) private var categories: [ContentCategory]
    @Query(sort: \ProductionStatus.sortIndex) private var statuses: [ProductionStatus]

    var body: some View {
        NavigationStack {
            Form {
                Section("Kategorien") {
                    ForEach(categories.filter { !$0.isArchived }) { category in
                        toggleRow(category.name, symbol: category.symbolName, hex: category.colorHex, isOn: filter.categoryIDs.contains(category.id)) {
                            if filter.categoryIDs.contains(category.id) { filter.categoryIDs.remove(category.id) } else { filter.categoryIDs.insert(category.id) }
                        }
                    }
                }
                Section("Produktionsstatus") {
                    ForEach(statuses.filter { !$0.isArchived }) { status in
                        toggleRow(status.name, symbol: status.symbolName, hex: status.colorHex, isOn: filter.statusIDs.contains(status.id)) {
                            if filter.statusIDs.contains(status.id) { filter.statusIDs.remove(status.id) } else { filter.statusIDs.insert(status.id) }
                        }
                    }
                }
                Section("Priorität") {
                    ForEach(Priority.allCases) { priority in
                        toggleRow(priority.displayName, symbol: priority.symbolName, hex: "#8A9A91", isOn: filter.priorities.contains(priority.rawValue)) {
                            if filter.priorities.contains(priority.rawValue) { filter.priorities.remove(priority.rawValue) } else { filter.priorities.insert(priority.rawValue) }
                        }
                    }
                }
                Section("Plattform") {
                    ForEach(SocialPlatform.allCases) { platform in
                        toggleRow(platform.displayName, symbol: platform.symbolName, hex: "#4A64A8", isOn: filter.platforms.contains(platform.rawValue)) {
                            if filter.platforms.contains(platform.rawValue) { filter.platforms.remove(platform.rawValue) } else { filter.platforms.insert(platform.rawValue) }
                        }
                    }
                }
                Section {
                    Toggle("Beiträge ohne Account anzeigen", isOn: $filter.includeUnassigned)
                    Button("Zusatzfilter zurücksetzen", role: .destructive) {
                        filter.categoryIDs = []; filter.statusIDs = []; filter.priorities = []; filter.platforms = []
                    }
                }
            }
            .navigationTitle("Weitere Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggleRow(_ title: String, symbol: String, hex: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                SymbolTile(symbol: symbol, colorHex: hex, size: 26)
                Text(title).foregroundStyle(Theme.ink)
                Spacer()
                if isOn { Image(systemName: "checkmark").foregroundStyle(Theme.mint).fontWeight(.semibold) }
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension ContentFilter {
    func matches(_ post: ContentPost) -> Bool {
        matches(accountID: post.account?.id, formatID: post.format?.id, categoryID: post.category?.id, statusID: post.status?.id,
                priority: post.priorityRaw, platform: post.platform?.rawValue)
    }
}
