import Foundation
import SwiftData

public enum CatalogueError: LocalizedError, Equatable {
    case emptyName
    case duplicateTag(String)
    case duplicateCategory(String)
    case queueIsFixed
    case cannotMergeIntoItself

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "A name is required."
        case .queueIsFixed: return "The queue cannot be renamed or deleted."
        case .cannotMergeIntoItself: return "Choose at least one other tag to merge."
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

    /// Saved playlists only; the queue is never listed.
    public func playlists() -> [Playlist] {
        allPlaylists().filter { !$0.isQueue }
    }

    /// The one queue, created on first use. Should more than one ever exist (e.g. after a sync), the oldest
    /// survives and absorbs the others' items.
    public func queue() -> Playlist {
        let queues = allPlaylists().filter(\.isQueue)
        guard let first = queues.first else {
            let queue = Playlist(name: "Queue", isQueue: true)
            context.insert(queue)
            save()
            return queue
        }
        for extra in queues.dropFirst() {
            add(extra.orderedItems, to: first)
            context.delete(extra)
        }
        if queues.count > 1 { save() }
        return first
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
        thumbnail: Data? = nil,
        dateCreated: Date? = nil
    ) -> MediaItem {
        let item = MediaItem(
            title: title, kind: kind, duration: duration, dateCreated: dateCreated, path: path, bookmark: bookmark,
            thumbnail: thumbnail
        )
        context.insert(item)
        save()
        return item
    }

    public func rename(_ item: MediaItem, to title: String) throws {
        item.title = try Self.cleaned(title)
        save()
    }

    /// Records the creation date read from the file (`nil`: the file has none), so it is not read again.
    public func setDateCreated(_ date: Date?, for item: MediaItem) {
        item.dateCreated = date
        item.dateCreatedChecked = true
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

    /// Reorders categories; same semantics as `Array.move(fromOffsets:toOffset:)` over `categories()`.
    public func moveCategories(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let ordered = Self.moved(categories(), fromOffsets: offsets, toOffset: destination)
        for (position, category) in ordered.enumerated() where category.position != position {
            category.position = position
        }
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

    /// Moves several tags at once. Refused as a whole if any name would clash in the destination.
    public func move(_ tags: [Tag], to category: TagCategory?) throws {
        let moving = tags.filter { $0.category?.id != category?.id }
        guard !moving.isEmpty else { return }
        let movingIDs = Set(moving.map(\.id))
        var names: [String] = self.tags()
            .filter { $0.category?.id == category?.id && !movingIDs.contains($0.id) }
            .map(\.name)
        for tag in moving {
            if names.contains(where: { Self.sameName($0, tag.name) }) {
                throw CatalogueError.duplicateTag(tag.name)
            }
            names.append(tag.name)
        }
        for tag in moving {
            tag.category = category
        }
        save()
    }

    /// Gives every item of `tags` the tag `target`, then deletes `tags`. No media is lost.
    public func merge(_ tags: [Tag], into target: Tag) throws {
        let others = tags.filter { $0.id != target.id }
        guard !others.isEmpty else { throw CatalogueError.cannotMergeIntoItself }
        for tag in others {
            for item in tag.items where !item.tags.contains(where: { $0.id == target.id }) {
                item.tags.append(target)
            }
            context.delete(tag)
        }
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
        guard !playlist.isQueue else { throw CatalogueError.queueIsFixed }
        playlist.name = try Self.cleaned(name)
        save()
    }

    /// Deletes a saved playlist (never its media). The queue cannot be deleted; asking does nothing.
    public func delete(_ playlist: Playlist) {
        guard !playlist.isQueue else { return }
        context.delete(playlist)
        save()
    }

    /// Appends `items` in order, skipping any already in the playlist (and repeats within `items`).
    @discardableResult
    public func add(_ items: [MediaItem], to playlist: Playlist) -> AddResult {
        var present = Set(playlist.entries.compactMap { $0.item?.id })
        var position = (playlist.entries.map(\.position).max() ?? -1) + 1
        var added: [MediaItem] = []
        var skipped = 0
        for item in items {
            guard present.insert(item.id).inserted else {
                skipped += 1
                continue
            }
            let entry = PlaylistEntry(position: position, item: item)
            context.insert(entry)
            entry.playlist = playlist
            position += 1
            added.append(item)
        }
        save()
        return AddResult(added: added.map(\.id), skipped: skipped)
    }

    /// Inserts `item` right after `anchor` (or appends it when `anchor` is nil or not in the playlist).
    /// Does nothing if the item is already present.
    @discardableResult
    public func insert(_ item: MediaItem, after anchor: MediaItem?, in playlist: Playlist) -> Bool {
        guard !playlist.contains(item) else { return false }
        var ordered = playlist.orderedEntries
        let index = anchor.flatMap { anchor in ordered.firstIndex { $0.item?.id == anchor.id } }
            .map { $0 + 1 } ?? ordered.count
        let entry = PlaylistEntry(position: index, item: item)
        context.insert(entry)
        entry.playlist = playlist
        ordered.insert(entry, at: index)
        renumber(ordered)
        save()
        return true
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
        let before = playlist.orderedEntries
        let ordered = Self.moved(before, fromOffsets: offsets, toOffset: destination)
        guard ordered.map(\.id) != before.map(\.id) else { return }
        renumber(ordered)
        save()
    }

    // MARK: Private

    private func allPlaylists() -> [Playlist] {
        (try? context.fetch(FetchDescriptor<Playlist>(sortBy: [SortDescriptor(\.dateCreated)]))) ?? []
    }

    private func renumber(_ entries: [PlaylistEntry]) {
        for (position, entry) in entries.enumerated() where entry.position != position {
            entry.position = position
        }
    }

    /// The tag with this name in the category (`nil`: among uncategorised tags), compared as names are for
    /// uniqueness.
    public func tag(named name: String, in category: TagCategory?) -> Tag? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return tags().first { $0.category?.id == category?.id && Self.sameName($0.name, name) }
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

    /// `Array.move(fromOffsets:toOffset:)` without SwiftUI: `destination` is an offset before the move.
    static func moved<T>(_ array: [T], fromOffsets offsets: IndexSet, toOffset destination: Int) -> [T] {
        var ordered = array
        let valid = offsets.filter { ordered.indices.contains($0) }
        guard !valid.isEmpty else { return array }
        let moving = valid.map { ordered[$0] }
        for index in valid.reversed() {
            ordered.remove(at: index)
        }
        let insertion = min(max(destination - valid.filter { $0 < destination }.count, 0), ordered.count)
        ordered.insert(contentsOf: moving, at: insertion)
        return ordered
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

/// What an add changed: the items appended (in order) and how many were skipped as already present.
public struct AddResult: Equatable, Sendable {
    public let added: [UUID]
    public let skipped: Int

    public init(added: [UUID], skipped: Int) {
        self.added = added
        self.skipped = skipped
    }

    public var addedCount: Int { added.count }

    /// "Added 14, 3 already in queue", for the status bar.
    public func summary(listName: String = "queue") -> String {
        switch (added.count, skipped) {
        case (0, 0): return "Nothing to add"
        case (0, let skipped): return skipped == 1 ? "Already in \(listName)" : "All \(skipped) already in \(listName)"
        case (let added, 0): return "Added \(added)"
        case (let added, let skipped): return "Added \(added), \(skipped) already in \(listName)"
        }
    }
}
