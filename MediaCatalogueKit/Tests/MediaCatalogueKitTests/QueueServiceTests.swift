import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct QueueServiceTests {
    let catalogue: TestCatalogue
    let queue: QueueService
    let alpha: MediaItem, bravo: MediaItem, charlie: MediaItem, delta: MediaItem
    let changes: ChangeLog

    final class ChangeLog {
        var calls: [[UUID]] = []
    }

    init() throws {
        catalogue = try TestCatalogue()
        queue = QueueService(store: catalogue.store)
        // Added out of title order, to show that tag snapshots sort by title.
        charlie = catalogue.addItem("Charlie")
        alpha = catalogue.addItem("Alpha")
        delta = catalogue.addItem("Delta", kind: .video)
        bravo = catalogue.addItem("Bravo")
        let changes = ChangeLog()
        self.changes = changes
        queue.onChange = { changes.calls.append($0) }
    }

    var titles: [String] { queue.items.map(\.title) }

    @Test func enqueueingSkipsItemsAlreadyQueued() {
        let first = queue.enqueue(items: [alpha, bravo])
        let second = queue.enqueue(items: [bravo, charlie])

        #expect(first.addedCount == 2)
        #expect(second == AddResult(added: [charlie.id], skipped: 1))
        #expect(titles == ["Alpha", "Bravo", "Charlie"])
    }

    @Test func enqueueingATagIsATitleOrderedSnapshot() throws {
        let chill = try catalogue.tag("Chill")
        catalogue.store.setTag(chill, assigned: true, on: [charlie, alpha])

        let result = queue.enqueue(tag: chill)
        catalogue.store.setTag(chill, assigned: true, on: [bravo])

        #expect(result.addedCount == 2)
        #expect(titles == ["Alpha", "Charlie"])
    }

    @Test func enqueueingTwoTagsGivesTheirUnion() throws {
        let chill = try catalogue.tag("Chill")
        let focus = try catalogue.tag("Focus")
        catalogue.store.setTag(chill, assigned: true, on: [alpha, bravo])
        catalogue.store.setTag(focus, assigned: true, on: [bravo, charlie])

        queue.enqueue(tag: chill)
        let second = queue.enqueue(tag: focus)

        #expect(second.summary() == "Added 1, 1 already in queue")
        #expect(titles == ["Alpha", "Bravo", "Charlie"])
    }

    @Test func insertingPlacesAnItemAfterTheAnchor() {
        queue.enqueue(items: [alpha, bravo])
        #expect(queue.insert(charlie, after: alpha))
        #expect(!queue.insert(bravo, after: charlie))
        #expect(queue.insert(delta, after: nil))
        #expect(titles == ["Alpha", "Charlie", "Bravo", "Delta"])
    }

    @Test func removingMovingAndClearing() {
        queue.enqueue(items: [alpha, bravo, charlie, delta])

        queue.remove(items: [bravo])
        #expect(titles == ["Alpha", "Charlie", "Delta"])

        queue.move(fromOffsets: [2], toOffset: 0)
        #expect(titles == ["Delta", "Alpha", "Charlie"])

        queue.clear()
        #expect(queue.isEmpty)
    }

    @Test func playNextMovesAnItemToJustAfterTheCurrentOne() {
        queue.enqueue(items: [alpha, bravo, charlie, delta])
        queue.currentItemID = bravo.id
        queue.playNext(delta)
        #expect(titles == ["Alpha", "Bravo", "Delta", "Charlie"])
        queue.playNext(alpha)
        #expect(titles == ["Bravo", "Alpha", "Delta", "Charlie"])

        // The current item stays put; with nothing current, the item goes to the top.
        queue.playNext(bravo)
        #expect(titles == ["Bravo", "Alpha", "Delta", "Charlie"])
        queue.currentItemID = nil
        queue.playNext(charlie)
        #expect(titles == ["Charlie", "Bravo", "Alpha", "Delta"])
    }

    @Test func placingMovesQueuedItemsAndAddsTheRestAtTheOffset() {
        queue.enqueue(items: [alpha, bravo, charlie])
        // Charlie (queued) and Delta (new) go before Bravo, in the order given.
        let result = queue.place([delta, charlie], at: 1)
        #expect(result == AddResult(added: [delta.id], skipped: 1))
        #expect(titles == ["Alpha", "Delta", "Charlie", "Bravo"])

        queue.place([alpha], at: 4)
        #expect(titles == ["Delta", "Charlie", "Bravo", "Alpha"])
        queue.place([bravo], at: 0)
        #expect(titles == ["Bravo", "Delta", "Charlie", "Alpha"])
    }

    @Test func everyChangeIsPublishedWithTheNewOrder() {
        queue.enqueue(items: [alpha, bravo])
        queue.enqueue(items: [alpha])          // nothing added: no change
        queue.move(fromOffsets: [1], toOffset: 0)
        queue.clear()

        #expect(changes.calls == [[alpha.id, bravo.id], [bravo.id, alpha.id], []])
    }

    @Test func savingCopiesRatherThanLinks() throws {
        queue.enqueue(items: [alpha, bravo])
        let saved = try queue.saveAsPlaylist(named: "Evening")

        queue.enqueue(items: [charlie])
        queue.clear()

        #expect(saved.orderedItems.map(\.title) == ["Alpha", "Bravo"])
        #expect(!saved.isQueue)
        #expect(catalogue.store.playlists().map(\.name) == ["Evening"])
    }

    @Test func aSavedPlaylistRefillsTheQueueOnce() throws {
        queue.enqueue(items: [alpha, bravo, charlie])
        let saved = try queue.saveAsPlaylist(named: "Evening")
        queue.clear()

        #expect(queue.enqueue(playlist: saved).addedCount == 3)
        #expect(queue.enqueue(playlist: saved).addedCount == 0)
        #expect(titles == ["Alpha", "Bravo", "Charlie"])
    }

    @Test func resumeMarkersLiveAsLongAsTheEntry() {
        queue.enqueue(items: [alpha, bravo])
        queue.setResumePosition(42, for: alpha.id)
        queue.currentItemID = alpha.id
        #expect(queue.resumePosition(for: alpha.id) == 42)

        queue.remove(items: [alpha])
        #expect(queue.currentItemID == nil)
        queue.enqueue(items: [alpha])
        #expect(queue.resumePosition(for: alpha.id) == 0)
    }

    @Test func clearingForgetsTheCurrentItem() {
        queue.enqueue(items: [alpha])
        queue.currentItemID = alpha.id
        queue.clear()
        #expect(queue.currentItemID == nil)
    }

    @Test func deletedMediaLeavesTheQueue() {
        queue.enqueue(items: [alpha, bravo])
        queue.currentItemID = alpha.id

        catalogue.store.delete([alpha])
        queue.catalogueDidChange()

        #expect(titles == ["Bravo"])
        #expect(queue.currentItemID == nil)
        #expect(changes.calls.last == [bravo.id])
    }
}
