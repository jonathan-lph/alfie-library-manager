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

        let locator = BookmarkMediaLocator()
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
            _ = try BookmarkMediaLocator().open(item)
        }
    }
}
