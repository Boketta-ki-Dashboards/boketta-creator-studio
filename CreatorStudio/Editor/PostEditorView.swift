import SwiftUI
import SwiftData
import CreatorStudioCore

/// Sheet wrapper: new post (from anywhere) or existing post (calendar, deep links).
struct PostEditorSheet: View {
    var postID: UUID?
    var initialDate: Date?
    var accountID: UUID?
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            PostEditorView(post: postID.flatMap { PostEditorModel.fetchPost($0, context: context) },
                           initialDate: initialDate, accountID: accountID, presentedAsSheet: true)
                .appDestinations()
        }
        // iPad: a page-sized sheet instead of the small form sheet, so prompt, media grid and caption have room.
        .presentationSizing(.page)
    }
}

/// The integrated editor in the Boketta design: compact header, three swipeable content areas
/// (Masterprompt · Medien · Caption), AI label, optional upload wishes and a save bar that is
/// always reachable. Every part is optional – unfinished posts can always be saved.
struct PostEditorView: View {
    @State private var model: PostEditorModel
    var presentedAsSheet: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @Query(sort: \SocialAccount.sortIndex) private var accounts: [SocialAccount]
    @Query(sort: \ContentFormat.sortIndex) private var formats: [ContentFormat]
    @Query(sort: \ProductionStatus.sortIndex) private var statuses: [ProductionStatus]
    @State private var showsDeleteConfirmation = false
    @State private var showsDetails = false

    init(post: ContentPost?, initialDate: Date? = nil, accountID: UUID? = nil, presentedAsSheet: Bool, context: ModelContext? = nil) {
        // The model needs the environment's context; it is injected in `task` when not given.
        _model = State(initialValue: PostEditorModel.placeholder(post: post, initialDate: initialDate, accountID: accountID))
        self.presentedAsSheet = presentedAsSheet
    }

    var body: some View {
        EditorContent(model: model, accounts: accounts.filter { !$0.isArchived }, formats: formats.filter { !$0.isArchived },
                      statuses: statuses.filter { !$0.isArchived })
            .navigationTitle(model.isNew && model.postID == nil ? "Neuer Beitrag" : "Beitrag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom, spacing: 0) { SaveBar(model: model) { finish() } }
            .onDisappear { model.save(explicit: false) }
            .onChange(of: scenePhase) { _, phase in if phase != .active { model.save(explicit: false) } }
            .onAppear {
                model.onSaved = { post in Task { await services.reminders.sync(post: post) } }
                model.reloadMedia()
            }
            .confirmationDialog("Beitrag löschen?", isPresented: $showsDeleteConfirmation, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { deletePost() }
            } message: {
                Text("Der Beitrag wird gelöscht. Zugeordnete Medien bleiben in der Medienbibliothek.")
            }
            .navigationDestination(isPresented: $showsDetails) {
                if let post = model.post { PostDetailView(post: post) }
            }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if presentedAsSheet {
            ToolbarItem(placement: .cancellationAction) {
                Button("Fertig") { finish() }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if let id = model.postID {
                    Button("Upload vorbereiten", systemImage: "paperplane") {
                        model.save(explicit: true)
                        router.sheet = .uploadAssistant(id)
                    }
                    Button("Alle Details & Verlauf", systemImage: "list.bullet.rectangle") {
                        model.save(explicit: true)
                        showsDetails = true
                    }
                    Divider()
                    Button("Beitrag löschen", systemImage: "trash", role: .destructive) { showsDeleteConfirmation = true }
                } else {
                    Text("Weitere Aktionen nach dem ersten Speichern")
                }
            } label: {
                Label("Aktionen", systemImage: "ellipsis.circle")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        }
    }

    private func finish() {
        model.save(explicit: model.postID != nil || model.hasMeaningfulContent)
        Haptics.success()
        if presentedAsSheet { dismiss() }
    }

    private func deletePost() {
        guard let post = model.post else { return }
        services.reminders.remove(postID: post.id)
        for asset in post.media ?? [] { asset.post = nil }
        model.context.delete(post)
        try? model.context.save()
        dismiss()
    }
}

extension PostEditorModel {
    /// The real context is only known inside the view hierarchy; `EditorContent` rebinds it.
    static func placeholder(post: ContentPost?, initialDate: Date?, accountID: UUID?) -> PostEditorModel {
        let context = post?.modelContext ?? AppServices.shared?.container.mainContext ?? ModelContext(try! PersistenceController.makeContainer(inMemory: true))
        return PostEditorModel(post: post, initialDate: initialDate, accountID: accountID, context: context)
    }
}

// MARK: - Content

private struct EditorContent: View {
    @Bindable var model: PostEditorModel
    var accounts: [SocialAccount]
    var formats: [ContentFormat]
    var statuses: [ProductionStatus]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                EditorHeaderCard(model: model, accounts: accounts, formats: formats, statuses: statuses)
                EditorSectionPicker(selection: $model.section)
                TabView(selection: $model.section) {
                    PromptPanel(model: model).tag(PostEditorModel.Section.prompt)
                    MediaPanel(model: model).tag(PostEditorModel.Section.media)
                    CaptionPanel(model: model, accounts: accounts).tag(PostEditorModel.Section.caption)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 470)
                .accessibilityElement(children: .contain)
                AIDisclosureCard(model: model, accounts: accounts, formats: formats)
                UploadPreferencesCard(model: model)
                MoreOptionsCard(model: model)
                ProgressOverviewCard(model: model)
            }
            .pageWidth(820)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .bokettaScreen()
        .overlay(alignment: .top) { ToastView(text: $model.toast) }
    }
}

/// Segmented control matching the design system (larger targets than the system picker).
struct EditorSectionPicker: View {
    @Binding var selection: PostEditorModel.Section

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PostEditorModel.Section.allCases) { section in
                Button {
                    Haptics.selection()
                    withAnimation(.snappy) { selection = section }
                } label: {
                    Label(section.title, systemImage: section.symbol)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(selection == section ? Theme.selectedText : Theme.label)
                        .background(selection == section ? Theme.mintSoft : Color.clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(selection == section ? Theme.selectedBorder : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == section ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.fieldBackground, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.glassBorder))
    }
}

// MARK: - Header

private struct EditorHeaderCard: View {
    @Bindable var model: PostEditorModel
    var accounts: [SocialAccount]
    var formats: [ContentFormat]
    var statuses: [ProductionStatus]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(accounts) { account in
                        Button {
                            Haptics.selection()
                            model.accountID = model.accountID == account.id ? nil : account.id
                        } label: {
                            HStack(spacing: 6) {
                                AccountAvatar(account: account, size: 24)
                                Text(account.displayName).font(.caption.weight(.semibold)).lineLimit(1)
                            }
                            .padding(.leading, 4).padding(.trailing, 11).padding(.vertical, 4)
                            .foregroundStyle(model.accountID == account.id ? Theme.selectedText : Theme.label)
                            .background(model.accountID == account.id ? Color(hexString: account.colorHex).opacity(0.18) : Theme.fieldBackground, in: Capsule())
                            .overlay(Capsule().strokeBorder(model.accountID == account.id ? Color(hexString: account.colorHex) : Theme.buttonBorder,
                                                            lineWidth: model.accountID == account.id ? 1.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Account \(account.displayName)")
                        .accessibilityAddTraits(model.accountID == account.id ? .isSelected : [])
                    }
                    if accounts.isEmpty {
                        Text("Noch keine Accounts – optional").font(.caption).foregroundStyle(Theme.sub)
                    }
                }
            }
            .scrollIndicators(.hidden)

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(formats) { format in
                        FormatCard(name: format.name, symbol: format.symbolName, colorHex: format.colorHex, isSelected: model.formatID == format.id) {
                            model.formatID = model.formatID == format.id ? nil : format.id
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 8) {
                TextField("Titel oder Thema (optional)", text: $model.title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1...3)
                    .submitLabel(.done)
                CopyButton(text: model.title, label: "Titel kopieren", compact: true)
            }
            .bokettaField()

            // One row when everything fits (iPad, short status names); otherwise the status moves to its own row
            // instead of truncating the chips ("Gepl…", "I…" on narrow iPhones).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    scheduleControls
                    Spacer(minLength: 0)
                    statusMenu
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        scheduleControls
                        Spacer(minLength: 0)
                    }
                    statusMenu
                }
            }
        }
        .glassCard()
    }

    @ViewBuilder private var scheduleControls: some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { model.hasSchedule.toggle() }
        } label: {
            Chip(title: model.hasSchedule ? "Geplant" : "Ohne Termin", symbol: model.hasSchedule ? "calendar.badge.clock" : "calendar",
                 isSelected: model.hasSchedule)
                .fixedSize()
        }
        .buttonStyle(.plain)
        if model.hasSchedule {
            DatePicker("Uploadtermin", selection: $model.scheduledAt, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
                .datePickerStyle(.compact)
                .fixedSize()
        }
    }

    private var statusMenu: some View {
        Menu {
            Picker("Produktionsstatus", selection: $model.statusID) {
                Text("Ohne Status").tag(UUID?.none)
                ForEach(statuses) { status in
                    Label(status.name, systemImage: status.symbolName).tag(Optional(status.id))
                }
            }
        } label: {
            let status = statuses.first { $0.id == model.statusID }
            Chip(title: status?.name ?? "Status", symbol: status?.symbolName ?? "circle.dashed", colorHex: status?.colorHex)
                .fixedSize()
        }
        .accessibilityLabel("Produktionsstatus")
    }
}

struct FormatCard: View {
    var name: String
    var symbol: String
    var colorHex: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SymbolTile(symbol: symbol, colorHex: colorHex, size: 30)
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(width: 96, height: 78, alignment: .topLeading)
            .padding(10)
            .background(isSelected ? Color(hexString: colorHex).opacity(0.16) : Theme.fieldBackground,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isSelected ? Color(hexString: colorHex) : Theme.glassBorder, lineWidth: isSelected ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hexString: colorHex)).padding(6)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Format \(name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Save bar

private struct SaveBar: View {
    @Bindable var model: PostEditorModel
    var onDone: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let error = model.saveError {
                    Text(error).font(.caption.weight(.semibold)).foregroundStyle(Theme.danger).lineLimit(2)
                } else if model.isImporting {
                    Label("Importiere Medien …", systemImage: "arrow.down.circle").font(.caption).foregroundStyle(Theme.sub)
                } else if model.isDirty {
                    Text("Änderungen werden automatisch gesichert …").font(.caption).foregroundStyle(Theme.sub)
                } else if let saved = model.lastSavedAt, model.postID != nil {
                    Text("Gespeichert \(saved.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(Theme.success)
                } else {
                    Text("Alles optional – auch Entwürfe lassen sich speichern.").font(.caption).foregroundStyle(Theme.sub)
                }
            }
            Spacer(minLength: 8)
            Button {
                model.save(explicit: true)
                Haptics.success()
                model.toast = "Gespeichert"
            } label: {
                Label("Speichern", systemImage: "checkmark")
                    .font(.headline)
                    .frame(minWidth: 120, minHeight: 22)
            }
            .buttonStyle(.boketta(.primary))
            .accessibilityHint("Speichert den Beitrag, auch wenn noch Teile fehlen")
        }
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

/// Small confirmation that disappears on its own (copy, save, import).
struct ToastView: View {
    @Binding var text: String?

    var body: some View {
        if let text, !text.isEmpty {
            Text(text)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(.thinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.glassBorder))
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(2.2))
                    withAnimation { self.text = nil }
                }
                .accessibilityAddTraits(.isStaticText)
        }
    }
}
