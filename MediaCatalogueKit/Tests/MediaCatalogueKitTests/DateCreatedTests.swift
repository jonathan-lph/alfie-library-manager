import Foundation
import Testing
@testable import MediaCatalogueKit

/// Counts creation-date reads, so the backfill can be shown to read each item once.
final class CountingDateReader: MediaMetadataReading, @unchecked Sendable {
    let date: Date?
    private(set) var dateReads: [URL] = []

    init(date: Date?) { self.date = date }

    func metadata(for url: URL) async -> MediaMetadata { MediaMetadata(duration: 1, dateCreated: date) }

    func dateCreated(for url: URL) async -> Date? {
        dateReads.append(url)
        return date
    }
}

@MainActor
@Suite struct DateCreatedTests {
    let catalogue: TestCatalogue
    let folder: TempFolder
    static let may2020 = Date(timeIntervalSince1970: 1_589_716_800)

    init() throws {
        catalogue = try TestCatalogue()
        folder = try TempFolder()
    }

    @Test func importRecordsTheEmbeddedCreationDate() async throws {
        let clip = try folder.file("Holiday.mov")
        let reader = FakeMetadataReader(metadata: MediaMetadata(duration: 5, dateCreated: Self.may2020))

        await MediaImporter(store: catalogue.store, metadataReader: reader, bookmarks: NoBookmarks())
            .importMedia(from: [clip])

        let item = try #require(catalogue.store.items().first)
        #expect(item.dateCreated == Self.may2020)
        #expect(item.dateCreatedChecked)
    }

    @Test func importWithoutACreationDateLeavesItEmpty() async throws {
        let song = try folder.file("a.mp3")

        await MediaImporter(store: catalogue.store, metadataReader: FakeMetadataReader(), bookmarks: NoBookmarks())
            .importMedia(from: [song])

        let item = try #require(catalogue.store.items().first)
        #expect(item.dateCreated == nil)
        #expect(item.dateCreatedChecked, "a file without a date is not read again")
    }

    @Test func undatedItemsSortBeforeDatedOnes() {
        let undated = catalogue.addItem("Undated")
        let dated = catalogue.addItem("Dated")
        catalogue.store.setDateCreated(Self.may2020, for: dated)

        let sorted = [dated, undated].sorted { $0.sortableDateCreated < $1.sortableDateCreated }
        #expect(sorted.map(\.title) == ["Undated", "Dated"])
    }

    @Test func backfillReadsUncheckedItemsOnce() async throws {
        let old = catalogue.addItem("Old", kind: .video)
        old.dateCreatedChecked = false
        let current = catalogue.addItem("Current", kind: .video)
        let reader = CountingDateReader(date: Self.may2020)
        let importer = MediaImporter(store: catalogue.store, metadataReader: reader, bookmarks: NoBookmarks())
        let locator = FakeLocator()

        await importer.backfillDateCreated(locator: locator)
        await importer.backfillDateCreated(locator: locator)

        #expect(reader.dateReads == [URL(fileURLWithPath: old.path)])
        #expect(locator.closed == locator.opened, "every file opened is closed again")
        #expect(old.dateCreated == Self.may2020)
        #expect(old.dateCreatedChecked)
        #expect(current.dateCreated == nil)
    }

    @Test func backfillRetriesFilesItCannotReach() async throws {
        let old = catalogue.addItem("Old", kind: .video)
        old.dateCreatedChecked = false
        let reader = CountingDateReader(date: Self.may2020)
        let importer = MediaImporter(store: catalogue.store, metadataReader: reader, bookmarks: NoBookmarks())
        let locator = FakeLocator()
        locator.missingTitles = ["Old"]

        await importer.backfillDateCreated(locator: locator)
        #expect(!old.dateCreatedChecked)

        locator.missingTitles = []
        await importer.backfillDateCreated(locator: locator)
        #expect(old.dateCreated == Self.may2020)
    }

    @Test func realReaderFindsTheCreationDateOfAGeneratedVideo() async throws {
        let url = folder.url.appendingPathComponent("dated.mp4")
        try await TestVideo.write(to: url, seconds: 1, creationDate: Self.may2020)

        let metadata = await AVMetadataReader().metadata(for: url)
        let quick = await AVMetadataReader().dateCreated(for: url)

        #expect(metadata.dateCreated == Self.may2020)
        #expect(quick == Self.may2020)
    }

    /// Without a creation-date tag, AVFoundation falls back to the MP4 container's own creation time, which
    /// is when the file was written (for a camera, when it was recorded).
    @Test func realReaderFallsBackToTheContainerTimeOfAnUntaggedVideo() async throws {
        let url = folder.url.appendingPathComponent("untagged.mp4")
        let before = Date().addingTimeInterval(-5)
        try await TestVideo.write(to: url, seconds: 1)

        let date = try #require(await AVMetadataReader().dateCreated(for: url))
        #expect(date >= before && date <= Date().addingTimeInterval(5))
    }

    @Test func realReaderReportsNoDateForAFileWithout() async throws {
        let wav = try folder.file("tone.wav", contents: SilentWAV.data(seconds: 1))
        #expect(await AVMetadataReader().dateCreated(for: wav) == nil)
    }

    @Test func textDatesAreParsed() {
        #expect(AVMetadataReader.parseDate("2020-05-17T12:00:00Z") == Self.may2020)
        #expect(AVMetadataReader.parseDate("2020-05-17") != nil)
        #expect(AVMetadataReader.parseDate("last summer") == nil)
    }
}
