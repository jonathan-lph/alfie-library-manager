import MediaCatalogueKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// What the detail area is showing, derived from the sidebar selection.
enum CatalogueSource {
    case library(kind: MediaKind?, tags: [Tag])
    case playlist(Playlist)
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \MediaItem.title) private var items: [MediaItem]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(sort: \Playlist.dateCreated) private var playlists: [Playlist]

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
            model.importMedia(from: urls)
            return !urls.isEmpty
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
            SidebarView(tags: tags, playlists: playlists, totalCount: items.count)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 320)
        } detail: {
            detail
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .toolbar { toolbar }
                .searchable(text: $model.searchText, prompt: "Search titles and tags")
                .inspector(isPresented: $model.showInspector) {
                    InspectorView(items: selectedItems, tags: tags)
                        .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
                }
        }
    }

    // MARK: Derived state

    private var source: CatalogueSource {
        let selection = model.sidebarSelection
        if case .playlist(let id) = selection.first, let playlist = playlists.first(where: { $0.id == id }) {
            return .playlist(playlist)
        }
        if selection.contains(.audio) { return .library(kind: .audio, tags: []) }
        if selection.contains(.video) { return .library(kind: .video, tags: []) }
        let ids = model.selectedTagIDs
        return .library(kind: nil, tags: tags.filter { ids.contains($0.id) })
    }

    /// The items on screen, in display order — also what "Play" queues.
    private var visibleItems: [MediaItem] {
        switch source {
        case .library(let kind, let selectedTags):
            let filter = TagFilter(tagIDs: Set(selectedTags.map(\.id)), mode: model.matchMode)
            return CatalogueQuery(kind: kind, tagFilter: filter, searchText: model.searchText).apply(to: items)
        case .playlist(let playlist):
            return CatalogueQuery(searchText: model.searchText).apply(to: playlist.orderedItems)
        }
    }

    private var selectedItems: [MediaItem] {
        switch source {
        case .library:
            return items.filter { model.selection.contains($0.id) }
        case .playlist(let playlist):
            return playlist.orderedEntries
                .filter { model.entrySelection.contains($0.id) }
                .compactMap(\.item)
        }
    }

    private var title: String {
        switch source {
        case .playlist(let playlist):
            return playlist.name
        case .library(let kind, let selectedTags):
            if !selectedTags.isEmpty {
                let separator = model.matchMode == .all ? " + " : ", "
                return selectedTags.map(\.name).joined(separator: separator)
            }
            switch kind {
            case .audio: return "Audio"
            case .video: return "Video"
            case nil: return "All Media"
            }
        }
    }

    private var subtitle: String {
        let visible = visibleItems
        let total = visible.reduce(0) { $0 + $1.duration }
        let count = "\(visible.count) \(visible.count == 1 ? "item" : "items")"
        return visible.isEmpty ? count : "\(count), \(DurationFormatter.string(from: total))"
    }

    // MARK: Views

    @ViewBuilder
    private var detail: some View {
        VStack(spacing: 0) {
            if model.playback.currentItem?.kind == .video {
                VideoSurface(player: model.engine.player)
                    .frame(minHeight: 180, idealHeight: 320, maxHeight: 420)
                    .background(.black)
                    .accessibilityIdentifier("video-surface")
                Divider()
            }
            list
            Divider()
            StatusBar(count: visibleItems.count, message: model.statusMessage)
        }
    }

    private var list: some View {
        listContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var listContent: some View {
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
                    "Nothing Here Yet",
                    systemImage: "tray",
                    description: Text(emptyHint)
                )
            } else {
                ContentUnavailableView.search(text: model.searchText)
            }
        } else {
            switch source {
            case .library:
                MediaTableView(items: visible, tags: tags, playlists: playlists)
            case .playlist(let playlist):
                PlaylistDetailView(playlist: playlist, tags: tags, playlists: playlists)
            }
        }
    }

    private var emptyHint: String {
        switch source {
        case .playlist:
            return "Add media from the library with the “Add to Playlist” menu."
        case .library(_, let selectedTags) where !selectedTags.isEmpty:
            return model.matchMode == .all && selectedTags.count > 1
                ? "No media carries all of the selected tags."
                : "No media carries this tag yet."
        case .library:
            return "No media of this kind in the catalogue."
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        @Bindable var model = model

        ToolbarItemGroup(placement: .primaryAction) {
            if model.selectedTagIDs.count > 1 {
                Picker("Match", selection: $model.matchMode) {
                    Text("Any").tag(TagFilter.Mode.any)
                    Text("All").tag(TagFilter.Mode.all)
                }
                .pickerStyle(.segmented)
                .help("Show media with any of the selected tags, or only media with all of them")
                .accessibilityIdentifier("match-mode")
            }

            Button {
                model.playback.play(visibleItems)
            } label: {
                Label("Play", systemImage: "play.fill")
            }
            .help("Play everything in this list")
            .disabled(visibleItems.isEmpty)
            .accessibilityIdentifier("play-all")

            Button {
                model.isImporting = true
            } label: {
                Label("Import", systemImage: "plus")
            }
            .help("Import media files or folders")
            .accessibilityIdentifier("import")

            Button {
                model.showInspector.toggle()
            } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help("Show or hide details and tags for the selection")
            .accessibilityIdentifier("toggle-inspector")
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

/// Asks for the name of a new or renamed tag or playlist.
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
