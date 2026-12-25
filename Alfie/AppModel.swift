import AppKit
import MediaCatalogueKit
import Observation
import SwiftData

enum LibraryViewMode: String, CaseIterable, Identifiable {
    case grid, smallGrid, list

    /// Named before Home became the Library; kept so the stored choice carries over.
    static let storageKey = "homeViewMode"
    var id: String { rawValue }
}

enum RightPanel: Equatable {
    case details
    case queue
}

/// The right panel's width: one value, shared by every panel, kept between `minimum` and half the window
/// It opens at `initialShare` of the window until the user resizes it; a resized width is remembered
/// across launches.
enum RightPanelWidth {
    static let storageKey = "rightPanelWidth"
    static let initialShare: CGFloat = 0.35
    static let minimum = Metrics.rightPanelMinWidth

    /// The width before any resize: a share of the whole window (rail included).
    static func initial(windowWidth: CGFloat) -> CGFloat {
        windowWidth * initialShare
    }

    static func clamped(_ width: CGFloat, windowWidth: CGFloat) -> CGFloat {
        min(max(width, minimum), max(minimum, windowWidth / 2))
    }
}

@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let store: CatalogueStore
    /// Every item, for the pages and search; see `LibraryItems` for when it is fetched.
    let library: LibraryItems
    let queue: QueueService
    let importer: MediaImporter
    let engine: AVPlayerEngine
    let playback: PlaybackController
    let captions: CaptionService
    let isUITesting: Bool
    /// Where the preferences below are kept. `nil` in UI-test runs, which neither read nor change the user's.
    @ObservationIgnored private let defaults: UserDefaults?
    let keyboard: KeyboardSettings
    let fullScreen: FullScreenController
    @ObservationIgnored private(set) lazy var previews: PreviewFrames = isUITesting
        ? PreviewFrames(directory: FileManager.default.temporaryDirectory.appending(path: "AlfieUITestPreviews"))
        : .inCaches()
    let names: NamePromptModel
    let fileDrag = FileDrag()
    @ObservationIgnored private var router: ShortcutRouter?
    @ObservationIgnored private var nowPlaying: NowPlayingBridge?

    /// Keys without ⌘ or ⌃ (Space, ←, → by default) act on playback only while this is true.
    /// Set when playback is started from the UI or the player is clicked; cleared by any other click.
    var playerHasFocus = false
    /// Where the player's parts are in the window, by view, for focus tracking.
    @ObservationIgnored var playerFrames: [UUID: CGRect] = [:]

    private(set) var history = NavigationHistory()
    var route: Route { history.current }
    /// Bumped by Find (⌘F); the top bar's search field takes focus when it changes.
    private(set) var searchFocusRequest = 0
    private(set) var reveal: RevealRequest?
    var picked = ItemSelection() {
        didSet { detailsFollowPlaying = false }
    }
    var selection: Set<UUID> {
        get { picked.ids }
        set { picked = ItemSelection(newValue) }
    }
    @ObservationIgnored var beforeClick: ClickedSelection?
    /// The details were opened from the player bar, so they move on with the playing item. Any other change of
    /// selection, or leaving the playing screen, ends that: the Library's selection must not move by itself.
    @ObservationIgnored private var detailsFollowPlaying = false
    /// A tag name is being typed in the details panel, which then keeps its item: Return must not tag the next one.
    @ObservationIgnored var isTypingTag = false {
        didSet { if !isTypingTag { updatePlayingItemDetails() } }
    }
    var rightPanel: RightPanel?
    /// The right panel's width as the user resized it; `nil` until then, when it is `RightPanelWidth.initial`.
    /// `RightPanelWidth.clamped` fits it to the window.
    var rightPanelWidth: CGFloat? {
        didSet {
            // Setting `nil` removes it.
            defaults?.set(rightPanelWidth.map(Double.init), forKey: RightPanelWidth.storageKey)
        }
    }
    var viewMode: LibraryViewMode {
        didSet { defaults?.set(viewMode.rawValue, forKey: LibraryViewMode.storageKey) }
    }
    var librarySort: LibrarySort {
        didSet { defaults?.set(librarySort.stored, forKey: LibrarySort.storageKey) }
    }
    var libraryGrouping: LibraryGrouping {
        didSet { defaults?.set(libraryGrouping.stored, forKey: LibraryGrouping.storageKey) }
    }
    var tagSort: TagSort {
        didSet { defaults?.set(tagSort.stored, forKey: TagSort.storageKey) }
    }

    private static let showsCaptionsKey = "showsSubtitles"
    private static let captionSizeKey = "subtitleSize"
    private(set) var captionSize = CaptionSize.normal
    var isImporting = false
    var isChoosingCaptions = false
    /// The video the file dialog was opened for, so the file goes to it even if playback moves on meanwhile.
    @ObservationIgnored private var captionsTarget: MediaItem?
    var toastMessage: ToastMessage?
    var importProgress: ImportProgress?
    @ObservationIgnored private var importTask: Task<Void, Never>?
    var errorMessage: String?
    var confirmation: Confirmation?

    init() {
        isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        defaults = isUITesting ? nil : .standard
        var startupError: String?
        do {
            container = try isUITesting ? Self.uiTestingContainer() : CatalogueContainer.make(inMemory: false)
        } catch {
            // Keep the app usable rather than crash; nothing will be saved this session.
            container = try! CatalogueContainer.make(inMemory: true)
            startupError = "The catalogue could not be opened, so changes will not be saved. \(error.localizedDescription)"
        }
        store = CatalogueStore(context: container.mainContext)
        library = LibraryItems(context: container.mainContext)
        queue = QueueService(store: store)
        importer = MediaImporter(store: store)
        engine = AVPlayerEngine()
        captions = CaptionService(store: store)
        playback = PlaybackController(
            engine: engine, locator: BookmarkMediaLocator(store: store), queue: queue, captions: captions
        )
        playback.showsCaptions = defaults?.object(forKey: Self.showsCaptionsKey) as? Bool ?? true
        if let percent = defaults?.object(forKey: Self.captionSizeKey) as? Int {
            captionSize = CaptionSize(percent: percent)
        }
        keyboard = KeyboardSettings(persistent: !isUITesting)
        // UI tests keep the window as it is, unless a test asks for real full screen.
        fullScreen = FullScreenController(
            playback: playback,
            usesWindowFullScreen: !isUITesting || ProcessInfo.processInfo.environment["UITEST_REAL_FULL_SCREEN"] != nil
        )
        viewMode = defaults?.string(forKey: LibraryViewMode.storageKey).flatMap(LibraryViewMode.init(rawValue:)) ?? .grid
        let storedWidth = defaults?.double(forKey: RightPanelWidth.storageKey) ?? 0
        rightPanelWidth = storedWidth == 0 ? nil : CGFloat(storedWidth)
        librarySort = defaults?.string(forKey: LibrarySort.storageKey).flatMap(LibrarySort.init(stored:)) ?? LibrarySort()
        libraryGrouping = defaults?.string(forKey: LibraryGrouping.storageKey).map(LibraryGrouping.init(stored:)) ?? .none
        tagSort = defaults?.string(forKey: TagSort.storageKey).flatMap(TagSort.init(stored:)) ?? TagSort()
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
        library.onError = store.onError
        names.onError = { [weak self] in self?.errorMessage = $0 }
        // A name sheet takes the keys, so the player gives up its focus.
        names.onPrompt = { [weak self] in self?.playerHasFocus = false }
        router = ShortcutRouter(model: self)
        router?.start()
        nowPlaying = NowPlayingBridge(playback: playback) { [weak self] in self?.showPlayingVideo() }
        playback.rememberPosition(on: NSApplication.willTerminateNotification)
        // Full screen shows the playing screen's video, with the player focused.
        fullScreen.onEnter = { [weak self] in self?.showPlayingScreen() }
        fullScreen.playerBar.isInUse = {
            // VoiceOver has no pointer to bring the bar back.
            NSEvent.pressedMouseButtons != 0 || MenuPresenter.shared.isOpen || NSApp.mainWindow?.attachedSheet != nil
                || NSWorkspace.shared.isVoiceOverEnabled
        }
        fullScreen.playerBar.onHide = { [isUITesting] in
            // XCUITest's moves don't count (see `keepPointerShownWhileTyping`), and in another app the pointer isn't
            // ours to hide.
            if NSApp.isActive, !isUITesting { NSCursor.setHiddenUntilMouseMoves(true) }
        }
    }

    // MARK: Navigation

    func select(_ item: RailItem) {
        guard history.stack != [item.route] else { return }
        let left = (route, pageRoute)
        history.select(item)
        pageDidChange(from: left.0, page: left.1)
    }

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

    private func pageDidChange(from left: Route, page leftPage: Route) {
        if left == .playing, route != .playing {
            detailsFollowPlaying = false
            fullScreen.exit()
            if playback.currentItem?.kind == .video { playback.pause() }
        }
        guard pageRoute != leftPage else { return }
        selection = []
        if rightPanel != .queue { rightPanel = nil }
    }

    /// The page under the playing screen, or the current page: the Library, Tags or a tag page.
    var pageRoute: Route { history.page }

    /// The page stays drawn under the playing screen, but takes no clicks or keys.
    var isPageCovered: Bool { route == .playing }

    var routeTagID: UUID? {
        if case .tag(let id) = pageRoute { return id }
        return nil
    }

    // MARK: Right panel

    var showsDetails: Bool {
        get { rightPanel == .details }
        set {
            if newValue { rightPanel = .details } else if rightPanel == .details { rightPanel = nil }
        }
    }

    /// Full screen covers the panel but leaves it open for afterwards.
    var showsQueue: Bool { rightPanel == .queue && !fullScreen.isFullScreen }

    /// The Queue panel replaces the details, so the selection they showed goes with them. In full screen it
    /// leaves full screen for the playing screen, with the panel open.
    func toggleQueue() {
        if fullScreen.isFullScreen {
            fullScreen.exit()
            showPlayingScreen()
            selection = []
            rightPanel = .queue
        } else if showsQueue {
            rightPanel = nil
        } else {
            selection = []
            rightPanel = .queue
        }
    }

    var pageHasDetails: Bool {
        switch route {
        case .library, .tag, .playing: return true
        case .tags: return false
        }
    }

    /// Full screen covers the panel, so there this leaves it and shows the playing item's details.
    func toggleDetails() {
        if fullScreen.isFullScreen {
            showPlayingItemDetails()
        } else if pageHasDetails {
            showsDetails.toggle()
        }
    }

    /// The player bar's thumbnail: the playing screen, with the playing item's details beside it.
    func showPlayingItemDetails() {
        guard let item = playback.currentItem else { return }
        fullScreen.exit()
        showPlayingScreen()
        selection = [item.id]
        detailsFollowPlaying = true
        rightPanel = .details
    }

    /// Moves details opened from the player bar on to the item now playing. When playback ends they stay.
    func updatePlayingItemDetails() {
        guard detailsFollowPlaying, !isTypingTag, let id = playback.currentItem?.id, selection != [id] else { return }
        selection = [id]
        detailsFollowPlaying = true
    }

    /// A click on empty space in the Library or on a tag page.
    func closeDetails() {
        clearSelection()
        showsDetails = false
    }

    func clearSelection() {
        picked.clear()
    }

    func previewFrames(for item: MediaItem) -> AsyncStream<Data> {
        let source = item.bookmark.flatMap { FileBookmarkResolver().resolve($0)?.url } ?? URL(fileURLWithPath: item.path)
        return previews.frames(for: item.id, source: source, duration: item.duration)
    }

    // MARK: Queue

    /// Adds `item`, or the selection it is part of, as Play and dragging do.
    func addToQueue(fromPage item: MediaItem) {
        addToQueue(selectionInPageOrder(around: item))
    }

    func addToQueue(_ items: [MediaItem]) {
        report(queue.enqueue(items: items))
    }

    func addToQueue(_ tag: Tag) {
        report(queue.enqueue(tag: tag))
    }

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
        LibraryLayout.dragIDs(for: item.id, selection: selection, order: order)
    }

    /// Plays `item` on its own: the queue becomes just this item.
    func playNow(_ item: MediaItem) {
        playback.playNow(item)
        didStartPlaying(item)
    }

    /// A Library Play button or Play now: with `item` in a multi-selection, the queue becomes the selection
    /// in the page's order and `item` plays; otherwise `item` alone.
    func play(fromPage item: MediaItem) {
        let chosen = selectionInPageOrder(around: item)
        guard chosen.count > 1 else { return playNow(item) }
        playback.play(chosen, startingAt: item)
        didStartPlaying(item)
    }

    /// The selection in the page's order when `item` is part of a multi-selection, else just `item`.
    func selectionInPageOrder(around item: MediaItem) -> [MediaItem] {
        selection.contains(item.id) && selection.count > 1 ? selectionInPageOrder : [item]
    }

    private var selectionInPageOrder: [MediaItem] {
        LibraryLayout.pageOrder(items(withIDs: Array(selection)), by: librarySort, groupedBy: pageGrouping)
    }

    private var pageGrouping: TagCategory? {
        guard pageRoute == .library, case .category(let id) = libraryGrouping else { return nil }
        return category(withID: id)
    }

    private func didStartPlaying(_ item: MediaItem) {
        playerHasFocus = playback.hasItem
        if item.kind == .video { showPlayingScreen() }
    }

    func jump(to item: MediaItem) {
        playback.jump(to: item)
        didStartPlaying(item)
    }

    func showPlayingScreen() {
        guard playback.hasItem else { return }
        playerHasFocus = true
        open(.playing)
    }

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
        let result = playback.place(dropped, before: anchor)
        // A reorder adds nothing and says nothing.
        if !result.added.isEmpty { report(result) }
        return true
    }

    func queueMenu(for item: MediaItem, isCurrent: Bool) -> [MenuItem] {
        var menu: [MenuItem] = [.action("Play", icon: .play) { self.jump(to: item) }]
        if !isCurrent {
            menu.append(.action("Play next", icon: .listStart) { self.playback.playNext(item) })
        }
        return menu + [
            .action("Show in Finder", icon: .folderOpen) { self.showInFinder([item]) },
            .separator,
            .action("Remove from queue", icon: .listMinus, destructive: true) { self.queue.remove(items: [item]) },
        ]
    }

    func playButton() {
        playback.togglePlayPause()
        playerHasFocus = playback.hasItem
        showPlayingVideo()
    }

    /// A video the user starts is shown, wherever they started it from.
    func showPlayingVideo() {
        if playback.isPlaying, playback.currentItem?.kind == .video { showPlayingScreen() }
    }

    // MARK: Subtitles

    /// The playing video has a subtitle file linked, even if the file is missing.
    var hasCaptions: Bool { playback.currentItem?.captionsPath != nil }

    var captionsMenu: [MenuItem] {
        guard hasCaptions else {
            return [.action("Add subtitles…", icon: .captions) { self.chooseCaptions(for: self.playback.currentItem) }]
        }
        let shows = playback.showsCaptions
        return [
            .option("Show subtitles", checked: shows) { self.setShowsCaptions(!shows) },
            .separator,
            .action("Replace subtitles…", icon: .captions) { self.chooseCaptions(for: self.playback.currentItem) },
            .action("Remove subtitles", icon: .x, destructive: true) { self.removeCaptions(from: self.playback.currentItem) },
        ]
    }

    func setShowsCaptions(_ shows: Bool) {
        playback.showsCaptions = shows
        defaults?.set(shows, forKey: Self.showsCaptionsKey)
    }

    /// The playing video's subtitles are linked and turned on, so their size can be changed.
    var canResizeCaptions: Bool { hasCaptions && playback.showsCaptions }

    private func resizeCaptions(to size: CaptionSize) {
        guard canResizeCaptions else { return }
        captionSize = size
        defaults?.set(size.percent, forKey: Self.captionSizeKey)
    }

    /// Opens the file dialog to link a subtitle file to a video.
    func chooseCaptions(for item: MediaItem?) {
        guard let item, item.kind == .video else { return }
        captionsTarget = item
        isChoosingCaptions = true
    }

    func addChosenCaptions(_ url: URL) {
        guard let item = captionsTarget else { return }
        captionsTarget = nil
        addCaptions(url, to: item)
    }

    /// Links the file and turns subtitles on, or says why it cannot be used.
    private func addCaptions(_ url: URL, to item: MediaItem) {
        // Removed from the library while the file dialog was open.
        guard item.modelContext != nil, !item.isDeleted else { return }
        do {
            try captions.link(url, to: item)
        } catch {
            showMessage(error.localizedDescription)
            return
        }
        setShowsCaptions(true)
        playback.captionsDidChange(for: item)
        // When a line shows at once, the subtitles say it themselves.
        if playback.captionText == nil || playback.currentItem?.id != item.id {
            showMessage("Added subtitles from “\(url.lastPathComponent)”")
        }
    }

    func removeCaptions(from item: MediaItem?) {
        guard let item else { return }
        captions.unlink(from: item)
        playback.captionsDidChange(for: item)
    }

    /// Files dropped on a video or its details: a subtitle file is linked to it, anything else is imported.
    /// With no video everything is imported.
    func dropFiles(_ urls: [URL], on item: MediaItem?) -> Bool {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return false }
        guard let item, item.kind == .video else {
            importMedia(from: files)
            return true
        }
        let drop = CaptionDrop(files)
        importMedia(from: drop.others)
        do {
            if let url = try drop.caption() { addCaptions(url, to: item) }
        } catch {
            showMessage(error.localizedDescription)
        }
        return true
    }

    // MARK: Shortcuts

    func perform(_ action: ShortcutAction) {
        switch action {
        case .playPause: playButton()
        case .rewind: playback.seek(by: -keyboard.skipInterval)
        case .fastForward: playback.seek(by: keyboard.skipInterval)
        case .nextItem: playback.next()
        case .previousItem: playback.previous()
        case .volumeUp: playback.adjustVolume(by: PlaybackController.volumeStep)
        case .volumeDown: playback.adjustVolume(by: -PlaybackController.volumeStep)
        case .mute: playback.toggleMute()
        case .showSubtitles: if hasCaptions { setShowsCaptions(!playback.showsCaptions) }
        case .largerSubtitles: resizeCaptions(to: captionSize.larger)
        case .smallerSubtitles: resizeCaptions(to: captionSize.smaller)
        case .addSelectionToQueue:
            let items = selectionInPageOrder
            if !items.isEmpty { addToQueue(items) }
        case .showQueue: toggleQueue()
        case .toggleTagPanel: toggleDetails()
        case .find: focusSearch()
        case .importMedia: isImporting = true
        }
    }

    func focusSearch() {
        fullScreen.exit()
        playerHasFocus = false
        searchFocusRequest += 1
    }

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

    func showMessage(_ text: String) {
        toastMessage = ToastMessage(text: text)
    }

    // MARK: Import

    /// Reads creation dates for items imported before they were recorded. Runs once per launch.
    func backfillDateCreated() async {
        guard !isUITesting else { return }
        await importer.backfillDateCreated(locator: BookmarkMediaLocator(store: store))
    }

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

    func cancelImport() {
        importTask?.cancel()
    }

    // MARK: Catalogue actions

    func delete(_ items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        picked.remove(ids)
        store.delete(items)
        queue.catalogueDidChange()
    }

    func delete(_ tag: Tag) {
        let left = (route, pageRoute)
        history.removeTag(tag.id)
        if pageRoute != left.1 { pageDidChange(from: left.0, page: left.1) }
        store.delete(tag)
    }

    /// Deletes the category and its tags; a page showing one of them is left first.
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
        showInFinder(paths: items.map(\.path))
    }

    func showInFinder(paths: [String]) {
        let urls = paths.map { URL(fileURLWithPath: $0) }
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
