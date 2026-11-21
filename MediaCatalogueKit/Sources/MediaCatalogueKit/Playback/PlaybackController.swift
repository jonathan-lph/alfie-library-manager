import Foundation
import Observation

/// The thing that actually makes sound and pictures. `AVPlayerEngine` in the app, a fake in tests.
@MainActor
public protocol PlayerEngine: AnyObject {
    /// Current time and total duration, in seconds.
    var onProgress: ((TimeInterval, TimeInterval) -> Void)? { get set }
    var onFinished: (() -> Void)? { get set }
    var onFailed: ((String) -> Void)? { get set }
    var volume: Float { get set }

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

/// Resolves the record's bookmark and holds security-scoped access while the file is in use.
@MainActor
public final class BookmarkMediaLocator: MediaLocator {
    private var scopedAccess: [URL: Int] = [:]

    public init() {}

    public func open(_ item: MediaItem) throws -> URL {
        let url = resolve(item)
        let scoped = url.startAccessingSecurityScopedResource()
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            if scoped { url.stopAccessingSecurityScopedResource() }
            throw MediaAccessError.missing(item.title)
        }
        if scoped { scopedAccess[url, default: 0] += 1 }
        if item.path != url.path { item.path = url.path }
        return url
    }

    public func close(_ url: URL) {
        guard let count = scopedAccess[url] else { return }
        url.stopAccessingSecurityScopedResource()
        scopedAccess[url] = count > 1 ? count - 1 : nil
    }

    private func resolve(_ item: MediaItem) -> URL {
        guard let bookmark = item.bookmark else { return URL(fileURLWithPath: item.path) }
        var stale = false
        for options in [URL.BookmarkResolutionOptions.withSecurityScope, []] {
            if let url = try? URL(
                resolvingBookmarkData: bookmark,
                options: options,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) {
                return url
            }
        }
        return URL(fileURLWithPath: item.path)
    }
}

/// Now-playing state and transport. Owns the queue and drives the engine.
@MainActor
@Observable
public final class PlaybackController {
    public private(set) var queue = PlaybackQueue()
    public private(set) var currentItem: MediaItem?
    public private(set) var isPlaying = false
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var volume: Float = 1
    public private(set) var isShuffled = false
    public private(set) var repeatMode: RepeatMode = .off
    /// The most recent playback problem, for the UI to show and clear.
    public var errorMessage: String?

    @ObservationIgnored private let engine: any PlayerEngine
    @ObservationIgnored private let locator: any MediaLocator
    @ObservationIgnored private var itemsByID: [UUID: MediaItem] = [:]
    @ObservationIgnored private var openURL: URL?

    /// Pressing "previous" later than this into an item restarts it instead of going back.
    public static let restartThreshold: TimeInterval = 3

    public init(engine: any PlayerEngine, locator: any MediaLocator) {
        self.engine = engine
        self.locator = locator
        self.volume = engine.volume
        engine.onProgress = { [weak self] time, duration in
            guard let self else { return }
            self.currentTime = time
            if duration > 0 { self.duration = duration }
        }
        engine.onFinished = { [weak self] in
            self?.itemEnded(userInitiated: false)
        }
        engine.onFailed = { [weak self] message in
            guard let self else { return }
            self.errorMessage = message
            self.itemEnded(userInitiated: true)
        }
    }

    public var hasItem: Bool { currentItem != nil }

    // MARK: Starting

    /// Queues `items` in order and starts at `startAt` (or the first item).
    public func play(_ items: [MediaItem], startAt: MediaItem? = nil) {
        guard !items.isEmpty else { return }
        itemsByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // With shuffle on and no explicit start, begin on a random item.
        let start = startAt ?? (isShuffled ? items.randomElement() : nil)
        queue = PlaybackQueue(ids: items.map(\.id), startAt: start?.id, repeatMode: repeatMode)
        if isShuffled {
            queue.setShuffled(true)
        }
        startCurrent()
    }

    // MARK: Transport

    public func togglePlayPause() {
        guard hasItem else { return }
        if isPlaying {
            engine.pause()
        } else {
            engine.play()
        }
        isPlaying.toggle()
    }

    public func next() {
        guard hasItem else { return }
        itemEnded(userInitiated: true)
    }

    public func previous() {
        guard hasItem else { return }
        if currentTime > Self.restartThreshold {
            seek(to: 0)
        } else {
            queue.goBack()
            startCurrent()
        }
    }

    public func seek(to seconds: TimeInterval) {
        guard hasItem else { return }
        let target = min(max(seconds, 0), max(duration, 0))
        engine.seek(to: target)
        currentTime = target
    }

    public func stop() {
        engine.unload()
        closeOpenURL()
        queue = PlaybackQueue(repeatMode: repeatMode)
        itemsByID = [:]
        currentItem = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    public func setVolume(_ value: Float) {
        volume = min(max(value, 0), 1)
        engine.volume = volume
    }

    public func toggleShuffle() {
        isShuffled.toggle()
        queue.setShuffled(isShuffled)
    }

    public func cycleRepeatMode() {
        let modes = RepeatMode.allCases
        repeatMode = modes[(modes.firstIndex(of: repeatMode)! + 1) % modes.count]
        queue.repeatMode = repeatMode
    }

    /// Call when items leave the catalogue so they stop playing and leave the queue.
    public func remove(itemIDs: Set<UUID>) {
        let wasCurrent = currentItem.map { itemIDs.contains($0.id) } ?? false
        for id in itemIDs {
            queue.remove(id)
            itemsByID[id] = nil
        }
        guard wasCurrent else { return }
        if queue.current != nil {
            startCurrent()
        } else {
            stop()
        }
    }

    // MARK: Private

    private func itemEnded(userInitiated: Bool) {
        if queue.advance(userInitiated: userInitiated) != nil {
            startCurrent()
        } else {
            stop()
        }
    }

    /// Plays the queue's current item, skipping over items whose files cannot be opened.
    private func startCurrent() {
        var attempts = 0
        while let id = queue.current, attempts < queue.count {
            attempts += 1
            if let item = itemsByID[id] {
                do {
                    let url = try locator.open(item)
                    closeOpenURL()
                    openURL = url
                    currentItem = item
                    currentTime = 0
                    duration = item.duration
                    engine.load(url)
                    engine.play()
                    isPlaying = true
                    return
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            if queue.advance(userInitiated: true) == nil { break }
        }
        stop()
    }

    private func closeOpenURL() {
        if let openURL {
            locator.close(openURL)
        }
        openURL = nil
    }
}
