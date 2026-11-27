import AppKit
import MediaCatalogueKit
import Observation
import SwiftData

/// A request for a name, shown as a sheet.
enum NamePrompt: Equatable {
    case newCategory
    case renameCategory(UUID)
    /// A new tag in a category (`nil`: uncategorised), assigned to `assignTo` right away.
    case newTag(categoryID: UUID?, assignTo: [UUID])
    case renameTag(UUID)
    case newPlaylist(adding: [UUID])
    case renamePlaylist(UUID)
    case saveQueue

    var title: String {
        switch self {
        case .newCategory: return "New Category"
        case .renameCategory: return "Rename Category"
        case .newTag: return "New Tag"
        case .renameTag: return "Rename Tag"
        case .newPlaylist: return "New Playlist"
        case .renamePlaylist: return "Rename Playlist"
        case .saveQueue: return "Save Queue as Playlist"
        }
    }

    var confirmLabel: String {
        switch self {
        case .newCategory, .newTag, .newPlaylist: return "Create"
        case .renameCategory, .renameTag, .renamePlaylist: return "Rename"
        case .saveQueue: return "Save"
        }
    }
}

/// How Home shows media. Remembered across launches.
enum HomeViewMode: String, CaseIterable, Identifiable {
    case grid, list

    static let storageKey = "homeViewMode"
    var id: String { rawValue }
    var label: String { self == .grid ? "Grid" : "List" }
    var symbol: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
}

/// A new tag's name matched one already in its category; the user may tag the items with that one instead.
struct ExistingTagOffer: Equatable {
    let tagID: UUID
    let tagName: String
    let categoryName: String
    let itemIDs: [UUID]
}

/// Home's list sort: a column and a direction. Remembered across pages and launches.
struct HomeSort: Equatable {
    enum Key: String, CaseIterable {
        case title, duration, dateAdded, dateCreated
    }

    var key: Key = .title
    var ascending = true

    static let storageKey = "homeSort"

    /// The comparator for the table's sort descriptors.
    var comparator: KeyPathComparator<MediaItem> {
        let order: SortOrder = ascending ? .forward : .reverse
        switch key {
        case .title: return KeyPathComparator(\.title, comparator: .localizedStandard, order: order)
        case .duration: return KeyPathComparator(\.duration, order: order)
        case .dateAdded: return KeyPathComparator(\.dateAdded, order: order)
        case .dateCreated: return KeyPathComparator(\.sortableDateCreated, order: order)
        }
    }

    /// The sort a table comparator stands for; `nil` for a column this type does not know.
    init?(_ comparator: KeyPathComparator<MediaItem>) {
        let ascending = comparator.order == .forward
        guard let key = Key.allCases.first(where: { HomeSort(key: $0).comparator.keyPath == comparator.keyPath })
        else { return nil }
        self.init(key: key, ascending: ascending)
    }

    init(key: Key = .title, ascending: Bool = true) {
        self.key = key
        self.ascending = ascending
    }

    /// "dateAdded:desc" and the like.
    var stored: String { "\(key.rawValue):\(ascending ? "asc" : "desc")" }

    init?(stored: String) {
        let parts = stored.split(separator: ":").map(String.init)
        guard parts.count == 2, let key = Key(rawValue: parts[0]) else { return nil }
        self.init(key: key, ascending: parts[1] != "desc")
    }
}

/// Composition root and window-level UI state.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let store: CatalogueStore
    let queue: QueueService
    let importer: MediaImporter
    let engine: AVPlayerEngine
    let playback: PlaybackController
    let isUITesting: Bool
    let keyboard: KeyboardSettings
    @ObservationIgnored private var router: ShortcutRouter?
    @ObservationIgnored private var nowPlaying: NowPlayingBridge?

    /// Keys without ⌘ or ⌃ (Space, ←, → by default) act on playback only while this is true.
    /// Set when playback is started from the UI or the player is clicked; cleared by any other click.
    var playerHasFocus = false
    /// Where the player's parts are in the window, for focus tracking.
    @ObservationIgnored var playerFrames: [String: CGRect] = [:]

    private(set) var sidebarSelection: Set<SidebarItem> = [.home]
    var searchText = ""
    /// The toolbar's search field, for Find (⌘F).
    @ObservationIgnored weak var searchField: NSSearchField?
    /// Selected media IDs on Home.
    var selection: Set<UUID> = []
    /// Selected entry IDs on the Queue page or in an open playlist.
    var entrySelection: Set<UUID> = []
    /// The saved playlist opened from the Playlists page, if any. Its items show in the side panel.
    var openPlaylistID: UUID?
    /// The category opened on the Tags page (`sectionKey`), if any. Its tags show in the side panel.
    var openCategoryKey: String?
    /// The tag panel on Home.
    var showTagPanel = false
    /// A video is playing in the full-window video screen (macOS full screen outside UI tests).
    private(set) var isWatchingVideo = false
    /// Whether the app put the window into full screen, so it only takes it out again in that case.
    @ObservationIgnored private var enteredFullScreen = false
    var viewMode: HomeViewMode {
        didSet {
            // UI-test runs neither read nor change the user's preference.
            if !isUITesting { UserDefaults.standard.set(viewMode.rawValue, forKey: HomeViewMode.storageKey) }
        }
    }
    var homeSort: HomeSort {
        didSet {
            if !isUITesting { UserDefaults.standard.set(homeSort.stored, forKey: HomeSort.storageKey) }
        }
    }
    /// Collapsed tag-category sections (category ID, or `uncategorisedKey`), shared by sidebar and tag panel.
    var collapsedSections: Set<String> = []
    static let uncategorisedKey = "uncategorised"

    var isImporting = false
    var namePrompt: NamePrompt?
    var isNamePromptPresented = false
    var nameText = ""
    var statusMessage: String?
    var errorMessage: String?
    var existingTagOffer: ExistingTagOffer?
    /// Held until the name sheet has gone, since an alert cannot open while the sheet is closing.
    @ObservationIgnored private var pendingTagOffer: ExistingTagOffer?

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
        queue = QueueService(store: store)
        importer = MediaImporter(store: store)
        engine = AVPlayerEngine()
        playback = PlaybackController(engine: engine, locator: BookmarkMediaLocator(), queue: queue)
        keyboard = KeyboardSettings(persistent: !isUITesting)
        viewMode = isUITesting ? .grid : UserDefaults.standard.string(forKey: HomeViewMode.storageKey)
            .flatMap(HomeViewMode.init(rawValue:)) ?? .grid
        homeSort = isUITesting ? HomeSort() : UserDefaults.standard.string(forKey: HomeSort.storageKey)
            .flatMap(HomeSort.init(stored:)) ?? HomeSort()
        errorMessage = startupError
        if isUITesting {
            playback.setVolume(0)
        }
        // Deferred: the store is also read while views draw, where state must not change. While one message
        // is showing, later ones are dropped rather than stacked.
        store.onError = { [weak self] error in
            Task { @MainActor in
                guard let self, self.errorMessage == nil else { return }
                self.errorMessage = error.localizedDescription
            }
        }
        router = ShortcutRouter(model: self)
        router?.start()
        nowPlaying = NowPlayingBridge(playback: playback)
        NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.windowDidExitFullScreen() }
        }
    }

    // MARK: Sidebar

    func selectSidebar(_ new: Set<SidebarItem>) {
        let normalized = SidebarItem.normalize(old: sidebarSelection, new: new)
        guard normalized != sidebarSelection else { return }
        sidebarSelection = normalized
        selection = []
        entrySelection = []
        openPlaylistID = nil
        openCategoryKey = nil
    }

    func show(_ item: SidebarItem) {
        selectSidebar([item])
    }

    var selectedTagIDs: Set<UUID> {
        Set(sidebarSelection.compactMap(\.tagID))
    }

    func isCollapsed(_ category: TagCategory?) -> Bool {
        collapsedSections.contains(Self.sectionKey(category))
    }

    func setCollapsed(_ collapsed: Bool, _ category: TagCategory?) {
        let key = Self.sectionKey(category)
        if collapsed { collapsedSections.insert(key) } else { collapsedSections.remove(key) }
    }

    static func sectionKey(_ category: TagCategory?) -> String {
        category?.id.uuidString ?? uncategorisedKey
    }

    // MARK: Queue

    func addToQueue(_ items: [MediaItem]) {
        report(queue.enqueue(items: items))
    }

    func addToQueue(_ tag: Tag) {
        report(queue.enqueue(tag: tag))
    }

    func addToQueue(_ playlist: Playlist) {
        report(queue.enqueue(playlist: playlist))
    }

    /// Adds whatever was dragged onto the queue (sidebar row, Queue page, player bar).
    @discardableResult
    func addToQueue(_ payloads: [CatalogueDrag]) -> Bool {
        var items: [MediaItem] = []
        var tags: [Tag] = []
        for payload in payloads {
            switch payload {
            case .tag(let id): tags += store.tags().filter { $0.id == id }
            case .media(let ids): items += self.items(withIDs: ids)
            }
        }
        guard !items.isEmpty || !tags.isEmpty else { return false }
        var added: [UUID] = []
        var skipped = 0
        for tag in tags {
            let result = queue.enqueue(tag: tag)
            added += result.added
            skipped += result.skipped
        }
        let result = queue.enqueue(items: items)
        report(AddResult(added: added + result.added, skipped: skipped + result.skipped))
        return true
    }

    /// Dragging an item that is part of the selection drags the whole selection, in `order` (the page's
    /// selected IDs in display order, worked out once per redraw rather than once per row).
    func dragIDs(for item: MediaItem, selectedInOrder order: [UUID]) -> [UUID] {
        guard selection.contains(item.id), selection.count > 1 else { return [item.id] }
        return order
    }

    /// A Play button on an item: plays it, shows the Queue page, and puts a video in full screen.
    func playNow(_ item: MediaItem) {
        playback.playNow(item)
        playerHasFocus = playback.hasItem
        show(.queue)
        if item.kind == .video { watchVideo() }
    }

    /// Jumps to a queued item (Queue page double-click) and gives the player focus.
    func jump(to item: MediaItem) {
        playback.jump(to: item)
        playerHasFocus = playback.hasItem
        if item.kind == .video { watchVideo() }
    }

    /// The play button: starts or toggles playback and gives the player focus.
    func playButton() {
        playback.togglePlayPause()
        playerHasFocus = playback.hasItem
    }

    // MARK: Video screen

    /// Called when the current item changes. Full screen is entered only by the user (a Play button or the
    /// bar's full-screen button); it ends by itself when playback moves to audio or stops.
    func playbackDidChange() {
        if playback.currentItem?.kind != .video { stopWatching() }
    }

    /// The player bar's full-screen button.
    func toggleWatching() {
        if isWatchingVideo { leaveVideo() } else if playback.currentItem?.kind == .video { watchVideo() }
    }

    func watchVideo() {
        if sidebarSelection != [.queue] { show(.queue) }
        isWatchingVideo = true
        playerHasFocus = true
        mainWindow?.toolbar?.isVisible = false
        // UI tests keep the window as it is (full-screen transitions move it to another Space), unless a test
        // asks for real full screen with UITEST_REAL_FULL_SCREEN.
        guard !isUITesting || ProcessInfo.processInfo.environment["UITEST_REAL_FULL_SCREEN"] != nil,
              let window = mainWindow, !window.styleMask.contains(.fullScreen) else { return }
        enteredFullScreen = true
        window.toggleFullScreen(nil)
    }

    /// The user leaves the video (Esc, the bar's buttons, or leaving full screen): it pauses.
    func leaveVideo() {
        guard isWatchingVideo else { return }
        playback.pause()
        stopWatching()
    }

    func stopWatching() {
        guard isWatchingVideo else { return }
        isWatchingVideo = false
        mainWindow?.toolbar?.isVisible = true
        if enteredFullScreen {
            enteredFullScreen = false
            if let window = mainWindow, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }

    private func windowDidExitFullScreen() {
        guard enteredFullScreen else { return }
        enteredFullScreen = false
        leaveVideo()
    }

    private var mainWindow: NSWindow? {
        NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible && $0.canBecomeMain && $0.identifier?.rawValue != "com_apple_SwiftUI_Settings_window" }
    }

    // MARK: Side panels

    func toggleCategory(_ category: TagCategory?) {
        let key = Self.sectionKey(category)
        openCategoryKey = openCategoryKey == key ? nil : key
    }

    func togglePlaylist(_ playlist: Playlist) {
        openPlaylistID = openPlaylistID == playlist.id ? nil : playlist.id
    }

    // MARK: Shortcuts

    func perform(_ action: ShortcutAction) {
        switch action {
        case .playPause: playback.togglePlayPause()
        case .rewind: playback.seek(by: -keyboard.skipInterval)
        case .fastForward: playback.seek(by: keyboard.skipInterval)
        case .nextItem: playback.next()
        case .previousItem: playback.previous()
        case .volumeUp: playback.adjustVolume(by: PlaybackController.volumeStep)
        case .volumeDown: playback.adjustVolume(by: -PlaybackController.volumeStep)
        case .mute: playback.toggleMute()
        case .addSelectionToQueue:
            let items = store.items().filter { selection.contains($0.id) }
            if !items.isEmpty { addToQueue(items) }
        case .showQueue: show(.queue)
        case .toggleTagPanel: showTagPanel.toggle()
        case .find: focusSearch()
        case .importMedia: isImporting = true
        }
    }

    /// Puts the caret in the toolbar search field.
    func focusSearch() {
        playerHasFocus = false
        guard let field = searchField else { return }
        field.window?.makeFirstResponder(field)
    }

    private func report(_ result: AddResult) {
        statusMessage = result.summary()
    }

    // MARK: Import

    /// Reads creation dates for items imported before they were recorded. Runs once per launch.
    func backfillDateCreated() async {
        guard !isUITesting else { return }
        await importer.backfillDateCreated(locator: BookmarkMediaLocator())
    }

    func importMedia(from urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            let summary = await importer.importMedia(from: urls)
            statusMessage = summary.message
        }
    }

    // MARK: Naming

    func prompt(_ prompt: NamePrompt, initialText: String = "") {
        playerHasFocus = false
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
            case .newCategory:
                try store.createCategory(named: nameText)
            case .renameCategory(let id):
                if let category = category(withID: id) {
                    try store.rename(category, to: nameText)
                }
            case .newTag(let categoryID, let itemIDs):
                try newTag(categoryID: categoryID, assignTo: itemIDs)
            case .renameTag(let id):
                if let tag = tag(withID: id) {
                    try store.rename(tag, to: nameText)
                }
            case .newPlaylist(let itemIDs):
                let playlist = try store.createPlaylist(named: nameText)
                store.add(items(withIDs: itemIDs), to: playlist)
            case .renamePlaylist(let id):
                if let playlist = store.playlists().first(where: { $0.id == id }) {
                    try store.rename(playlist, to: nameText)
                }
            case .saveQueue:
                let playlist = try queue.saveAsPlaylist(named: nameText)
                statusMessage = "Saved “\(playlist.name)”"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func newTag(categoryID: UUID?, assignTo itemIDs: [UUID]) throws {
        let category = categoryID.flatMap(category(withID:))
        do {
            let tag = try store.createTag(named: nameText, in: category)
            store.setTag(tag, assigned: true, on: items(withIDs: itemIDs))
        } catch CatalogueError.duplicateTag {
            // From the tag panel there is something to tag, so offer the existing tag instead of failing.
            guard !itemIDs.isEmpty, let existing = store.tag(named: nameText, in: category) else { throw CatalogueError.duplicateTag(nameText) }
            pendingTagOffer = ExistingTagOffer(
                tagID: existing.id,
                tagName: existing.name,
                categoryName: category?.name ?? "Uncategorised",
                itemIDs: itemIDs
            )
        }
    }

    /// The name sheet closed: show any offer it left.
    func namePromptDidDismiss() {
        existingTagOffer = pendingTagOffer
        pendingTagOffer = nil
    }

    /// Accepts an `ExistingTagOffer`: tags its items with the existing tag.
    func acceptExistingTagOffer() {
        guard let offer = existingTagOffer else { return }
        existingTagOffer = nil
        guard let tag = tag(withID: offer.tagID) else { return }
        let items = items(withIDs: offer.itemIDs)
        store.setTag(tag, assigned: true, on: items)
        statusMessage = "Tagged \(items.count) \(items.count == 1 ? "item" : "items") with “\(tag.name)”"
    }

    // MARK: Catalogue actions

    func delete(_ items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        selection.subtract(ids)
        store.delete(items)
        queue.catalogueDidChange()
    }

    func delete(_ tag: Tag) {
        deselect(.tag(tag.id))
        store.delete(tag)
    }

    func delete(_ category: TagCategory) {
        if openCategoryKey == Self.sectionKey(category) { openCategoryKey = nil }
        collapsedSections.remove(Self.sectionKey(category))
        store.delete(category)
    }

    func delete(_ playlist: Playlist) {
        if openPlaylistID == playlist.id { openPlaylistID = nil }
        store.delete(playlist)
    }

    func move(_ tag: Tag, to category: TagCategory?) {
        do {
            try store.move(tag, to: category)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func showInFinder(_ items: [MediaItem]) {
        let urls = items.map { URL(fileURLWithPath: $0.path) }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func items(withIDs ids: [UUID]) -> [MediaItem] {
        guard !ids.isEmpty else { return [] }
        let all = Dictionary(store.items().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { all[$0] }
    }

    func tag(withID id: UUID) -> Tag? {
        store.tags().first { $0.id == id }
    }

    func category(withID id: UUID) -> TagCategory? {
        store.categories().first { $0.id == id }
    }

    private func deselect(_ item: SidebarItem) {
        guard sidebarSelection.contains(item) else { return }
        var remaining = sidebarSelection
        remaining.remove(item)
        sidebarSelection = remaining.isEmpty ? [.home] : remaining
    }

    // MARK: UI testing

    /// In `-ui-testing` runs, link generated media through the real import pipeline.
    /// Delta carries a creation date of 17 May 2020. `UITEST_SCENARIO=tagged` also adds category Mood:
    /// Chill on Alpha and Bravo, Focus on Bravo and Charlie. `UITEST_SCENARIO=large` instead seeds
    /// `SampleCatalogue` (no media files) for checking performance by hand: 150 items, or
    /// `UITEST_ITEM_COUNT`.
    func seedForUITestingIfNeeded() async {
        guard isUITesting, store.items().isEmpty else { return }
        let environment = ProcessInfo.processInfo.environment
        if environment["UITEST_SCENARIO"] == "large" {
            let count = environment["UITEST_ITEM_COUNT"].flatMap(Int.init) ?? SampleCatalogue.defaultCount
            do {
                try SampleCatalogue.seed(into: store, count: count)
            } catch {
                errorMessage = "Could not create the sample catalogue: \(error.localizedDescription)"
            }
            return
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestMedia-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in ["Alpha", "Bravo", "Charlie"] {
                try SilentWAV.write(to: folder.appendingPathComponent("\(name).wav"), seconds: 30)
            }
            // 17 May 2020, 12:00 UTC: the E2E tests look for it in the Date Created column.
            try await TestVideo.write(to: folder.appendingPathComponent("Delta.mp4"), seconds: 30,
                                      creationDate: Date(timeIntervalSince1970: 1_589_716_800))
        } catch {
            errorMessage = "Could not create UI-test media: \(error.localizedDescription)"
            return
        }
        await importer.importMedia(from: [folder])

        guard ProcessInfo.processInfo.environment["UITEST_SCENARIO"] == "tagged" else { return }
        let byTitle = Dictionary(store.items().map { ($0.title, $0) }, uniquingKeysWith: { first, _ in first })
        if let mood = try? store.createCategory(named: "Mood"),
           let chill = try? store.createTag(named: "Chill", in: mood),
           let focus = try? store.createTag(named: "Focus", in: mood) {
            store.setTag(chill, assigned: true, on: ["Alpha", "Bravo"].compactMap { byTitle[$0] })
            store.setTag(focus, assigned: true, on: ["Bravo", "Charlie"].compactMap { byTitle[$0] })
        }
    }
}
