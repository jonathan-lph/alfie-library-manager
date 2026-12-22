import AppKit
import MediaCatalogueKit

/// Decoded thumbnails by item. Thumbnails live in external storage, so reading `item.thumbnail` loads a file
/// and decoding it costs more; without the cache every redraw of every visible card did both.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private final class Entry {
        let image: NSImage?
        init(_ image: NSImage?) { self.image = image }
    }

    private let cache: NSCache<NSUUID, Entry> = {
        let cache = NSCache<NSUUID, Entry>()
        cache.countLimit = 1_000
        return cache
    }()

    func image(for item: MediaItem) -> NSImage? {
        let key = item.id as NSUUID
        if let entry = cache.object(forKey: key) { return entry.image }
        let image = item.thumbnail.flatMap(NSImage.init(data:))
        cache.setObject(Entry(image), forKey: key)
        return image
    }
}
