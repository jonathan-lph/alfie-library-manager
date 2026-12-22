import Foundation
import SwiftData
import Testing
@testable import MediaCatalogueKit

@MainActor
struct LibraryItemsTests {
    @Test func startsWithEveryItemByTitle() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("b")
        catalogue.addItem("a")
        let library = LibraryItems(context: catalogue.container.mainContext)
        #expect(library.all.map(\.title) == ["a", "b"])
        #expect(library.fetches == 1)
    }

    @Test func addingOrDeletingAnItemFetchesAgain() throws {
        let catalogue = try TestCatalogue()
        let library = LibraryItems(context: catalogue.container.mainContext)
        let item = catalogue.addItem("a")
        #expect(library.all.map(\.title) == ["a"])
        catalogue.store.delete([item])
        #expect(library.all.isEmpty)
        #expect(library.fetches == 3)
    }

    @Test func aBatchImportFetchesOncePerSave() throws {
        let catalogue = try TestCatalogue()
        let library = LibraryItems(context: catalogue.container.mainContext)
        for title in ["a", "b", "c"] {
            catalogue.store.addItem(title: title, kind: .audio, duration: 1, path: "/\(title)", bookmark: nil, saving: false)
        }
        #expect(library.all.isEmpty)
        catalogue.store.save()
        #expect(library.all.count == 3)
        #expect(library.fetches == 2)
    }

    /// The point of the type: a change to items, or to tags, leaves the list alone, and the item itself
    /// already shows the change.
    @Test func changingItemsOrTagsDoesNotFetch() throws {
        let catalogue = try TestCatalogue()
        let item = catalogue.addItem("a")
        let library = LibraryItems(context: catalogue.container.mainContext)
        let tag = try catalogue.tag("Rock")
        catalogue.store.setTag(tag, assigned: true, on: [item])
        item.title = "b"
        catalogue.store.save()
        catalogue.store.delete(tag)
        #expect(library.fetches == 1)
        #expect(library.all.first?.title == "b")
        #expect(library.all.first?.tags.isEmpty == true)
    }

    @Test func aSaveThatDoesNotSayWhatChangedFetches() {
        #expect(LibraryItems.changesMembership(nil))
        #expect(LibraryItems.changesMembership([ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue: []]))
        #expect(!LibraryItems.changesMembership([:]))
    }
}
