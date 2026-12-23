import MediaCatalogueKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(sort: \TagCategory.position) private var categories: [TagCategory]
    @State private var isFileDropTargeted = false

    var body: some View {
        @Bindable var model = model
        @Bindable var names = model.names

        // The normal layout stays in place under a full-screen video, so leaving full screen finds the playing
        // screen, and the page under it, exactly as they were.
        ZStack {
            AppShell(showsPanel: showsPanel) {
                page
            } panel: {
                rightPanel
            }
            .accessibilityHidden(model.fullScreen.isFullScreen)
            if model.fullScreen.isFullScreen {
                VideoScreen()
                    .ignoresSafeArea()
            }
        }
        .onChange(of: model.playback.currentItem?.id) { _, _ in
            model.fullScreen.playbackDidChange()
            model.updatePlayingItemDetails()
        }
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
        // On a view of its own: of two importers on one view, only one opens.
        .background { CaptionImporter() }
        // Files dragged onto the window import. Only file URLs target it; the app's own drags carry
        // text, so they never show the overlay.
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            model.importMedia(from: files)
            return !files.isEmpty
        } isTargeted: { isFileDropTargeted = $0 }
        .overlay {
            if isFileDropTargeted {
                FileDropOverlay()
            }
        }
        .animation(Motion.hover, value: isFileDropTargeted)
        .sheet(isPresented: $names.isPresented) {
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
        .confirmationDialog(
            model.confirmation?.title ?? "",
            isPresented: Binding(
                get: { model.confirmation != nil },
                set: { if !$0 { model.confirmation = nil } }
            ),
            presenting: model.confirmation
        ) { confirmation in
            Button(confirmation.confirmLabel, role: .destructive) { model.confirm(confirmation) }
                .accessibilityIdentifier("confirm-button")
        } message: { confirmation in
            Text(confirmation.message)
        }
        .onChange(of: model.playback.errorMessage) { _, message in
            if let message {
                model.showMessage(message)
                model.playback.errorMessage = nil
            }
        }
    }

    // MARK: Derived state

    private var routeTag: Tag? {
        model.routeTagID.flatMap { id in tags.first { $0.id == id } }
    }

    private var groupCategory: TagCategory? {
        guard case .category(let id) = model.libraryGrouping else { return nil }
        return categories.first { $0.id == id }
    }

    private var items: [MediaItem] { model.library.all }

    private var visibleItems: [MediaItem] {
        CatalogueQuery(tagID: model.routeTagID).apply(to: items)
    }

    private var showsPanel: Bool {
        switch model.rightPanel {
        case nil: return false
        case .queue: return true
        case .details: return model.pageHasDetails
        }
    }

    // MARK: Views

    /// The page, with the playing screen laid over it, so going back finds the page it was opened from as it
    /// was, scrolled where it was.
    private var page: some View {
        let isPlaying = model.route == .playing
        return ZStack {
            ZStack {
                switch model.pageRoute {
                case .library, .playing:
                    mediaPage(title: "Library", onBack: nil, visibleItems)
                case .tag:
                    mediaPage(title: routeTag?.name ?? "", onBack: backAction, visibleItems)
                case .tags:
                    TagsPage(categories: categories)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isPlaying ? 0 : 1)
            .allowsHitTesting(!isPlaying)
            // Under the playing screen the page leaves the accessibility tree: its children are ignored, not
            // just the stack hidden (which leaves a page that is an element of its own in the tree).
            .accessibilityElement(children: isPlaying ? .ignore : .contain)
            .accessibilityHidden(isPlaying)
            if isPlaying {
                PlayingScreen()
            }
        }
        .frame(minWidth: 360)
    }

    private var backAction: (() -> Void)? {
        guard model.history.canGoBack else { return nil }
        return { model.goBack() }
    }

    private func mediaPage(title: String, onBack: (() -> Void)?, _ visible: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // With nothing imported, the view and sort controls have nothing to act on.
            let hasMedia = !items.isEmpty
            PageHeader(title: title, onBack: onBack, count: visible.count,
                       titleAction: model.pageRoute == .library || visible.isEmpty ? nil : queueAllAction(visible)) {
                if hasMedia {
                    IconToggleGroup(
                        options: [
                            .init(value: LibraryViewMode.grid, icon: .grid2x2, label: "Grid", identifier: "view-grid"),
                            .init(value: LibraryViewMode.smallGrid, icon: .grid3x3, label: "Small Grid",
                                  identifier: "view-small-grid"),
                            .init(value: LibraryViewMode.list, icon: .rows2, label: "List", identifier: "view-list"),
                        ],
                        selection: Binding(get: { model.viewMode }, set: { model.viewMode = $0 })
                    )
                }
            } controls: {
                if hasMedia {
                    LibraryPills(categories: categories, groups: model.pageRoute == .library)
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.lg)
            // Room between the pills and the cards scrolled up under them.
            .padding(.bottom, Spacing.sm)
            // Empty space here closes the details, as it does round the cards. Behind the header, not on it: a tap
            // on the header itself makes accessibility see the whole of it as one element.
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.closeDetails() }
                    .accessibilityHidden(true)
            }
            media(visible)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(model.pageRoute == .library ? "library-page" : "tag-page")
    }

    private func queueAllAction(_ visible: [MediaItem]) -> PageTitleAction {
        PageTitleAction(icon: .listPlus, label: "Add all to queue", identifier: "page-queue-all") {
            let ids = LibraryLayout.sections(for: visible, sort: model.librarySort, groupedBy: nil).flatMap(\.itemIDs)
            model.addToQueue(model.items(withIDs: ids))
        }
    }

    @ViewBuilder
    private var rightPanel: some View {
        switch model.rightPanel {
        case .details:
            LibraryTagPanel(items: items, categories: categories)
        case .queue:
            QueuePanel()
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder
    private func media(_ visible: [MediaItem]) -> some View {
        if items.isEmpty {
            EmptyState(icon: .library, title: "Empty library",
                       detail: "Import audio and video files to start.",
                       actionIcon: .import, actionLabel: "Import Media…") { model.isImporting = true }
        } else if visible.isEmpty {
            EmptyState(icon: .tag, title: "Nothing is tagged “\(routeTag?.name ?? "")”",
                       detail: "Add this tag to media from its details panel.")
        } else {
            let sections = LibraryLayout.sections(
                for: visible, sort: model.librarySort, groupedBy: model.pageRoute == .library ? groupCategory : nil
            )
            let anyFeatured = categories.contains(where: \.isFeatured)
            switch model.viewMode {
            case .grid:
                MediaGridView(items: visible, sections: sections, anyFeatured: anyFeatured)
            case .smallGrid:
                MediaGridView(items: visible, sections: sections, anyFeatured: anyFeatured,
                              thumbnailWidth: Metrics.smallCardWidth)
            case .list:
                MediaListView(items: visible, sections: sections, anyFeatured: anyFeatured)
            }
        }
    }
}

/// The file dialog for adding subtitles to the playing video.
private struct CaptionImporter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        // macOS has no type of its own for SRT, so the types come from the extensions.
        Color.clear.fileImporter(
            isPresented: $model.isChoosingCaptions,
            allowedContentTypes: CaptionDrop.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        ) { result in
            switch result {
            case .success(let url): model.addChosenCaptions(url)
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
    }
}

/// The details panel for the Library's selection. Its own view, so a selection change redraws the panel and not
/// the whole window (which would filter the catalogue again and hand the grid or list a new array).
private struct LibraryTagPanel: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let categories: [TagCategory]

    var body: some View {
        let selection = model.selection
        DetailPanel(items: items.filter { selection.contains($0.id) }, categories: categories)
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

/// The Group and Sort pills under the Library's title. Idle they read "Group" and "Sort";
/// set, "Grouped by: Mood" and "Sorted by: Duration". The tag page has Sort only.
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
