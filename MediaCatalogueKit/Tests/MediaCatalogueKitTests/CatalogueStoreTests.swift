import Foundation
import SwiftData
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct CatalogueStoreTests {
    // MARK: Media

    @Test func addedItemsAreListedByTitle() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Bravo")
        catalogue.addItem("Alpha")
        #expect(catalogue.store.items().map(\.title) == ["Alpha", "Bravo"])
        #expect(catalogue.store.containsItem(atPath: "/media/Alpha.mp3"))
        #expect(!catalogue.store.containsItem(atPath: "/media/Zulu.mp3"))
    }

    @Test func deletingAnItemRemovesItFromTagsAndPlaylists() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let tag = try catalogue.tag("Chill")
        catalogue.store.setTag(tag, assigned: true, on: [alpha, bravo])
        let playlist = try catalogue.store.createPlaylist(named: "Mix")
        catalogue.store.add([alpha, bravo], to: playlist)

        catalogue.store.delete([alpha])

        #expect(catalogue.store.items().map(\.title) == ["Bravo"])
        #expect(tag.items.map(\.title) == ["Bravo"])
        #expect(playlist.orderedItems.map(\.title) == ["Bravo"])
    }

    // MARK: Tags

    @Test func tagNamesAreTrimmedAndMustBeUnique() throws {
        let catalogue = try TestCatalogue()
        let tag = try catalogue.tag("  Chill ")
        #expect(tag.name == "Chill")
        #expect(throws: CatalogueError.duplicateTag("chill")) {
            try catalogue.tag("chill")
        }
        #expect(throws: CatalogueError.emptyName) {
            try catalogue.tag("   ")
        }
        #expect(catalogue.store.tags().count == 1)
    }

    // MARK: Tag categories

    @Test func categoriesAreListedInCreationOrderWithDistinctColours() throws {
        let catalogue = try TestCatalogue()
        let producer = try catalogue.store.createCategory(named: "Producer")
        let actor = try catalogue.store.createCategory(named: " Actor ")

        #expect(catalogue.store.categories().map(\.name) == ["Producer", "Actor"])
        #expect(producer.color != actor.color)
        #expect(throws: CatalogueError.duplicateCategory("actor")) {
            try catalogue.store.createCategory(named: "actor")
        }
        #expect(throws: CatalogueError.emptyName) {
            try catalogue.store.createCategory(named: " ")
        }
    }

    @Test func tagsBelongToACategoryAndTakeItsColour() throws {
        let catalogue = try TestCatalogue()
        let actor = try catalogue.store.createCategory(named: "Actor", color: .purple)
        let tag = try catalogue.store.createTag(named: "Tilda Swinton", in: actor)

        #expect(tag.category?.name == "Actor")
        #expect(tag.color == .purple)
        #expect(actor.sortedTags.map(\.name) == ["Tilda Swinton"])
    }

    @Test func recolouringACategoryRecoloursEveryTagInIt() throws {
        let catalogue = try TestCatalogue()
        let mood = try catalogue.store.createCategory(named: "Mood", color: .blue)
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)
        let focus = try catalogue.store.createTag(named: "Focus", in: mood)

        catalogue.store.setColor(.orange, for: mood)

        #expect(chill.color == .orange)
        #expect(focus.color == .orange)
    }

    @Test func theSameTagNameMayExistInDifferentCategories() throws {
        let catalogue = try TestCatalogue()
        let producer = try catalogue.store.createCategory(named: "Producer")
        let actor = try catalogue.store.createCategory(named: "Actor")

        try catalogue.store.createTag(named: "Clint Eastwood", in: producer)
        try catalogue.store.createTag(named: "Clint Eastwood", in: actor)
        #expect(throws: CatalogueError.duplicateTag("clint eastwood")) {
            try catalogue.store.createTag(named: "clint eastwood", in: actor)
        }
        #expect(catalogue.store.tags().count == 2)
    }

    @Test func movingATagChangesItsCategoryUnlessTheNameClashes() throws {
        let catalogue = try TestCatalogue()
        let genre = try catalogue.store.createCategory(named: "Genre")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let chill = try catalogue.store.createTag(named: "Chill", in: genre)
        try catalogue.store.createTag(named: "Chill", in: mood)
        let jazz = try catalogue.tag("Jazz")
        let misc = try #require(jazz.category)

        try catalogue.store.move(jazz, to: genre)
        #expect(misc.tags.isEmpty)
        #expect(genre.sortedTags.map(\.name) == ["Chill", "Jazz"])

        #expect(throws: CatalogueError.duplicateTag("Chill")) {
            try catalogue.store.move(chill, to: mood)
        }
        #expect(chill.category?.id == genre.id)
    }

    @Test func categoriesCanBeReordered() throws {
        let catalogue = try TestCatalogue()
        for name in ["Producer", "Actor", "Genre"] { try catalogue.store.createCategory(named: name) }

        catalogue.store.moveCategories(fromOffsets: [2], toOffset: 0)
        #expect(catalogue.store.categories().map(\.name) == ["Genre", "Producer", "Actor"])

        // New categories still go last.
        try catalogue.store.createCategory(named: "Mood")
        #expect(catalogue.store.categories().map(\.name).last == "Mood")
    }

    @Test func deletingACategoryDeletesItsTagsButNotTheMedia() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let genre = try catalogue.store.createCategory(named: "Genre")
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)
        let focus = try catalogue.store.createTag(named: "Focus", in: mood)
        try catalogue.store.createTag(named: "Unused", in: mood)
        let jazz = try catalogue.store.createTag(named: "Jazz", in: genre)
        catalogue.store.setTag(chill, assigned: true, on: [alpha, bravo])
        catalogue.store.setTag(focus, assigned: true, on: [bravo])
        catalogue.store.setTag(jazz, assigned: true, on: [alpha])

        // The confirmation's counts: three tags, two items (Bravo counted once).
        #expect(mood.tags.count == 3)
        #expect(mood.taggedItemCount == 2)

        catalogue.store.delete(mood)

        #expect(catalogue.store.categories().map(\.name) == ["Genre"])
        #expect(catalogue.store.tags().map(\.name) == ["Jazz"])
        #expect(catalogue.store.items().count == 2)
        #expect(alpha.tags.map(\.name) == ["Jazz"])
        #expect(bravo.tags.isEmpty)
    }

    @Test func featuredCategoriesComeFirstAndMoveAmongThemselves() throws {
        let catalogue = try TestCatalogue()
        let names = ["Producer", "Actor", "Genre", "Mood"]
        let categories = try names.map { try catalogue.store.createCategory(named: $0) }
        let (producer, actor, genre, mood) = (categories[0], categories[1], categories[2], categories[3])
        func shown() -> [String] { TagCategory.shownOrder(catalogue.store.categories()).map(\.name) }

        catalogue.store.setFeatured(true, for: genre)
        catalogue.store.setFeatured(true, for: mood)
        #expect(shown() == ["Genre", "Mood", "Producer", "Actor"])
        #expect(genre.isFeatured)

        // Move left / right swap with the neighbour, never across the featured boundary.
        #expect(!catalogue.store.canMove(genre, by: -1))
        #expect(!catalogue.store.canMove(mood, by: 1))
        #expect(!catalogue.store.canMove(producer, by: -1))
        #expect(!catalogue.store.canMove(actor, by: 1))
        catalogue.store.move(mood, by: -1)
        #expect(shown() == ["Mood", "Genre", "Producer", "Actor"])
        catalogue.store.move(producer, by: 1)
        #expect(shown() == ["Mood", "Genre", "Actor", "Producer"])
        catalogue.store.move(producer, by: 1)
        #expect(shown() == ["Mood", "Genre", "Actor", "Producer"], "the last one stays")

        // An unfeatured category goes back to its place among the rest.
        catalogue.store.setFeatured(false, for: genre)
        #expect(shown() == ["Mood", "Actor", "Producer", "Genre"])
        catalogue.store.setFeatured(false, for: mood)
        #expect(shown() == ["Actor", "Producer", "Mood", "Genre"])
    }

    @Test func tagsSortByAmountOrName() throws {
        let catalogue = try TestCatalogue()
        let items = (0..<3).map { catalogue.addItem("Item \($0)") }
        let b = try catalogue.tag("B")
        let a = try catalogue.tag("a")
        let c = try catalogue.tag("C")
        try catalogue.tag("Track 10")
        try catalogue.tag("Track 2")
        catalogue.store.setTag(c, assigned: true, on: items)
        catalogue.store.setTag(b, assigned: true, on: [items[0]])
        catalogue.store.setTag(a, assigned: true, on: [items[1]])
        let tags = catalogue.store.tags()

        // The default: most used first; equal counts A–Z either way round.
        #expect(TagSort().sorted(tags).map(\.name) == ["C", "a", "B", "Track 2", "Track 10"])
        #expect(TagSort(key: .amount, ascending: true).sorted(tags).map(\.name)
            == ["Track 2", "Track 10", "a", "B", "C"])
        #expect(TagSort(key: .name, ascending: true).sorted(tags).map(\.name) == ["a", "B", "C", "Track 2", "Track 10"])
        #expect(TagSort(key: .name, ascending: false).sorted(tags).map(\.name)
            == ["Track 10", "Track 2", "C", "B", "a"])

        let sort = TagSort(key: .name, ascending: false)
        #expect(sort.stored == "name:desc")
        #expect(TagSort(stored: sort.stored) == sort)
        #expect(TagSort(stored: "nonsense") == nil)
    }

    @Test func renamingACategoryRejectsAnotherCategorysName() throws {
        let catalogue = try TestCatalogue()
        let mood = try catalogue.store.createCategory(named: "Mood")
        try catalogue.store.createCategory(named: "Genre")
        #expect(throws: CatalogueError.duplicateCategory("genre")) {
            try catalogue.store.rename(mood, to: "genre")
        }
        try catalogue.store.rename(mood, to: "Feeling")
        #expect(mood.name == "Feeling")
    }

    @Test func assigningATagIsIdempotentAndReversible() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let tag = try catalogue.tag("Chill")

        catalogue.store.setTag(tag, assigned: true, on: [alpha])
        catalogue.store.setTag(tag, assigned: true, on: [alpha])
        #expect(alpha.tags.count == 1)
        #expect(tag.items.map(\.title) == ["Alpha"])

        catalogue.store.setTag(tag, assigned: false, on: [alpha])
        #expect(alpha.tags.isEmpty)
        #expect(tag.items.isEmpty)
    }

    @Test func renamingATagRejectsAnotherTagsName() throws {
        let catalogue = try TestCatalogue()
        let chill = try catalogue.tag("Chill")
        try catalogue.tag("Focus")

        #expect(throws: CatalogueError.duplicateTag("focus")) {
            try catalogue.store.rename(chill, to: "focus")
        }
        try catalogue.store.rename(chill, to: "CHILL")
        #expect(chill.name == "CHILL")
    }

    @Test func deletingATagLeavesItsItems() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let tag = try catalogue.tag("Chill")
        catalogue.store.setTag(tag, assigned: true, on: [alpha])

        catalogue.store.delete(tag)

        #expect(catalogue.store.tags().isEmpty)
        #expect(catalogue.store.items().count == 1)
        #expect(alpha.tags.isEmpty)
    }

    // MARK: Playlists

    @Test func playlistKeepsInsertionOrderAndSkipsItemsAlreadyPresent() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let playlist = try catalogue.store.createPlaylist(named: "Mix")

        let first = catalogue.store.add([bravo, alpha, bravo], to: playlist)
        let second = catalogue.store.add([bravo], to: playlist)

        #expect(first == AddResult(added: [bravo.id, alpha.id], skipped: 1))
        #expect(second == AddResult(added: [], skipped: 1))
        #expect(playlist.orderedItems.map(\.title) == ["Bravo", "Alpha"])
        #expect(playlist.orderedEntries.map(\.position) == [0, 1])
    }

    @Test func insertingPlacesTheItemAfterTheAnchorOrAtTheEnd() throws {
        let catalogue = try TestCatalogue()
        let (a, b, c, d) = (catalogue.addItem("A"), catalogue.addItem("B"), catalogue.addItem("C"), catalogue.addItem("D"))
        let playlist = try catalogue.store.createPlaylist(named: "Mix")
        catalogue.store.add([a, b], to: playlist)

        #expect(catalogue.store.insert(c, after: a, in: playlist))
        #expect(catalogue.store.insert(d, after: nil, in: playlist))
        #expect(!catalogue.store.insert(a, after: d, in: playlist))

        #expect(playlist.orderedItems.map(\.title) == ["A", "C", "B", "D"])
        #expect(playlist.orderedEntries.map(\.position) == [0, 1, 2, 3])
    }

    @Test func removingEntriesClosesTheGaps() throws {
        let catalogue = try TestCatalogue()
        let items = ["A", "B", "C", "D"].map { catalogue.addItem($0) }
        let playlist = try catalogue.store.createPlaylist(named: "Mix")
        catalogue.store.add(items, to: playlist)

        let entries = playlist.orderedEntries
        catalogue.store.remove([entries[1], entries[2]], from: playlist)

        #expect(playlist.orderedItems.map(\.title) == ["A", "D"])
        #expect(playlist.orderedEntries.map(\.position) == [0, 1])
        #expect(catalogue.store.items().count == 4)
    }

    @Test(arguments: [
        (IndexSet(integer: 0), 4, ["B", "C", "D", "A"]),
        (IndexSet(integer: 3), 0, ["D", "A", "B", "C"]),
        (IndexSet(integer: 1), 3, ["A", "C", "B", "D"]),
        (IndexSet([0, 2]), 4, ["B", "D", "A", "C"]),
        (IndexSet([1, 2]), 0, ["B", "C", "A", "D"]),
        (IndexSet(integer: 2), 2, ["A", "B", "C", "D"]),
    ])
    func movingEntriesReordersLikeAListDrag(offsets: IndexSet, destination: Int, expected: [String]) throws {
        let catalogue = try TestCatalogue()
        let items = ["A", "B", "C", "D"].map { catalogue.addItem($0) }
        let playlist = try catalogue.store.createPlaylist(named: "Mix")
        catalogue.store.add(items, to: playlist)

        catalogue.store.moveEntries(in: playlist, fromOffsets: offsets, toOffset: destination)

        #expect(playlist.orderedItems.map(\.title) == expected)
        #expect(playlist.orderedEntries.map(\.position) == [0, 1, 2, 3])
    }

    @Test func deletingAPlaylistKeepsTheMedia() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let playlist = try catalogue.store.createPlaylist(named: "Mix")
        catalogue.store.add([alpha], to: playlist)

        catalogue.store.delete(playlist)

        #expect(catalogue.store.playlists().isEmpty)
        #expect(catalogue.store.items().map(\.title) == ["Alpha"])
        #expect(alpha.playlistEntries.isEmpty)
    }

    @Test func playlistNameIsRequired() throws {
        let catalogue = try TestCatalogue()
        #expect(throws: CatalogueError.emptyName) {
            try catalogue.store.createPlaylist(named: "")
        }
    }

    // MARK: The queue

    @Test func thereIsExactlyOneQueueAndItIsNotListed() throws {
        let catalogue = try TestCatalogue()
        let queue = catalogue.store.queue()
        try catalogue.store.createPlaylist(named: "Evening")

        #expect(catalogue.store.queue().id == queue.id)
        #expect(queue.isQueue)
        #expect(catalogue.store.playlists().map(\.name) == ["Evening"])
    }

    @Test func theQueueCannotBeRenamedOrDeleted() throws {
        let catalogue = try TestCatalogue()
        let queue = catalogue.store.queue()

        #expect(throws: CatalogueError.queueIsFixed) { try catalogue.store.rename(queue, to: "Mine") }
        catalogue.store.delete(queue)

        #expect(catalogue.store.queue().id == queue.id)
        #expect(queue.name == "Queue")
    }

    @Test func extraQueuesAreFoldedIntoTheOldest() throws {
        let catalogue = try TestCatalogue()
        let (a, b) = (catalogue.addItem("A"), catalogue.addItem("B"))
        let oldest = catalogue.store.queue()
        catalogue.store.add([a], to: oldest)
        let stray = Playlist(name: "Queue", dateCreated: .now.addingTimeInterval(10), isQueue: true)
        catalogue.container.mainContext.insert(stray)
        catalogue.store.add([a, b], to: stray)

        let queue = catalogue.store.queue()

        #expect(queue.id == oldest.id)
        #expect(queue.orderedItems.map(\.title) == ["A", "B"])
        #expect(catalogue.store.playlists().isEmpty)
    }

    @Test func theQueueAndItsPlaybackStateSurviveANewContext() throws {
        let catalogue = try TestCatalogue()
        let (a, b) = (catalogue.addItem("A"), catalogue.addItem("B"))
        let queue = catalogue.store.queue()
        catalogue.store.add([b, a], to: queue)
        queue.currentItemID = a.id
        queue.orderedEntries[1].resumePosition = 12
        try catalogue.container.mainContext.save()

        let fresh = CatalogueStore(context: ModelContext(catalogue.container))
        let reloaded = fresh.queue()

        #expect(reloaded.id == queue.id)
        #expect(reloaded.orderedItems.map(\.title) == ["B", "A"])
        #expect(reloaded.currentItemID == a.id)
        #expect(reloaded.orderedEntries.map(\.resumePosition) == [0, 12])
    }

    // MARK: Bulk tag edits

    @Test func mergingKeepsAllMediaOnTheSurvivingTag() throws {
        let catalogue = try TestCatalogue()
        let (a, b, c) = (catalogue.addItem("A"), catalogue.addItem("B"), catalogue.addItem("C"))
        let jazz = try catalogue.tag("Jazz")
        let jaz = try catalogue.tag("Jaz")
        let bebop = try catalogue.tag("Bebop")
        catalogue.store.setTag(jazz, assigned: true, on: [a])
        catalogue.store.setTag(jaz, assigned: true, on: [a, b])
        catalogue.store.setTag(bebop, assigned: true, on: [c])

        try catalogue.store.merge([jazz, jaz, bebop], into: jazz)

        #expect(catalogue.store.tags().map(\.name) == ["Jazz"])
        #expect(Set(jazz.items.map(\.title)) == ["A", "B", "C"])
        #expect(a.tags.count == 1)
        #expect(catalogue.store.items().count == 3)
    }

    @Test func mergingATagIntoOnlyItselfIsRefused() throws {
        let catalogue = try TestCatalogue()
        let jazz = try catalogue.tag("Jazz")
        #expect(throws: CatalogueError.cannotMergeIntoItself) { try catalogue.store.merge([jazz], into: jazz) }
    }

    @Test func movingSeveralTagsIsAllOrNothing() throws {
        let catalogue = try TestCatalogue()
        let actor = try catalogue.store.createCategory(named: "Actor")
        let producer = try catalogue.store.createCategory(named: "Producer")
        let clint = try catalogue.store.createTag(named: "Clint", in: producer)
        let meryl = try catalogue.tag("Meryl")
        let other = try catalogue.tag("Other")
        try catalogue.store.createTag(named: "Clint", in: actor)

        let misc = try #require(meryl.category)
        #expect(throws: CatalogueError.duplicateTag("Clint")) { try catalogue.store.move([meryl, clint], to: actor) }
        #expect(meryl.category?.id == misc.id)

        try catalogue.store.move([meryl, other], to: actor)
        #expect(meryl.category?.id == actor.id)
        #expect(other.category?.id == actor.id)
    }

    @Test func movingTwoTagsOfTheSameNameIntoOneCategoryIsRefused() throws {
        let catalogue = try TestCatalogue()
        let actor = try catalogue.store.createCategory(named: "Actor")
        let producer = try catalogue.store.createCategory(named: "Producer")
        let a = try catalogue.store.createTag(named: "Clint", in: actor)
        let b = try catalogue.store.createTag(named: "Clint", in: producer)
        let genre = try catalogue.store.createCategory(named: "Genre")

        #expect(throws: CatalogueError.duplicateTag("Clint")) { try catalogue.store.move([a, b], to: genre) }
    }

    @Test(arguments: [
        (0, 0, "Nothing to add"), (0, 1, "Already in queue"), (0, 3, "All 3 already in queue"),
        (2, 0, "Added 2"), (14, 3, "Added 14, 3 already in queue"),
    ])
    func addSummaryReadsNaturally(added: Int, skipped: Int, text: String) {
        let result = AddResult(added: (0..<added).map { _ in UUID() }, skipped: skipped)
        #expect(result.summary() == text)
    }
}

@MainActor
@Suite struct TagLookupTests {
    let catalogue: TestCatalogue

    init() throws {
        catalogue = try TestCatalogue()
    }

    @Test func findsATagByNameWithinItsCategoryOnly() throws {
        let mood = try catalogue.store.createCategory(named: "Mood")
        let genre = try catalogue.store.createCategory(named: "Genre")
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)

        #expect(catalogue.store.tag(named: "chill ", in: mood)?.id == chill.id, "compared as uniqueness compares")
        #expect(catalogue.store.tag(named: "Chill", in: genre) == nil)
    }
}

@MainActor
@Suite struct LookupByIDTests {
    @Test func findsEachKindOfRecordByID() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("Alpha")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let tag = try catalogue.store.createTag(named: "Chill", in: mood)
        let playlist = try catalogue.store.createPlaylist(named: "Evening")

        #expect(catalogue.store.item(id: item.id)?.title == "Alpha")
        #expect(catalogue.store.tag(id: tag.id)?.name == "Chill")
        #expect(catalogue.store.category(id: mood.id)?.name == "Mood")
        #expect(catalogue.store.playlist(id: playlist.id)?.name == "Evening")
    }

    @Test func unknownIDsFindNothing() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Alpha")
        #expect(catalogue.store.item(id: UUID()) == nil)
        #expect(catalogue.store.tag(id: UUID()) == nil)
        #expect(catalogue.store.category(id: UUID()) == nil)
        #expect(catalogue.store.playlist(id: UUID()) == nil)
        #expect(catalogue.store.items(ids: []).isEmpty)
    }

    @Test func playlistByIDNeverReturnsTheQueue() throws {
        let catalogue = try TestCatalogue()
        let queue = catalogue.store.queue()
        #expect(catalogue.store.playlist(id: queue.id) == nil)
    }

    @Test func itemsByIDKeepTheGivenOrderAndSkipUnknownsAndRepeats() throws {
        let catalogue = try TestCatalogue()
        let (a, b, c) = (catalogue.addItem("A"), catalogue.addItem("B"), catalogue.addItem("C"))
        let found = catalogue.store.items(ids: [c.id, UUID(), a.id, c.id])
        #expect(found.map(\.id) == [c.id, a.id])
        #expect(!found.contains { $0.id == b.id })
    }

    @Test func aFailedLookupIsReportedAndFindsNothing() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("Alpha")
        catalogue.faults.failsReads = true
        #expect(catalogue.store.item(id: item.id) == nil)
        #expect(catalogue.store.items(ids: [item.id]).isEmpty)
        #expect(catalogue.errors.list == [.readFailed("simulated failure")])
    }
}

@MainActor
@Suite struct NewTagOutcomeTests {
    @Test func aNewNameCreatesTheTagAndTagsTheItems() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let mood = try catalogue.store.createCategory(named: "Mood")

        let outcome = try catalogue.store.createTag(named: "Chill", in: mood, tagging: [alpha])

        guard case .created(let tag) = outcome else { Issue.record("expected a new tag"); return }
        #expect(tag.category?.id == mood.id)
        #expect(alpha.tags.map(\.id) == [tag.id])
    }

    @Test func aTakenNameWithItemsToTagOffersTheExistingTagAndChangesNothing() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)

        let outcome = try catalogue.store.createTag(named: " chill ", in: mood, tagging: [alpha])

        guard case .existing(let tag) = outcome else { Issue.record("expected the existing tag"); return }
        #expect(tag.id == chill.id)
        #expect(alpha.tags.isEmpty)
        #expect(catalogue.store.tags().count == 1)
    }

    @Test func aTakenNameWithNothingToTagIsAnError() throws {
        let catalogue = try TestCatalogue()
        let misc = try #require(try catalogue.tag("Chill").category)

        #expect(throws: CatalogueError.duplicateTag("Chill")) {
            try catalogue.store.createTag(named: "Chill", in: misc, tagging: [])
        }
    }

    @Test func theSameNameInAnotherCategoryIsANewTag() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let actor = try catalogue.store.createCategory(named: "Actor")
        let producer = try catalogue.store.createCategory(named: "Producer")
        _ = try catalogue.store.createTag(named: "Clint Eastwood", in: actor)

        let outcome = try catalogue.store.createTag(named: "Clint Eastwood", in: producer, tagging: [alpha])

        guard case .created = outcome else { Issue.record("expected a new tag"); return }
        #expect(catalogue.store.tags().count == 2)
    }
}
