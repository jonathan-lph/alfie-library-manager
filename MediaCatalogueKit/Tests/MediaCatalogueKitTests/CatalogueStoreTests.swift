import Foundation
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
        let tag = try catalogue.store.createTag(named: "Chill")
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
        let tag = try catalogue.store.createTag(named: "  Chill ")
        #expect(tag.name == "Chill")
        #expect(throws: CatalogueError.duplicateTag("chill")) {
            try catalogue.store.createTag(named: "chill")
        }
        #expect(throws: CatalogueError.emptyName) {
            try catalogue.store.createTag(named: "   ")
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
        #expect(producer.color != .gray, "grey is reserved for uncategorised tags")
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
        let loose = try catalogue.store.createTag(named: "Favourite")

        #expect(tag.category?.name == "Actor")
        #expect(tag.color == .purple)
        #expect(actor.sortedTags.map(\.name) == ["Tilda Swinton"])
        #expect(loose.category == nil)
        #expect(loose.color == .gray)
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
        let jazz = try catalogue.store.createTag(named: "Jazz")

        try catalogue.store.move(jazz, to: genre)
        #expect(genre.sortedTags.map(\.name) == ["Chill", "Jazz"])

        #expect(throws: CatalogueError.duplicateTag("Chill")) {
            try catalogue.store.move(chill, to: mood)
        }
        #expect(chill.category?.id == genre.id)
    }

    @Test func deletingACategoryKeepsItsTagsUncategorised() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)
        catalogue.store.setTag(chill, assigned: true, on: [alpha])

        catalogue.store.delete(mood)

        #expect(catalogue.store.categories().isEmpty)
        #expect(catalogue.store.tags().map(\.name) == ["Chill"])
        #expect(chill.category == nil)
        #expect(alpha.tags.map(\.name) == ["Chill"])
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
        let tag = try catalogue.store.createTag(named: "Chill")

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
        let chill = try catalogue.store.createTag(named: "Chill")
        try catalogue.store.createTag(named: "Focus")

        #expect(throws: CatalogueError.duplicateTag("focus")) {
            try catalogue.store.rename(chill, to: "focus")
        }
        try catalogue.store.rename(chill, to: "CHILL")
        #expect(chill.name == "CHILL")
    }

    @Test func deletingATagLeavesItsItems() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let tag = try catalogue.store.createTag(named: "Chill")
        catalogue.store.setTag(tag, assigned: true, on: [alpha])

        catalogue.store.delete(tag)

        #expect(catalogue.store.tags().isEmpty)
        #expect(catalogue.store.items().count == 1)
        #expect(alpha.tags.isEmpty)
    }

    // MARK: Playlists

    @Test func playlistKeepsInsertionOrderAndAllowsRepeats() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let playlist = try catalogue.store.createPlaylist(named: "Mix")

        catalogue.store.add([bravo, alpha], to: playlist)
        catalogue.store.add([bravo], to: playlist)

        #expect(playlist.orderedItems.map(\.title) == ["Bravo", "Alpha", "Bravo"])
        #expect(playlist.orderedEntries.map(\.position) == [0, 1, 2])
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
}
