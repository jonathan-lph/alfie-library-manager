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
}

@MainActor
@Suite struct SearchSuggestionTests {
    @Test func tagsComeFirstThenFilesMatchedByTitleOrTag() throws {
        let catalogue = try TestCatalogue()
        let only = catalogue.addItem("only-in-tag")
        catalogue.addItem("season-1-act-1")
        catalogue.addItem("Unrelated")
        let actor = try catalogue.store.createTag(named: "Actor X")
        catalogue.store.setTag(actor, assigned: true, on: [only])

        let result = SearchSuggestions.suggestions(for: "act", tags: catalogue.store.tags(), items: catalogue.store.items())
        #expect(result.map(\.label) == ["tag Actor X", "season-1-act-1", "only-in-tag"],
                "a title match comes before a match only through a tag")
        guard case .item(_, _, _, let names) = result[2] else { Issue.record("expected an item"); return }
        #expect(names == ["Actor X"])
    }

    @Test func matchingIgnoresCaseAndAccentsAndPrefersTheStart() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Café del Mar")
        catalogue.addItem("Le café")
        catalogue.addItem("Night Drive")
        let items = catalogue.store.items()

        #expect(SearchSuggestions.suggestions(for: "CAFE", tags: [], items: items).map(\.label) == ["Café del Mar", "Le café"])
        #expect(SearchSuggestions.suggestions(for: "  ", tags: [], items: items).isEmpty)
        #expect(SearchSuggestions.suggestions(for: "zzz", tags: [], items: items).isEmpty)
    }

    @Test func matchesTheFileNameEvenWhenTheTitleDiffers() throws {
        let catalogue = try TestCatalogue()
        catalogue.store.addItem(title: "Blue in Green", kind: .audio, duration: 1, path: "/music/track03.flac", bookmark: nil)
        catalogue.addItem("Other")
        let items = catalogue.store.items()

        #expect(SearchSuggestions.suggestions(for: "track03", tags: [], items: items).map(\.label) == ["Blue in Green"])
        #expect(SearchSuggestions.suggestions(for: ".flac", tags: [], items: items).map(\.label) == ["Blue in Green"])
    }

    @Test func eachGroupIsCapped() throws {
        let catalogue = try TestCatalogue()
        for index in 1...10 {
            catalogue.addItem("Clip \(index)")
            _ = try catalogue.store.createTag(named: "Clip tag \(index)")
        }
        let result = SearchSuggestions.suggestions(for: "clip", tags: catalogue.store.tags(), items: catalogue.store.items())
        #expect(result.filter { if case .tag = $0 { true } else { false } }.count == SearchSuggestions.tagLimit)
        #expect(result.count == SearchSuggestions.tagLimit + SearchSuggestions.itemLimit)
    }
}

private extension SearchSuggestion {
    var label: String {
        switch self {
        case .tag(_, let name): return "tag \(name)"
        case .item(_, let title, _, _): return title
        }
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
