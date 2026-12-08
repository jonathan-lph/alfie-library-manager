import MediaCatalogueKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \MediaItem.title) private var items: [MediaItem]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(sort: \TagCategory.position) private var categories: [TagCategory]

    var body: some View {
        @Bindable var model = model
        @Bindable var names = model.names

        // The normal layout stays in place under the video, so leaving full screen finds the page exactly as
        // it was.
        ZStack {
            AppShell(showsPanel: showsPanel) {
                page
            } panel: {
                rightPanel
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

    // MARK: Derived state

    /// The tag a tag page shows, while it exists.
    private var routeTag: Tag? {
        model.routeTagID.flatMap { id in tags.first { $0.id == id } }
    }

    /// The category the Library is grouped by, while it exists.
    private var groupCategory: TagCategory? {
        guard case .category(let id) = model.libraryGrouping else { return nil }
        return categories.first { $0.id == id }
    }

    /// The Library's items, or a tag page's.
    private var visibleItems: [MediaItem] {
        CatalogueQuery(tagID: model.routeTagID).apply(to: items)
    }

    private var openCategory: (category: TagCategory?, tags: [Tag])? {
        guard let key = model.openCategoryKey else { return nil }
        if key == AppModel.uncategorisedKey {
            let uncategorised = tags.filter { $0.category == nil }
            return uncategorised.isEmpty ? nil : (nil, uncategorised)
        }
        return categories.first { AppModel.sectionKey($0) == key }.map { ($0, $0.sortedTags) }
    }

    /// A panel shows only on the pages it belongs to; the Queue panel on every page.
    private var showsPanel: Bool {
        switch model.rightPanel {
        case nil: return false
        case .queue: return true
        case .details: return model.pageHasDetails
        case .category: return model.route == .tags && openCategory != nil
        }
    }

    // MARK: Views

    /// The page, then the status bar (until toasts replace it, M13).
    private var page: some View {
        // Filtered once per redraw, for both the page and the status bar.
        let visible: [MediaItem] = visibleItems
        let count: Int? = model.route == .tags ? nil : visible.count
        return VStack(spacing: 0) {
            Group {
                switch model.route {
                case .library:
                    mediaPage(title: "Library", onBack: nil, visible)
                case .tag:
                    mediaPage(title: routeTag?.name ?? "", onBack: backAction, visible)
                case .tags:
                    tagsPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            StatusBar(count: count, message: model.statusMessage,
                      importProgress: model.importProgress, cancelImport: model.cancelImport)
        }
        .frame(minWidth: 360)
    }

    private var backAction: (() -> Void)? {
        guard model.history.canGoBack else { return nil }
        return { model.goBack() }
    }

    private var tagsPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Tags") {
                PillButton(icon: .bookPlus, label: "New category") { model.names.prompt(.newCategory) }
                    .accessibilityIdentifier("tags-new-category")
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.lg)
            TagsPage(categories: categories, tags: tags)
        }
    }

    /// The Library or a tag page: the header with the grid / list switch, then the media.
    private func mediaPage(title: String, onBack: (() -> Void)?, _ visible: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: title, onBack: onBack) {
                IconToggleGroup(
                    options: [
                        .init(value: LibraryViewMode.grid, icon: .grid2x2, label: "Grid", identifier: "view-grid"),
                        .init(value: LibraryViewMode.list, icon: .rows2, label: "List", identifier: "view-list"),
                    ],
                    selection: Binding(get: { model.viewMode }, set: { model.viewMode = $0 })
                )
            } controls: {
                LibraryPills(categories: categories, groups: model.route == .library)
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.lg)
            // Room between the pills and the cards scrolled up under them.
            .padding(.bottom, Spacing.sm)
            media(visible)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(model.route == .library ? "library-page" : "tag-page")
    }

    @ViewBuilder
    private var rightPanel: some View {
        switch model.rightPanel {
        case .details:
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    IconButton(.panelRightClose, label: "Close Panel", size: .medium) { model.showsDetails = false }
                        .accessibilityIdentifier("panel-close")
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.sm)
                LibraryTagPanel(items: items, categories: categories, tags: tags)
            }
        case .queue:
            QueuePanel()
        case .category:
            if let open = openCategory {
                CategoryTagsPanel(category: open.category, tags: open.tags, categories: categories)
            }
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private func media(_ visible: [MediaItem]) -> some View {
        if items.isEmpty {
            ContentUnavailableView {
                Label("No Media", systemImage: "music.note.list")
            } description: {
                Text("Import audio or video files to link them into your catalogue. Files stay where they are.")
            } actions: {
                Button("Import Media…") { model.isImporting = true }
            }
        } else if visible.isEmpty {
            ContentUnavailableView(
                "Nothing Here",
                systemImage: "tray",
                description: Text("No media carries this tag yet.")
            )
        } else {
            switch model.viewMode {
            case .grid:
                MediaGridView(
                    items: visible,
                    sections: LibraryLayout.sections(
                        for: visible, sort: model.librarySort,
                        groupedBy: model.route == .library ? groupCategory : nil
                    ),
                    anyFeatured: categories.contains(where: \.isFeatured)
                )
            case .list:
                MediaTableView(
                    rows: MediaRow.rows(
                        for: visible, sortedBy: model.librarySort, queued: Set(model.queue.itemIDs),
                        currentID: model.playback.currentItem?.id
                    ),
                    items: visible
                )
            }
        }
    }
}

/// The tag panel for the Library's selection. Its own view, so a selection change redraws the panel and not the
/// whole window (which would filter the catalogue again and hand the grid or table a new array).
private struct LibraryTagPanel: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let categories: [TagCategory]
    let tags: [Tag]

    var body: some View {
        let selection = model.selection
        TagPanel(items: items.filter { selection.contains($0.id) }, categories: categories, tags: tags)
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

/// The Group and Sort pills under the Library's title (pages 8, 9). Idle they read "Group" and "Sort";
/// set, "Grouped by: Mood" and "Sorted by: Duration". The tag page has Sort only (A15).
private struct LibraryPills: View {
    @Environment(AppModel.self) private var model
    let categories: [TagCategory]
    let groups: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if groups {
                WithMenuAnchor { anchor in
                    PillButton(icon: .group, label: groupCategory == nil ? "Group" : "Grouped by",
                               value: groupCategory?.name) { anchor.present(groupMenu) }
                        .accessibilityIdentifier("library-group")
                }
            }
            WithMenuAnchor { anchor in
                PillButton(icon: .arrowDownUp, label: isDefaultSort ? "Sort" : "Sorted by",
                           value: isDefaultSort ? nil : Self.title(model.librarySort.key)) { anchor.present(sortMenu) }
                    .accessibilityIdentifier("library-sort")
            }
        }
    }

    /// The grouping's category, while it still exists.
    private var groupCategory: TagCategory? {
        guard case .category(let id) = model.libraryGrouping else { return nil }
        return categories.first { $0.id == id }
    }

    private var isDefaultSort: Bool { model.librarySort == LibrarySort() }

    private var groupMenu: [MenuItem] {
        [.option("None", checked: groupCategory == nil) { model.libraryGrouping = .none }]
            + categories.map { category in
                .option(category.name, checked: groupCategory?.id == category.id) {
                    model.libraryGrouping = .category(category.id)
                }
            }
    }

    private var sortMenu: [MenuItem] {
        let sort = model.librarySort
        let keys: [LibrarySort.Key] = [.title, .dateAdded, .duration, .dateCreated]
        return keys.map { key in
            .option(Self.title(key), checked: sort.key == key) { model.librarySort.key = key }
        } + [
            .separator,
            .option("Ascending", checked: sort.ascending) { model.librarySort.ascending = true },
            .option("Descending", checked: !sort.ascending) { model.librarySort.ascending = false },
        ]
    }

    static func title(_ key: LibrarySort.Key) -> String {
        switch key {
        case .title: return "Title"
        case .dateAdded: return "Added At"
        case .duration: return "Duration"
        case .dateCreated: return "Date Created"
        }
    }
}
