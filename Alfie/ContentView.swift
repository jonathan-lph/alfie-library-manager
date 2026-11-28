import MediaCatalogueKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \MediaItem.title) private var items: [MediaItem]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(sort: \TagCategory.position) private var categories: [TagCategory]
    @Query(filter: #Predicate<Playlist> { !$0.isQueue }, sort: \Playlist.dateCreated) private var playlists: [Playlist]

    var body: some View {
        @Bindable var model = model
        @Bindable var names = model.names

        // The normal layout stays in place under the video, so leaving full screen finds the toolbar, sidebar
        // and page exactly as they were.
        ZStack {
            VStack(spacing: 0) {
                splitView
                if !model.video.isWatching { PlayerBar() }
            }
            .accessibilityHidden(model.video.isWatching)
            if model.video.isWatching {
                VideoScreen()
                    .ignoresSafeArea()
            }
        }
        .onChange(of: model.playback.currentItem?.id) { _, _ in model.video.playbackDidChange() }
        .fileImporter(
            isPresented: $model.isImporting,
            allowedContentTypes: [.audio, .movie, .video, .folder],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls): model.importMedia(from: urls)
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            model.importMedia(from: files)
            return !files.isEmpty
        }
        .sheet(isPresented: $names.isPresented, onDismiss: { model.names.sheetDidDismiss() }) {
            NamePromptSheet()
        }
        .alert(
            "Something Went Wrong",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert(
            "“\(model.names.existingTagOffer?.tagName ?? "")” Already Exists",
            isPresented: Binding(
                get: { model.names.existingTagOffer != nil },
                set: { if !$0 { model.names.existingTagOffer = nil } }
            ),
            presenting: model.names.existingTagOffer
        ) { offer in
            Button("Use Existing Tag") { model.names.acceptExistingTagOffer() }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("use-existing-tag")
            Button("Cancel", role: .cancel) { model.names.existingTagOffer = nil }
        } message: { offer in
            let count = offer.itemIDs.count
            Text("\(offer.categoryName) already has a tag named “\(offer.tagName)”. Tag the \(count == 1 ? "selected item" : "\(count) selected items") with it instead?")
        }
        .onChange(of: model.playback.errorMessage) { _, message in
            if let message {
                model.statusMessage = message
                model.playback.errorMessage = nil
            }
        }
    }

    private var splitView: some View {
        @Bindable var model = model

        return NavigationSplitView {
            SidebarView(categories: categories, tags: tags)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 320)
        } detail: {
            detail
                .navigationTitle(title)
                .toolbar { toolbar }
        }
    }

    // MARK: Derived state

    private var page: SidebarItem {
        model.sidebarSelection.count == 1 && !(model.sidebarSelection.first?.isTag ?? true)
            ? model.sidebarSelection.first!
            : .home
    }

    private var selectedTags: [Tag] {
        let ids = model.selectedTagIDs
        return tags.filter { ids.contains($0.id) }
    }

    /// Home's items: search plus the sidebar's tags (an item must have all of them).
    private var visibleItems: [MediaItem] {
        let filter = TagFilter(tagIDs: model.selectedTagIDs)
        return CatalogueQuery(tagFilter: filter, searchText: model.searchText).apply(to: items)
    }

    private var title: String {
        switch page {
        case .queue: return "Queue"
        case .tags: return "Tags"
        case .playlists: return "Playlists"
        case .home, .tag:
            return selectedTags.isEmpty ? "Home" : selectedTags.map(\.name).joined(separator: " + ")
        }
    }

    // MARK: Views

    /// The page, then the side panel when the page has one open. The panel is part of the detail column,
    /// so opening it narrows the page and leaves the sidebar where it is.
    private var detail: some View {
        // Filtered once per redraw, for both the page and the status bar.
        let visible = visibleItems
        // The panel slides in over the page's right edge with its divider. The page itself resizes in one step,
        // unanimated, so its cards reflow once instead of zooming through every intermediate width.
        return ZStack(alignment: .trailing) {
            VStack(spacing: 0) {
                Group {
                    switch page {
                    case .queue: QueuePage()
                    case .tags: TagsPage(categories: categories, tags: tags)
                    case .playlists: PlaylistsPage(playlists: playlists)
                    case .home, .tag: home(visible)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                StatusBar(count: statusCount(visible), message: model.statusMessage,
                          importProgress: model.importProgress, cancelImport: model.cancelImport)
            }
            .frame(minWidth: 360)
            .padding(.trailing, hasSidePanel ? Self.panelWidth : 0)
            .animation(nil, value: hasSidePanel)
            if hasSidePanel {
                sidePanel
                    .frame(width: Self.panelWidth)
                    .frame(maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(.separator).frame(width: 1)
                    }
                    .transition(.move(edge: .trailing))
            }
        }
        .clipped()
        .animation(.easeOut(duration: 0.22), value: hasSidePanel)
    }

    private static let panelWidth: CGFloat = 300


    /// Media count for Home and Queue; the card pages have their counts on the cards.
    private func statusCount(_ visible: [MediaItem]) -> Int? {
        switch page {
        case .queue: return model.queue.count
        case .home, .tag: return visible.count
        case .tags, .playlists: return nil
        }
    }

    private var openCategory: (category: TagCategory?, tags: [Tag])? {
        guard let key = model.openCategoryKey else { return nil }
        if key == AppModel.uncategorisedKey {
            let uncategorised = tags.filter { $0.category == nil }
            return uncategorised.isEmpty ? nil : (nil, uncategorised)
        }
        return categories.first { AppModel.sectionKey($0) == key }.map { ($0, $0.sortedTags) }
    }

    private var openPlaylist: Playlist? {
        model.openPlaylistID.flatMap { id in playlists.first { $0.id == id } }
    }

    private var hasSidePanel: Bool {
        switch page {
        case .home, .tag: return model.showTagPanel
        case .tags: return openCategory != nil
        case .playlists: return openPlaylist != nil
        case .queue: return false
        }
    }

    @ViewBuilder
    private var sidePanel: some View {
        switch page {
        case .home, .tag:
            HomeTagPanel(items: items, categories: categories, tags: tags)
        case .tags:
            if let open = openCategory {
                CategoryTagsPanel(category: open.category, tags: open.tags, categories: categories)
            }
        case .playlists:
            if let playlist = openPlaylist {
                PlaylistItemsPanel(playlist: playlist)
            }
        case .queue:
            EmptyView()
        }
    }

    @ViewBuilder
    private func home(_ visible: [MediaItem]) -> some View {
        if items.isEmpty {
            ContentUnavailableView {
                Label("No Media", systemImage: "music.note.list")
            } description: {
                Text("Import audio or video files to link them into your catalogue. Files stay where they are.")
            } actions: {
                Button("Import Media…") { model.isImporting = true }
            }
        } else if visible.isEmpty {
            if model.searchText.isEmpty {
                ContentUnavailableView(
                    "Nothing Here",
                    systemImage: "tray",
                    description: Text(selectedTags.count > 1
                        ? "No media carries all of the selected tags."
                        : "No media carries this tag yet.")
                )
            } else {
                ContentUnavailableView.search(text: model.searchText)
            }
        } else {
            switch model.viewMode {
            case .grid: MediaGridView(items: visible)
            case .list:
                MediaTableView(
                    rows: MediaRow.rows(
                        for: visible, sortedBy: model.homeSort, queued: Set(model.queue.itemIDs),
                        currentID: model.playback.currentItem?.id
                    ),
                    items: visible
                )
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if page == .home {
                Picker("View", selection: Binding(get: { model.viewMode }, set: { model.viewMode = $0 })) {
                    ForEach(HomeViewMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .help("Show media as a grid or a list")
                .accessibilityIdentifier("view-mode")

                Button {
                    model.isImporting = true
                } label: {
                    Label("Import", systemImage: "tray.and.arrow.down")
                }
                .help("Import media files or folders")
                .accessibilityIdentifier("import")
            }
            // Every page's buttons are declared here, so the search field's group always comes after them.
            pageButtons
        }
        // A fixed-width field rather than `.searchable`, whose toolbar item collapses to an icon while the
        // sidebar animates and expands again after.
        // Its own glass group, apart from the page's buttons.
        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        // It may narrow (never below 140 pt) so the toolbar never runs out of room and shows its overflow
        // chevron mid-animation.
        ToolbarItem(placement: .primaryAction) {
            ToolbarSearchField(text: Binding(get: { model.searchText }, set: { model.searchText = $0 }),
                               prompt: "Search titles, files and tags")
                .frame(minWidth: 140, idealWidth: 220, maxWidth: 220)
        }
    }
}

/// The tag panel for Home's selection. Its own view, so a selection change redraws the panel and not the
/// whole window (which would filter the catalogue again and hand the grid or table a new array).
private struct HomeTagPanel: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let categories: [TagCategory]
    let tags: [Tag]

    var body: some View {
        let selection = model.selection
        TagPanel(items: items.filter { selection.contains($0.id) }, categories: categories, tags: tags)
    }
}

/// The toolbar's search field: an `NSSearchField` that keeps its width.
private struct ToolbarSearchField: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    @Binding var text: String
    let prompt: String

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        // The clear button reports through the action rather than a text change.
        field.target = context.coordinator
        field.action = #selector(Coordinator.searchChanged(_:))
        field.setAccessibilityIdentifier("search")
        model.searchField = field
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
        model.searchField = field
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            text.wrappedValue = field.stringValue
        }

        @objc func searchChanged(_ field: NSSearchField) {
            if text.wrappedValue != field.stringValue { text.wrappedValue = field.stringValue }
        }
    }
}

extension ContentView {
    @ViewBuilder
    private var pageButtons: some View {
        switch page {
        case .queue:
            let isEmpty = model.queue.entries.isEmpty
            Button {
                model.names.prompt(.saveQueue)
            } label: {
                Label("Save as Playlist…", systemImage: "square.and.arrow.down")
            }
            .disabled(isEmpty)
            .accessibilityIdentifier("queue-save")

            Button {
                model.entrySelection = []
                model.queue.clear()
            } label: {
                Label("Clear", systemImage: "trash")
            }
            .disabled(isEmpty)
            .accessibilityIdentifier("queue-clear")
        case .tags:
            Button {
                model.names.prompt(.newCategory)
            } label: {
                Label("New Category", systemImage: "folder.badge.plus")
            }
            .help("New Category")
            .accessibilityIdentifier("tags-new-category")
        case .playlists:
            Button {
                model.names.prompt(.newPlaylist(adding: []))
            } label: {
                Label("New Playlist", systemImage: "text.badge.plus")
            }
            .help("New Playlist")
            .accessibilityIdentifier("playlists-new")
        case .home, .tag:
            EmptyView()
        }
    }
}

private struct StatusBar: View {
    let count: Int?
    let message: String?
    let importProgress: ImportProgress?
    let cancelImport: () -> Void

    var body: some View {
        HStack {
            if let count {
                Text("\(count) \(count == 1 ? "item" : "items")")
                    .accessibilityIdentifier("item-count")
            }
            Spacer()
            if let progress = importProgress {
                ProgressView(value: progress.fraction)
                    .frame(width: 120)
                    .accessibilityIdentifier("import-progress")
                Text("Importing \(progress.done) of \(progress.total)")
                    .monospacedDigit()
                Button("Stop", action: cancelImport)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("import-stop")
            } else if let message {
                Text(message)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("status-message")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(minHeight: 18)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.bar)
    }
}

/// Asks for a name: new or renamed category, tag or playlist, or saving the queue.
struct NamePromptSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        @Bindable var names = model.names

        VStack(alignment: .leading, spacing: 14) {
            Text(model.names.prompt?.title ?? "")
                .font(.headline)
            TextField("Name", text: $names.text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(commit)
                .accessibilityIdentifier("name-field")
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(model.names.prompt?.confirmLabel ?? "OK", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.names.text.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("name-confirm")
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear { focused = true }
    }

    private func commit() {
        guard !model.names.text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.names.commit()
    }
}
