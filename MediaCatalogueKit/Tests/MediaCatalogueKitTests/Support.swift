import Foundation
import SwiftData
@testable import MediaCatalogueKit

/// An isolated in-memory catalogue. Holds the container so it outlives the test body.
@MainActor
struct TestCatalogue {
    let container: ModelContainer
    let store: CatalogueStore
    /// Makes the store's reads or saves fail on demand.
    let faults: FaultyBackend
    /// Every error the store reported, in order.
    let errors = ErrorLog()

    init() throws {
        container = try CatalogueContainer.make(inMemory: true)
        faults = FaultyBackend(container.mainContext)
        store = CatalogueStore(context: container.mainContext, backend: faults)
        store.onError = { [errors] in errors.list.append($0) }
    }

    /// A tag in a "Misc" category, for tests where the category does not matter (every tag needs one).
    @discardableResult
    func tag(_ name: String) throws -> Tag {
        let misc = try store.categories().first { $0.name == "Misc" } ?? store.createCategory(named: "Misc")
        return try store.createTag(named: name, in: misc)
    }

    @discardableResult
    func addItem(_ title: String, kind: MediaKind = .audio, duration: TimeInterval = 60) -> MediaItem {
        store.addItem(title: title, kind: kind, duration: duration, path: "/media/\(title).\(kind == .audio ? "mp3" : "mp4")", bookmark: nil)
    }
}

@MainActor
final class ErrorLog {
    var list: [CatalogueError] = []
}

/// Passes through to the context unless told to fail, as a full disk or a damaged store would.
@MainActor
final class FaultyBackend: StoreBackend {
    struct Failure: LocalizedError {
        var errorDescription: String? { "simulated failure" }
    }

    let context: ModelContext
    var failsReads = false
    var failsSaves = false

    init(_ context: ModelContext) { self.context = context }

    func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        if failsReads { throw Failure() }
        return try context.fetch(descriptor)
    }

    func fetchCount<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> Int {
        if failsReads { throw Failure() }
        return try context.fetchCount(descriptor)
    }

    private(set) var saveCount = 0

    func save() throws {
        saveCount += 1
        if failsSaves { throw Failure() }
        try context.save()
    }
}

@MainActor
final class FakeEngine: PlayerEngine {
    var onProgress: ((TimeInterval, TimeInterval) -> Void)?
    var onFinished: (() -> Void)?
    var onFailed: ((String) -> Void)?
    var onBoundary: ((TimeInterval) -> Void)?
    var volume: Float = 1
    var hidesEmbeddedCaptions = false

    private(set) var boundaries: [TimeInterval] = []
    private(set) var loaded: [URL] = []
    private(set) var isPlaying = false
    private(set) var seeks: [TimeInterval] = []
    private(set) var unloadCount = 0

    func setBoundaries(_ times: [TimeInterval]) { boundaries = times }
    func load(_ url: URL) {
        loaded.append(url)
        boundaries = []
        hidesEmbeddedCaptions = false
    }
    func play() { isPlaying = true }
    func pause() { isPlaying = false }
    func seek(to seconds: TimeInterval) { seeks.append(seconds) }
    func unload() {
        isPlaying = false
        boundaries = []
        unloadCount += 1
    }

    func finishItem() { onFinished?() }
    func progress(to time: TimeInterval, of duration: TimeInterval) { onProgress?(time, duration) }
}

@MainActor
final class FakeLocator: MediaLocator {
    var missingTitles: Set<String> = []
    private(set) var opened: [URL] = []
    private(set) var closed: [URL] = []

    func open(_ item: MediaItem) throws -> URL {
        guard !missingTitles.contains(item.title) else { throw MediaAccessError.missing(item.title) }
        let url = URL(fileURLWithPath: item.path)
        opened.append(url)
        return url
    }

    func close(_ url: URL) { closed.append(url) }
}

@MainActor
final class FakeCaptions: CaptionLoading {
    var tracks: [String: CaptionTrack] = [:]
    var missingTitles: Set<String> = []

    func track(for item: MediaItem) throws -> CaptionTrack? {
        guard !missingTitles.contains(item.title) else { throw CaptionError.missing("\(item.title).srt") }
        return tracks[item.title]
    }
}

struct FakeMetadataReader: MediaMetadataReading {
    var metadata = MediaMetadata(title: nil, duration: 42)
    func metadata(for url: URL) async -> MediaMetadata { metadata }
}

struct NoBookmarks: BookmarkCreating {
    func bookmark(for url: URL) -> Data? { nil }
}

/// A scratch folder removed when the value is deallocated.
final class TempFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MediaCatalogueKitTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func file(_ relativePath: String, contents: Data = Data([0])) throws -> URL {
        let file = url.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: file)
        return file
    }
}

/// Deterministic generator so shuffle tests are repeatable.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}
