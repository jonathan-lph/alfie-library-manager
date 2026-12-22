import AppKit
import MediaCatalogueKit
import SwiftUI

struct MediaListView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let sections: [LibrarySection]
    let anyFeatured: Bool
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    @State private var columns = ListColumns()

    var body: some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return LibraryScrollView(sections: sections, identifier: "media-list", onArrow: arrow) { navigator in
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(sections) { section in
                    if let title = section.title {
                        GroupHeading(title: title, itemIDs: section.itemIDs)
                            .padding(.top, section.id == sections.first?.id ? 0 : Spacing.xl)
                            .padding(.bottom, Spacing.sm)
                    }
                    // Grouped, each group has its own header, as drawn.
                    if section.title != nil || section.id == sections.first?.id {
                        ColumnHeader()
                            .padding(.bottom, Spacing.xxs)
                    }
                    ForEach(section.itemIDs, id: \.self) { id in
                        if let item = byID[id] {
                            row(item, in: section, navigator: navigator)
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
        }
        .environment(\.listColumns, columns)
        // A row is the list's width less the page's and the row's own insets.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            columns = ListColumns.forRow(width: width - 2 * Spacing.xl - 2 * Spacing.sm)
        }
    }

    private func arrow(_ navigator: LibraryNavigator, _ key: KeyEquivalent, extending: Bool) -> KeyPress.Result {
        switch key {
        case .upArrow: navigator.move(by: -1, extending: extending)
        case .downArrow: navigator.move(by: 1, extending: extending)
        default: return .ignored
        }
        return .handled
    }

    private func row(_ item: MediaItem, in section: LibrarySection, navigator: LibraryNavigator) -> some View {
        let row = MediaListRow(
            title: item.title,
            kind: item.kind,
            tags: SubtitleTags.tags(of: item, anyFeatured: anyFeatured).map { SubtitleTag(id: $0.id, name: $0.name) },
            tagLimit: tagLimit,
            dateAdded: item.dateAdded,
            duration: item.duration,
            isSelected: model.selection.contains(item.id),
            key: item.title,
            onSelect: { navigator.select(item.id, .replace) },
            onOpen: { model.play(fromPage: item) },
            onPlay: { model.play(fromPage: item) },
            onAddToQueue: { model.addToQueue([item]) },
            menuItems: { model.libraryMenu(for: item) },
            onTag: { model.open(.tag($0.id)) }
        )
        .equatable()
        return navigator.item(item, in: section, view: row) {
            Text(item.title).textStyle(.body).foregroundStyle(Theme.text).padding(Spacing.xs)
        }
    }
}
