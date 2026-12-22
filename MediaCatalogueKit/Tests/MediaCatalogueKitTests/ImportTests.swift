import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct MediaImporterTests {
    let catalogue: TestCatalogue
    let folder: TempFolder

    init() throws {
        catalogue = try TestCatalogue()
        folder = try TempFolder()
    }

    private func importer(reader: any MediaMetadataReading = FakeMetadataReader()) -> MediaImporter {
        MediaImporter(store: catalogue.store, metadataReader: reader, bookmarks: NoBookmarks())
    }

    @Test func importsFilesAsLinksWithKindTitleAndDuration() async throws {
        let song = try folder.file("Night Drive.mp3")
        let clip = try folder.file("Holiday.mov")

        let summary = await importer().importMedia(from: [song, clip])

        #expect(summary == ImportSummary(imported: 2))
        let items = catalogue.store.items()
        #expect(items.map(\.title) == ["Holiday", "Night Drive"])
        #expect(items.map(\.kind) == [.video, .audio])
        #expect(items.map(\.duration) == [42, 42])
        #expect(items[1].path == song.standardizedFileURL.path)
        #expect(FileManager.default.fileExists(atPath: song.path), "the original file must stay in place")
    }

    @Test func embeddedTitleWinsOverTheFileName() async throws {
        let song = try folder.file("track01.mp3")
        let reader = FakeMetadataReader(metadata: MediaMetadata(title: "Blue in Green", duration: 337))

        await importer(reader: reader).importMedia(from: [song])

        #expect(catalogue.store.items().map(\.title) == ["Blue in Green"])
    }

    @Test func foldersAreScannedRecursivelyAndNonMediaIsCounted() async throws {
        try folder.file("a.mp3")
        try folder.file("sub/b.m4a")
        try folder.file("sub/deeper/c.mp4")
        try folder.file("sub/cover.jpg")
        try folder.file("notes.txt")

        let summary = await importer().importMedia(from: [folder.url])

        #expect(summary == ImportSummary(imported: 3, duplicates: 0, unsupported: 2))
        #expect(catalogue.store.items().map(\.title) == ["a", "b", "c"])
    }

    @Test func importingTheSameFileTwiceDoesNotDuplicateIt() async throws {
        let song = try folder.file("a.mp3")

        await importer().importMedia(from: [song])
        let second = await importer().importMedia(from: [song, folder.url])

        #expect(second == ImportSummary(imported: 0, duplicates: 2))
        #expect(catalogue.store.items().count == 1)
    }

    @Test func missingPathsAreIgnored() async throws {
        let summary = await importer().importMedia(from: [folder.url.appendingPathComponent("nope.mp3")])
        #expect(summary == ImportSummary())
    }

    @Test func theSameFileTwiceInOneImportIsAddedOnce() async throws {
        let song = try folder.file("a.mp3")

        let summary = await importer().importMedia(from: [song, folder.url])

        #expect(summary == ImportSummary(imported: 1, duplicates: 1))
        #expect(catalogue.store.items().count == 1)
    }

    @Test func progressCountsEveryFileFoundFromZeroToTheTotal() async throws {
        try folder.file("a.mp3")
        try folder.file("b.mp3")
        try folder.file("notes.txt")
        var reports: [ImportProgress] = []

        await importer().importMedia(from: [folder.url]) { reports.append($0) }

        #expect(reports.map(\.done) == [0, 1, 2, 3])
        #expect(reports.allSatisfy { $0.total == 3 })
        #expect(reports.last?.fraction == 1)
    }

    @Test func importedItemsAreSavedInBatchesAndAtTheEnd() async throws {
        for index in 0..<(MediaImporter.batchSize + 3) {
            try folder.file(String(format: "%03d.mp3", index))
        }
        let savesBefore = catalogue.faults.saveCount

        let summary = await importer().importMedia(from: [folder.url])

        #expect(summary.imported == MediaImporter.batchSize + 3)
        #expect(catalogue.faults.saveCount - savesBefore == 2)
        #expect(!catalogue.container.mainContext.hasChanges)
    }

    @Test func cancellingKeepsWhatWasImportedAndSaysItStopped() async throws {
        for name in ["a", "b", "c", "d"] {
            try folder.file("\(name).mp3")
        }
        let reader = CancellingReader(after: 2)
        let importer = MediaImporter(store: catalogue.store, metadataReader: reader, bookmarks: NoBookmarks())

        let summary = await Task { await importer.importMedia(from: [folder.url]) }.value

        #expect(summary == ImportSummary(imported: 2, cancelled: true))
        #expect(summary.message == "Import stopped. Imported 2 items")
        #expect(catalogue.store.items().map(\.title) == ["a", "b"])
        #expect(!catalogue.container.mainContext.hasChanges, "what was imported is saved")
    }

    @Test func mediaThatCannotBePlayedIsCountedAndNotImported() async throws {
        let clip = try folder.file("clip.mkv")
        let reader = FakeMetadataReader(metadata: MediaMetadata(isPlayable: false))

        let summary = await importer(reader: reader).importMedia(from: [clip])

        #expect(summary == ImportSummary(unsupported: 1))
        #expect(catalogue.store.items().isEmpty)
    }

    @Test func summaryMessageReadsNaturally() {
        #expect(ImportSummary(imported: 1).message == "Imported 1 item")
        #expect(ImportSummary(imported: 3, duplicates: 2, unsupported: 1).message
            == "Imported 3 items, 2 already in the catalogue, 1 not playable media")
    }

    // MARK: Real AVFoundation and bookmarks

    @Test func realMetadataReaderMeasuresAGeneratedWAV() async throws {
        let wav = try folder.file("tone.wav", contents: SilentWAV.data(seconds: 2))

        let metadata = await AVMetadataReader().metadata(for: wav)

        #expect(abs(metadata.duration - 2) < 0.05)
        #expect(metadata.title == nil)
        #expect(metadata.thumbnail == nil, "plain audio has no artwork, so the UI shows a generic thumbnail")
    }

    @Test func realMetadataReaderTellsPlayableFilesFromOthers() async throws {
        let wav = try folder.file("tone.wav", contents: SilentWAV.data(seconds: 1))
        let broken = try folder.file("broken.mp4", contents: Data("not a video".utf8))

        #expect(await AVMetadataReader().metadata(for: wav).isPlayable)
        #expect(await !AVMetadataReader().metadata(for: broken).isPlayable)
    }

    @Test func realMetadataReaderMakesAThumbnailForVideo() async throws {
        let video = folder.url.appendingPathComponent("clip.mp4")
        try await TestVideo.write(to: video, seconds: 2)

        let metadata = await AVMetadataReader().metadata(for: video)

        #expect(abs(metadata.duration - 2) < 0.2)
        let thumbnail = try #require(metadata.thumbnail)
        #expect(thumbnail.starts(with: [0xFF, 0xD8]), "thumbnail should be JPEG data")
    }

    @Test func thumbnailIsStoredWithTheImportedItem() async throws {
        let clip = try folder.file("clip.mp4")
        let poster = Data([0xFF, 0xD8, 0xFF])
        let reader = FakeMetadataReader(metadata: MediaMetadata(title: nil, duration: 5, thumbnail: poster))

        await importer(reader: reader).importMedia(from: [clip])

        #expect(catalogue.store.items().first?.thumbnail == poster)
    }

    @Test func bookmarkedItemIsFoundAgainAfterTheFileIsRenamed() async throws {
        let wav = try folder.file("before.wav", contents: SilentWAV.data(seconds: 1))
        let importer = MediaImporter(store: catalogue.store, metadataReader: FakeMetadataReader(), bookmarks: FileBookmarks())
        await importer.importMedia(from: [wav])
        let item = try #require(catalogue.store.items().first)
        #expect(item.bookmark != nil)

        let moved = folder.url.appendingPathComponent("after.wav")
        try FileManager.default.moveItem(at: wav, to: moved)

        let locator = BookmarkMediaLocator(store: catalogue.store)
        let url = try locator.open(item)
        locator.close(url)
        #expect(url.lastPathComponent == "after.wav")
        #expect(item.path.hasSuffix("after.wav"))
    }

    @Test func locatorReportsADeletedFile() async throws {
        let wav = try folder.file("gone.wav", contents: SilentWAV.data(seconds: 1))
        let importer = MediaImporter(store: catalogue.store, metadataReader: FakeMetadataReader(), bookmarks: FileBookmarks())
        await importer.importMedia(from: [wav])
        let item = try #require(catalogue.store.items().first)
        try FileManager.default.removeItem(at: wav)

        #expect(throws: MediaAccessError.missing("gone")) {
            _ = try BookmarkMediaLocator(store: catalogue.store).open(item)
        }
    }
}

/// Reads like `FakeMetadataReader`, and cancels the importing task once it has read `limit` files.
final class CancellingReader: MediaMetadataReading, @unchecked Sendable {
    private let limit: Int
    private var reads = 0

    init(after limit: Int) { self.limit = limit }

    func metadata(for url: URL) async -> MediaMetadata {
        reads += 1
        if reads == limit { withUnsafeCurrentTask { $0?.cancel() } }
        return MediaMetadata(duration: 42)
    }
}

@MainActor
@Suite struct BookmarkRefreshTests {
    let catalogue: TestCatalogue
    let folder: TempFolder

    init() throws {
        catalogue = try TestCatalogue()
        folder = try TempFolder()
    }

    struct FakeResolver: BookmarkResolving {
        let url: URL
        let isStale: Bool
        func resolve(_ bookmark: Data) -> (url: URL, isStale: Bool)? { (url, isStale) }
    }

    struct FixedBookmarks: BookmarkCreating {
        let data: Data?
        func bookmark(for url: URL) -> Data? { data }
    }

    private func linkedItem() -> MediaItem {
        catalogue.store.addItem(title: "Song", kind: .audio, duration: 1, path: "/old/Song.wav", bookmark: Data("old".utf8))
    }

    @Test func aStaleBookmarkIsMadeAgainAndSavedWithTheNewPath() throws {
        let moved = try folder.file("Song.wav")
        let item = linkedItem()
        let locator = BookmarkMediaLocator(
            store: catalogue.store, resolver: FakeResolver(url: moved, isStale: true),
            bookmarks: FixedBookmarks(data: Data("new".utf8))
        )
        let savesBefore = catalogue.faults.saveCount

        let url = try locator.open(item)

        #expect(url == moved)
        #expect(item.bookmark == Data("new".utf8))
        #expect(item.path == moved.path)
        #expect(catalogue.faults.saveCount == savesBefore + 1)
        #expect(!catalogue.container.mainContext.hasChanges)
    }

    @Test func aFreshBookmarkIsKeptAndOnlyAMovedPathIsSaved() throws {
        let moved = try folder.file("Song.wav")
        let item = linkedItem()
        let locator = BookmarkMediaLocator(
            store: catalogue.store, resolver: FakeResolver(url: moved, isStale: false),
            bookmarks: FixedBookmarks(data: Data("new".utf8))
        )

        _ = try locator.open(item)

        #expect(item.bookmark == Data("old".utf8))
        #expect(item.path == moved.path)
        #expect(!catalogue.container.mainContext.hasChanges)
    }

    @Test func anUnchangedLinkSavesNothing() throws {
        let file = try folder.file("Song.wav")
        let item = catalogue.store.addItem(title: "Song", kind: .audio, duration: 1, path: file.path, bookmark: Data("old".utf8))
        let locator = BookmarkMediaLocator(
            store: catalogue.store, resolver: FakeResolver(url: file, isStale: false), bookmarks: FixedBookmarks(data: nil)
        )
        let savesBefore = catalogue.faults.saveCount

        _ = try locator.open(item)

        #expect(catalogue.faults.saveCount == savesBefore)
    }

    @Test func aStaleBookmarkThatCannotBeMadeAgainKeepsTheOldOne() throws {
        let moved = try folder.file("Song.wav")
        let item = linkedItem()
        let locator = BookmarkMediaLocator(
            store: catalogue.store, resolver: FakeResolver(url: moved, isStale: true), bookmarks: FixedBookmarks(data: nil)
        )

        _ = try locator.open(item)

        #expect(item.bookmark == Data("old".utf8))
        #expect(item.path == moved.path)
    }
}
