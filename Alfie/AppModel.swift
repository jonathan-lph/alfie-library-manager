import AppKit
import MediaCatalogueKit
import Observation
import SwiftData

/// How the Library shows media. Remembered across launches.
enum LibraryViewMode: String, CaseIterable, Identifiable {
    /// The grid; `smallGrid` is the same with thumbnails two thirds as wide.
    case grid, smallGrid, list

    /// Named before Home became the Library; kept so the stored choice carries over.
    static let storageKey = "homeViewMode"
    var id: String { rawValue }
}

/// What the right-hand panel shows. One panel at a time shares the slot (A7 in proposal 0003).
enum RightPanel: Equatable {
    /// The selection's tags and metadata (Library and tag pages).
    case details
    /// The queue, on any page.
    case queue
}

/// The right panel's width: one value, shared by every panel, kept between `minimum` and half the window
/// (A23). It opens at `initialShare` of the window until the user resizes it; a resized width is remembered
/// across launches.
enum RightPanelWidth {
    static let storageKey = "rightPanelWidth"
    static let initialShare: CGFloat = 0.35
    static let minimum = Metrics.rightPanelMinWidth

    /// The width before any resize: a share of the whole window (rail included).
    static func initial(windowWidth: CGFloat) -> CGFloat {
        windowWidth * initialShare
    }

    /// `width` limited to what a window `windowWidth` wide allows.
    static func clamped(_ width: CGFloat, windowWidth: CGFloat) -> CGFloat {
        min(max(width, minimum), max(minimum, windowWidth / 2))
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
    let fullScreen: FullScreenController
    /// Hover-preview frames on disk (A24): the caches folder, or a throwaway folder under UI tests.
    @ObservationIgnored private(set) lazy var previews: PreviewFrames = isUITesting
        ? PreviewFrames(directory: FileManager.default.temporaryDirectory.appending(path: "AlfieUITestPreviews"))
        : .inCaches()
    let names: NamePromptModel
    @ObservationIgnored private var router: ShortcutRouter?
    @ObservationIgnored private var nowPlaying: NowPlayingBridge?

    /// Keys without ⌘ or ⌃ (Space, ←, → by default) act on playback only while this is true.
    /// Set when playback is started from the UI or the player is clicked; cleared by any other click.
    var playerHasFocus = false
    /// Where the player's parts are in the window, for focus tracking.
    @ObservationIgnored var playerFrames: [String: CGRect] = [:]

    /// The page showing, and the pages Back returns to.
    private(set) var history = NavigationHistory()
    var route: Route { history.current }
    /// Bumped by Find (⌘F); the top bar's search field takes focus when it changes.
    private(set) var searchFocusRequest = 0
    /// An item a search result asked the Library to scroll to.
    private(set) var reveal: RevealRequest?
    /// Selected media IDs on the Library or a tag page.
    var selection: Set<UUID> = []
    /// The open right-hand panel, if any.
    var rightPanel: RightPanel?
    /// The right panel's width as the user resized it; `nil` until then, when it is `RightPanelWidth.initial`.
    /// `RightPanelWidth.clamped` fits it to the window.
    var rightPanelWidth: CGFloat? {
        didSet {
            guard !isUITesting else { return }
            if let rightPanelWidth {
                UserDefaults.standard.set(Double(rightPanelWidth), forKey: RightPanelWidth.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: RightPanelWidth.storageKey)
            }
        }
    }
    var viewMode: LibraryViewMode {
        didSet {
            // UI-test runs neither read nor change the user's preference.
            if !isUITesting { UserDefaults.standard.set(viewMode.rawValue, forKey: LibraryViewMode.storageKey) }
        }
    }
    var librarySort: LibrarySort {
        didSet {
            if !isUITesting { UserDefaults.standard.set(librarySort.stored, forKey: LibrarySort.storageKey) }
        }
    }
    /// The Library's grouping (A9): none, or a category's tags. The tag page has none (A15).
    var libraryGrouping: LibraryGrouping {
        didSet {
            if !isUITesting { UserDefaults.standard.set(libraryGrouping.stored, forKey: LibraryGrouping.storageKey) }
        }
    }
    /// How the Tags page orders each category's tags (A16).
    var tagSort: TagSort {
        didSet {
            if !isUITesting { UserDefaults.standard.set(tagSort.stored, forKey: TagSort.storageKey) }
        }
    }

    var isImporting = false
    /// The message the toast above the player bar shows (D13): it hides itself after a few seconds, and a new
    /// message replaces it.
    var toastMessage: ToastMessage?
    /// Set while an import runs; the toast shows its progress and Stop instead of a message.
    var importProgress: ImportProgress?
    @ObservationIgnored private var importTask: Task<Void, Never>?
    var errorMessage: String?
    /// A tag deletion or merge waiting for the user's yes (the tag menu, A14).
    var tagConfirmation: TagConfirmation?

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
        playback = PlaybackController(engine: engine, locator: BookmarkMediaLocator(store: store), queue: queue)
        keyboard = KeyboardSettings(persistent: !isUITesting)
        // UI tests keep the window as it is, unless a test asks for real full screen.
        fullScreen = FullScreenController(
            playback: playback,
            usesWindowFullScreen: !isUITesting || ProcessInfo.processInfo.environment["UITEST_REAL_FULL_SCREEN"] != nil
        )
        viewMode = isUITesting ? .grid : UserDefaults.standard.string(forKey: LibraryViewMode.storageKey)
            .flatMap(LibraryViewMode.init(rawValue:)) ?? .grid
        let storedWidth = UserDefaults.standard.double(forKey: RightPanelWidth.storageKey)
        rightPanelWidth = isUITesting || storedWidth == 0 ? nil : CGFloat(storedWidth)
        librarySort = isUITesting ? LibrarySort() : UserDefaults.standard.string(forKey: LibrarySort.storageKey)
            .flatMap(LibrarySort.init(stored:)) ?? LibrarySort()
        libraryGrouping = isUITesting ? .none : UserDefaults.standard.string(forKey: LibraryGrouping.storageKey)
            .map(LibraryGrouping.init(stored:)) ?? .none
        tagSort = isUITesting ? TagSort() : UserDefaults.standard.string(forKey: TagSort.storageKey)
            .flatMap(TagSort.init(stored:)) ?? TagSort()
        names = NamePromptModel(store: store)
        errorMessage = startupError
        if isUITesting {
            playback.setVolume(0)
            Self.keepPointerShownWhileTyping()
        }
        // Deferred: the store is also read while views draw, where state must not change. While one message
        // is showing, later ones are dropped rather than stacked.
        store.onError = { [weak self] error in
            Task { @MainActor in
                guard let self, self.errorMessage == nil else { return }
                self.errorMessage = error.localizedDescription
            }
        }
        names.onError = { [weak self] in self?.errorMessage = $0 }
        // A name sheet takes the keys, so the player gives up its focus.
        names.onPrompt = { [weak self] in self?.playerHasFocus = false }
        router = ShortcutRouter(model: self)
        router?.start()
        nowPlaying = NowPlayingBridge(playback: playback)
        // Full screen shows the playing screen's video, with the player focused.
        fullScreen.onEnter = { [weak self] in self?.showPlayingScreen() }
    }

    // MARK: Navigation

    /// A rail item: its page, afresh.
    func select(_ item: RailItem) {
        guard history.stack != [item.route] else { return }
        let left = (route, pageRoute)
        history.select(item)
        pageDidChange(from: left.0, page: left.1)
    }

    /// Opens a page from the current one; Back returns here.
    func open(_ route: Route) {
        guard route != self.route else { return }
        let left = (self.route, pageRoute)
        history.open(route)
        pageDidChange(from: left.0, page: left.1)
    }

    func goBack() {
        guard history.canGoBack else { return }
        let left = (route, pageRoute)
        history.goBack()
        pageDidChange(from: left.0, page: left.1)
    }

    /// A new page starts with nothing selected. The Queue panel stays; the other panels belong to their page.
    /// The playing screen is laid over the page it was opened from, which keeps its selection and panel.
    /// Leaving the playing screen pauses a video; audio plays on (D20).
    private func pageDidChange(from left: Route, page leftPage: Route) {
        if left == .playing, route != .playing {
            fullScreen.exit()
            if playback.currentItem?.kind == .video { playback.pause() }
        }
        guard pageRoute != leftPage else { return }
        selection = []
        if rightPanel != .queue { rightPanel = nil }
    }

    /// The page under the playing screen, or the current page: the Library, Tags or a tag page.
    var pageRoute: Route { history.page }

    /// The tag a tag page shows, if the page is one (under the playing screen too).
    var routeTagID: UUID? {
        if case .tag(let id) = pageRoute { return id }
        return nil
    }

    // MARK: Right panel

    /// The details panel, on the pages that have one.
    var showsDetails: Bool {
        get { rightPanel == .details }
        set {
            if newValue { rightPanel = .details } else if rightPanel == .details { rightPanel = nil }
        }
    }

    var showsQueue: Bool { rightPanel == .queue }

    /// The Queue panel replaces the details, so the selection they showed goes with them.
    func toggleQueue() {
        if showsQueue {
            rightPanel = nil
        } else {
            selection = []
            rightPanel = .queue
        }
    }

    /// Details only belong to the pages that list media.
    var pageHasDetails: Bool {
        switch route {
        case .library, .tag: return true
        case .tags, .playing: return false
        }
    }

    /// The frames a video card steps through while hovered, made on first hover (A24).
    func previewFrames(for item: MediaItem) -> AsyncStream<Data> {
        let source = item.bookmark.flatMap { FileBookmarkResolver().resolve($0)?.url } ?? URL(fileURLWithPath: item.path)
        return previews.frames(for: item.id, source: source, duration: item.duration)
    }

    // MARK: Queue

    func addToQueue(_ items: [MediaItem]) {
        report(queue.enqueue(items: items))
    }

    func addToQueue(_ tag: Tag) {
        report(queue.enqueue(tag: tag))
    }

    /// Adds whatever was dragged onto the queue (Queue panel, player bar).
    @discardableResult
    func addToQueue(_ payloads: [CatalogueDrag]) -> Bool {
        var items: [MediaItem] = []
        var tags: [Tag] = []
        for payload in payloads {
            switch payload {
            case .tag(let id): tags += store.tag(id: id).map { [$0] } ?? []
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
        MediaRow.dragIDs(for: item.id, selection: selection, order: order)
    }

    /// A Play button on an item: plays it, and shows a video on the playing screen (D20). Audio leaves the
    /// user where they are.
    func playNow(_ item: MediaItem) {
        playback.playNow(item)
        playerHasFocus = playback.hasItem
        if item.kind == .video { showPlayingScreen() }
    }

    /// Play now on a selection of several (the card menu): those not yet queued go in after the current item,
    /// in the order given, as a single Play now puts its item there; then `item`, the one the menu came from,
    /// plays.
    func playNow(_ item: MediaItem, along selection: [MediaItem]) {
        let fresh = selection.filter { !queue.contains($0) }
        if !fresh.isEmpty {
            let queued = queue.items
            let current = playback.currentItem?.id
            let offset = current.flatMap { id in queued.firstIndex { $0.id == id } }.map { $0 + 1 } ?? queued.count
            queue.place(fresh, at: offset)
        }
        playNow(item)
    }

    /// Plays a queued item (the Queue panel's Play), the same way.
    func jump(to item: MediaItem) {
        playback.jump(to: item)
        playerHasFocus = playback.hasItem
        if item.kind == .video { showPlayingScreen() }
    }

    /// The playing screen (D20), from the player bar's thumbnail or a Play on a video. It holds the player's
    /// focus.
    func showPlayingScreen() {
        guard playback.hasItem else { return }
        playerHasFocus = true
        open(.playing)
    }

    /// Something dropped on the Queue panel: media and tags go before `anchor`, or last. Items already
    /// queued move there, so dragging a row reorders the queue.
    @discardableResult
    func dropOnQueue(_ payloads: [CatalogueDrag], before anchor: MediaItem?) -> Bool {
        var dropped: [MediaItem] = []
        for payload in payloads {
            switch payload {
            case .tag(let id):
                dropped += (store.tag(id: id)?.items ?? [])
                    .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            case .media(let ids):
                dropped += items(withIDs: ids)
            }
        }
        guard !dropped.isEmpty else { return false }
        let queued = queue.items
        let offset = anchor.flatMap { anchor in queued.firstIndex { $0.id == anchor.id } } ?? queued.count
        let result = queue.place(dropped, at: offset)
        // A reorder adds nothing and says nothing.
        if !result.added.isEmpty { report(result) }
        return true
    }

    /// A queue row's right-click menu: Play, Play next (not on the current item), Show in Finder, then
    /// Remove from queue.
    func queueMenu(for item: MediaItem, isCurrent: Bool) -> [MenuItem] {
        var menu: [MenuItem] = [.action("Play", icon: .play) { self.jump(to: item) }]
        if !isCurrent {
            menu.append(.action("Play next", icon: .listStart) { self.queue.playNext(item) })
        }
        return menu + [
            .action("Show in Finder", icon: .folderOpen) { self.showInFinder([item]) },
            .separator,
            .action("Remove from queue", icon: .listMinus, destructive: true) { self.queue.remove(items: [item]) },
        ]
    }

    /// The play button: starts or toggles playback and gives the player focus.
    func playButton() {
        playback.togglePlayPause()
        playerHasFocus = playback.hasItem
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
            let items = store.items(ids: Array(selection)).sorted(using: SortDescriptor(\.title))
            if !items.isEmpty { addToQueue(items) }
        case .showQueue: toggleQueue()
        case .toggleTagPanel: if pageHasDetails { showsDetails.toggle() }
        case .find: focusSearch()
        case .importMedia: isImporting = true
        }
    }

    /// Puts the caret in the top bar's search field.
    func focusSearch() {
        playerHasFocus = false
        searchFocusRequest += 1
    }

    /// A file chosen in search (D11): the Library with the item selected, its details open and scrolled to.
    func revealInLibrary(_ itemID: UUID) {
        select(.library)
        selection = [itemID]
        showsDetails = true
        reveal = RevealRequest(itemID: itemID)
    }

    /// The item the Library should scroll to, once: the request is cleared as it is read.
    func takeReveal() -> UUID? {
        defer { reveal = nil }
        return reveal?.itemID
    }

    private func report(_ result: AddResult) {
        showMessage(result.summary())
    }

    /// Shows a message in the toast.
    func showMessage(_ text: String) {
        toastMessage = ToastMessage(text: text)
    }

    // MARK: Import

    /// Reads creation dates for items imported before they were recorded. Runs once per launch.
    func backfillDateCreated() async {
        guard !isUITesting else { return }
        await importer.backfillDateCreated(locator: BookmarkMediaLocator(store: store))
    }

    /// One import at a time; the toast shows its progress and can stop it.
    func importMedia(from urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard importTask == nil else {
            showMessage("An import is already running")
            return
        }
        importTask = Task {
            let summary = await importer.importMedia(from: urls) { progress in
                self.importProgress = progress
            }
            importProgress = nil
            importTask = nil
            showMessage(summary.message)
        }
    }

    /// Stops the running import between files; what was imported stays.
    func cancelImport() {
        importTask?.cancel()
    }

    // MARK: Catalogue actions

    func delete(_ items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        selection.subtract(ids)
        store.delete(items)
        queue.catalogueDidChange()
    }

    func delete(_ tag: Tag) {
        let left = (route, pageRoute)
        history.removeTag(tag.id)
        if pageRoute != left.1 { pageDidChange(from: left.0, page: left.1) }
        store.delete(tag)
    }

    /// Deletes the category and its tags (D22); a page showing one of them is left first.
    func delete(_ category: TagCategory) {
        let ids = Set(category.tags.map(\.id))
        let left = (route, pageRoute)
        for id in ids { history.removeTag(id) }
        if pageRoute != left.1 { pageDidChange(from: left.0, page: left.1) }
        store.delete(category)
    }

    func move(_ tag: Tag, to category: TagCategory) {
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
        store.items(ids: ids)
    }

    func tag(withID id: UUID) -> Tag? {
        store.tag(id: id)
    }

    func category(withID id: UUID) -> TagCategory? {
        store.category(id: id)
    }
}

/// Asks the Library to scroll to an item. Each request is new, so asking twice for one item scrolls twice.
struct RevealRequest: Equatable {
    let itemID: UUID
    let token = UUID()
}

/// A message for the toast. Each has its own identity, so the same text shown twice starts its timer again.
struct ToastMessage: Equatable, Identifiable {
    let id = UUID()
    let text: String
}
