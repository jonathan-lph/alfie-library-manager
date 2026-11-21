import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct PlaybackQueueTests {
    let ids = (0..<4).map { _ in UUID() }

    @Test func startsAtTheRequestedItem() {
        #expect(PlaybackQueue(ids: ids).current == ids[0])
        #expect(PlaybackQueue(ids: ids, startAt: ids[2]).current == ids[2])
        #expect(PlaybackQueue(ids: ids, startAt: UUID()).current == ids[0])
        #expect(PlaybackQueue().current == nil)
    }

    @Test func advancesToTheEndThenStops() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[2])
        #expect(queue.advance(userInitiated: false) == ids[3])
        #expect(queue.advance(userInitiated: false) == nil)
        #expect(queue.current == ids[3])
    }

    @Test func repeatAllWrapsInBothDirections() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[3], repeatMode: .all)
        #expect(queue.advance(userInitiated: false) == ids[0])
        #expect(queue.goBack() == ids[3])
    }

    @Test func repeatOneReplaysOnlyWhenTheItemEndsByItself() {
        var queue = PlaybackQueue(ids: ids, repeatMode: .one)
        #expect(queue.advance(userInitiated: false) == ids[0])
        #expect(queue.advance(userInitiated: true) == ids[1])
    }

    @Test func goingBackAtTheStartStaysOnTheFirstItem() {
        var queue = PlaybackQueue(ids: ids)
        #expect(queue.goBack() == ids[0])
    }

    @Test func shuffleKeepsTheCurrentItemFirstAndEveryItemOnce() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[2])
        var generator = SeededGenerator(seed: 7)
        queue.setShuffled(true, using: &generator)

        #expect(queue.isShuffled)
        #expect(queue.current == ids[2])
        #expect(queue.order.first == ids[2])
        #expect(Set(queue.order) == Set(ids))
        #expect(queue.order.count == ids.count)
    }

    @Test func unshufflingRestoresTheOriginalOrderAroundTheCurrentItem() {
        var queue = PlaybackQueue(ids: ids)
        var generator = SeededGenerator(seed: 7)
        queue.setShuffled(true, using: &generator)
        queue.advance(userInitiated: true)
        let playing = queue.current

        queue.setShuffled(false, using: &generator)

        #expect(queue.order == ids)
        #expect(queue.current == playing)
    }

    @Test func removingAnEarlierItemKeepsTheCurrentOne() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[2])
        queue.remove(ids[0])
        #expect(queue.current == ids[2])
        #expect(queue.count == 3)
    }

    @Test func removingTheCurrentItemMovesToTheFollowingOne() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[1])
        queue.remove(ids[1])
        #expect(queue.current == ids[2])

        var atEnd = PlaybackQueue(ids: ids, startAt: ids[3])
        atEnd.remove(ids[3])
        #expect(atEnd.current == nil)
    }
}

@MainActor
@Suite struct PlaybackControllerTests {
    let catalogue: TestCatalogue
    let engine = FakeEngine()
    let locator = FakeLocator()
    let controller: PlaybackController
    let items: [MediaItem]

    init() throws {
        let catalogue = try TestCatalogue()
        self.catalogue = catalogue
        controller = PlaybackController(engine: engine, locator: locator)
        items = ["Alpha", "Bravo", "Charlie"].map { catalogue.addItem($0, duration: 100) }
    }

    @Test func playingAListStartsAtTheChosenItem() {
        controller.play(items, startAt: items[1])

        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.isPlaying)
        #expect(controller.duration == 100)
        #expect(engine.isPlaying)
        #expect(engine.loaded.map(\.lastPathComponent) == ["Bravo.mp3"])
    }

    @Test func playingNothingDoesNothing() {
        controller.play([])
        #expect(controller.currentItem == nil)
        #expect(engine.loaded.isEmpty)
    }

    @Test func itemsPlayInOrderAndPlaybackStopsAfterTheLast() {
        controller.play(items)
        engine.finishItem()
        #expect(controller.currentItem?.title == "Bravo")
        engine.finishItem()
        #expect(controller.currentItem?.title == "Charlie")
        engine.finishItem()

        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
        #expect(engine.unloadCount == 1)
    }

    @Test func pauseAndResume() {
        controller.play(items)
        controller.togglePlayPause()
        #expect(!controller.isPlaying)
        #expect(!engine.isPlaying)
        controller.togglePlayPause()
        #expect(controller.isPlaying)
        #expect(engine.isPlaying)
    }

    @Test func nextAndPreviousMoveThroughTheQueue() {
        controller.play(items)
        controller.next()
        #expect(controller.currentItem?.title == "Bravo")
        controller.previous()
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func previousRestartsTheItemOnceItHasBeenPlayingAWhile() {
        controller.play(items, startAt: items[1])
        engine.progress(to: 10, of: 100)

        controller.previous()

        #expect(controller.currentItem?.title == "Bravo")
        #expect(engine.seeks == [0])
        #expect(controller.currentTime == 0)
    }

    @Test func seekIsClampedToTheItem() {
        controller.play(items)
        controller.seek(to: 500)
        controller.seek(to: -5)
        #expect(engine.seeks == [100, 0])
    }

    @Test func progressUpdatesTimeAndDuration() {
        controller.play(items)
        engine.progress(to: 12.5, of: 98)
        #expect(controller.currentTime == 12.5)
        #expect(controller.duration == 98)
    }

    @Test func missingFilesAreSkippedAndReported() {
        locator.missingTitles = ["Alpha", "Bravo"]
        controller.play(items)

        #expect(controller.currentItem?.title == "Charlie")
        #expect(controller.errorMessage?.contains("Bravo") == true)
    }

    @Test func playbackStopsWhenNoFileCanBeOpenedEvenWithRepeatAll() {
        locator.missingTitles = ["Alpha", "Bravo", "Charlie"]
        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .all)

        controller.play(items)

        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
        #expect(controller.errorMessage != nil)
    }

    @Test func repeatAllLoopsBackToTheFirstItem() {
        controller.cycleRepeatMode()
        controller.play(items, startAt: items[2])
        engine.finishItem()
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func repeatOneReplaysTheSameItem() {
        controller.cycleRepeatMode()
        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .one)
        controller.play(items)
        engine.finishItem()
        #expect(controller.currentItem?.title == "Alpha")
        #expect(engine.loaded.count == 2)
    }

    @Test func shufflePlaysEveryItemExactlyOnce() {
        controller.toggleShuffle()
        controller.play(items)
        var played: [String] = []
        while let title = controller.currentItem?.title {
            played.append(title)
            engine.finishItem()
        }
        #expect(played.sorted() == ["Alpha", "Bravo", "Charlie"])
    }

    @Test func engineFailureSkipsToTheNextItem() {
        controller.play(items)
        engine.onFailed?("Unsupported format")
        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.errorMessage == "Unsupported format")
    }

    @Test func removingThePlayingItemMovesOn() {
        controller.play(items)
        controller.remove(itemIDs: [items[0].id])
        #expect(controller.currentItem?.title == "Bravo")

        controller.remove(itemIDs: [items[1].id, items[2].id])
        #expect(controller.currentItem == nil)
    }

    @Test func filesAreReleasedWhenPlaybackMovesOn() {
        controller.play(items)
        controller.next()
        #expect(locator.closed.map(\.lastPathComponent) == ["Alpha.mp3"])
        controller.stop()
        #expect(locator.closed.map(\.lastPathComponent) == ["Alpha.mp3", "Bravo.mp3"])
    }

    @Test func volumeIsClampedAndForwarded() {
        controller.setVolume(1.7)
        #expect(controller.volume == 1)
        controller.setVolume(0.3)
        #expect(engine.volume == 0.3)
    }
}
