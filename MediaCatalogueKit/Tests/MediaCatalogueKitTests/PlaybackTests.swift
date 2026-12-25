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

    @Test func shufflingWithNothingCurrentLeavesNothingCurrent() {
        let many = (0..<20).map { _ in UUID() }
        var queue = PlaybackQueue(ids: many)
        queue.deselect()
        var generator = SeededGenerator(seed: 11)
        var firsts = Set<UUID>()
        for _ in 0..<5 {
            queue.setShuffled(true, using: &generator)
            #expect(queue.current == nil)
            firsts.insert(queue.order[0])
            queue.setShuffled(false, using: &generator)
            #expect(queue.current == nil)
        }
        #expect(firsts.count > 1, "each shuffle starts somewhere new")
    }

    @Test func removingAnEarlierItemKeepsTheCurrentOne() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[2])
        queue.sync(ids: Array(ids.dropFirst()))
        #expect(queue.current == ids[2])
        #expect(queue.count == 3)
    }

    @Test func removingTheCurrentItemMovesToTheFollowingOne() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[1])
        queue.sync(ids: [ids[0], ids[2], ids[3]])
        #expect(queue.current == ids[2])

        var atEnd = PlaybackQueue(ids: ids, startAt: ids[3])
        atEnd.sync(ids: Array(ids.dropLast()))
        #expect(atEnd.current == nil)
    }

    @Test func syncKeepsTheCurrentItemAcrossEdits() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[1])
        let extra = UUID()
        queue.sync(ids: [ids[3], ids[1], extra])
        #expect(queue.current == ids[1])
        #expect(queue.order == [ids[3], ids[1], extra])
    }

    @Test func syncMovesToTheFollowingItemWhenTheCurrentOneGoes() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[1])
        queue.sync(ids: [ids[0], ids[3]])
        #expect(queue.current == ids[3])

        var last = PlaybackQueue(ids: ids, startAt: ids[3])
        last.sync(ids: [ids[0]])
        #expect(last.current == nil)
    }

    @Test func syncKeepsShuffleAndRepeat() {
        var queue = PlaybackQueue(ids: ids, startAt: ids[0], repeatMode: .all)
        var generator = SeededGenerator(seed: 3)
        queue.setShuffled(true, using: &generator)
        let playOrder = queue.order
        let extra = UUID()

        queue.sync(ids: ids + [extra], using: &generator)

        #expect(queue.isShuffled)
        #expect(queue.repeatMode == .all)
        #expect(queue.order == playOrder + [extra])
        #expect(queue.original == ids + [extra])
        #expect(queue.current == ids[0])
    }

    @Test func syncWithNothingCurrentSelectsNothing() {
        var queue = PlaybackQueue(ids: ids)
        queue.deselect()
        queue.sync(ids: ids.reversed())
        #expect(queue.current == nil)
    }
}

@MainActor
@Suite struct PlaybackControllerTests {
    let catalogue: TestCatalogue
    let engine = FakeEngine()
    let locator = FakeLocator()
    let queue: QueueService
    let controller: PlaybackController
    let items: [MediaItem]

    init() throws {
        let catalogue = try TestCatalogue()
        self.catalogue = catalogue
        queue = QueueService(store: catalogue.store)
        controller = PlaybackController(engine: engine, locator: locator, queue: queue)
        items = ["Alpha", "Bravo", "Charlie"].map { catalogue.addItem($0, duration: 100) }
    }

    /// Queues the three items and starts at `start`.
    func playQueue(startingAt start: Int = 0) {
        queue.enqueue(items: items)
        controller.jump(to: items[start])
    }

    var queuedTitles: [String] { queue.items.map(\.title) }

    // MARK: Starting

    @Test func jumpingStartsTheChosenQueuedItem() {
        playQueue(startingAt: 1)

        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.isPlaying)
        #expect(controller.duration == 100)
        #expect(engine.isPlaying)
        #expect(engine.loaded.map(\.lastPathComponent) == ["Bravo.mp3"])
        #expect(queue.currentItemID == items[1].id)
    }

    @Test func playWithAnEmptyQueueDoesNothing() {
        controller.play()
        controller.togglePlayPause()
        #expect(controller.currentItem == nil)
        #expect(engine.loaded.isEmpty)
    }

    @Test func playStartsAtTheQueuesCurrentItemOrTheFirst() {
        queue.enqueue(items: items)
        controller.play()
        #expect(controller.currentItem?.title == "Alpha")

        controller.stop()
        queue.currentItemID = items[2].id
        controller.play()
        #expect(controller.currentItem?.title == "Charlie")
    }

    @Test func playNowReplacesTheQueueWithTheItem() {
        let delta = catalogue.addItem("Delta", duration: 100)
        playQueue()

        controller.playNow(delta)

        #expect(controller.currentItem?.title == "Delta")
        #expect(queuedTitles == ["Delta"])
        #expect(engine.loaded.map(\.lastPathComponent) == ["Alpha.mp3", "Delta.mp3"])
    }

    @Test func playNowOfAQueuedItemKeepsItsResumeMarker() {
        playQueue()
        controller.jump(to: items[1])
        engine.progress(to: 40, of: 100)
        controller.playNow(items[1])

        #expect(queuedTitles == ["Bravo"])
        #expect(controller.currentTime == 40)
    }

    @Test func playingASelectionReplacesTheQueueAndStartsTheChosenItem() {
        let delta = catalogue.addItem("Delta", duration: 100)
        playQueue()

        controller.play([items[1], delta, items[2]], startingAt: delta)

        #expect(controller.currentItem?.title == "Delta")
        #expect(queuedTitles == ["Bravo", "Delta", "Charlie"])
        controller.next()
        #expect(controller.currentItem?.title == "Charlie")
    }

    @Test func playingASelectionWhileShuffledStartsTheChosenItemThenTheRest() {
        controller.toggleShuffle()
        controller.play(items, startingAt: items[1])

        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.playOrder.first == items[1].id)
        #expect(Set(controller.playOrder) == Set(items.map(\.id)))
        #expect(queuedTitles == ["Alpha", "Bravo", "Charlie"])
    }

    // MARK: Moving through the queue

    @Test func itemsPlayInOrderAndTheEndStopsWithTheQueueIntact() {
        playQueue()
        engine.finishItem()
        #expect(controller.currentItem?.title == "Bravo")
        engine.finishItem()
        #expect(controller.currentItem?.title == "Charlie")
        engine.finishItem()

        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
        #expect(engine.unloadCount == 1)
        #expect(queuedTitles == ["Alpha", "Bravo", "Charlie"])
        #expect(queue.currentItemID == nil)
    }

    @Test func afterTheEndPlayStartsOverFromTheTop() {
        playQueue(startingAt: 2)
        engine.finishItem()
        controller.play()
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func pauseAndResume() {
        playQueue()
        controller.togglePlayPause()
        #expect(!controller.isPlaying)
        #expect(!engine.isPlaying)
        controller.togglePlayPause()
        #expect(controller.isPlaying)
        #expect(engine.isPlaying)
    }

    @Test func nextAndPreviousMoveThroughTheQueue() {
        playQueue()
        controller.next()
        #expect(controller.currentItem?.title == "Bravo")
        controller.previous()
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func nextAndPreviousStayPaused() {
        playQueue()
        controller.pause()
        controller.next()
        #expect(controller.currentItem?.title == "Bravo")
        #expect(!controller.isPlaying)
        #expect(!engine.isPlaying)
        controller.previous()
        #expect(controller.currentItem?.title == "Alpha")
        #expect(!controller.isPlaying)
    }

    @Test func previousRestartsTheItemOnceItHasBeenPlayingAWhile() {
        playQueue(startingAt: 1)
        engine.progress(to: 10, of: 100)

        controller.previous()

        #expect(controller.currentItem?.title == "Bravo")
        #expect(engine.seeks == [0])
        #expect(controller.currentTime == 0)
    }

    @Test func previousOnTheFirstItemRestartsIt() {
        playQueue()
        engine.progress(to: 2, of: 100)
        controller.previous()
        #expect(controller.currentItem?.title == "Alpha")
        #expect(engine.seeks == [0])
    }

    // MARK: Resume markers

    @Test func anItemLeftMidwayResumesWhereItWasStopped() {
        playQueue()
        engine.progress(to: 40, of: 100)
        controller.next()
        #expect(queue.resumePosition(for: items[0].id) == 40)

        controller.jump(to: items[0])

        #expect(engine.seeks == [40])
        #expect(controller.currentTime == 40)
    }

    @Test func anItemThatPlayedToTheEndStartsOver() {
        playQueue()
        engine.progress(to: 100, of: 100)
        engine.finishItem()
        #expect(queue.resumePosition(for: items[0].id) == 0)

        controller.jump(to: items[0])
        #expect(engine.seeks.isEmpty)
    }

    @Test func pausingStoresTheMarkerAndPlayAfterRelaunchResumesThere() throws {
        playQueue(startingAt: 1)
        engine.progress(to: 25, of: 100)
        controller.pause()

        // A new controller and service over the same store stand in for a relaunch.
        let engine2 = FakeEngine()
        let relaunched = PlaybackController(
            engine: engine2, locator: FakeLocator(), queue: QueueService(store: catalogue.store)
        )
        relaunched.play()

        #expect(relaunched.currentItem?.title == "Bravo")
        #expect(engine2.seeks == [25])
    }

    @Test func quittingWhilePlayingKeepsThePlace() {
        let center = NotificationCenter()
        let quitting = Notification.Name("quitting")
        controller.rememberPosition(on: quitting, from: center)
        playQueue(startingAt: 1)
        engine.progress(to: 25, of: 100)

        center.post(name: quitting, object: nil)

        #expect(queue.resumePosition(for: items[1].id) == 25)
        #expect(!catalogue.container.mainContext.hasChanges, "it is saved, not just noted")
    }

    // MARK: Following queue edits

    @Test func removingThePlayingItemPlaysTheNextOne() {
        playQueue()
        queue.remove(items: [items[0]])
        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.isPlaying)

        queue.remove(items: [items[1], items[2]])
        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
    }

    @Test func removingThePausedItemLoadsTheNextOnePaused() {
        playQueue()
        controller.pause()
        queue.remove(items: [items[0]])
        #expect(controller.currentItem?.title == "Bravo")
        #expect(!controller.isPlaying)
    }

    @Test func reorderingKeepsTheCurrentItemAndChangesWhatComesNext() {
        playQueue()
        queue.move(fromOffsets: [2], toOffset: 1)
        #expect(controller.currentItem?.title == "Alpha")
        controller.next()
        #expect(controller.currentItem?.title == "Charlie")
    }

    @Test func clearingStopsPlayback() {
        playQueue()
        queue.clear()
        #expect(controller.currentItem == nil)
        #expect(queue.isEmpty)
    }

    @Test func itemsAddedWhilePlayingAreReachable() {
        let delta = catalogue.addItem("Delta", duration: 100)
        playQueue(startingAt: 2)
        queue.enqueue(items: [delta])
        engine.finishItem()
        #expect(controller.currentItem?.title == "Delta")
    }

    // MARK: Seeking

    @Test func seekIsClampedToTheItem() {
        playQueue()
        controller.seek(to: 500)
        controller.seek(to: -5)
        #expect(engine.seeks == [100, 0])
    }

    @Test func seekByIsRelativeAndClampedAtBothEnds() {
        playQueue()
        engine.progress(to: 30, of: 100)
        controller.seek(by: 10)
        #expect(controller.currentTime == 40)
        controller.seek(by: -100)
        #expect(controller.currentTime == 0)
        controller.seek(by: 500)
        #expect(controller.currentTime == 100)
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func seekByWithNothingLoadedDoesNothing() {
        controller.seek(by: 10)
        #expect(engine.seeks.isEmpty)
    }

    @Test func progressUpdatesTimeAndDuration() {
        playQueue()
        engine.progress(to: 12.5, of: 98)
        #expect(controller.currentTime == 12.5)
        #expect(controller.duration == 98)
    }

    // MARK: Errors, repeat, shuffle

    @Test func missingFilesAreSkippedAndReported() {
        locator.missingTitles = ["Alpha", "Bravo"]
        playQueue()

        #expect(controller.currentItem?.title == "Charlie")
        #expect(controller.errorMessage?.contains("Bravo") == true)
    }

    @Test func playbackStopsWhenNoFileCanBeOpenedEvenWithRepeatAll() {
        locator.missingTitles = ["Alpha", "Bravo", "Charlie"]
        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .all)

        playQueue()

        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
        #expect(controller.errorMessage != nil)
    }

    @Test func repeatAllLoopsBackToTheFirstItem() {
        controller.cycleRepeatMode()
        playQueue(startingAt: 2)
        engine.finishItem()
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func repeatOneReplaysTheSameItem() {
        controller.cycleRepeatMode()
        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .one)
        playQueue()
        engine.finishItem()
        #expect(controller.currentItem?.title == "Alpha")
        #expect(engine.loaded.count == 2)
    }

    @Test func shufflePlaysEveryItemExactlyOnceAndKeepsTheQueueOrder() {
        controller.toggleShuffle()
        queue.enqueue(items: items)
        controller.play()
        var played: [String] = []
        while let title = controller.currentItem?.title {
            played.append(title)
            engine.finishItem()
        }
        #expect(played.sorted() == ["Alpha", "Bravo", "Charlie"])
        #expect(queuedTitles == ["Alpha", "Bravo", "Charlie"])
    }

    @Test func whileShuffledAddedItemsGoToTheEndOfThePlayOrder() {
        controller.toggleShuffle()
        playQueue()
        let shuffled = controller.playOrder
        let delta = catalogue.addItem("Delta", duration: 100)

        queue.enqueue(items: [delta])

        #expect(controller.playOrder == shuffled + [delta.id])
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func whileShuffledRemovingKeepsTheRestOfThePlayOrder() {
        controller.toggleShuffle()
        playQueue()
        let shuffled = controller.playOrder
        let removed = shuffled[1]

        queue.remove(items: items.filter { $0.id == removed })

        #expect(controller.playOrder == shuffled.filter { $0 != removed })
    }

    @Test func whileShuffledReorderingChangesOnlyThePlayOrder() {
        controller.toggleShuffle()
        playQueue()
        let last = controller.playOrder[2]
        let item = items.first { $0.id == last }!

        controller.playNext(item)

        #expect(controller.playOrder[1] == last)
        #expect(queuedTitles == ["Alpha", "Bravo", "Charlie"])
        controller.next()
        #expect(controller.currentItem?.id == last)
    }

    @Test func whileShuffledADropIsPlacedInThePlayOrderAndAddedToTheQueuesEnd() {
        controller.toggleShuffle()
        playQueue()
        let delta = catalogue.addItem("Delta", duration: 100)
        let anchor = items.first { $0.id == controller.playOrder[1] }!

        controller.place([delta], before: anchor)

        #expect(controller.playOrder[1] == delta.id)
        #expect(queuedTitles == ["Alpha", "Bravo", "Charlie", "Delta"])
    }

    @Test func unshufflingGoesBackToTheQueuesOrderWithItsEdits() {
        controller.toggleShuffle()
        playQueue()
        let delta = catalogue.addItem("Delta", duration: 100)
        queue.enqueue(items: [delta])
        controller.playNext(items.first { $0.id == controller.playOrder[2] }!)
        queue.remove(items: [items[1]])

        controller.toggleShuffle()

        #expect(controller.playOrder == [items[0].id, items[2].id, delta.id])
        #expect(controller.currentItem?.title == "Alpha")
    }

    @Test func unshuffledPlayNextAndPlaceEditTheQueue() {
        playQueue()
        controller.playNext(items[2])
        #expect(queuedTitles == ["Alpha", "Charlie", "Bravo"])

        let delta = catalogue.addItem("Delta", duration: 100)
        controller.place([delta], before: items[2])
        #expect(queuedTitles == ["Alpha", "Delta", "Charlie", "Bravo"])
        #expect(controller.playOrder == queue.itemIDs)
    }

    @Test func engineFailureSkipsToTheNextItem() {
        playQueue()
        engine.onFailed?("Unsupported format")
        #expect(controller.currentItem?.title == "Bravo")
        #expect(controller.errorMessage == "Unsupported format")
    }

    @Test func aPausedItemThatFailsLeavesTheNextOnePaused() {
        playQueue(startingAt: 1)
        controller.pause()
        controller.previous()
        engine.onFailed?("Unsupported format")
        #expect(controller.currentItem?.title == "Bravo")
        #expect(!controller.isPlaying)
    }

    @Test func playbackStopsWhenEveryItemFailsEvenWithRepeatAll() {
        controller.cycleRepeatMode()
        playQueue()
        for _ in items { engine.onFailed?("Unsupported format") }

        #expect(controller.currentItem == nil)
        #expect(!controller.isPlaying)
        #expect(engine.loaded.count == 3)
    }

    @Test func failuresWithAPlayingItemBetweenThemDoNotStopRepeatAll() {
        controller.cycleRepeatMode()
        playQueue()
        for round in 1...3 {
            engine.onFailed?("Unsupported format")
            #expect(controller.currentItem?.title == "Bravo", "round \(round)")
            engine.progress(to: 1, of: 100)
            engine.finishItem()
            engine.finishItem()
            #expect(controller.currentItem?.title == "Alpha", "round \(round)")
        }
    }

    @Test func filesAreReleasedWhenPlaybackMovesOn() {
        playQueue()
        controller.next()
        #expect(locator.closed.map(\.lastPathComponent) == ["Alpha.mp3"])
        controller.stop()
        #expect(locator.closed.map(\.lastPathComponent) == ["Alpha.mp3", "Bravo.mp3"])
    }

    // MARK: Volume

    @Test func volumeIsClampedAndForwarded() {
        controller.setVolume(1.7)
        #expect(controller.volume == 1)
        controller.setVolume(0.3)
        #expect(engine.volume == 0.3)
    }

    @Test func volumeStepsAndMute() {
        controller.setVolume(0.5)
        controller.adjustVolume(by: PlaybackController.volumeStep)
        #expect(abs(controller.volume - 0.6) < 0.0001)
        controller.toggleMute()
        #expect(engine.volume == 0)
        controller.toggleMute()
        #expect(abs(engine.volume - 0.6) < 0.0001)
    }
}

/// The real engine with real files: AVFoundation reports a file it cannot open only through the item's status.
@MainActor
@Suite struct AVPlayerEngineTests {
    @Test func aPlayingVideoKeepsTheDisplayAwake() {
        #expect(AVPlayerEngine().player.preventsDisplaySleepDuringVideoPlayback)
    }

    @Test func aFileThatCannotBeOpenedIsReportedOnce() async throws {
        let folder = try TempFolder()
        let broken = try folder.file("broken.mp4", contents: Data("not a video".utf8))
        let engine = AVPlayerEngine()
        engine.volume = 0
        var failures: [String] = []
        engine.onFailed = { failures.append($0) }

        engine.load(broken)
        engine.play()
        for _ in 0..<100 where failures.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(200))

        #expect(failures == ["“broken.mp4” could not be played."])
        #expect(engine.player.currentItem == nil)
    }
}
