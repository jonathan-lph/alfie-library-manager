import AppKit
import MediaCatalogueKit
import SwiftUI

/// Poster frame or artwork, else a placeholder for the kind. 16:9, rounded. Video frames are fitted on black,
/// so a vertical (or 4:3) video shows whole with bars at the sides; artwork fills the frame.
struct Thumbnail: View {
    let item: MediaItem

    var body: some View {
        let image = ThumbnailCache.shared.image(for: item)
        ZStack {
            Rectangle().fill(image != nil && item.kind == .video ? AnyShapeStyle(.black) : AnyShapeStyle(.quaternary))
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: item.kind == .video ? .fit : .fill)
            } else {
                Image(systemName: item.kind == .video ? "film" : "music.note")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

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
