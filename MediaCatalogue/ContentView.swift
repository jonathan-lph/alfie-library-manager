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

        VStack(spacing: 0) {
            splitView
            PlayerBar()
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
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            model.importMedia(from: files)
            return !files.isEmpty
        }
        .sheet(isPresented: $model.isNamePromptPresented) {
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
                .searchable(text: $model.searchText, placement: .toolbar, prompt: "Search titles, files and tags")
                .inspector(isPresented: $model.showTagPanel) {
                    TagPanel(items: selectedItems, categories: categories, tags: tags)
                        .inspectorColumnWidth(min: 240, ideal: 290, max: 400)
                }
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
        let filter = TagFilter(tagIDs: model.selectedTagIDs, mode: .all)
        return CatalogueQuery(tagFilter: filter, searchText: model.searchText).apply(to: items)
    }

    private var selectedItems: [MediaItem] {
        items.filter { model.selection.contains($0.id) }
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

    @ViewBuilder
    private var detail: some View {
        VStack(spacing: 0) {
            if model.playback.currentItem?.kind == .video {
                VideoSurface(player: model.engine.player)
                    .frame(minHeight: 180, idealHeight: 320, maxHeight: 420)
                    .background(.black)
                    // AVPlayerView without controls is not exposed to accessibility on its own.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Video: \(model.playback.currentItem?.title ?? "")")
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("video-surface")
                    .playerFocusRing(model.playerHasFocus, cornerRadius: 0)
                    .reportsPlayerFrame("video")
                Divider()
            }
            Group {
                switch page {
                case .queue: QueuePage()
                case .tags: TagsPage(categories: categories, tags: tags)
                case .playlists: PlaylistsPage(playlists: playlists)
                case .home, .tag: home
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            StatusBar(count: page == .queue ? model.queue.count : visibleItems.count, message: model.statusMessage)
        }
    }

    @ViewBuilder
    private var home: some View {
        let visible = visibleItems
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
            case .list: MediaTableView(items: visible)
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
                    model.addToQueue(visibleItems)
                } label: {
                    Label("Add All to Queue", systemImage: "text.badge.plus")
                }
                .help("Add everything shown to the queue")
                .disabled(visibleItems.isEmpty)
                .accessibilityIdentifier("add-all-to-queue")
            }

            Button {
                model.isImporting = true
            } label: {
                Label("Import", systemImage: "plus")
            }
            .help("Import media files or folders")
            .accessibilityIdentifier("import")

            Button {
                model.showTagPanel.toggle()
            } label: {
                Label("Tag Panel", systemImage: "sidebar.trailing")
            }
            .help("Show or hide the tag panel")
            .accessibilityIdentifier("toggle-tag-panel")
        }
    }
}

private struct StatusBar: View {
    let count: Int
    let message: String?

    var body: some View {
        HStack {
            Text("\(count) \(count == 1 ? "item" : "items")")
                .accessibilityIdentifier("item-count")
            Spacer()
            if let message {
                Text(message)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("status-message")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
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

        VStack(alignment: .leading, spacing: 14) {
            Text(model.namePrompt?.title ?? "")
                .font(.headline)
            TextField("Name", text: $model.nameText)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(commit)
                .accessibilityIdentifier("name-field")
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(model.namePrompt?.confirmLabel ?? "OK", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.nameText.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("name-confirm")
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear { focused = true }
    }

    private func commit() {
        guard !model.nameText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.commitNamePrompt()
    }
}
