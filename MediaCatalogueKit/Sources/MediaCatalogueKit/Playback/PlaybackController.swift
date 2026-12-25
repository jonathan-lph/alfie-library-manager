import Foundation
import Observation

/// The thing that actually makes sound and pictures. `AVPlayerEngine` in the app, a fake in tests.
@MainActor
public protocol PlayerEngine: AnyObject {
    /// Current time and total duration, in seconds.
    var onProgress: ((TimeInterval, TimeInterval) -> Void)? { get set }
    var onFinished: (() -> Void)? { get set }
    var onFailed: ((String) -> Void)? { get set }
    /// Playback reached one of the times given to `setBoundaries`, with the time it is at. Not called by a seek.
    var onBoundary: ((TimeInterval) -> Void)? { get set }
    var volume: Float { get set }
    /// Turns off subtitles embedded in the loaded file. Each `load` starts with them allowed.
    var hidesEmbeddedCaptions: Bool { get set }

    /// Replaces the times `onBoundary` is called at. `load` and `unload` clear them.
    func setBoundaries(_ times: [TimeInterval])
    func load(_ url: URL)
    func play()
    func pause()
    func seek(to seconds: TimeInterval)
    func unload()
}

public enum MediaAccessError: LocalizedError, Equatable {
    case missing(String)

    public var errorDescription: String? {
        switch self {
        case .missing(let title):
            return "“\(title)” could not be found. The file may have been moved, renamed or deleted."
        }
    }
}

/// Turns a catalogue record into a readable file URL.
@MainActor
public protocol MediaLocator: AnyObject {
    func open(_ item: MediaItem) throws -> URL
    func close(_ url: URL)
}

/// Turns bookmark data back into a URL, saying whether the bookmark should be made again.
public protocol BookmarkResolving: Sendable {
    func resolve(_ bookmark: Data) -> (url: URL, isStale: Bool)?
}

/// Resolves security-scoped bookmarks, falling back to plain ones.
public struct FileBookmarkResolver: BookmarkResolving {
    public init() {}

    public func resolve(_ bookmark: Data) -> (url: URL, isStale: Bool)? {
        for options in [URL.BookmarkResolutionOptions.withSecurityScope, []] {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: options, relativeTo: nil,
                                  bookmarkDataIsStale: &stale) {
                return (url, stale)
            }
        }
        return nil
    }
}

/// Finds a linked file from its bookmark, or its last known path without one.
struct LinkedFileOpener {
    let resolver: any BookmarkResolving
    let bookmarks: any BookmarkCreating

    struct Opened {
        let url: URL
        /// Access was started and must be stopped.
        let isScoped: Bool
        /// The bookmark made again because the old one was stale.
        let renewedBookmark: Data?
    }

    /// `nil` if the file cannot be read.
    func open(path: String, bookmark: Data?) -> Opened? {
        let resolved = bookmark.flatMap(resolver.resolve)
        let url = resolved?.url ?? URL(fileURLWithPath: path)
        let scoped = url.startAccessingSecurityScopedResource()
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            if scoped { url.stopAccessingSecurityScopedResource() }
            return nil
        }
        // Made while access is held, so a security-scoped bookmark can be created.
        let renewed = resolved?.isStale == true ? bookmarks.bookmark(for: url) : nil
        return Opened(url: url, isScoped: scoped, renewedBookmark: renewed)
    }
}

/// Resolves the record's bookmark and holds security-scoped access while the file is in use.
///
/// A bookmark that resolves but is stale (the file moved, or its volume changed) keeps working for a while
/// and can then stop, so it is made again from the resolved URL. A new path or bookmark is saved through
/// the store.
@MainActor
public final class BookmarkMediaLocator: MediaLocator {
    private let store: CatalogueStore
    private let opener: LinkedFileOpener
    private var scopedAccess: [URL: Int] = [:]

    public init(
        store: CatalogueStore,
        resolver: any BookmarkResolving = FileBookmarkResolver(),
        bookmarks: any BookmarkCreating = FileBookmarks()
    ) {
        self.store = store
        opener = LinkedFileOpener(resolver: resolver, bookmarks: bookmarks)
    }

    public func open(_ item: MediaItem) throws -> URL {
        guard let file = opener.open(path: item.path, bookmark: item.bookmark) else {
            throw MediaAccessError.missing(item.title)
        }
        if file.isScoped { scopedAccess[file.url, default: 0] += 1 }
        if item.path != file.url.path || file.renewedBookmark != nil {
            store.relink(item, to: file.url.path, bookmark: file.renewedBookmark)
        }
        return file.url
    }

    public func close(_ url: URL) {
        guard let count = scopedAccess[url] else { return }
        url.stopAccessingSecurityScopedResource()
        scopedAccess[url] = count > 1 ? count - 1 : nil
    }

}

/// Now-playing state and transport. Plays the queue (`QueueService`) and follows its edits.
///
/// Every queued item remembers where it was stopped (its resume marker); starting it again resumes there.
/// An item that plays to its end is reset to the start. When the last item ends, playback stops and the
/// queue is left as it is.
@MainActor
@Observable
public final class PlaybackController {
    /// Play-order cursor over the queue's item IDs.
    public private(set) var cursor = PlaybackQueue()
    public private(set) var currentItem: MediaItem?
    public private(set) var isPlaying = false
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var volume: Float = 1
    public private(set) var isMuted = false
    public private(set) var isShuffled = false
    public private(set) var repeatMode: RepeatMode = .off
    /// The subtitles to show now: `nil` between cues, while hidden, and when the item has none.
    public private(set) var captionText: String?
    /// Whether linked subtitles show, for every video.
    public var showsCaptions = true {
        didSet { if showsCaptions != oldValue { captionsShownDidChange() } }
    }
    /// The most recent playback problem, for the UI to show and clear.
    public var errorMessage: String?

    @ObservationIgnored public let queue: QueueService
    @ObservationIgnored private let engine: any PlayerEngine
    @ObservationIgnored private let locator: any MediaLocator
    @ObservationIgnored private let captions: (any CaptionLoading)?
    @ObservationIgnored private var captionTrack: CaptionTrack?
    @ObservationIgnored private var openURL: URL?
    @ObservationIgnored private var isReplacing = false
    /// Items that failed one after another with nothing played in between.
    @ObservationIgnored private var failuresInARow = 0

    /// Pressing "previous" later than this into an item restarts it instead of going back.
    public static let restartThreshold: TimeInterval = 3
    /// A resume marker this close to the end counts as finished, so the item starts over.
    public static let resumeTailMargin: TimeInterval = 1
    public static let volumeStep: Float = 0.1
    /// The player's clock can read a hair before the cue time it has just reached.
    static let captionTolerance: TimeInterval = 0.005

    public init(
        engine: any PlayerEngine, locator: any MediaLocator, queue: QueueService,
        captions: (any CaptionLoading)? = nil
    ) {
        self.engine = engine
        self.locator = locator
        self.captions = captions
        self.queue = queue
        self.volume = engine.volume
        cursor = PlaybackQueue(ids: queue.itemIDs)
        cursor.deselect()
        engine.onProgress = { [weak self] time, duration in
            guard let self else { return }
            if time > self.currentTime { self.failuresInARow = 0 }
            self.currentTime = time
            if duration > 0 { self.duration = duration }
            self.updateCaptionText(at: time)
        }
        engine.onBoundary = { [weak self] time in
            self?.updateCaptionText(at: time)
        }
        engine.onFinished = { [weak self] in
            self?.itemEnded(userInitiated: false)
        }
        engine.onFailed = { [weak self] message in
            self?.itemFailed(message)
        }
        queue.onChange = { [weak self] ids in
            self?.queueDidChange(ids: ids)
        }
    }

    /// Something is loaded (playing or paused).
    public var hasItem: Bool { currentItem != nil }

    // MARK: Starting

    /// Resumes, or starts the queue at its current item (or the first; a random one when shuffled).
    public func play() {
        if hasItem {
            if !isPlaying { resume() }
            return
        }
        let ids = queue.itemIDs
        guard !ids.isEmpty else { return }
        cursor.sync(ids: ids)
        let start = queue.currentItemID.flatMap { ids.contains($0) ? $0 : nil }
            ?? (isShuffled ? cursor.order.first : ids.first)
        guard let start, cursor.select(start) else { return }
        startCurrent(autoplay: true)
    }

    /// Plays `item` now, as the whole queue: the queue is replaced by it.
    public func playNow(_ item: MediaItem) {
        play([item], startingAt: item)
    }

    /// Replaces the queue with `items` (in their order) and starts `start`, which should be one of them.
    /// Shuffled, `start` plays first and the rest follow in random order.
    public func play(_ items: [MediaItem], startingAt start: MediaItem) {
        let items = items.contains { $0.id == start.id } ? items : items + [start]
        failuresInARow = 0
        rememberPosition()
        // The queue's change would move playback along the old order; the new order is set here instead.
        isReplacing = true
        queue.replace(with: items)
        isReplacing = false
        cursor.replace(ids: queue.itemIDs, startAt: start.id)
        startCurrent(autoplay: true)
    }

    /// The queue in play order: its own order, or the shuffled one while shuffled.
    public var playOrder: [UUID] { cursor.order }

    /// Moves `item` to just after the current item in play order (to the top when nothing is current).
    /// Shuffled, only the shuffled order changes.
    public func playNext(_ item: MediaItem) {
        guard isShuffled else {
            queue.playNext(item)
            return
        }
        guard item.id != cursor.current, item.id != cursor.upNext else { return }
        cursor.move([item.id], before: cursor.upNext)
    }

    /// Puts `items` together just before `anchor` in play order (at the end when `anchor` is nil), adding
    /// those not queued. Unshuffled this is the queue's order; shuffled, items not queued are also added to
    /// the end of the queue's order, which otherwise stays as it is.
    @discardableResult
    public func place(_ items: [MediaItem], before anchor: MediaItem?) -> AddResult {
        guard isShuffled else {
            let queued = queue.itemIDs
            let offset = anchor.flatMap { queued.firstIndex(of: $0.id) } ?? queued.count
            return queue.place(items, at: offset)
        }
        let result = queue.enqueue(items: items)
        cursor.move(items.map(\.id), before: anchor?.id)
        return result
    }

    /// Starts a queued item (at its resume marker). Does nothing if it is not queued.
    public func jump(to item: MediaItem) {
        guard queue.contains(item) else { return }
        failuresInARow = 0
        rememberPosition()
        cursor.sync(ids: queue.itemIDs)
        guard cursor.select(item.id) else { return }
        startCurrent(autoplay: true)
    }

    // MARK: Transport

    public func togglePlayPause() {
        if !hasItem {
            play()
        } else if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    public func pause() {
        guard hasItem, isPlaying else { return }
        engine.pause()
        isPlaying = false
        rememberPosition()
    }

    public func next() {
        guard hasItem else { return }
        itemEnded(userInitiated: true)
    }

    public func previous() {
        guard let item = currentItem else { return }
        if currentTime > Self.restartThreshold {
            seek(to: 0)
            return
        }
        rememberPosition()
        if cursor.goBack() == item.id {
            seek(to: 0)
        } else {
            startCurrent(autoplay: isPlaying)
        }
    }

    public func seek(to seconds: TimeInterval) {
        guard hasItem else { return }
        let target = min(max(seconds, 0), max(duration, 0))
        engine.seek(to: target)
        currentTime = target
        updateCaptionText(at: target)
    }

    /// Relative seek (rewind with a negative interval). Clamped to the item; never changes item.
    public func seek(by seconds: TimeInterval) {
        guard hasItem else { return }
        seek(to: currentTime + seconds)
    }

    /// Unloads the item, keeping its resume marker and the queue's current item.
    public func stop() {
        rememberPosition()
        unload()
    }

    public func setVolume(_ value: Float) {
        volume = min(max(value, 0), 1)
        isMuted = false
        engine.volume = volume
    }

    public func adjustVolume(by delta: Float) {
        setVolume(volume + delta)
    }

    public func toggleMute() {
        isMuted.toggle()
        engine.volume = isMuted ? 0 : volume
    }

    public func toggleShuffle() {
        isShuffled.toggle()
        cursor.setShuffled(isShuffled)
    }

    public func cycleRepeatMode() {
        let modes = RepeatMode.allCases
        repeatMode = modes[(modes.firstIndex(of: repeatMode)! + 1) % modes.count]
        cursor.repeatMode = repeatMode
    }

    /// Stores the current item's position as its resume marker.
    public func rememberPosition() {
        guard let item = currentItem else { return }
        queue.setResumePosition(currentTime, for: item.id)
    }

    /// Stores the position each time `name` is posted (on the main thread). The app passes the notification sent
    /// as it quits: playing on until then, nothing else would store it.
    public func rememberPosition(on name: Notification.Name, from center: NotificationCenter = .default) {
        center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.rememberPosition() }
        }
    }

    // MARK: Subtitles

    /// Call after `item`'s subtitle link changed, so they show, change or go at once if it is playing.
    public func captionsDidChange(for item: MediaItem) {
        guard item.id == currentItem?.id else { return }
        loadCaptions(for: item)
    }

    /// A subtitle file that cannot be read is reported, and the video plays without it.
    private func loadCaptions(for item: MediaItem) {
        captionTrack = nil
        do {
            captionTrack = try captions?.track(for: item)
        } catch {
            errorMessage = error.localizedDescription
        }
        // Also while hidden: hiding the linked subtitles should not bring up the file's own.
        engine.hidesEmbeddedCaptions = captionTrack != nil
        captionsShownDidChange()
    }

    private func captionsShownDidChange() {
        engine.setBoundaries(showsCaptions ? captionTrack?.boundaries ?? [] : [])
        updateCaptionText(at: currentTime)
    }

    private func updateCaptionText(at time: TimeInterval) {
        let text = showsCaptions ? captionTrack?.text(at: time + Self.captionTolerance) : nil
        // Set only when it changes: views redraw on every set.
        if captionText != text { captionText = text }
    }

    // MARK: Following the queue

    /// Re-syncs the play order after a queue edit. The current item keeps playing; if it was removed, the
    /// following item takes over (keeping play/pause), or playback stops.
    public func queueDidChange(ids: [UUID]) {
        guard !isReplacing else { return }
        let loadedID = currentItem?.id
        cursor.sync(ids: ids)
        guard let loadedID, cursor.current != loadedID else { return }
        if cursor.current != nil {
            startCurrent(autoplay: isPlaying)
        } else {
            unload()
        }
    }

    // MARK: Private

    private func resume() {
        engine.play()
        isPlaying = true
    }

    private func itemEnded(userInitiated: Bool) {
        if let item = currentItem {
            queue.setResumePosition(userInitiated ? currentTime : 0, for: item.id)
        }
        if cursor.advance(userInitiated: userInitiated) != nil {
            startCurrent(autoplay: !userInitiated || isPlaying)
        } else {
            finishQueue()
        }
    }

    /// The item could not be played: says so and moves on, still playing or still paused. Once every item has
    /// failed in a row playback stops, or repeat-all would try them for ever.
    private func itemFailed(_ message: String) {
        errorMessage = message
        rememberPosition()
        failuresInARow += 1
        if failuresInARow < cursor.count, cursor.advance(userInitiated: true) != nil {
            startCurrent(autoplay: isPlaying)
        } else {
            finishQueue()
        }
    }

    /// The end of the queue: nothing is current any more, the queue itself is untouched.
    private func finishQueue() {
        queue.currentItemID = nil
        cursor.deselect()
        unload()
    }

    /// Loads the cursor's current item at its resume marker, skipping items whose files cannot be opened.
    private func startCurrent(autoplay: Bool) {
        var attempts = 0
        while let id = cursor.current, attempts < cursor.count {
            attempts += 1
            if let item = queue.item(withID: id) {
                do {
                    let url = try locator.open(item)
                    closeOpenURL()
                    openURL = url
                    currentItem = item
                    duration = item.duration
                    currentTime = 0
                    queue.currentItemID = id
                    engine.load(url)
                    let marker = queue.resumePosition(for: id)
                    if marker > 0, duration <= 0 || marker < duration - Self.resumeTailMargin {
                        engine.seek(to: marker)
                        currentTime = marker
                    }
                    loadCaptions(for: item)
                    if autoplay { engine.play() }
                    isPlaying = autoplay
                    return
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            if cursor.advance(userInitiated: true) == nil { break }
        }
        finishQueue()
    }

    private func unload() {
        engine.unload()
        closeOpenURL()
        captionTrack = nil
        captionText = nil
        currentItem = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        failuresInARow = 0
    }

    private func closeOpenURL() {
        if let openURL {
            locator.close(openURL)
        }
        openURL = nil
    }
}
