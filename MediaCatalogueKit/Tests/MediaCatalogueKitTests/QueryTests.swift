import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct TagFilterTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func emptyFilterMatchesEverything() {
        #expect(TagFilter().matches([]))
        #expect(TagFilter().matches([a]))
    }

    @Test func anyMatchesItemsWithAtLeastOneTag() {
        let filter = TagFilter(tagIDs: [a, b], mode: .any)
        #expect(filter.matches([a]))
        #expect(filter.matches([b, c]))
        #expect(!filter.matches([c]))
        #expect(!filter.matches([]))
    }

    @Test func allMatchesOnlyItemsWithEveryTag() {
        let filter = TagFilter(tagIDs: [a, b], mode: .all)
        #expect(filter.matches([a, b]))
        #expect(filter.matches([a, b, c]))
        #expect(!filter.matches([a]))
        #expect(!filter.matches([a, c]))
    }
}

@MainActor
@Suite struct CatalogueQueryTests {
    @Test func filtersByKind() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Song", kind: .audio)
        catalogue.addItem("Film", kind: .video)
        let items = catalogue.store.items()

        #expect(CatalogueQuery(kind: .audio).apply(to: items).map(\.title) == ["Song"])
        #expect(CatalogueQuery(kind: .video).apply(to: items).map(\.title) == ["Film"])
        #expect(CatalogueQuery().apply(to: items).count == 2)
    }

    @Test func filtersBySeveralTagsWithAnyAndAll() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let bravo = catalogue.addItem("Bravo")
        let charlie = catalogue.addItem("Charlie")
        let chill = try catalogue.store.createTag(named: "Chill")
        let focus = try catalogue.store.createTag(named: "Focus")
        catalogue.store.setTag(chill, assigned: true, on: [alpha, bravo])
        catalogue.store.setTag(focus, assigned: true, on: [bravo, charlie])
        let items = catalogue.store.items()

        let any = CatalogueQuery(tagFilter: TagFilter(tagIDs: [chill.id, focus.id], mode: .any))
        #expect(any.apply(to: items).map(\.title) == ["Alpha", "Bravo", "Charlie"])

        let all = CatalogueQuery(tagFilter: TagFilter(tagIDs: [chill.id, focus.id], mode: .all))
        #expect(all.apply(to: items).map(\.title) == ["Bravo"])

        let single = CatalogueQuery(tagFilter: TagFilter(tagIDs: [chill.id]))
        #expect(single.apply(to: items).map(\.title) == ["Alpha", "Bravo"])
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

@Suite struct SidebarSelectionTests {
    let tagA = SidebarItem.tag(UUID()), tagB = SidebarItem.tag(UUID())

    @Test func severalTagsCanBeSelectedTogether() {
        #expect(SidebarItem.normalize(old: [tagA], new: [tagA, tagB]) == [tagA, tagB])
    }

    @Test func addingATagToAQuickLinkKeepsOnlyTheTag() {
        #expect(SidebarItem.normalize(old: [.home], new: [.home, tagA]) == [tagA])
    }

    @Test func addingANonTagReplacesTheTags() {
        #expect(SidebarItem.normalize(old: [tagA, tagB], new: [tagA, tagB, .playlists]) == [.playlists])
        #expect(SidebarItem.normalize(old: [tagA], new: [.tags]) == [.tags])
    }

    @Test func queueIsAnExclusiveQuickLink() {
        #expect(SidebarItem.normalize(old: [tagA, tagB], new: [tagA, tagB, .queue]) == [.queue])
        #expect(SidebarItem.normalize(old: [.home], new: [.home, .queue]) == [.queue])
        #expect(SidebarItem.normalize(old: [.queue], new: [.queue, tagA]) == [tagA])
    }

    @Test func deselectingOneTagKeepsTheOthers() {
        #expect(SidebarItem.normalize(old: [tagA, tagB], new: [tagB]) == [tagB])
    }

    @Test func selectionNeverBecomesEmpty() {
        #expect(SidebarItem.normalize(old: [tagA], new: []) == [tagA])
        #expect(SidebarItem.normalize(old: [], new: []) == [.home])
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
