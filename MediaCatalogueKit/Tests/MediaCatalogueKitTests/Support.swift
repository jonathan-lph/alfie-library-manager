import Foundation
import SwiftData
@testable import MediaCatalogueKit

/// An isolated in-memory catalogue. Holds the container so it outlives the test body.
@MainActor
struct TestCatalogue {
    let container: ModelContainer
    let store: CatalogueStore

    init() throws {
        container = try CatalogueContainer.make(inMemory: true)
        store = CatalogueStore(context: container.mainContext)
    }

    @discardableResult
    func addItem(_ title: String, kind: MediaKind = .audio, duration: TimeInterval = 60) -> MediaItem {
        store.addItem(title: title, kind: kind, duration: duration, path: "/media/\(title).\(kind == .audio ? "mp3" : "mp4")", bookmark: nil)
    }
}

@MainActor
final class FakeEngine: PlayerEngine {
    var onProgress: ((TimeInterval, TimeInterval) -> Void)?
    var onFinished: (() -> Void)?
    var onFailed: ((String) -> Void)?
    var volume: Float = 1

    private(set) var loaded: [URL] = []
    private(set) var isPlaying = false
    private(set) var seeks: [TimeInterval] = []
    private(set) var unloadCount = 0

    func load(_ url: URL) { loaded.append(url) }
    func play() { isPlaying = true }
    func pause() { isPlaying = false }
    func seek(to seconds: TimeInterval) { seeks.append(seconds) }
    func unload() {
        isPlaying = false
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
