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
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)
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
            MediaRow.Chip(id: chill.id, name: "Chill", color: .blue),
            MediaRow.Chip(id: focus.id, name: "focus", color: .blue),
        ])
        #expect(row.isQueued)
        #expect(!row.isCurrent)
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
            }
        }
    }

    @Test func rejectsUnknownStoredValues() {
        #expect(LibrarySort(stored: "") == nil)
        #expect(LibrarySort(stored: "colour:asc") == nil)
        #expect(LibrarySort(stored: "title") == nil)
    }
}
