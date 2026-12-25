import Foundation

/// Everything the user can bind a shortcut to.
public enum ShortcutAction: String, CaseIterable, Codable, Sendable, Identifiable {
    case playPause
    case rewind
    case fastForward
    case nextItem
    case previousItem
    case volumeUp
    case volumeDown
    case mute
    case showSubtitles
    case largerSubtitles
    case smallerSubtitles
    case addSelectionToQueue
    case showQueue
    case toggleTagPanel
    case find
    case importMedia

    public var id: String { rawValue }

    /// Menu and settings title. Rewind and fast-forward name the skip interval.
    public func title(skipInterval: TimeInterval = KeyBindings.defaultSkipInterval) -> String {
        let seconds = Int(skipInterval)
        switch self {
        case .playPause: return "Play / Pause"
        case .rewind: return "Rewind \(seconds) s"
        case .fastForward: return "Fast-Forward \(seconds) s"
        case .nextItem: return "Next Item"
        case .previousItem: return "Previous Item"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .mute: return "Mute"
        case .showSubtitles: return "Show / Hide Subtitles"
        case .largerSubtitles: return "Larger Subtitles"
        case .smallerSubtitles: return "Smaller Subtitles"
        case .addSelectionToQueue: return "Add Selection to Queue"
        case .showQueue: return "Show / Hide Queue"
        case .toggleTagPanel: return "Show / Hide Details"
        case .find: return "Find"
        case .importMedia: return "Import Media…"
        }
    }
}

/// A key plus modifiers, independent of AppKit so it can be tested and persisted.
public struct KeyChord: Hashable, Codable, Sendable, CustomStringConvertible {
    public enum Key: Hashable, Codable, Sendable {
        /// A printable key, stored lowercased ("k", "1", ",").
        case character(String)
        case space, leftArrow, rightArrow, upArrow, downArrow
        case returnKey, escape, delete, forwardDelete, tab
        case home, end, pageUp, pageDown

        public static func char(_ value: String) -> Key { .character(value.lowercased()) }

        var symbol: String {
            switch self {
            // The +/= key is shown as macOS shows it for Zoom In.
            case .character("="): return "+"
            case .character(let value): return value.uppercased()
            case .space: return "Space"
            case .leftArrow: return "←"
            case .rightArrow: return "→"
            case .upArrow: return "↑"
            case .downArrow: return "↓"
            case .returnKey: return "↩"
            case .escape: return "⎋"
            case .delete: return "⌫"
            case .forwardDelete: return "⌦"
            case .tab: return "⇥"
            case .home: return "↖"
            case .end: return "↘"
            case .pageUp: return "⇞"
            case .pageDown: return "⇟"
            }
        }
    }

    public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    public var key: Key
    public var modifiers: Modifiers

    public init(_ key: Key, _ modifiers: Modifiers = []) {
        if case .character(let value) = key {
            self.key = .character(value.lowercased())
        } else {
            self.key = key
        }
        self.modifiers = modifiers
    }

    /// "Space", "⌘→", "⌥⌘I", in the standard macOS modifier order.
    public var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + key.symbol
    }

    public var description: String { displayString }

    /// Chords without ⌘ or ⌃ act only while the player has focus; otherwise the key keeps its usual meaning.
    public var requiresPlayerFocus: Bool {
        modifiers.isDisjoint(with: [.command, .control])
    }

    /// Arrows that move or select in a text field, which they do whatever they are bound to.
    public var movesCaret: Bool {
        [.leftArrow, .rightArrow, .upArrow, .downArrow].contains(key) && !modifiers.contains(.control)
    }
}

public enum KeyBindingError: LocalizedError, Equatable {
    case usedBy(ShortcutAction)
    case reserved(KeyChord)

    public var errorDescription: String? {
        switch self {
        case .usedBy(let action):
            return "That shortcut is already used by “\(action.title())”."
        case .reserved(let chord):
            return "\(chord.displayString) is a system shortcut and cannot be assigned."
        }
    }
}

/// The user's shortcut assignments. Pure value: the app persists it (`Codable`) and routes key presses
/// through `action(for:)`. An action may be unassigned; no chord is ever used twice.
public struct KeyBindings: Equatable, Codable, Sendable {
    public static let defaultSkipInterval: TimeInterval = 10
    public static let skipIntervalChoices: [TimeInterval] = [5, 10, 15, 30]

    private var chords: [ShortcutAction: KeyChord]

    public init() {
        chords = Self.defaultChords
    }

    public static let defaults = KeyBindings()

    static let defaultChords: [ShortcutAction: KeyChord] = [
        .playPause: KeyChord(.space),
        .rewind: KeyChord(.leftArrow),
        .fastForward: KeyChord(.rightArrow),
        .nextItem: KeyChord(.rightArrow, .command),
        .previousItem: KeyChord(.leftArrow, .command),
        .volumeUp: KeyChord(.upArrow, .command),
        .volumeDown: KeyChord(.downArrow, .command),
        // .mute: unassigned — ⌘M is Minimise.
        // .showSubtitles: unassigned.
        .largerSubtitles: KeyChord(.char("=")),
        .smallerSubtitles: KeyChord(.char("-")),
        .addSelectionToQueue: KeyChord(.returnKey, .command),
        .showQueue: KeyChord(.char("u"), .command),
        .toggleTagPanel: KeyChord(.char("i"), [.option, .command]),
        .find: KeyChord(.char("f"), .command),
        .importMedia: KeyChord(.char("o"), .command),
    ]

    /// Fixed system and app shortcuts that can never be assigned.
    public static let reserved: Set<KeyChord> = {
        var set: Set<KeyChord> = [
            KeyChord(.escape), KeyChord(.delete), KeyChord(.forwardDelete),
            KeyChord(.tab), KeyChord(.tab, .shift),
            KeyChord(.char("z"), [.shift, .command]),
            KeyChord(.char("h"), [.option, .command]),
            KeyChord(.char("f"), [.control, .command]),
            KeyChord(.tab, .command), KeyChord(.space, .command),
        ]
        for key in ["a", "q", "w", ",", "c", "v", "x", "z", "h", "m", "n", "`", "?"] {
            set.insert(KeyChord(.char(key), .command))
        }
        return set
    }()

    public func chord(for action: ShortcutAction) -> KeyChord? {
        chords[action]
    }

    /// "+" also finds what "=" is bound to: it is the same key with ⇧, and a key of its own on number pads and
    /// some keyboards.
    public func action(for chord: KeyChord) -> ShortcutAction? {
        if let action = chords.first(where: { $0.value == chord })?.key { return action }
        guard chord.key == .character("+") else { return nil }
        let equals = KeyChord(.character("="), chord.modifiers.subtracting(.shift))
        return chords.first { $0.value == equals }?.key
    }

    /// Assigns `chord` to `action`. Refused, naming the conflict, if another action or the system uses it.
    public mutating func set(_ chord: KeyChord, for action: ShortcutAction) throws {
        if Self.reserved.contains(chord) { throw KeyBindingError.reserved(chord) }
        if let other = self.action(for: chord), other != action { throw KeyBindingError.usedBy(other) }
        chords[action] = chord
    }

    /// Leaves `action` without a shortcut; it stays available from the menus.
    public mutating func clear(_ action: ShortcutAction) {
        chords[action] = nil
    }

    public mutating func restoreDefaults() {
        chords = Self.defaultChords
    }

    // MARK: Codable — a list, so unknown actions from a newer version are skipped instead of failing.

    private struct Entry: Codable {
        var action: String
        var chord: KeyChord?
    }

    public init(from decoder: any Decoder) throws {
        let entries = try decoder.singleValueContainer().decode([Entry].self)
        var chords: [ShortcutAction: KeyChord] = [:]
        var seen: Set<ShortcutAction> = []
        for entry in entries {
            guard let action = ShortcutAction(rawValue: entry.action) else { continue }
            seen.insert(action)
            if let chord = entry.chord, !Self.reserved.contains(chord), !chords.values.contains(chord) {
                chords[action] = chord
            }
        }
        // Actions this data did not know about get their default, if it is still free.
        for action in ShortcutAction.allCases where !seen.contains(action) {
            if let chord = Self.defaultChords[action], !chords.values.contains(chord) {
                chords[action] = chord
            }
        }
        self.chords = chords
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(ShortcutAction.allCases.map { Entry(action: $0.rawValue, chord: chords[$0]) })
    }
}
