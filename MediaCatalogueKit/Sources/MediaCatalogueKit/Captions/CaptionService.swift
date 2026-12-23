import Foundation

/// Gives playback an item's subtitles.
@MainActor
public protocol CaptionLoading: AnyObject {
    /// `nil` when the item has none linked; throws when the linked file cannot be used.
    func track(for item: MediaItem) throws -> CaptionTrack?
}

/// Links subtitle files to videos and reads them. A link works like the media's: the file is found through
/// its bookmark, only ever read, and never copied. A video has one at most.
@MainActor
public final class CaptionService: CaptionLoading {
    private let store: CatalogueStore
    private let opener: LinkedFileOpener
    private let bookmarks: any BookmarkCreating

    /// A feature film's subtitles are around 100 KB, so anything this large is some other file.
    static let maximumSize = 5_000_000

    public init(
        store: CatalogueStore,
        resolver: any BookmarkResolving = FileBookmarkResolver(),
        bookmarks: any BookmarkCreating = FileBookmarks()
    ) {
        self.store = store
        self.bookmarks = bookmarks
        opener = LinkedFileOpener(resolver: resolver, bookmarks: bookmarks)
    }

    /// Links the file to `item`, in place of any it had. A file that cannot be used changes nothing.
    public func link(_ url: URL, to item: MediaItem) throws {
        let url = url.standardizedFileURL
        guard CaptionDrop.isSupported(url) else { throw CaptionError.unsupported(url.lastPathComponent) }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        _ = try Self.read(url)
        store.setCaptions(path: url.path, bookmark: bookmarks.bookmark(for: url), for: item)
    }

    /// Removes the link; the file is left as it is.
    public func unlink(from item: MediaItem) {
        store.setCaptions(path: nil, bookmark: nil, for: item)
    }

    public func track(for item: MediaItem) throws -> CaptionTrack? {
        guard let path = item.captionsPath else { return nil }
        guard let file = opener.open(path: path, bookmark: item.captionsBookmark) else {
            throw CaptionError.missing(item.captionsFileName ?? "")
        }
        defer { if file.isScoped { file.url.stopAccessingSecurityScopedResource() } }
        if path != file.url.path || file.renewedBookmark != nil {
            store.setCaptions(path: file.url.path, bookmark: file.renewedBookmark ?? item.captionsBookmark, for: item)
        }
        return try Self.read(file.url)
    }

    private static func read(_ url: URL) throws -> CaptionTrack {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumSize,
              let data = try? Data(contentsOf: url), case let track = CaptionParser.track(from: data), !track.isEmpty
        else { throw CaptionError.unreadable(url.lastPathComponent) }
        return track
    }
}
