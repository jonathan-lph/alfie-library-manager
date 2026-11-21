import AppKit
import MediaCatalogueKit
import Observation
import SwiftData

/// A request for a name, shown as a sheet.
enum NamePrompt: Equatable {
    case newTag(assignTo: [UUID])
    case newPlaylist(adding: [UUID])
    case renameTag(UUID)
    case renamePlaylist(UUID)

    var title: String {
        switch self {
        case .newTag: return "New Tag"
        case .newPlaylist: return "New Playlist"
        case .renameTag: return "Rename Tag"
        case .renamePlaylist: return "Rename Playlist"
        }
    }

    var confirmLabel: String {
        switch self {
        case .newTag, .newPlaylist: return "Create"
        case .renameTag, .renamePlaylist: return "Rename"
        }
    }
}

/// Composition root and window-level UI state.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let store: CatalogueStore
    let importer: MediaImporter
    let engine: AVPlayerEngine
    let playback: PlaybackController
    let isUITesting: Bool

    private(set) var sidebarSelection: Set<SidebarItem> = [.all]
    var matchMode: TagFilter.Mode = .any
    var searchText = ""
    /// Selected media item IDs in the library table.
    var selection: Set<UUID> = []
    /// Selected playlist entry IDs when a playlist is shown.
    var entrySelection: Set<UUID> = []
    var showInspector = false
    var isImporting = false
    var namePrompt: NamePrompt?
    var isNamePromptPresented = false
    var nameText = ""
    var statusMessage: String?
    var errorMessage: String?

    init() {
        isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        var startupError: String?
        do {
            container = try CatalogueContainer.make(inMemory: isUITesting)
        } catch {
            // Keep the app usable rather than crash; nothing will be saved this session.
            container = try! CatalogueContainer.make(inMemory: true)
            startupError = "The catalogue could not be opened, so changes will not be saved. \(error.localizedDescription)"
        }
        store = CatalogueStore(context: container.mainContext)
        importer = MediaImporter(store: store)
        engine = AVPlayerEngine()
        playback = PlaybackController(engine: engine, locator: BookmarkMediaLocator())
        errorMessage = startupError
        if isUITesting {
            playback.setVolume(0)
        }
    }

    // MARK: Sidebar

    func selectSidebar(_ new: Set<SidebarItem>) {
        let normalized = SidebarItem.normalize(old: sidebarSelection, new: new)
        guard normalized != sidebarSelection else { return }
        sidebarSelection = normalized
        selection = []
        entrySelection = []
    }

    var selectedTagIDs: Set<UUID> {
        Set(sidebarSelection.compactMap(\.tagID))
    }

    // MARK: Import

    func importMedia(from urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            let summary = await importer.importMedia(from: urls)
            statusMessage = summary.message
        }
    }

    // MARK: Naming

    func prompt(_ prompt: NamePrompt, initialText: String = "") {
        namePrompt = prompt
        nameText = initialText
        isNamePromptPresented = true
    }

    func commitNamePrompt() {
        guard let prompt = namePrompt else { return }
        isNamePromptPresented = false
        namePrompt = nil
        do {
            switch prompt {
            case .newTag(let itemIDs):
                let tag = try store.createTag(named: nameText)
                store.setTag(tag, assigned: true, on: items(withIDs: itemIDs))
            case .newPlaylist(let itemIDs):
                let playlist = try store.createPlaylist(named: nameText)
                store.add(items(withIDs: itemIDs), to: playlist)
                if itemIDs.isEmpty {
                    selectSidebar([.playlist(playlist.id)])
                }
            case .renameTag(let id):
                if let tag = store.tags().first(where: { $0.id == id }) {
                    try store.rename(tag, to: nameText)
                }
            case .renamePlaylist(let id):
                if let playlist = store.playlists().first(where: { $0.id == id }) {
                    try store.rename(playlist, to: nameText)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Catalogue actions

    func delete(_ items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        playback.remove(itemIDs: ids)
        selection.subtract(ids)
        store.delete(items)
    }

    func delete(_ tag: Tag) {
        deselect(.tag(tag.id))
        store.delete(tag)
    }

    func delete(_ playlist: Playlist) {
        deselect(.playlist(playlist.id))
        store.delete(playlist)
    }

    func showInFinder(_ items: [MediaItem]) {
        let urls = items.map { URL(fileURLWithPath: $0.path) }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    private func deselect(_ item: SidebarItem) {
        guard sidebarSelection.contains(item) else { return }
        var remaining = sidebarSelection
        remaining.remove(item)
        sidebarSelection = remaining.isEmpty ? [.all] : remaining
    }

    private func items(withIDs ids: [UUID]) -> [MediaItem] {
        guard !ids.isEmpty else { return [] }
        let all = Dictionary(store.items().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { all[$0] }
    }

    // MARK: UI testing

    /// In `-ui-testing` runs, link generated silent audio through the real import pipeline.
    /// `UITEST_SCENARIO=tagged` also adds tags: Alpha[Chill], Bravo[Chill, Focus], Charlie[Focus].
    func seedForUITestingIfNeeded() async {
        guard isUITesting, store.items().isEmpty else { return }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestMedia-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in ["Alpha", "Bravo", "Charlie"] {
                try SilentWAV.write(to: folder.appendingPathComponent("\(name).wav"), seconds: 30)
            }
        } catch {
            errorMessage = "Could not create UI-test media: \(error.localizedDescription)"
            return
        }
        await importer.importMedia(from: [folder])

        guard ProcessInfo.processInfo.environment["UITEST_SCENARIO"] == "tagged" else { return }
        let byTitle = Dictionary(store.items().map { ($0.title, $0) }, uniquingKeysWith: { first, _ in first })
        if let chill = try? store.createTag(named: "Chill"), let focus = try? store.createTag(named: "Focus") {
            store.setTag(chill, assigned: true, on: ["Alpha", "Bravo"].compactMap { byTitle[$0] })
            store.setTag(focus, assigned: true, on: ["Bravo", "Charlie"].compactMap { byTitle[$0] })
        }
    }
}
