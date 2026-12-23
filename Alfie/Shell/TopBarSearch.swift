import MediaCatalogueKit
import SwiftData
import SwiftUI

struct TopBarSearch: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Tag.name) private var tags: [Tag]
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    @State private var text = ""
    @State private var highlighted: Int?
    /// Esc hid the dropdown; typing shows it again.
    @State private var isDismissed = false
    @FocusState private var isFocused: Bool
    @State private var region = FieldRegion()
    @State private var watcher = ClickOutsideWatcher()

    var body: some View {
        let suggestions = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? [] : SearchSuggestions.suggestions(for: text, tags: tags, items: model.library.all)
        let showsDropdown = isFocused && !isDismissed && !text.trimmingCharacters(in: .whitespaces).isEmpty
        SearchField(placeholder: "Search files and tags", text: $text, isFocused: $isFocused) { key in
            handle(key, suggestions: suggestions, showsDropdown: showsDropdown)
        }
        .frame(width: Metrics.searchFieldLargeWidth)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { region.field = $0 }
        .overlay(alignment: .top) {
            if showsDropdown {
                dropdown(suggestions)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { region.dropdownInWindow = $0 }
                    .onDisappear { region.dropdownInWindow = .null }
                    .offset(y: Metrics.searchFieldLargeHeight + Spacing.xs)
            }
        }
        .onChange(of: text) { _, _ in
            highlighted = nil
            isDismissed = false
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                model.playerHasFocus = false
                // SwiftUI keeps the focus in the field when anything else is clicked.
                watcher.start(isOutside: { !region.contains(screenPoint: $0) }) { isFocused = false }
            } else {
                watcher.stop()
                highlighted = nil
            }
        }
        .onDisappear { watcher.stop() }
        .onChange(of: model.searchFocusRequest) { _, _ in isFocused = true }
    }

    private func dropdown(_ suggestions: [SearchSuggestion]) -> some View {
        DropdownSurface {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if suggestions.isEmpty {
                            Text("No files or tags match “\(text.trimmingCharacters(in: .whitespaces))”")
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textStyle(.body)
                                .foregroundStyle(Theme.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, Spacing.md)
                                .frame(height: Metrics.suggestionRowHeight)
                                .accessibilityIdentifier("search-no-results")
                        }
                        ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                            row(suggestion, isHighlighted: highlighted == index) { inside in
                                if inside { highlighted = index } else if highlighted == index { highlighted = nil }
                            }
                            .id(index)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: Metrics.dropdownMaxHeight - 2 * Spacing.xs)
                .fixedSize(horizontal: false, vertical: true)
                // ↑ ↓ keep the highlighted row in view.
                .onChange(of: highlighted) { _, index in
                    if let index { proxy.scrollTo(index) }
                }
            }
        }
        .frame(width: Metrics.searchFieldLargeWidth)
        .menuElevation()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-suggestions")
    }

    private func row(_ suggestion: SearchSuggestion, isHighlighted: Bool,
                     onHover: @escaping (Bool) -> Void) -> some View {
        switch suggestion {
        case .tag(_, let name):
            return SuggestionRow(title: name, kind: .tag, isHighlighted: isHighlighted, key: "tag-\(name)",
                                 onHover: onHover) { choose(suggestion) }
        case .item(_, let title, let kind, let tagNames):
            return SuggestionRow(title: title,
                                 kind: .file(kind, tagSummary: SubtitleText.summary(tagNames, limit: tagLimit)),
                                 isHighlighted: isHighlighted, key: "file-\(title)",
                                 onHover: onHover) { choose(suggestion) }
        }
    }

    private func handle(_ key: SearchField.Key, suggestions: [SearchSuggestion], showsDropdown: Bool) -> Bool {
        switch key {
        case .down:
            guard showsDropdown, !suggestions.isEmpty else { return showsDropdown }
            highlighted = min((highlighted ?? -1) + 1, suggestions.count - 1)
            return true
        case .up:
            guard showsDropdown, let current = highlighted else { return showsDropdown }
            highlighted = current > 0 ? current - 1 : nil
            return true
        case .submit:
            if showsDropdown, let index = highlighted, suggestions.indices.contains(index) {
                choose(suggestions[index])
            }
            return true
        case .escape:
            if showsDropdown {
                isDismissed = true
            } else {
                isFocused = false
            }
            return true
        }
    }

    private func choose(_ suggestion: SearchSuggestion) {
        switch suggestion {
        case .tag(let id, _): model.open(.tag(id))
        case .item(let id, _, _, _): model.revealInLibrary(id)
        }
        text = ""
        isFocused = false
    }
}
