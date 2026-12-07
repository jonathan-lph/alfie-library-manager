import Foundation
import MediaCatalogueKit
import Observation

/// A request for a name, shown as a sheet.
enum NamePrompt: Equatable {
    case newCategory
    case renameCategory(UUID)
    /// A new tag in a category (`nil`: uncategorised), assigned to `assignTo` right away.
    case newTag(categoryID: UUID?, assignTo: [UUID])
    case renameTag(UUID)

    var title: String {
        switch self {
        case .newCategory: return "New Category"
        case .renameCategory: return "Rename Category"
        case .newTag: return "New Tag"
        case .renameTag: return "Rename Tag"
        }
    }

    var confirmLabel: String {
        switch self {
        case .newCategory, .newTag: return "Create"
        case .renameCategory, .renameTag: return "Rename"
        }
    }
}

/// A new tag's name matched one already in its category; the user may tag the items with that one instead.
struct ExistingTagOffer: Equatable {
    let tagID: UUID
    let tagName: String
    let categoryName: String
    let itemIDs: [UUID]
}

/// The name sheet (new or renamed category or tag) and the offer of an
/// existing tag that a taken tag name can lead to.
@MainActor
@Observable
final class NamePromptModel {
    var prompt: NamePrompt?
    var isPresented = false
    var text = ""
    var existingTagOffer: ExistingTagOffer?
    /// Held until the name sheet has gone, since an alert cannot open while the sheet is closing.
    @ObservationIgnored private var pendingTagOffer: ExistingTagOffer?

    @ObservationIgnored private let store: CatalogueStore
    /// For the status bar and the error alert, which the app model holds.
    @ObservationIgnored var onStatus: ((String) -> Void)?
    @ObservationIgnored var onError: ((String) -> Void)?
    /// Called as a sheet opens.
    @ObservationIgnored var onPrompt: (() -> Void)?

    init(store: CatalogueStore) {
        self.store = store
    }

    func prompt(_ prompt: NamePrompt, initialText: String = "") {
        onPrompt?()
        self.prompt = prompt
        text = initialText
        isPresented = true
    }

    func commit() {
        guard let prompt else { return }
        isPresented = false
        self.prompt = nil
        do {
            switch prompt {
            case .newCategory:
                try store.createCategory(named: text)
            case .renameCategory(let id):
                if let category = store.category(id: id) {
                    try store.rename(category, to: text)
                }
            case .newTag(let categoryID, let itemIDs):
                let category = categoryID.flatMap(store.category(id:))
                let outcome = try store.createTag(named: text, in: category, tagging: store.items(ids: itemIDs))
                if case .existing(let existing) = outcome {
                    pendingTagOffer = ExistingTagOffer(
                        tagID: existing.id,
                        tagName: existing.name,
                        categoryName: category?.name ?? "Uncategorised",
                        itemIDs: itemIDs
                    )
                }
            case .renameTag(let id):
                if let tag = store.tag(id: id) {
                    try store.rename(tag, to: text)
                }
            }
        } catch {
            onError?(error.localizedDescription)
        }
    }

    /// The name sheet closed: show any offer it left.
    func sheetDidDismiss() {
        existingTagOffer = pendingTagOffer
        pendingTagOffer = nil
    }

    /// Accepts the `ExistingTagOffer`: tags its items with the existing tag.
    func acceptExistingTagOffer() {
        guard let offer = existingTagOffer else { return }
        existingTagOffer = nil
        guard let tag = store.tag(id: offer.tagID) else { return }
        let items = store.items(ids: offer.itemIDs)
        store.setTag(tag, assigned: true, on: items)
        onStatus?("Tagged \(items.count) \(items.count == 1 ? "item" : "items") with “\(tag.name)”")
    }
}
