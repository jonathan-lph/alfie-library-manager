import Foundation
import SwiftData

public enum CatalogueError: LocalizedError, Equatable {
    case emptyName
    case duplicateTag(String)
    case duplicateCategory(String)
    case queueIsFixed
    case cannotMergeIntoItself
    /// The store could not be read, so a change that depends on what it holds was refused.
    case readFailed(String)
    case saveFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "A name is required."
        case .queueIsFixed: return "The queue cannot be renamed or deleted."
        case .cannotMergeIntoItself: return "Choose at least one other tag to merge."
        case .duplicateTag(let name): return "A tag named “\(name)” already exists in this category."
        case .duplicateCategory(let name): return "A category named “\(name)” already exists."
        case .readFailed(let reason): return "Could not read the catalogue: \(reason)"
        case .saveFailed(let reason): return "Could not save your changes: \(reason)"
        }
    }
}

/// What the store reads from and saves to: the model context, or a test double that fails on demand.
@MainActor
protocol StoreBackend: AnyObject {
    func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T]
    func fetchCount<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> Int
    func save() throws
}

extension ModelContext: StoreBackend {}

/// Every change to the catalogue goes through here.
///
/// A failed read or save never passes silently: it is reported through `onError` (the app shows it). Reads
/// that a write depends on (the queue, name uniqueness, duplicate paths) refuse the write when they fail.
@MainActor
public final class CatalogueStore {
    public let context: ModelContext
    private let backend: StoreBackend

    /// Called with a `CatalogueError` (`.readFailed` or `.saveFailed`) when the store cannot be read or
    /// saved. Every failed save is reported; failed reads only once until a read succeeds again, since views
    /// read on every redraw.
    public var onError: ((CatalogueError) -> Void)?
    private var readIsFailing = false

    public convenience init(context: ModelContext) {
        self.init(context: context, backend: context)
    }

    init(context: ModelContext, backend: StoreBackend) {
        self.context = context
        self.backend = backend
    }

    // MARK: Reading

    /// Reading failures return an empty list and are reported through `onError`.
    public func items() -> [MediaItem] {
        listed { try fetchItems() }
    }

    public func tags() -> [Tag] {
        listed { try fetchTags() }
    }

    public func categories() -> [TagCategory] {
        listed { try fetchCategories() }
    }

    /// Saved playlists only; the queue is never listed.
    public func playlists() -> [Playlist] {
        listed { try fetchPlaylists() }.filter { !$0.isQueue }
    }

    /// The one queue, created on first use. Should more than one ever exist (e.g. after a sync), the oldest
    /// survives and absorbs the others' items.
    ///
    /// If the playlists cannot be read, nothing is created: the error is reported and an empty queue that is
    /// not part of the catalogue is returned. Adding to it does nothing.
    public func queue() -> Playlist {
        guard let queues = try? fetchPlaylists().filter(\.isQueue) else {
            return Playlist(name: "Queue", isQueue: true)
        }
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

    // MARK: Looking up by ID

    public func item(id: UUID) -> MediaItem? {
        first(#Predicate<MediaItem> { $0.id == id })
    }

    /// The items with these IDs, in the order given; unknown IDs and repeats are skipped.
    public func items(ids: [UUID]) -> [MediaItem] {
        guard !ids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<MediaItem>(predicate: #Predicate { ids.contains($0.id) })
        let found = listed { try read { try backend.fetch(descriptor) } }
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<UUID>()
        return ids.compactMap { seen.insert($0).inserted ? byID[$0] : nil }
    }

    public func tag(id: UUID) -> Tag? {
        first(#Predicate<Tag> { $0.id == id })
    }

    public func category(id: UUID) -> TagCategory? {
        first(#Predicate<TagCategory> { $0.id == id })
    }

    /// A saved playlist; the queue is never returned (use `queue()`).
    public func playlist(id: UUID) -> Playlist? {
        first(#Predicate<Playlist> { $0.id == id && !$0.isQueue })
    }

    private func first<T: PersistentModel>(_ predicate: Predicate<T>) -> T? {
        var descriptor = FetchDescriptor<T>(predicate: predicate)
        descriptor.fetchLimit = 1
        return listed { try read { try backend.fetch(descriptor) } }.first
    }

    /// True if an item links to `path`. When the store cannot be read this also answers true (and reports
    /// the error), so an import does not add a second record for the same file.
    public func containsItem(atPath path: String) -> Bool {
        let descriptor = FetchDescriptor<MediaItem>(predicate: #Predicate { $0.path == path })
        return (try? read { try backend.fetchCount(descriptor) > 0 }) ?? true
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
        dateCreated: Date? = nil,
        saving: Bool = true
    ) -> MediaItem {
        let item = MediaItem(
            title: title, kind: kind, duration: duration, dateCreated: dateCreated, path: path, bookmark: bookmark,
            thumbnail: thumbnail
        )
        context.insert(item)
        if saving { save() }
        return item
    }

    public func rename(_ item: MediaItem, to title: String) throws {
        item.title = try Self.cleaned(title)
        save()
    }

    /// Records where the file is now, and a new bookmark for it if one was made (`nil` keeps the old one).
    public func relink(_ item: MediaItem, to path: String, bookmark: Data?) {
        item.path = path
        if let bookmark { item.bookmark = bookmark }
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
        let existing = try fetchCategories()
        guard !existing.contains(where: { Self.sameName($0.name, name) }) else {
            throw CatalogueError.duplicateCategory(name)
        }
        let palette = TagColor.palette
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
        guard try !fetchCategories()
            .contains(where: { $0.id != category.id && Self.sameName($0.name, name) }) else {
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

    /// Features a category, or stops featuring it (D8): featured categories come first and make up subtitles.
    public func setFeatured(_ featured: Bool, for category: TagCategory) {
        guard category.isFeatured != featured else { return }
        category.isFeatured = featured
        save()
    }

    /// Whether `category` can move one place left (`step` -1) or right (+1) in the shown order. Featured
    /// categories always come first, so a category moves only among those with the same featuring.
    public func canMove(_ category: TagCategory, by step: Int) -> Bool {
        neighbour(of: category, by: step) != nil
    }

    /// Moves `category` one place left (`step` -1) or right (+1) in the shown order (Move left, Move right).
    public func move(_ category: TagCategory, by step: Int) {
        guard let other = neighbour(of: category, by: step) else { return }
        let ordered = categories()
        for (position, each) in ordered.enumerated() where each.position != position {
            each.position = position
        }
        (category.position, other.position) = (other.position, category.position)
        save()
    }

    private func neighbour(of category: TagCategory, by step: Int) -> TagCategory? {
        let shown = TagCategory.shownOrder(categories())
        guard let index = shown.firstIndex(where: { $0.id == category.id }), shown.indices.contains(index + step)
        else { return nil }
        let other = shown[index + step]
        return other.isFeatured == category.isFeatured ? other : nil
    }

    /// Deletes the category and its tags (D22). Media loses those tags and keeps its files and other tags.
    public func delete(_ category: TagCategory) {
        for tag in category.tags {
            context.delete(tag)
        }
        context.delete(category)
        save()
    }

    // MARK: Tags

    /// Every tag belongs to a category (D21); names are unique within it.
    @discardableResult
    public func createTag(named name: String, in category: TagCategory) throws -> Tag {
        let name = try Self.cleaned(name)
        try ensureNoTag(named: name, in: category, except: nil)
        let tag = Tag(name: name)
        context.insert(tag)
        tag.category = category
        save()
        return tag
    }

    /// Creates a tag in `category` and tags `items` with it.
    ///
    /// When the name is taken in that category and there are items to tag, nothing changes and the existing
    /// tag comes back as `.existing`, so the user can be offered it instead. With nothing to tag, a taken
    /// name is an error (`duplicateTag`).
    public func createTag(named name: String, in category: TagCategory, tagging items: [MediaItem]) throws -> NewTagOutcome {
        do {
            let tag = try createTag(named: name, in: category)
            if !items.isEmpty { setTag(tag, assigned: true, on: items) }
            return .created(tag)
        } catch CatalogueError.duplicateTag(let taken) {
            guard !items.isEmpty, let existing = tag(named: name, in: category) else {
                throw CatalogueError.duplicateTag(taken)
            }
            return .existing(existing)
        }
    }

    public func rename(_ tag: Tag, to name: String) throws {
        let name = try Self.cleaned(name)
        try ensureNoTag(named: name, in: tag.category, except: tag)
        tag.name = name
        save()
    }

    public func move(_ tag: Tag, to category: TagCategory) throws {
        guard tag.category?.id != category.id else { return }
        try ensureNoTag(named: tag.name, in: category, except: tag)
        tag.category = category
        save()
    }

    public func delete(_ tag: Tag) {
        context.delete(tag)
        save()
    }

    /// Moves several tags at once. Refused as a whole if any name would clash in the destination.
    public func move(_ tags: [Tag], to category: TagCategory) throws {
        let moving = tags.filter { $0.category?.id != category.id }
        guard !moving.isEmpty else { return }
        let movingIDs = Set(moving.map(\.id))
        var names: [String] = try fetchTags()
            .filter { $0.category?.id == category.id && !movingIDs.contains($0.id) }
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
        guard playlist.modelContext != nil else { return AddResult(added: [], skipped: 0) }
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
        guard playlist.modelContext != nil, !playlist.contains(item) else { return false }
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

    /// Gives the playlist's entries this order. `ordered` must hold exactly its entries.
    public func setOrder(_ ordered: [PlaylistEntry], in playlist: Playlist) {
        guard Set(ordered.map(\.id)) == Set(playlist.entries.map(\.id)),
              ordered.map(\.id) != playlist.orderedEntries.map(\.id) else { return }
        renumber(ordered)
        save()
    }

    // MARK: Private

    private func fetchItems() throws -> [MediaItem] {
        try read { try backend.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.title)])) }
    }

    private func fetchTags() throws -> [Tag] {
        try read { try backend.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)])) }
    }

    private func fetchCategories() throws -> [TagCategory] {
        try read { try backend.fetch(FetchDescriptor<TagCategory>(sortBy: [SortDescriptor(\.position)])) }
    }

    private func fetchPlaylists() throws -> [Playlist] {
        try read { try backend.fetch(FetchDescriptor<Playlist>(sortBy: [SortDescriptor(\.dateCreated)])) }
    }

    /// Every read goes through here. A failure throws `.readFailed`, so a write that depends on the read is
    /// refused, and is reported unless the previous read failed too.
    private func read<T>(_ body: () throws -> T) throws -> T {
        do {
            let value = try body()
            readIsFailing = false
            return value
        } catch {
            let failure = CatalogueError.readFailed(error.localizedDescription)
            if !readIsFailing { onError?(failure) }
            readIsFailing = true
            throw failure
        }
    }

    /// A read for display: on failure (already reported), nothing is listed.
    private func listed<T>(_ fetch: () throws -> [T]) -> [T] {
        (try? fetch()) ?? []
    }

    private func renumber(_ entries: [PlaylistEntry]) {
        for (position, entry) in entries.enumerated() where entry.position != position {
            entry.position = position
        }
    }

    /// The tag with this name in the category, compared as names are for uniqueness.
    public func tag(named name: String, in category: TagCategory) -> Tag? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return tags().first { $0.category?.id == category.id && Self.sameName($0.name, name) }
    }

    private func ensureNoTag(named name: String, in category: TagCategory?, except: Tag?) throws {
        let clash = try fetchTags().contains {
            $0.id != except?.id && $0.category?.id == category?.id && Self.sameName($0.name, name)
        }
        if clash { throw CatalogueError.duplicateTag(name) }
    }

    /// Saves the context; a failure is reported through `onError`. The changes stay in the context, so a
    /// later save may still write them. Every change saves on its own; call this only after changes made
    /// with `saving: false` (a batch import).
    public func save() {
        do {
            try backend.save()
        } catch {
            onError?(.saveFailed(error.localizedDescription))
        }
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

    static func sameName(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// What `createTag(named:in:tagging:)` did.
public enum NewTagOutcome {
    /// The tag was created and the items tagged with it.
    case created(Tag)
    /// The name was taken in the category: nothing changed, and this is the tag that has it.
    case existing(Tag)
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
