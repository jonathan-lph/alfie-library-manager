import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct LibraryLayoutTests {
    /// Alpha 30 s (Chill), Bravo 10 s (Chill, Focus), Charlie 20 s (Focus), Delta 40 s (no Mood tag).
    private func catalogue() throws -> (TestCatalogue, TagCategory) {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha", duration: 30)
        let bravo = catalogue.addItem("Bravo", duration: 10)
        let charlie = catalogue.addItem("Charlie", duration: 20)
        catalogue.addItem("Delta", duration: 40)
        let mood = try catalogue.store.createCategory(named: "Mood")
        let chill = try catalogue.store.createTag(named: "Chill", in: mood)
        let focus = try catalogue.store.createTag(named: "Focus", in: mood)
        _ = try catalogue.store.createTag(named: "Unused", in: mood)
        catalogue.store.setTag(chill, assigned: true, on: [alpha, bravo])
        catalogue.store.setTag(focus, assigned: true, on: [bravo, charlie])
        return (catalogue, mood)
    }

    private func titles(_ ids: [UUID], in catalogue: TestCatalogue) -> [String] {
        let items = catalogue.store.items()
        return ids.compactMap { id in items.first { $0.id == id }?.title }
    }

    @Test func draggingASelectedItemCarriesTheSelectionInPageOrder() {
        let (a, b, c) = (UUID(), UUID(), UUID())
        #expect(LibraryLayout.dragIDs(for: c, selection: [c, a], order: [a, b, c]) == [a, c])
        #expect(LibraryLayout.dragIDs(for: b, selection: [c, a], order: [a, b, c]) == [b])
        #expect(LibraryLayout.dragIDs(for: a, selection: [a], order: [a, b, c]) == [a])
        #expect(LibraryLayout.dragIDs(for: a, selection: [], order: [a, b, c]) == [a])
    }

    @Test func sortsByEachKeyBothWays() throws {
        let (catalogue, _) = try catalogue()
        let items = catalogue.store.items()
        let byDuration = LibraryLayout.sorted(items, by: LibrarySort(key: .duration, ascending: true))
        #expect(byDuration.map(\.title) == ["Bravo", "Charlie", "Alpha", "Delta"])
        let byTitleDown = LibraryLayout.sorted(items, by: LibrarySort(key: .title, ascending: false))
        #expect(byTitleDown.map(\.title) == ["Delta", "Charlie", "Bravo", "Alpha"])
    }

    @Test func thePageOrderFollowsTheGroups() throws {
        let (catalogue, mood) = try catalogue()
        let items = catalogue.store.items()
        let down = LibrarySort(key: .title, ascending: false)
        #expect(LibraryLayout.pageOrder(items, by: down, groupedBy: mood).map(\.title)
            == ["Bravo", "Alpha", "Charlie", "Delta"])
        #expect(LibraryLayout.pageOrder(items, by: down, groupedBy: nil).map(\.title)
            == ["Delta", "Charlie", "Bravo", "Alpha"])
        #expect(LibraryLayout.pageOrder([], by: down, groupedBy: mood).isEmpty)
    }

    @Test func ungroupedIsOneUntitledSection() throws {
        let (catalogue, _) = try catalogue()
        let sections = LibraryLayout.sections(for: catalogue.store.items(), sort: LibrarySort(), groupedBy: nil)
        #expect(sections.count == 1)
        #expect(sections[0].title == nil)
        #expect(titles(sections[0].itemIDs, in: catalogue) == ["Alpha", "Bravo", "Charlie", "Delta"])
    }

    @Test func groupsByTagAToZWithItemsInEachOfTheirGroupsAndTheRestLast() throws {
        let (catalogue, mood) = try catalogue()
        let sections = LibraryLayout.sections(
            for: catalogue.store.items(), sort: LibrarySort(key: .duration, ascending: true), groupedBy: mood
        )
        #expect(sections.map(\.title) == ["Chill", "Focus", "No Mood"], "a tag nobody carries has no group")
        #expect(titles(sections[0].itemIDs, in: catalogue) == ["Bravo", "Alpha"], "sorted inside the group")
        #expect(titles(sections[1].itemIDs, in: catalogue) == ["Bravo", "Charlie"])
        #expect(titles(sections[2].itemIDs, in: catalogue) == ["Delta"])
    }

    @Test func groupingIsStoredAsText() {
        let id = UUID()
        #expect(LibraryGrouping(stored: LibraryGrouping.category(id).stored) == .category(id))
        #expect(LibraryGrouping(stored: "none") == LibraryGrouping.none)
        #expect(LibraryGrouping(stored: "garbage") == LibraryGrouping.none)
    }

    @Test func subtitleShowsFeaturedCategoriesInOrderOrEveryTagWhenNoneIsFeatured() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("Alpha")
        let actor = try catalogue.store.createCategory(named: "Actor")
        let genre = try catalogue.store.createCategory(named: "Genre")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let tags = [
            try catalogue.store.createTag(named: "Zed", in: actor),
            try catalogue.store.createTag(named: "Amy", in: actor),
            try catalogue.store.createTag(named: "Jazz", in: genre),
            try catalogue.store.createTag(named: "Calm", in: mood),
        ]
        for tag in tags { catalogue.store.setTag(tag, assigned: true, on: [item]) }

        #expect(SubtitleTags.tags(of: item, anyFeatured: false).map(\.name) == ["Amy", "Calm", "Jazz", "Zed"])

        actor.isFeatured = true
        mood.isFeatured = true
        #expect(SubtitleTags.tags(of: item, anyFeatured: true).map(\.name) == ["Amy", "Zed", "Calm"],
                "featured categories in their order, A–Z within each; Genre is left out")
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
