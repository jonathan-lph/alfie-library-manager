import Foundation
import MediaCatalogueKit
import Observation

/// A request for a name, shown as a sheet.
enum NamePrompt: Equatable {
    case newCategory
    case renameCategory(UUID)
    case renameTag(UUID)

    var title: String {
        switch self {
        case .newCategory: return "New Category"
        case .renameCategory: return "Rename Category"
        case .renameTag: return "Rename Tag"
        }
    }

    var confirmLabel: String {
        switch self {
        case .newCategory: return "Create"
        case .renameCategory, .renameTag: return "Rename"
        }
    }
}

/// The name sheet: a new or renamed category, or a renamed tag. New tags are named inline (A11, A17).
@MainActor
@Observable
final class NamePromptModel {
    var prompt: NamePrompt?
    var isPresented = false
    var text = ""

    @ObservationIgnored private let store: CatalogueStore
    /// For the error alert, which the app model holds.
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
            case .renameTag(let id):
                if let tag = store.tag(id: id) {
                    try store.rename(tag, to: text)
                }
            }
        } catch {
            onError?(error.localizedDescription)
        }
    }
}
