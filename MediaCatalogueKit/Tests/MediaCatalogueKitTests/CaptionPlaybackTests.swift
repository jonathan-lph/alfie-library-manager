import Foundation
import Testing
@testable import MediaCatalogueKit

private let sample = Data("1\n00:00:01,000 --> 00:00:02,000\nHello\n".utf8)

@MainActor
@Suite struct CaptionServiceTests {
    let catalogue: TestCatalogue
    let folder: TempFolder
    let service: CaptionService
    let video: MediaItem

    init() throws {
        catalogue = try TestCatalogue()
        folder = try TempFolder()
        service = CaptionService(store: catalogue.store)
        video = catalogue.addItem("Movie", kind: .video)
    }

    @Test func aLinkedFileIsReadBackAndNeverChanged() throws {
        let file = try folder.file("a.srt", contents: sample)
        #expect(try service.track(for: video) == nil)
        try service.link(file, to: video)
        #expect(video.captionsFileName == "a.srt")
        #expect(video.captionsBookmark != nil)
        #expect(try service.track(for: video)?.text(at: 1.5) == "Hello")
        #expect(try Data(contentsOf: file) == sample)
    }

    @Test func aSecondFileReplacesTheFirstAndRemovingLeavesTheFile() throws {
        let first = try folder.file("a.srt", contents: sample)
        let second = try folder.file("b.VTT", contents: Data("WEBVTT\n\n00:01.000 --> 00:02.000\nOther".utf8))
        try service.link(first, to: video)
        try service.link(first, to: video)
        try service.link(second, to: video)
        #expect(try service.track(for: video)?.text(at: 1) == "Other")

        service.unlink(from: video)
        service.unlink(from: video)
        #expect(video.captionsPath == nil && video.captionsBookmark == nil)
        #expect(try service.track(for: video) == nil)
        #expect(FileManager.default.fileExists(atPath: second.path))
    }

    @Test func aFileThatCannotBeUsedKeepsTheOldLink() throws {
        try service.link(try folder.file("a.srt", contents: sample), to: video)
        let empty = try folder.file("empty.srt", contents: Data())
        let large = try folder.file("large.srt", contents: sample + Data(count: CaptionService.maximumSize))
        let ass = try folder.file("c.ass", contents: sample)
        try folder.file("folder.srt/inside.txt")
        #expect(throws: CaptionError.unreadable("empty.srt")) { try service.link(empty, to: video) }
        #expect(throws: CaptionError.unreadable("large.srt")) { try service.link(large, to: video) }
        #expect(throws: CaptionError.unsupported("c.ass")) { try service.link(ass, to: video) }
        #expect(throws: CaptionError.unreadable("folder.srt")) {
            try service.link(folder.url.appendingPathComponent("folder.srt"), to: video)
        }
        #expect(video.captionsFileName == "a.srt")
    }

    @Test func aMovedFileIsFollowedAndADeletedOneReported() throws {
        let file = try folder.file("a.srt", contents: sample)
        try service.link(file, to: video)
        let moved = folder.url.appendingPathComponent("moved.srt")
        try FileManager.default.moveItem(at: file, to: moved)
        #expect(try service.track(for: video)?.isEmpty == false)
        #expect(video.captionsFileName == "moved.srt")
        #expect(video.captionsBookmark != nil)

        try FileManager.default.removeItem(at: moved)
        #expect(throws: CaptionError.missing("moved.srt")) { try service.track(for: video) }
        #expect(video.captionsFileName == "moved.srt", "the link stays, in case the file comes back")
    }

    @Test func theLinkSurvivesReopeningTheStore() throws {
        let url = folder.url.appendingPathComponent("Catalogue.store")
        let file = try folder.file("a.srt", contents: sample)
        do {
            let container = try CatalogueContainer.make(at: url)
            let store = CatalogueStore(context: container.mainContext)
            let item = store.addItem(title: "Movie", kind: .video, duration: 1, path: "/m.mp4", bookmark: nil)
            try CaptionService(store: store).link(file, to: item)
            withExtendedLifetime(container) {}
        }
        let container = try CatalogueContainer.make(at: url)
        let store = CatalogueStore(context: container.mainContext)
        let item = try #require(store.items().first)
        #expect(try CaptionService(store: store).track(for: item)?.text(at: 1) == "Hello")
        withExtendedLifetime(container) {}
    }
}

@MainActor
@Suite struct CaptionPlaybackTests {
    let catalogue: TestCatalogue
    let engine = FakeEngine()
    let captions = FakeCaptions()
    let controller: PlaybackController
    let items: [MediaItem]

    init() throws {
        let catalogue = try TestCatalogue()
        self.catalogue = catalogue
        controller = PlaybackController(
            engine: engine, locator: FakeLocator(), queue: QueueService(store: catalogue.store), captions: captions
        )
        items = ["Alpha", "Bravo"].map { catalogue.addItem($0, kind: .video, duration: 100) }
        captions.tracks["Alpha"] = CaptionTrack(cues: [
            CaptionCue(start: 0, end: 1, text: "First"), CaptionCue(start: 50, end: 60, text: "Middle"),
        ])
    }

    private func playAlpha() { controller.play(items, startingAt: items[0]) }

    @Test func theTextFollowsPlayback() {
        playAlpha()
        #expect(controller.captionText == "First")
        #expect(engine.boundaries == [0, 1, 50, 60])
        engine.onBoundary?(1)
        #expect(controller.captionText == nil)
        engine.onBoundary?(49.999)
        #expect(controller.captionText == "Middle", "the clock may read just short of the cue")
        engine.progress(to: 61, of: 100)
        #expect(controller.captionText == nil)
    }

    @Test func seekingWhilePausedChangesTheText() {
        playAlpha()
        controller.pause()
        controller.seek(to: 55)
        #expect(controller.captionText == "Middle")
        controller.seek(to: 70)
        #expect(controller.captionText == nil)
    }

    @Test func resumingMidwayShowsTheTextThere() {
        playAlpha()
        controller.seek(to: 55)
        controller.next()
        controller.jump(to: items[0])
        #expect(controller.captionText == "Middle")
    }

    @Test func hidingKeepsEmbeddedSubtitlesOffToo() {
        playAlpha()
        controller.showsCaptions = false
        #expect(controller.captionText == nil)
        #expect(engine.boundaries.isEmpty)
        #expect(engine.hidesEmbeddedCaptions)
        controller.showsCaptions = true
        #expect(controller.captionText == "First")
        #expect(engine.boundaries.count == 4)
    }

    @Test func anItemWithoutSubtitlesShowsNoneAndAllowsEmbeddedOnes() {
        playAlpha()
        #expect(engine.hidesEmbeddedCaptions)
        controller.next()
        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.captionText == nil)
        #expect(engine.boundaries.isEmpty)
        #expect(!engine.hidesEmbeddedCaptions)
    }

    @Test func stoppingClearsTheText() {
        playAlpha()
        controller.stop()
        #expect(controller.captionText == nil)
        engine.onBoundary?(50)
        #expect(controller.captionText == nil)
    }

    @Test func linkingOrRemovingWhilePlayingShowsAtOnce() {
        controller.play(items, startingAt: items[1])
        captions.tracks["Bravo"] = CaptionTrack(cues: [CaptionCue(start: 0, end: 9, text: "New")])
        controller.captionsDidChange(for: items[0])
        #expect(controller.captionText == nil, "another item's subtitles change nothing here")
        controller.captionsDidChange(for: items[1])
        #expect(controller.captionText == "New")
        captions.tracks["Bravo"] = nil
        controller.captionsDidChange(for: items[1])
        #expect(controller.captionText == nil)
        #expect(!engine.hidesEmbeddedCaptions)
    }

    @Test func aMissingSubtitleFileIsReportedAndTheVideoPlays() {
        captions.missingTitles = ["Alpha"]
        playAlpha()
        #expect(controller.isPlaying)
        #expect(controller.currentItem?.title == "Alpha")
        #expect(controller.errorMessage == "The subtitles “Alpha.srt” could not be found.")
    }
}

/// The real player calls back at the cue times. With the main thread busy running other tests, callbacks may
/// merge or come late, so this counts on some of many times, not on each.
@MainActor
@Suite struct CaptionEngineTests {
    @Test func boundariesAreReachedUntilAnotherItemLoads() async throws {
        let folder = try TempFolder()
        let file = try folder.file("a.wav", contents: SilentWAV.data(seconds: 30))
        let engine = AVPlayerEngine()
        engine.volume = 0
        var reached: [TimeInterval] = []
        engine.onBoundary = { reached.append($0) }
        engine.load(file)
        // A time too large to count is ignored.
        engine.setBoundaries((1...90).map { Double($0) * 0.3 } + [1e300])
        engine.play()
        for _ in 0..<200 where reached.count < 2 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(reached.count >= 2)
        #expect(reached.allSatisfy { $0 >= 0.3 - PlaybackController.captionTolerance })

        engine.load(file)
        try await Task.sleep(for: .milliseconds(100))
        reached = []
        engine.play()
        for _ in 0..<200 where engine.player.currentTime().seconds < 1 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(engine.player.currentTime().seconds >= 1)
        #expect(reached.isEmpty)
        engine.unload()
    }
}
