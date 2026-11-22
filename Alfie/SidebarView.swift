import MediaCatalogueKit
import SwiftUI

/// Quick links, then one collapsible section per tag category. Tags and media dragged onto Queue are added.
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    let categories: [TagCategory]
    let tags: [Tag]

    var body: some View {
        List(selection: Binding(
            get: { model.sidebarSelection },
            set: { model.selectSidebar($0) }
        )) {
            Section {
                Label("Home", systemImage: "house")
                    .navRowSize()
                    .tag(SidebarItem.home)
                    .accessibilityIdentifier("sidebar-home")
                QueueLink()
                    .tag(SidebarItem.queue)
                Label("Tags", systemImage: "tag")
                    .navRowSize()
                    .tag(SidebarItem.tags)
                    .accessibilityIdentifier("sidebar-tags")
                Label("Playlists", systemImage: "music.note.list")
                    .navRowSize()
                    .tag(SidebarItem.playlists)
                    .accessibilityIdentifier("sidebar-playlists")
            }

            ForEach(categories) { category in
                categorySection(category, tags: category.sortedTags)
            }

            let uncategorised = tags.filter { $0.category == nil }
            if !uncategorised.isEmpty {
                categorySection(nil, tags: uncategorised)
            }
        }
        .listStyle(.sidebar)
        // The sidebar gives every row one height; small rows suit the tags, and the quick links are padded
        // back to the regular size (NavRow).
        .environment(\.sidebarRowSize, .small)
        .accessibilityIdentifier("sidebar")
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button {
                    model.prompt(.newCategory)
                } label: {
                    Label("New Category", systemImage: "plus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("new-category")
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    /// A category's tags under a header that collapses and expands them on click. The chevron shows while the
    /// pointer is over the header. New tags come from the header's context menu or the Tags page.
    private func categorySection(_ category: TagCategory?, tags: [Tag]) -> some View {
        let isExpanded = !model.isCollapsed(category)
        return Section {
            if isExpanded {
                ForEach(tags) { tag in
                    TagRow(tag: tag, categories: categories)
                }
            }
        } header: {
            CategoryHeader(category: category, isExpanded: isExpanded) {
                withAnimation(.easeOut(duration: 0.15)) { model.setCollapsed(isExpanded, category) }
            }
        }
    }
}

private struct CategoryHeader: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory?
    let isExpanded: Bool
    let toggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        let name = category?.name ?? "Uncategorised"
        let addTag = { model.prompt(.newTag(categoryID: category?.id, assignTo: [])) }
        HStack(spacing: 4) {
            Text(name)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .imageScale(.small)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .opacity(isHovering ? 1 : 0)
        }
        // The list's header inset is wider on the leading side; this evens out the chevron's side.
        .padding(.trailing, 13)
        .foregroundStyle(.secondary)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { isHovering = $0 }
        .help(isExpanded ? "Collapse \(name)" : "Expand \(name)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(isExpanded ? "expanded" : "collapsed")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, toggle)
        .accessibilityAction(named: isExpanded ? "Collapse" : "Expand", toggle)
        .accessibilityAction(named: "New Tag in \(name)", addTag)
        .accessibilityIdentifier("category-header-\(name)")
        .contextMenu {
            Button("New Tag in \(name)…", action: addTag)
            if let category {
                Divider()
                CategoryMenu(category: category)
            }
        }
    }
}

private extension View {
    /// A quick link at the regular sidebar size, inside a list set to small rows for the tags.
    func navRowSize() -> some View {
        font(.body).imageScale(.large).padding(.vertical, 2)
    }
}

/// The Queue quick link: count badge, and accepts dragged tags and media.
private struct QueueLink: View {
    @Environment(AppModel.self) private var model
    @State private var isTargeted = false

    var body: some View {
        HStack {
            Label("Queue", systemImage: "list.bullet.below.rectangle")
                .accessibilityIdentifier("sidebar-queue")
                .navRowSize()
            Spacer()
            // Drawn like a badge, but as its own element so tests and VoiceOver can read it.
            Text("\(model.queue.count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(model.queue.count) in queue")
                .accessibilityIdentifier("queue-count")
        }
            .dropDestination(for: CatalogueDrag.self) { payloads, _ in
                model.addToQueue(payloads)
            } isTargeted: { isTargeted = $0 }
            .listRowBackground(isTargeted ? Color.accentColor.opacity(0.2) : nil)
    }
}

private struct TagRow: View {
    @Environment(AppModel.self) private var model
    let tag: Tag
    let categories: [TagCategory]

    var body: some View {
        Text(tag.name)
        .badge(tag.items.count)
        .tag(SidebarItem.tag(tag.id))
        .accessibilityIdentifier("sidebar-tag-\(tag.name)")
        .draggable(CatalogueDrag.tag(tag.id)) {
            Label(tag.name, systemImage: "tag.fill")
                .padding(6)
                .background(.regularMaterial, in: Capsule())
        }
        .contextMenu {
            TagMenu(tag: tag, categories: categories)
        }
    }
}

/// Tag actions shared by the sidebar and the Tags page.
struct TagMenu: View {
    @Environment(AppModel.self) private var model
    let tag: Tag
    let categories: [TagCategory]

    var body: some View {
        Button("Add to Queue") { model.addToQueue(tag) }
            .disabled(tag.items.isEmpty)
        Divider()
        Button("Rename…") { model.prompt(.renameTag(tag.id), initialText: tag.name) }
        Menu("Move to Category") {
            ForEach(categories) { category in
                Button(category.name) { model.move(tag, to: category) }
                    .disabled(tag.category?.id == category.id)
            }
            Divider()
            Button("Uncategorised") { model.move(tag, to: nil) }
                .disabled(tag.category == nil)
        }
        Divider()
        Button("Delete Tag", role: .destructive) { model.delete(tag) }
    }
}

/// Category actions shared by the sidebar and the Tags page.
struct CategoryMenu: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory

    var body: some View {
        Button("Rename…") { model.prompt(.renameCategory(category.id), initialText: category.name) }
        Picker("Colour", selection: Binding(
            get: { category.color },
            set: { model.store.setColor($0, for: category) }
        )) {
            ForEach(TagColor.allCases.filter { $0 != .gray }, id: \.self) { color in
                Label {
                    Text(color.rawValue.capitalized)
                } icon: {
                    Image(nsImage: color.swatch)
                }
                .tag(color)
            }
        }
        Divider()
        Button("Delete Category", role: .destructive) { model.delete(category) }
    }
}
