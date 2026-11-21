import Foundation
import SwiftData

public enum CatalogueError: LocalizedError, Equatable {
    case emptyName
    case duplicateTag(String)
    case duplicateCategory(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "A name is required."
        case .duplicateTag(let name): return "A tag named “\(name)” already exists in this category."
        case .duplicateCategory(let name): return "A category named “\(name)” already exists."
        }
    }
}

/// Every change to the catalogue goes through here.
@MainActor
public final class CatalogueStore {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    // MARK: Reading

    public func items() -> [MediaItem] {
        (try? context.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.title)]))) ?? []
    }

    public func tags() -> [Tag] {
        (try? context.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)]))) ?? []
    }

    public func categories() -> [TagCategory] {
        (try? context.fetch(FetchDescriptor<TagCategory>(sortBy: [SortDescriptor(\.position)]))) ?? []
    }

    public func playlists() -> [Playlist] {
        (try? context.fetch(FetchDescriptor<Playlist>(sortBy: [SortDescriptor(\.dateCreated)]))) ?? []
    }

    public func containsItem(atPath path: String) -> Bool {
        let descriptor = FetchDescriptor<MediaItem>(predicate: #Predicate { $0.path == path })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    // MARK: Media

    @discardableResult
    public func addItem(
        title: String,
        kind: MediaKind,
        duration: TimeInterval,
        path: String,
        bookmark: Data?,
        thumbnail: Data? = nil
    ) -> MediaItem {
        let item = MediaItem(
            title: title, kind: kind, duration: duration, path: path, bookmark: bookmark, thumbnail: thumbnail
        )
        context.insert(item)
        save()
        return item
    }

    public func rename(_ item: MediaItem, to title: String) throws {
        item.title = try Self.cleaned(title)
        save()
    }

    /// Removes the records only; the linked files are left untouched.
    public func delete(_ items: [MediaItem]) {
        for item in items {
            context.delete(item)
        }
        save()
    }

    // MARK: Tag categories

    @discardableResult
    public func createCategory(named name: String, color: TagColor? = nil) throws -> TagCategory {
        let name = try Self.cleaned(name)
        let existing = categories()
        guard !existing.contains(where: { Self.sameName($0.name, name) }) else {
            throw CatalogueError.duplicateCategory(name)
        }
        // Grey is reserved for uncategorised tags.
        let palette = TagColor.allCases.filter { $0 != .gray }
        let category = TagCategory(
            name: name,
            color: color ?? palette[existing.count % palette.count],
            position: (existing.map(\.position).max() ?? -1) + 1
        )
        context.insert(category)
        save()
        return category
    }

    public func rename(_ category: TagCategory, to name: String) throws {
        let name = try Self.cleaned(name)
        guard !categories().contains(where: { $0.id != category.id && Self.sameName($0.name, name) }) else {
            throw CatalogueError.duplicateCategory(name)
        }
        category.name = name
        save()
    }

    public func setColor(_ color: TagColor, for category: TagCategory) {
        category.color = color
        save()
    }

    /// Deletes the category only; its tags stay, uncategorised.
    public func delete(_ category: TagCategory) {
        for tag in category.tags {
            tag.category = nil
        }
        context.delete(category)
        save()
    }

    // MARK: Tags

    /// Tag names are unique within their category (or among uncategorised tags).
    @discardableResult
    public func createTag(named name: String, in category: TagCategory? = nil) throws -> Tag {
        let name = try Self.cleaned(name)
        try ensureNoTag(named: name, in: category, except: nil)
        let tag = Tag(name: name)
        context.insert(tag)
        tag.category = category
        save()
        return tag
    }

    public func rename(_ tag: Tag, to name: String) throws {
        let name = try Self.cleaned(name)
        try ensureNoTag(named: name, in: tag.category, except: tag)
        tag.name = name
        save()
    }

    public func move(_ tag: Tag, to category: TagCategory?) throws {
        guard tag.category?.id != category?.id else { return }
        try ensureNoTag(named: tag.name, in: category, except: tag)
        tag.category = category
        save()
    }

    public func delete(_ tag: Tag) {
        context.delete(tag)
        save()
    }

    public func setTag(_ tag: Tag, assigned: Bool, on items: [MediaItem]) {
        for item in items {
            let has = item.tags.contains { $0.id == tag.id }
            if assigned, !has {
                item.tags.append(tag)
            } else if !assigned, has {
                item.tags.removeAll { $0.id == tag.id }
            }
        }
        save()
    }

    // MARK: Playlists

    @discardableResult
    public func createPlaylist(named name: String) throws -> Playlist {
        let playlist = Playlist(name: try Self.cleaned(name))
        context.insert(playlist)
        save()
        return playlist
    }

    public func rename(_ playlist: Playlist, to name: String) throws {
        playlist.name = try Self.cleaned(name)
        save()
    }

    public func delete(_ playlist: Playlist) {
        context.delete(playlist)
        save()
    }

    public func add(_ items: [MediaItem], to playlist: Playlist) {
        var position = (playlist.entries.map(\.position).max() ?? -1) + 1
        for item in items {
            let entry = PlaylistEntry(position: position, item: item)
            context.insert(entry)
            entry.playlist = playlist
            position += 1
        }
        save()
    }

    public func remove(_ entries: [PlaylistEntry], from playlist: Playlist) {
        let ids = Set(entries.map(\.id))
        let remaining = playlist.orderedEntries.filter { !ids.contains($0.id) }
        for entry in entries {
            context.delete(entry)
        }
        renumber(remaining)
        save()
    }

    /// Same semantics as `Array.move(fromOffsets:toOffset:)`: `destination` is an offset in the list before the move.
    public func moveEntries(in playlist: Playlist, fromOffsets offsets: IndexSet, toOffset destination: Int) {
        var ordered = playlist.orderedEntries
        let valid = offsets.filter { ordered.indices.contains($0) }
        guard !valid.isEmpty else { return }
        let moving = valid.map { ordered[$0] }
        for index in valid.reversed() {
            ordered.remove(at: index)
        }
        let insertion = min(max(destination - valid.filter { $0 < destination }.count, 0), ordered.count)
        ordered.insert(contentsOf: moving, at: insertion)
        renumber(ordered)
        save()
    }

    // MARK: Private

    private func renumber(_ entries: [PlaylistEntry]) {
        for (position, entry) in entries.enumerated() where entry.position != position {
            entry.position = position
        }
    }

    private func ensureNoTag(named name: String, in category: TagCategory?, except: Tag?) throws {
        let clash = tags().contains {
            $0.id != except?.id && $0.category?.id == category?.id && Self.sameName($0.name, name)
        }
        if clash { throw CatalogueError.duplicateTag(name) }
    }

    private func save() {
        try? context.save()
    }

    private static func cleaned(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CatalogueError.emptyName }
        return trimmed
    }

    private static func sameName(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
