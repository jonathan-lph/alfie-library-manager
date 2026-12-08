import Foundation
import MediaCatalogueKit
import Testing

@MainActor
@Suite struct TagSuggestionsTests {
    @Test func offersTheCategorysOpenTagsStartMatchesFirst() throws {
        let catalogue = try TestCatalogue()
        let actor = try catalogue.store.createCategory(named: "Actor")
        let mood = try catalogue.store.createCategory(named: "Mood")
        let x = try catalogue.store.createTag(named: "Actor X", in: actor)
        try catalogue.store.createTag(named: "Actor Y", in: actor)
        try catalogue.store.createTag(named: "Lead Actor", in: actor)
        try catalogue.store.createTag(named: "Bob", in: actor)
        try catalogue.store.createTag(named: "Actor mood", in: mood)

        func names(_ text: String, applied: Set<UUID> = []) -> [String] {
            TagSuggestions.suggestions(for: text, in: actor, excluding: applied).map(\.name)
        }
        #expect(names("act") == ["Actor X", "Actor Y", "Lead Actor"], "start matches, then inside, never another category")
        #expect(names("ACT", applied: [x.id]) == ["Actor Y", "Lead Actor"], "applied tags are left out")
        #expect(names("") == ["Actor X", "Actor Y", "Bob", "Lead Actor"], "empty: every tag, A–Z")
        #expect(names("zzz").isEmpty)
    }

    @Test func offersCreateOnlyForANewName() throws {
        let catalogue = try TestCatalogue()
        let actor = try catalogue.store.createCategory(named: "Actor")
        let mood = try catalogue.store.createCategory(named: "Mood")
        try catalogue.store.createTag(named: "Actor X", in: actor)
        try catalogue.store.createTag(named: "Calm", in: mood)

        #expect(TagSuggestions.offersCreate("Actor Z", in: actor))
        #expect(TagSuggestions.offersCreate("Calm", in: actor), "a name taken in another category is free here")
        #expect(!TagSuggestions.offersCreate(" actor x ", in: actor), "the existing tag is suggested instead")
        #expect(!TagSuggestions.offersCreate("   ", in: actor))
    }
}
