import Foundation
import Testing
@testable import MediaCatalogueKit

@MainActor
@Suite struct CatalogueQueryTests {
    @Test func aTagShowsOnlyItemsCarryingIt() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let charlie = catalogue.addItem("Charlie")
        let chill = try catalogue.store.createTag(named: "Chill")
        let focus = try catalogue.store.createTag(named: "Focus")
        catalogue.store.setTag(chill, assigned: true, on: [alpha, bravo])
        catalogue.store.setTag(focus, assigned: true, on: [bravo, charlie])
        let items = catalogue.store.items()

        #expect(CatalogueQuery(tagID: chill.id).apply(to: items).map(\.title) == ["Alpha", "Bravo"])
        #expect(CatalogueQuery(tagID: focus.id).apply(to: items).map(\.title) == ["Bravo", "Charlie"])
        #expect(CatalogueQuery().apply(to: items).count == 3)
        #expect(CatalogueQuery(tagID: UUID()).apply(to: items).isEmpty)
    }

    @Test func searchMatchesTitleAndTagNameIgnoringCaseAndAccents() throws {
        let catalogue = try TestCatalogue()
        let cafe = catalogue.addItem("Café del Mar")
        catalogue.addItem("Night Drive")
        let tag = try catalogue.store.createTag(named: "Sunset")
        catalogue.store.setTag(tag, assigned: true, on: [cafe])
        let items = catalogue.store.items()

        #expect(CatalogueQuery(searchText: "cafe").apply(to: items).map(\.title) == ["Café del Mar"])
        #expect(CatalogueQuery(searchText: "sunset").apply(to: items).map(\.title) == ["Café del Mar"])
        #expect(CatalogueQuery(searchText: "  ").apply(to: items).count == 2)
        #expect(CatalogueQuery(searchText: "zzz").apply(to: items).isEmpty)
    }

    @Test func searchMatchesTheFileNameEvenWhenTheTitleDiffers() throws {
        let catalogue = try TestCatalogue()
        catalogue.store.addItem(title: "Blue in Green", kind: .audio, duration: 1, path: "/music/track03.flac", bookmark: nil)
        catalogue.addItem("Other")
        let items = catalogue.store.items()

        #expect(CatalogueQuery(searchText: "track03").apply(to: items).map(\.title) == ["Blue in Green"])
        #expect(CatalogueQuery(searchText: ".flac").apply(to: items).map(\.title) == ["Blue in Green"])
    }
}


@Suite struct FormattingTests {
    @Test func formatsMinutesAndHours() {
        #expect(DurationFormatter.string(from: 0) == "0:00")
        #expect(DurationFormatter.string(from: 187.9) == "3:07")
        #expect(DurationFormatter.string(from: 3765) == "1:02:45")
    }

    @Test func invalidDurationsShowAPlaceholder() {
        #expect(DurationFormatter.string(from: .nan) == "–:––")
        #expect(DurationFormatter.string(from: -1) == "–:––")
    }

    @Test func mediaKindComesFromTheFileExtension() {
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/song.MP3")) == .audio)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/song.wav")) == .audio)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/clip.mp4")) == .video)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/clip.mov")) == .video)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/notes.txt")) == nil)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/photo.jpg")) == nil)
        #expect(MediaKind(url: URL(fileURLWithPath: "/a/noextension")) == nil)
    }
}

@MainActor
@Suite struct TagOrderTests {
    @Test func tagsSortByNameAsPeopleDo() throws {
        let catalogue = try TestCatalogue()
        let names = ["track 10", "Track 2", "alpha", "Bravo"]
        let tags = try names.map { try catalogue.store.createTag(named: $0) }
        #expect(tags.sortedByName.map(\.name) == ["alpha", "Bravo", "Track 2", "track 10"])
    }

    @Test func thePaletteLeavesOutGreyForUncategorisedTags() {
        #expect(!TagColor.palette.contains(.gray))
        #expect(TagColor.palette.count == TagColor.allCases.count - 1)
    }
}
