/// How large subtitles are drawn, as a percentage of their normal size. Always one of `steps`.
public struct CaptionSize: Equatable, Sendable {
    public static let steps = Array(stride(from: 50, through: 200, by: 25))
    public static let normal = CaptionSize(percent: 100)

    public let percent: Int

    /// The nearest step, so a stored value from another version still gives a usable size.
    public init(percent: Int) {
        self.percent = Self.steps.min { abs($0 - percent) < abs($1 - percent) } ?? 100
    }

    public var scale: Double { Double(percent) / 100 }

    /// The next step up, or this size at the largest.
    public var larger: CaptionSize { CaptionSize(percent: Self.steps.first { $0 > percent } ?? percent) }

    /// The next step down, or this size at the smallest.
    public var smaller: CaptionSize { CaptionSize(percent: Self.steps.last { $0 < percent } ?? percent) }
}
