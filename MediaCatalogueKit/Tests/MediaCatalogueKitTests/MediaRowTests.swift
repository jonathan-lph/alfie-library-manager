import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct MediaRowTests {
    @Test func aRowCopiesTheItemAndItsChipsSortedByName() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("Alpha", kind: .video, duration: 90)
        let mood = try catalogue.store.createCategory(named: "Mood", color: .blue)
        let focus = try catalogue.store.createTag(named: "focus", in: mood)
        let chill = try catalogue.store.createTag(named: "Chill")
        catalogue.store.setTag(focus, assigned: true, on: [item])
        catalogue.store.setTag(chill, assigned: true, on: [item])

        let row = MediaRow(item, isQueued: true, isCurrent: false)

        #expect(row.id == item.id)
        #expect(row.title == "Alpha")
        #expect(row.kind == .video)
        #expect(row.duration == 90)
        #expect(row.dateAdded == item.dateAdded)
        #expect(row.dateCreated == nil)
        #expect(row.chips == [
            MediaRow.Chip(id: chill.id, name: "Chill", color: .gray),
            MediaRow.Chip(id: focus.id, name: "focus", color: .blue),
        ])
        #expect(row.isQueued)
        #expect(!row.isCurrent)
    }

    @Test func rowsMarkQueuedAndCurrentItems() throws {
        let catalogue = try TestCatalogue()
        let (a, b, c) = (catalogue.addItem("A"), catalogue.addItem("B"), catalogue.addItem("C"))

        let rows = MediaRow.rows(for: [a, b, c], sortedBy: LibrarySort(), queued: [a.id, b.id], currentID: b.id)

        #expect(rows.map(\.isQueued) == [true, true, false])
        #expect(rows.map(\.isCurrent) == [false, true, false])
    }

    @Test func rowsFollowTheSort() throws {
        let catalogue = try TestCatalogue()
        let short = catalogue.addItem("Track 10", duration: 30)
        let long = catalogue.addItem("Track 2", duration: 300)
        let none = catalogue.addItem("Track 1", duration: 60)
        catalogue.store.setDateCreated(.now, for: short)
        catalogue.store.setDateCreated(.distantFuture, for: long)
        let items = [short, long, none]
        func titles(_ sort: LibrarySort) -> [String] {
            MediaRow.rows(for: items, sortedBy: sort, queued: [], currentID: nil).map(\.title)
        }

        #expect(titles(LibrarySort()) == ["Track 1", "Track 2", "Track 10"])
        #expect(titles(LibrarySort(key: .title, ascending: false)) == ["Track 10", "Track 2", "Track 1"])
        #expect(titles(LibrarySort(key: .duration)) == ["Track 10", "Track 1", "Track 2"])
        #expect(titles(LibrarySort(key: .dateCreated)) == ["Track 1", "Track 10", "Track 2"])
    }

    @Test func anUnchangedItemGivesAnEqualRow() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("A")
        #expect(MediaRow(item, isQueued: false, isCurrent: false) == MediaRow(item, isQueued: false, isCurrent: false))
        let before = MediaRow(item, isQueued: false, isCurrent: false)
        try catalogue.store.rename(item, to: "B")
        #expect(MediaRow(item, isQueued: false, isCurrent: false) != before)
    }

    @Test func draggingARowOfASelectionCarriesTheSelectionInListOrder() {
        let (a, b, c) = (UUID(), UUID(), UUID())
        #expect(MediaRow.dragIDs(for: c, selection: [c, a], order: [a, b, c]) == [a, c])
        #expect(MediaRow.dragIDs(for: b, selection: [c, a], order: [a, b, c]) == [b])
        #expect(MediaRow.dragIDs(for: a, selection: [a], order: [a, b, c]) == [a])
        #expect(MediaRow.dragIDs(for: a, selection: [], order: [a, b, c]) == [a])
    }
}

@Suite struct LibrarySortTests {
    @Test func roundTripsThroughItsStoredForm() {
        for key in LibrarySort.Key.allCases {
            for ascending in [true, false] {
                let sort = LibrarySort(key: key, ascending: ascending)
                #expect(LibrarySort(stored: sort.stored) == sort)
                #expect(LibrarySort(sort.comparator) == sort)
            }
        }
    }

    @Test func rejectsUnknownStoredValues() {
        #expect(LibrarySort(stored: "") == nil)
        #expect(LibrarySort(stored: "colour:asc") == nil)
        #expect(LibrarySort(stored: "title") == nil)
    }
}
