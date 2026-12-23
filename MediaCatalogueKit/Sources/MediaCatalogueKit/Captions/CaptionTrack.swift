import Foundation

// "Captions" in the code, "Subtitles" to the user: here a subtitle is already the tags under a title.

/// One piece of text and when it shows, in seconds.
public struct CaptionCue: Equatable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String

    public init(start: TimeInterval, end: TimeInterval, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// A subtitle file's cues, in start order.
public struct CaptionTrack: Equatable, Sendable {
    public let cues: [CaptionCue]

    /// Cues with no text, or that end before they start, are dropped.
    public init(cues: [CaptionCue]) {
        self.cues = cues.filter { $0.end > $0.start && !$0.text.isEmpty }.sorted { $0.start < $1.start }
    }

    public var isEmpty: Bool { cues.isEmpty }

    /// What shows at `time`: every cue that has started and not ended, one under the other.
    public func text(at time: TimeInterval) -> String? {
        let showing = cues.prefix { $0.start <= time }.filter { time < $0.end }
        return showing.isEmpty ? nil : showing.map(\.text).joined(separator: "\n")
    }

    /// Every time at which the text can change, in order.
    public var boundaries: [TimeInterval] {
        Set(cues.flatMap { [$0.start, $0.end] }).sorted()
    }
}
