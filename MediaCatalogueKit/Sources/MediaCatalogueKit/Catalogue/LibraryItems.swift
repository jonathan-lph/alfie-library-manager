import Foundation
import Observation
import SwiftData

/// Every media item, by title: the list the pages show and search through.
///
/// A list of the context's own objects, not copies, so a change to an item (its tags, title, thumbnail)
/// reaches the views that read it without fetching. The list is fetched again only after a save that adds or
/// removes items, which is all that can make it wrong. (`@Query` fetches again after every save.)
@MainActor
@Observable
public final class LibraryItems {
    public private(set) var all: [MediaItem] = []

    /// Called with `.readFailed` when the list cannot be fetched; the previous list is kept.
    @ObservationIgnored public var onError: ((CatalogueError) -> Void)?
    /// How many times the list has been fetched, for tests.
    @ObservationIgnored private(set) var fetches = 0

    @ObservationIgnored private let context: ModelContext
    /// Set once in `init`, read once in `deinit`, which is not on the main actor.
    @ObservationIgnored nonisolated(unsafe) private var observer: (any NSObjectProtocol)?

    public init(context: ModelContext) {
        self.context = context
        fetch()
        // `queue: nil` runs the block during `save()`, on the thread that saved: the main context saves on the
        // main thread, so the list is right before anything redraws.
        observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: context, queue: nil
        ) { [weak self] note in
            guard Self.changesMembership(note.userInfo) else { return }
            MainActor.assumeIsolated { self?.fetch() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Whether a save added or removed items, from what `didSave` lists. A save that only changed items
    /// leaves the list as it is.
    nonisolated static func changesMembership(_ info: [AnyHashable: Any]?) -> Bool {
        // A save that does not say what it touched, or says everything is stale, is taken as a change.
        guard let info else { return true }
        if info[ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue] != nil { return true }
        let keys: [ModelContext.NotificationKey] = [.insertedIdentifiers, .deletedIdentifiers]
        return keys.contains { key in
            let ids = info[key.rawValue] as? [PersistentIdentifier] ?? []
            return ids.contains { $0.entityName == entityName }
        }
    }

    private nonisolated static let entityName = String(describing: MediaItem.self)

    private func fetch() {
        do {
            all = try context.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.title)]))
            fetches += 1
        } catch {
            onError?(.readFailed(error.localizedDescription))
        }
    }
}
