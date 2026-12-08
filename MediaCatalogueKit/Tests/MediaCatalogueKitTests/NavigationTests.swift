import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct NavigationTests {
    let actor = UUID(), genre = UUID()

    @Test func startsOnTheLibraryWithNothingToGoBackTo() {
        let history = NavigationHistory()
        #expect(history.current == .library)
        #expect(!history.canGoBack)
    }

    @Test func backReturnsToThePageATagWasOpenedFrom() {
        var history = NavigationHistory()
        history.select(.tags)
        history.open(.tag(actor))
        #expect(history.current == .tag(actor))
        #expect(history.canGoBack)
        history.goBack()
        #expect(history.current == .tags)
        #expect(!history.canGoBack)
        history.goBack()
        #expect(history.current == .tags)
    }

    @Test func theRailStartsAfresh() {
        var history = NavigationHistory()
        history.open(.tag(actor))
        history.open(.tag(genre))
        history.select(.library)
        #expect(history.stack == [.library])
    }

    @Test func openingTheCurrentPageAgainAddsNoStep() {
        var history = NavigationHistory()
        history.open(.tag(actor))
        history.open(.tag(actor))
        #expect(history.stack == [.library, .tag(actor)])
    }

    @Test func aDeletedTagsPagesAreForgotten() {
        var history = NavigationHistory()
        history.open(.tag(actor))
        history.open(.tag(genre))
        history.open(.tag(actor))
        history.removeTag(actor)
        #expect(history.stack == [.library, .tag(genre)])

        history.select(.tags)
        history.open(.tag(genre))
        history.removeTag(genre)
        #expect(history.stack == [.tags])
    }

    @Test func aTagPageKeepsLibraryHighlightedInTheRail() {
        #expect(Route.library.railItem == .library)
        #expect(Route.tag(actor).railItem == .library)
        #expect(Route.tags.railItem == .tags)
    }

    @Test func thePlayingScreenKeepsThePageItWasOpenedFromLit() {
        var history = NavigationHistory()
        #expect(Route.playing.railItem == nil)
        history.select(.tags)
        history.open(.playing)
        #expect(history.railItem == .tags)
        history.goBack()
        #expect(history.current == .tags)
    }

    @Test func reopeningThePlayingScreenReturnsToIt() {
        var history = NavigationHistory()
        history.open(.playing)
        history.open(.tag(actor))
        history.open(.tag(genre))
        #expect(history.railItem == .library)
        history.open(.playing)
        #expect(history.stack == [.library, .playing])
    }
}
