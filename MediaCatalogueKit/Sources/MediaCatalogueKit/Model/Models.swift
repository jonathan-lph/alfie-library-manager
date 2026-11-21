import Foundation
import SwiftData
import UniformTypeIdentifiers

public enum MediaKind: String, Codable, CaseIterable, Sendable {
    case audio
    case video

    /// The kind of a file, judged by its extension. `nil` means it is not playable media.
    public init?(url: URL) {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return nil }
        if type.conforms(to: .audio) {
            self = .audio
        } else if type.conforms(to: .movie) || type.conforms(to: .video) {
            self = .video
        } else {
            return nil
        }
    }
}

public enum TagColor: String, Codable, CaseIterable, Sendable {
    case red, orange, yellow, green, mint, blue, purple, pink, gray
}

/// A media file linked into the catalogue. The file itself is never copied.
@Model
public final class MediaItem {
    public var id: UUID
    public var title: String
    public var kindRaw: String
    public var duration: TimeInterval
    public var dateAdded: Date
    /// Last known location; the bookmark is the source of truth.
    public var path: String
    public var bookmark: Data?
    /// JPEG poster frame (video) or embedded artwork (audio); `nil` shows a generic placeholder.
    @Attribute(.externalStorage) public var thumbnail: Data?

    @Relationship(inverse: \Tag.items)
    public var tags: [Tag] = []

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.item)
    public var playlistEntries: [PlaylistEntry] = []

    public init(
        id: UUID = UUID(),
        title: String,
        kind: MediaKind,
        duration: TimeInterval = 0,
        dateAdded: Date = .now,
        path: String,
        bookmark: Data? = nil,
        thumbnail: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.kindRaw = kind.rawValue
        self.duration = duration
        self.dateAdded = dateAdded
        self.path = path
        self.bookmark = bookmark
        self.thumbnail = thumbnail
    }

    public var kind: MediaKind {
        get { MediaKind(rawValue: kindRaw) ?? .audio }
        set { kindRaw = newValue.rawValue }
    }

    public var fileName: String { URL(fileURLWithPath: path).lastPathComponent }

    public var tagIDs: Set<UUID> { Set(tags.map(\.id)) }

    public var sortedTags: [Tag] {
        tags.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// A group of tags such as "Producer", "Actor" or "Genre". Its colour is shared by its tags.
@Model
public final class TagCategory {
    public var id: UUID
    public var name: String
    public var colorRaw: String
    /// Creation order; categories are listed by it.
    public var position: Int

    @Relationship(deleteRule: .nullify, inverse: \Tag.category)
    public var tags: [Tag] = []

    public init(id: UUID = UUID(), name: String, color: TagColor = .blue, position: Int = 0) {
        self.id = id
        self.name = name
        self.colorRaw = color.rawValue
        self.position = position
    }

    public var color: TagColor {
        get { TagColor(rawValue: colorRaw) ?? .gray }
        set { colorRaw = newValue.rawValue }
    }

    public var sortedTags: [Tag] {
        tags.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

@Model
public final class Tag {
    public var id: UUID
    public var name: String
    /// `nil` means the tag is uncategorised.
    public var category: TagCategory?
    public var items: [MediaItem] = []

    public init(id: UUID = UUID(), name: String, category: TagCategory? = nil) {
        self.id = id
        self.name = name
        self.category = category
    }

    /// Tags take their category's colour; uncategorised tags are grey.
    public var color: TagColor { category?.color ?? .gray }
}

@Model
public final class Playlist {
    public var id: UUID
    public var name: String
    public var dateCreated: Date

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.playlist)
    public var entries: [PlaylistEntry] = []

    public init(id: UUID = UUID(), name: String, dateCreated: Date = .now) {
        self.id = id
        self.name = name
        self.dateCreated = dateCreated
    }

    public var orderedEntries: [PlaylistEntry] {
        entries.sorted { $0.position < $1.position }
    }

    public var orderedItems: [MediaItem] {
        orderedEntries.compactMap(\.item)
    }
}

/// One slot in a playlist. Entries, not items, carry the order, so an item may repeat.
@Model
public final class PlaylistEntry {
    public var id: UUID
    public var position: Int
    public var item: MediaItem?
    public var playlist: Playlist?

    public init(id: UUID = UUID(), position: Int, item: MediaItem) {
        self.id = id
        self.position = position
        self.item = item
    }
}

public enum CatalogueContainer {
    public static let schema = Schema([MediaItem.self, Tag.self, TagCategory.self, Playlist.self, PlaylistEntry.self])

    public static func make(inMemory: Bool) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
