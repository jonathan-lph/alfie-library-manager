import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct SampleCatalogueTests {
    @Test func seedsTheCountWithThreeToFiveTagsEachAcrossThreeCategories() throws {
        let catalogue = try TestCatalogue()
        try SampleCatalogue.seed(into: catalogue.store, count: 40)

        let items = catalogue.store.items()
        #expect(items.count == 40)
        #expect(catalogue.store.categories().map(\.name) == ["Genre", "Actor", "Mood"])
        #expect(items.allSatisfy { (3...5).contains($0.tags.count) })
        #expect(items.allSatisfy { $0.thumbnail != nil && $0.kind == .video })
        #expect(Set(items.map(\.path)).count == 40)
        #expect(catalogue.errors.list.isEmpty)
    }

    @Test func defaultsTo150Items() throws {
        let catalogue = try TestCatalogue()
        try SampleCatalogue.seed(into: catalogue.store)
        #expect(catalogue.store.items().count == 150)
    }

    @Test func tagCountsReplaceTheCategories() throws {
        let catalogue = try TestCatalogue()
        try SampleCatalogue.seed(into: catalogue.store, count: 20, tagCounts: [40, 10])

        let categories = catalogue.store.categories()
        #expect(categories.map(\.name) == ["Actor", "Keyword"])
        #expect(categories.map { $0.tags.count } == [40, 10])
        #expect(catalogue.store.items().allSatisfy { (3...5).contains($0.tags.count) })
    }

    @Test func theSameCountGivesTheSameCatalogue() throws {
        let (first, second) = (try TestCatalogue(), try TestCatalogue())
        try SampleCatalogue.seed(into: first.store, count: 10)
        try SampleCatalogue.seed(into: second.store, count: 10)
        func summary(_ catalogue: TestCatalogue) -> [String] {
            catalogue.store.items().map { "\($0.title) \($0.tags.map(\.name).sorted())" }
        }
        #expect(summary(first) == summary(second))
    }
}
