import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct KeyBindingsTests {
    @Test(arguments: [
        (ShortcutAction.playPause, "Space"), (.rewind, "←"), (.fastForward, "→"),
        (.nextItem, "⌘→"), (.previousItem, "⌘←"), (.volumeUp, "⌘↑"), (.volumeDown, "⌘↓"),
        (.addSelectionToQueue, "⌘↩"), (.showQueue, "⌘U"), (.toggleTagPanel, "⌥⌘I"),
        (.find, "⌘F"), (.importMedia, "⌘O"), (.largerSubtitles, "+"), (.smallerSubtitles, "-"),
    ])
    func defaultsMatchTheSpec(action: ShortcutAction, display: String) {
        #expect(KeyBindings.defaults.chord(for: action)?.displayString == display)
    }

    @Test func muteIsUnassignedByDefault() {
        #expect(KeyBindings.defaults.chord(for: .mute) == nil)
    }

    @Test func noDefaultIsReservedOrUsedTwice() {
        let chords = ShortcutAction.allCases.compactMap { KeyBindings.defaults.chord(for: $0) }
        #expect(Set(chords).count == chords.count)
        #expect(Set(chords).isDisjoint(with: KeyBindings.reserved))
    }

    @Test func lookingUpAChordFindsItsAction() {
        let bindings = KeyBindings.defaults
        #expect(bindings.action(for: KeyChord(.space)) == .playPause)
        #expect(bindings.action(for: KeyChord(.rightArrow, .command)) == .nextItem)
        #expect(bindings.action(for: KeyChord(.char("K"))) == nil)
    }

    @Test func charactersAreCaseInsensitive() {
        #expect(KeyChord(.char("K")) == KeyChord(.character("k")))
        #expect(KeyChord(.character("K")) == KeyChord(.char("k")))
    }

    /// ⇧= on most keyboards, or a key of its own on number pads.
    @Test func plusFindsWhatEqualsIsBoundTo() throws {
        var bindings = KeyBindings.defaults
        #expect(bindings.action(for: KeyChord(.char("="))) == .largerSubtitles)
        #expect(bindings.action(for: KeyChord(.char("+"), .shift)) == .largerSubtitles)
        #expect(bindings.action(for: KeyChord(.char("+"))) == .largerSubtitles)
        #expect(bindings.action(for: KeyChord(.char("+"), [.shift, .command])) == nil)
        #expect(throws: KeyBindingError.usedBy(.largerSubtitles)) {
            try bindings.set(KeyChord(.char("+"), .shift), for: .mute)
        }

        bindings.clear(.largerSubtitles)
        #expect(bindings.action(for: KeyChord(.char("+"), .shift)) == nil)
        try bindings.set(KeyChord(.char("+"), .shift), for: .mute)
        #expect(bindings.action(for: KeyChord(.char("+"), .shift)) == .mute)
    }

    @Test func rebindingReplacesTheOldChord() throws {
        var bindings = KeyBindings.defaults
        try bindings.set(KeyChord(.char("k")), for: .playPause)

        #expect(bindings.action(for: KeyChord(.char("k"))) == .playPause)
        #expect(bindings.action(for: KeyChord(.space)) == nil)
    }

    @Test func aChordUsedByAnotherActionIsRefused() throws {
        var bindings = KeyBindings.defaults
        try bindings.set(KeyChord(.char("k")), for: .playPause)

        #expect(throws: KeyBindingError.usedBy(.playPause)) {
            try bindings.set(KeyChord(.char("k")), for: .mute)
        }
        #expect(bindings.chord(for: .mute) == nil)
        // Setting an action to its own chord is fine.
        try bindings.set(KeyChord(.char("k")), for: .playPause)
    }

    @Test(arguments: [
        KeyChord(.escape), KeyChord(.delete), KeyChord(.char("a"), .command), KeyChord(.char("q"), .command),
        KeyChord(.char("w"), .command), KeyChord(.char(","), .command), KeyChord(.char("m"), .command),
    ])
    func reservedChordsAreRefused(chord: KeyChord) {
        var bindings = KeyBindings.defaults
        #expect(throws: KeyBindingError.reserved(chord)) { try bindings.set(chord, for: .mute) }
    }

    @Test func conflictMessagesNameTheConflict() {
        #expect(KeyBindingError.usedBy(.playPause).localizedDescription.contains("Play / Pause"))
        #expect(KeyBindingError.reserved(KeyChord(.char("q"), .command)).localizedDescription.contains("⌘Q"))
    }

    @Test func clearingAndRestoringDefaults() throws {
        var bindings = KeyBindings.defaults
        bindings.clear(.playPause)
        try bindings.set(KeyChord(.char("m"), [.option, .command]), for: .mute)
        #expect(bindings.chord(for: .playPause) == nil)

        bindings.restoreDefaults()
        #expect(bindings == KeyBindings.defaults)
    }

    @Test func bindingsRoundTripThroughCodable() throws {
        var bindings = KeyBindings.defaults
        try bindings.set(KeyChord(.char("k")), for: .playPause)
        bindings.clear(.find)
        try bindings.set(KeyChord(.char("m"), [.shift, .command]), for: .mute)

        let data = try JSONEncoder().encode(bindings)
        let decoded = try JSONDecoder().decode(KeyBindings.self, from: data)

        #expect(decoded == bindings)
        #expect(decoded.chord(for: .find) == nil)
    }

    @Test func decodingSkipsUnknownActionsAndFillsInNewOnes() throws {
        let json = #"[{"action":"teleport","chord":{"key":{"space":{}},"modifiers":0}}]"#
        let decoded = try JSONDecoder().decode(KeyBindings.self, from: Data(json.utf8))
        #expect(decoded == KeyBindings.defaults)
    }

    @Test func onlyChordsWithCommandOrControlWorkWithoutPlayerFocus() {
        #expect(KeyChord(.space).requiresPlayerFocus)
        #expect(KeyChord(.char("k"), .shift).requiresPlayerFocus)
        #expect(KeyChord(.char("k"), .option).requiresPlayerFocus)
        #expect(!KeyChord(.rightArrow, .command).requiresPlayerFocus)
        #expect(!KeyChord(.char("p"), .control).requiresPlayerFocus)
    }

    @Test func commandArrowsMoveTheCaret() {
        #expect(KeyChord(.leftArrow, .command).movesCaret)
        #expect(KeyChord(.upArrow, [.command, .shift]).movesCaret)
        #expect(!KeyChord(.leftArrow, [.control, .command]).movesCaret)
        #expect(!KeyChord(.returnKey, .command).movesCaret)
        #expect(!KeyChord(.char("f"), .command).movesCaret)
    }

    @Test func displayUsesStandardModifierOrder() {
        #expect(KeyChord(.char("i"), [.command, .option, .shift, .control]).displayString == "⌃⌥⇧⌘I")
    }

    @Test func titlesNameTheSkipInterval() {
        #expect(ShortcutAction.rewind.title(skipInterval: 15) == "Rewind 15 s")
        #expect(ShortcutAction.fastForward.title() == "Fast-Forward 10 s")
        #expect(KeyBindings.skipIntervalChoices == [5, 10, 15, 30])
    }
}
