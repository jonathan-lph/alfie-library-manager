import Foundation
import SwiftData
import Testing
@testable import MediaCatalogueKit

/// The catalogue on disk must keep opening as the schema gains versions.
@MainActor
@Suite struct SchemaTests {
    @Test func aStoreWrittenByV1OpensAgainWithItsData() throws {
        let folder = try TempFolder()
        let url = folder.url.appendingPathComponent("Catalogue.store")
        try write(to: try CatalogueContainer.make(at: url))

        try expectSampleData(in: try CatalogueContainer.make(at: url))
    }

    /// Stores written before versioning used a plain `Schema` of the same models.
    @Test func aStoreWrittenBeforeVersioningOpensWithThePlan() throws {
        let folder = try TempFolder()
        let url = folder.url.appendingPathComponent("Catalogue.store")
        let plain = Schema([MediaItem.self, Tag.self, TagCategory.self, Playlist.self, PlaylistEntry.self])
        try write(to: try ModelContainer(for: plain, configurations: [ModelConfiguration(schema: plain, url: url)]))

        try expectSampleData(in: try CatalogueContainer.make(at: url))
    }

    @Test func thePlanStartsAtV1() {
        #expect(CatalogueMigrationPlan.schemas.first == CatalogueSchemaV1.self)
        #expect(CatalogueSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(CatalogueSchemaV1.models.count == 5)
    }

    private func write(to container: ModelContainer) throws {
        let store = CatalogueStore(context: container.mainContext)
        let item = store.addItem(title: "Alpha", kind: .audio, duration: 30, path: "/a.wav", bookmark: nil)
        let tag = try store.createTag(named: "Chill", in: try store.createCategory(named: "Mood"))
        store.setTag(tag, assigned: true, on: [item])
        store.add([item], to: store.queue())
    }

    private func expectSampleData(in container: ModelContainer) throws {
        let store = CatalogueStore(context: container.mainContext)
        let item = try #require(store.items().first)
        #expect(item.title == "Alpha")
        #expect(item.tags.map(\.name) == ["Chill"])
        #expect(item.tags.first?.category?.name == "Mood")
        #expect(store.queue().orderedItems.map(\.title) == ["Alpha"])
    }
}
