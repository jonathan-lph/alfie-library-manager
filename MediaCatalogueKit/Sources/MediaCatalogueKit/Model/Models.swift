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

    /// The colours a new category is given in turn. Stored but no longer shown.
    public static let palette = allCases.filter { $0 != .gray }
}

public extension Array where Element == Tag {
    /// By name, as people sort (case-insensitive, "Track 2" before "Track 10").
    var sortedByName: [Tag] {
        // Each name read once: a model's property goes through SwiftData, and a sort reads each about log₂(n) times.
        let names = map(\.name)
        return indices.sorted { names[$0].localizedStandardCompare(names[$1]) == .orderedAscending }.map { self[$0] }
    }
}

/// A media file linked into the catalogue. The file itself is never copied.
@Model
public final class MediaItem {
    public var id: UUID
    public var title: String
    public var kindRaw: String
    public var duration: TimeInterval
    public var dateAdded: Date
    /// When the recording was made, from the file's embedded metadata; `nil` when the file does not say.
    public var dateCreated: Date?
    /// Whether the file's metadata has been read for `dateCreated` (items imported before it existed are
    /// read once, later).
    public var dateCreatedChecked: Bool = false
    /// Last known location; the bookmark is the source of truth.
    public var path: String
    public var bookmark: Data?
    /// JPEG poster frame (video) or embedded artwork (audio); `nil` shows a generic placeholder.
    @Attribute(.externalStorage) public var thumbnail: Data?
    /// The subtitle file linked to a video, like the media: last known location, and the bookmark that finds it.
    /// `nil` when it has none.
    public var captionsPath: String?
    public var captionsBookmark: Data?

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
        dateCreated: Date? = nil,
        path: String,
        bookmark: Data? = nil,
        thumbnail: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.kindRaw = kind.rawValue
        self.duration = duration
        self.dateAdded = dateAdded
        self.dateCreated = dateCreated
        self.dateCreatedChecked = true
        self.path = path
        self.bookmark = bookmark
        self.thumbnail = thumbnail
    }

    public var kind: MediaKind {
        get { MediaKind(rawValue: kindRaw) ?? .audio }
        set { kindRaw = newValue.rawValue }
    }

    /// `dateCreated` for sorting: items without one sort before the oldest dated item.
    public var sortableDateCreated: Date { dateCreated ?? .distantPast }

    public var fileName: String { URL(fileURLWithPath: path).lastPathComponent }

    /// The linked subtitle file's name.
    public var captionsFileName: String? { captionsPath.map { URL(fileURLWithPath: $0).lastPathComponent } }

    public var tagIDs: Set<UUID> { Set(tags.map(\.id)) }

    public var sortedTags: [Tag] {
        tags.sortedByName
    }
}

/// A group of tags such as "Producer", "Actor" or "Genre".
@Model
public final class TagCategory {
    public var id: UUID
    public var name: String
    public var colorRaw: String
    /// Creation order; categories are listed by it.
    public var position: Int
    /// Featured categories' tags make up the subtitle under every title. Defaulted, so
    /// stores written before it open unchanged.
    public var isFeatured: Bool = false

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
        tags.sortedByName
    }

    /// The media that loses a tag if the category is deleted, each item once (for the confirmation).
    public var taggedItemCount: Int {
        Set(tags.flatMap { $0.items.map(\.id) }).count
    }

    /// The order categories are shown in: featured first, each part in creation order (`position`).
    public static func shownOrder(_ categories: [TagCategory]) -> [TagCategory] {
        let ordered = categories.sorted { $0.position < $1.position }
        return ordered.filter(\.isFeatured) + ordered.filter { !$0.isFeatured }
    }
}

/// How the Tags page orders each category's tags: by how many items have the tag, or by name, either
/// way round. Kept by the app.
public struct TagSort: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable {
        case amount, name
    }

    public var key: Key
    public var ascending: Bool

    public static let storageKey = "tagSort"

    /// Most-used first.
    public init(key: Key = .amount, ascending: Bool = false) {
        self.key = key
        self.ascending = ascending
    }

    /// "amount:desc" and the like.
    public var stored: String { "\(key.rawValue):\(ascending ? "asc" : "desc")" }

    public init?(stored: String) {
        let parts = stored.split(separator: ":").map(String.init)
        guard parts.count == 2, let key = Key(rawValue: parts[0]) else { return nil }
        self.init(key: key, ascending: parts[1] != "desc")
    }

    public func sorted(_ tags: [Tag]) -> [Tag] {
        let byName = tags.sortedByName
        switch key {
        case .name:
            return ascending ? byName : byName.reversed()
        case .amount:
            // Equal counts keep A–Z either way round.
            return byName.enumerated()
                .sorted { lhs, rhs in
                    let (a, b) = (lhs.element.items.count, rhs.element.items.count)
                    if a != b { return ascending ? a < b : a > b }
                    return lhs.offset < rhs.offset
                }
                .map(\.element)
        }
    }
}

@Model
public final class Tag {
    public var id: UUID
    public var name: String
    /// Always set: the store creates and moves tags only into a category. Optional because SwiftData
    /// relationships are.
    public var category: TagCategory?
    public var items: [MediaItem] = []

    public init(id: UUID = UUID(), name: String, category: TagCategory? = nil) {
        self.id = id
        self.name = name
        self.category = category
    }
}

/// An ordered list of media. Exactly one playlist is the queue (`isQueue`); the rest are saved playlists.
@Model
public final class Playlist {
    public var id: UUID
    public var name: String
    public var dateCreated: Date
    /// The one play queue. It is created by the store, never renamed or deleted, and hidden from `playlists()`.
    public var isQueue: Bool = false
    /// Queue only: the item playback is on (or resumes at). Persisted so playback resumes after relaunch.
    public var currentItemID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.playlist)
    public var entries: [PlaylistEntry] = []

    public init(id: UUID = UUID(), name: String, dateCreated: Date = .now, isQueue: Bool = false) {
        self.id = id
        self.name = name
        self.dateCreated = dateCreated
        self.isQueue = isQueue
    }

    public func contains(_ item: MediaItem) -> Bool {
        entries.contains { $0.item?.id == item.id }
    }

    public var orderedEntries: [PlaylistEntry] {
        entries.sorted { $0.position < $1.position }
    }

    public var orderedItems: [MediaItem] {
        orderedEntries.compactMap(\.item)
    }
}

/// One slot in a playlist. Entries carry the order; no playlist holds the same item twice.
@Model
public final class PlaylistEntry {
    public var id: UUID
    public var position: Int
    /// Queue only: where playback of this item was stopped, in seconds. It lives as long as the entry,
    /// so it is forgotten when the item leaves the queue. 0 means "from the start".
    public var resumePosition: TimeInterval = 0
    public var item: MediaItem?
    public var playlist: Playlist?

    public init(id: UUID = UUID(), position: Int, item: MediaItem) {
        self.id = id
        self.position = position
        self.item = item
    }
}

/// The catalogue's first versioned schema: the five models as they were when versioning began.
///
/// Changing a model in a way SwiftData cannot migrate on its own (a rename, a type change, a removed
/// property) needs a new version: freeze today's models as nested copies inside this enum, add
/// `CatalogueSchemaV2` with the new models, and a migration stage from V1 to V2 in `CatalogueMigrationPlan`.
/// Adding an optional or defaulted property needs none of this.
public enum CatalogueSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [MediaItem.self, Tag.self, TagCategory.self, Playlist.self, PlaylistEntry.self]
    }
}

/// How a store written by an older schema version reaches the current one. One version so far.
public enum CatalogueMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [CatalogueSchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}

public enum CatalogueContainer {
    public static let schema = Schema(versionedSchema: CatalogueSchemaV1.self)

    public static func make(inMemory: Bool) throws -> ModelContainer {
        try make(ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory))
    }

    /// A store in a file of its own, for tests that reopen it.
    public static func make(at url: URL) throws -> ModelContainer {
        try make(ModelConfiguration(schema: schema, url: url))
    }

    private static func make(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: CatalogueMigrationPlan.self, configurations: [configuration])
    }
}
