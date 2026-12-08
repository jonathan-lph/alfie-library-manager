import AppKit
import MediaCatalogueKit
import Observation
import SwiftData

/// How the Library shows media. Remembered across launches.
enum LibraryViewMode: String, CaseIterable, Identifiable {
    case grid, list

    /// Named before Home became the Library; kept so the stored choice carries over.
    static let storageKey = "homeViewMode"
    var id: String { rawValue }
    var label: String { self == .grid ? "Grid" : "List" }
    var symbol: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
}

/// What the right-hand panel shows. One panel at a time shares the slot (A7 in proposal 0003).
enum RightPanel: Equatable {
    /// The selection's tags and metadata (Library and tag pages).
    case details
    /// The queue, on any page.
    case queue
    /// A category's tags on the Tags page (`AppModel.sectionKey`).
    case category(String)
}

/// The right panel's width: one value, shared by every panel, kept between `minimum` and half the window
/// (A23). Remembered across launches.
enum RightPanelWidth {
    static let storageKey = "rightPanelWidth"
    static let standard = Metrics.rightPanelWidth
    static let minimum = Metrics.rightPanelMinWidth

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
    let video: VideoScreenController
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
    /// Selected entry IDs in the Queue panel.
    var entrySelection: Set<UUID> = []
    /// The open right-hand panel, if any.
    var rightPanel: RightPanel?
    /// The right panel's width as the user left it; `RightPanelWidth.clamped` fits it to the window.
    var rightPanelWidth: CGFloat {
        didSet {
            if !isUITesting { UserDefaults.standard.set(Double(rightPanelWidth), forKey: RightPanelWidth.storageKey) }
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
    /// Collapsed tag-category sections (category ID, or `uncategorisedKey`), shared by sidebar and tag panel.
    var collapsedSections: Set<String> = []
    static let uncategorisedKey = "uncategorised"

    var isImporting = false
    var statusMessage: String?
    /// Set while an import runs, for the status bar.
    var importProgress: ImportProgress?
    @ObservationIgnored private var importTask: Task<Void, Never>?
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
        queue = QueueService(store: store)
        importer = MediaImporter(store: store)
        engine = AVPlayerEngine()
        playback = PlaybackController(engine: engine, locator: BookmarkMediaLocator(store: store), queue: queue)
        keyboard = KeyboardSettings(persistent: !isUITesting)
        // UI tests keep the window as it is, unless a test asks for real full screen.
        video = VideoScreenController(
            playback: playback,
            usesFullScreen: !isUITesting || ProcessInfo.processInfo.environment["UITEST_REAL_FULL_SCREEN"] != nil
        )
        viewMode = isUITesting ? .grid : UserDefaults.standard.string(forKey: LibraryViewMode.storageKey)
            .flatMap(LibraryViewMode.init(rawValue:)) ?? .grid
        let storedWidth = UserDefaults.standard.double(forKey: RightPanelWidth.storageKey)
        rightPanelWidth = isUITesting || storedWidth == 0 ? RightPanelWidth.standard : CGFloat(storedWidth)
        librarySort = isUITesting ? LibrarySort() : UserDefaults.standard.string(forKey: LibrarySort.storageKey)
            .flatMap(LibrarySort.init(stored:)) ?? LibrarySort()
        libraryGrouping = isUITesting ? .none : UserDefaults.standard.string(forKey: LibraryGrouping.storageKey)
            .map(LibraryGrouping.init(stored:)) ?? .none
        names = NamePromptModel(store: store)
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
        names.onStatus = { [weak self] in self?.statusMessage = $0 }
        names.onError = { [weak self] in self?.errorMessage = $0 }
        // A name sheet takes the keys, so the player gives up its focus.
        names.onPrompt = { [weak self] in self?.playerHasFocus = false }
        router = ShortcutRouter(model: self)
        router?.start()
        nowPlaying = NowPlayingBridge(playback: playback)
        // The video screen opens with the Queue panel beside it, and the player focused.
        video.onWatch = { [weak self] in
            guard let self else { return }
            rightPanel = .queue
            playerHasFocus = true
        }
    }

    // MARK: Navigation

    /// A rail item: its page, afresh.
    func select(_ item: RailItem) {
        guard history.stack != [item.route] else { return }
        history.select(item)
        pageDidChange()
    }

    /// Opens a page from the current one; Back returns here.
    func open(_ route: Route) {
        guard route != self.route else { return }
        history.open(route)
        pageDidChange()
    }

    func goBack() {
        guard history.canGoBack else { return }
        history.goBack()
        pageDidChange()
    }

    /// A new page starts with nothing selected. The Queue panel stays; the other panels belong to their page.
    private func pageDidChange() {
        selection = []
        if rightPanel != .queue { rightPanel = nil }
    }

    /// The tag a tag page shows, if the current page is one.
    var routeTagID: UUID? {
        if case .tag(let id) = route { return id }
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

    func toggleQueue() {
        rightPanel = showsQueue ? nil : .queue
    }

    /// Details only belong to the pages that list media.
    var pageHasDetails: Bool {
        switch route {
        case .library, .tag: return true
        case .tags: return false
        }
    }

    /// The category whose tags the panel shows on the Tags page (`sectionKey`), if any.
    var openCategoryKey: String? {
        if case .category(let key) = rightPanel { return key }
        return nil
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

    /// A Play button on an item: plays it, opens the Queue panel, and puts a video in full screen.
    func playNow(_ item: MediaItem) {
        playback.playNow(item)
        playerHasFocus = playback.hasItem
        rightPanel = .queue
        if item.kind == .video { video.watch() }
    }

    /// Jumps to a queued item (Queue page double-click) and gives the player focus.
    func jump(to item: MediaItem) {
        playback.jump(to: item)
        playerHasFocus = playback.hasItem
        if item.kind == .video { video.watch() }
    }

    /// The player bar's thumbnail: shows the current item playing (D20). Until the playing screen arrives
    /// (M11) that is the video screen, so only a video has one.
    func showPlayingScreen() {
        guard playback.currentItem?.kind == .video else { return }
        playerHasFocus = true
        video.watch()
    }

    /// The play button: starts or toggles playback and gives the player focus.
    func playButton() {
        playback.togglePlayPause()
        playerHasFocus = playback.hasItem
    }

    // MARK: Side panels

    func toggleCategory(_ category: TagCategory?) {
        let key = Self.sectionKey(category)
        rightPanel = openCategoryKey == key ? nil : .category(key)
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
        video.leave()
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
        statusMessage = result.summary()
    }

    // MARK: Import

    /// Reads creation dates for items imported before they were recorded. Runs once per launch.
    func backfillDateCreated() async {
        guard !isUITesting else { return }
        await importer.backfillDateCreated(locator: BookmarkMediaLocator(store: store))
    }

    /// One import at a time; the status bar shows its progress and can stop it.
    func importMedia(from urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard importTask == nil else {
            statusMessage = "An import is already running"
            return
        }
        importTask = Task {
            let summary = await importer.importMedia(from: urls) { progress in
                self.importProgress = progress
            }
            importProgress = nil
            importTask = nil
            statusMessage = summary.message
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
        let wasShowing = route == .tag(tag.id)
        history.removeTag(tag.id)
        if wasShowing { pageDidChange() }
        store.delete(tag)
    }

    func delete(_ category: TagCategory) {
        if openCategoryKey == Self.sectionKey(category) { rightPanel = nil }
        collapsedSections.remove(Self.sectionKey(category))
        store.delete(category)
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
