import Foundation

public enum CaptionError: LocalizedError, Equatable {
    case several
    case unsupported(String)
    case unreadable(String)
    case missing(String)

    public var errorDescription: String? {
        switch self {
        case .several: return "Add one subtitle file at a time."
        case .unsupported(let name): return "“\(name)” can’t be used. Subtitles must be SRT or VTT."
        case .unreadable(let name): return "No subtitles could be read from “\(name)”."
        case .missing(let name): return "The subtitles “\(name)” could not be found."
        }
    }
}

/// Files dropped on a video, told apart: subtitles for it, and the rest, to import.
public struct CaptionDrop: Equatable, Sendable {
    public let captions: [URL]
    public let others: [URL]

    /// The formats Alfie reads, by extension.
    public static let supportedExtensions = ["srt", "vtt"]
    /// Known to be subtitles, so the message can say that rather than "not playable media".
    private static let otherExtensions = ["ass", "ssa", "sub", "idx", "sup", "sbv", "smi", "ttml", "dfxp"]

    public init(_ urls: [URL]) {
        let isCaption = { (url: URL) in
            (Self.supportedExtensions + Self.otherExtensions).contains(url.pathExtension.lowercased())
        }
        captions = urls.filter(isCaption)
        others = urls.filter { !isCaption($0) }
    }

    /// Nothing in it can be imported.
    public var isOnlyCaptions: Bool { !captions.isEmpty && others.isEmpty }

    static func isSupported(_ url: URL) -> Bool { supportedExtensions.contains(url.pathExtension.lowercased()) }

    /// The one subtitle file to add, or `nil` if there is none.
    public func caption() throws -> URL? {
        if let wrong = captions.first(where: { !Self.isSupported($0) }) {
            throw CaptionError.unsupported(wrong.lastPathComponent)
        }
        guard captions.count < 2 else { throw CaptionError.several }
        return captions.first
    }
}
