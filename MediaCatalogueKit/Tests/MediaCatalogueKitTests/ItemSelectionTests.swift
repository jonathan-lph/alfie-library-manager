import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct ItemSelectionTests {
    private let order = (0..<6).map { _ in UUID() }
    private func ids(_ indices: Int...) -> Set<UUID> { Set(indices.map { order[$0] }) }

    @Test func extendingSelectsEverythingBetweenBothWays() {
        var selection = ItemSelection()
        selection.select(order[1])
        selection.extend(to: order[4], in: order)
        #expect(selection.ids == ids(1, 2, 3, 4))
        selection.extend(to: order[0], in: order)
        #expect(selection.ids == ids(0, 1), "the range turns round the item it starts from")
    }

    @Test func extendingLessFarShrinksTheRange() {
        var selection = ItemSelection()
        selection.select(order[0])
        selection.extend(to: order[4], in: order)
        selection.extend(to: order[2], in: order)
        #expect(selection.ids == ids(0, 1, 2))
        #expect(selection.lead == order[2])
        #expect(selection.anchor == order[0])
    }

    @Test func extendingKeepsWhatWasToggledOnBefore() {
        var selection = ItemSelection()
        selection.select(order[0])
        selection.toggle(order[2])
        selection.extend(to: order[4], in: order)
        #expect(selection.ids == ids(0, 2, 3, 4))
        selection.extend(to: order[3], in: order)
        #expect(selection.ids == ids(0, 2, 3))
    }

    /// A selection made in the grid, or by a search, is extended in the list as well.
    @Test func aSelectionSetFromElsewhereIsWhereExtendingStarts() {
        var selection = ItemSelection([order[1]])
        #expect(selection.item(1, in: order) == order[2])
        selection.extend(to: order[3], in: order)
        #expect(selection.ids == ids(1, 2, 3))
    }

    @Test func withNothingToExtendFromOnlyTheItemIsAdded() {
        var selection = ItemSelection()
        selection.extend(to: order[3], in: order)
        #expect(selection.ids == ids(3))
        selection.extend(to: order[5], in: order)
        #expect(selection.ids == ids(3, 4, 5), "and it becomes the start")

        selection.select(order[1])
        selection.clear()
        selection.extend(to: order[4], in: order)
        #expect(selection.ids == ids(4), "a deselected item is not extended from")

        selection = ItemSelection()
        selection.select(order[0])
        selection.toggle(order[2])
        selection.toggle(order[2])
        selection.extend(to: order[4], in: order)
        #expect(selection.ids == ids(0, 4))
    }

    @Test func anItemNoLongerShownIsNotExtendedFrom() {
        var selection = ItemSelection()
        selection.select(UUID())
        let gone = selection.ids
        selection.extend(to: order[2], in: order)
        #expect(selection.ids == gone.union(ids(2)))
    }

    @Test func arrowsGoOnFromTheLastItemAndStopAtTheEnds() {
        var selection = ItemSelection()
        #expect(selection.item(1, in: order) == order[0])
        #expect(selection.item(-1, in: order) == order[5])
        #expect(selection.item(1, in: []) == nil)
        selection.select(order[4])
        #expect(selection.item(3, in: order) == order[5])
        #expect(selection.item(-1, in: order) == order[3])
        selection.clear()
        #expect(selection.item(-1, in: order) == order[3], "clearing keeps the place")
    }

    @Test func removedItemsLeaveTheSelectionForGood() {
        var selection = ItemSelection()
        selection.select(order[0])
        selection.extend(to: order[2], in: order)
        selection.remove(ids(0))
        #expect(selection.ids == ids(1, 2))
        selection.extend(to: order[4], in: order)
        #expect(selection.ids == ids(1, 2, 4))
        selection.remove(ids(0, 1, 2, 4))
        #expect(selection.ids.isEmpty)
    }
}
