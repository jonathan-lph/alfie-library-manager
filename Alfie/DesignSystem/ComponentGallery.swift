#if DEBUG
import AppKit
import MediaCatalogueKit
import SwiftUI

/// The components page of the design gallery: every component in every state, with sample data. The
/// "live" samples react to the pointer and keyboard; the others are forced into one state each.
struct ComponentGallery: View {
    @State private var viewMode = "grid"
    @State private var searchText = ""
    @State private var typedText = "act"
    @State private var volume = 0.3
    @State private var progress = 0.25
    @State private var lastAction = "Nothing yet"
    @FocusState private var largeFieldFocused: Bool
    @FocusState private var smallFieldFocused: Bool
    @FocusState private var unusedFocus: Bool

    private static let tags = ["Actor X", "Actor Y", "Actor Z", "Actor W", "Actor V", "Actor U"]
        .map { SubtitleTag(id: UUID(), name: $0) }
    private static let addedAt = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 1)) ?? .now
    private static let sampleImage = NSImage(size: NSSize(width: 320, height: 180), flipped: false) { rect in
        NSGradient(starting: .systemIndigo, ending: .systemTeal)?.draw(in: rect, angle: 30)
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxxl) {
            Text("Last action: \(lastAction)")
                .textStyle(.caption)
                .foregroundStyle(Theme.textMuted)
                .accessibilityIdentifier("gallery-last-action")
            buttons
            chipsAndFields
            menus
            cards
            rows
            headersAndPlayer
            feedback
        }
    }

    // MARK: Sections

    private var buttons: some View {
        section("Icon buttons, pills, toggle group") {
            states("Plain, 24 / 32 / 48") {
                HStack(spacing: Spacing.sm) {
                    IconButton(.ellipsis, label: "More", size: .small) {}
                    IconButton(.arrowDownUp, label: "Sort", size: .medium) {}
                    IconButton(.library, label: "Library", size: .medium) {}
                }
            }
            states("Overlay, on a thumbnail") {
                HStack(spacing: Spacing.sm) {
                    IconButton(.listPlus, label: "Add to queue", size: .medium, style: .overlay) {}
                    IconButton(.play, label: "Play", size: .medium, style: .overlay) {}
                }
                .padding(Spacing.sm)
                .background(Theme.placeholder, in: RoundedRectangle(cornerRadius: Radius.thumbnail))
            }
            states("Pill, idle and active", perRow: 3) {
                HStack(spacing: Spacing.sm) {
                    PillButton(icon: .arrowDownUp, label: "Sort") {}
                    PillButton(icon: .group, label: "Grouped by", value: "Publisher") {}
                }
            }
            states("Outline button (actions; pills are for Group and Sort only)", perRow: 3) {
                OutlineButton(icon: .import, label: "Import Media…") {}
            }
            live("Toggle group") {
                IconToggleGroup(options: [
                    .init(value: "grid", icon: .grid2x2, label: "Grid"),
                    .init(value: "list", icon: .rows2, label: "List"),
                ], selection: $viewMode)
            }
        }
    }

    private var chipsAndFields: some View {
        section("Tag chips and search fields") {
            states("Chip, applied") {
                TagChip(name: "Actor X", onRemove: { lastAction = "Removed Actor X" })
            }
            states("Chip, on some of the selection") {
                TagChip(name: "Actor Y", variant: .partial, onTap: { lastAction = "Applied Actor Y to all" },
                        onRemove: { lastAction = "Removed Actor Y from all" })
            }
            states("Search, large", perRow: 3) {
                SearchField(placeholder: "Search files and tags", text: .constant(""), isFocused: $unusedFocus)
            }
            states("Search, small, typed") {
                SearchField(placeholder: "Search Actor…", text: .constant("Actor"), size: .small,
                            isFocused: $unusedFocus)
            }
            live("Search fields") {
                HStack(spacing: Spacing.lg) {
                    SearchField(placeholder: "Search files and tags", text: $searchText, isFocused: $largeFieldFocused) { key in
                        lastAction = "Search key: \(key)"
                        return key != .submit
                    }
                    .frame(width: 360)
                    SearchField(placeholder: "Search Publisher…", text: $typedText, size: .small,
                                isFocused: $smallFieldFocused, identifier: "gallery-small-search")
                }
            }
        }
    }

    private var menus: some View {
        section("Menus and search suggestions") {
            HStack(alignment: .top, spacing: Spacing.xxl) {
                labelled("Card menu, row 2 highlighted") { MenuPanel(items: cardMenu, initialHighlight: 1) }
                labelled("Tag menu") { MenuPanel(items: tagMenu) }
                labelled("Category menu") { MenuPanel(items: categoryMenu, initialHighlight: 0) }
                labelled("Search suggestions") {
                    DropdownSurface {
                        VStack(spacing: 0) {
                            SuggestionRow(title: "Actor X", kind: .tag, isHighlighted: true, key: "Actor X") {
                                lastAction = "Suggestion Actor X"
                            }
                            SuggestionRow(title: "only-in-tag.mp4",
                                          kind: .file(.video, tagSummary: SubtitleText.summary(["Actor X", "Actor Y", "Actor Z", "Actor W"], limit: 2)),
                                          key: "only-in-tag") { lastAction = "Suggestion only-in-tag" }
                            SuggestionRow(title: "recording.mp3",
                                          kind: .file(.audio, tagSummary: SubtitleText.summary(["Actor X"], limit: 2)),
                                          key: "recording") { lastAction = "Suggestion recording" }
                        }
                    }
                    .frame(width: 420)
                }
            }
            live("Open a real menu: ⋯ button, pill, or right-click the box") {
                HStack(spacing: Spacing.lg) {
                    MenuButton(items: { tagMenu })
                        .accessibilityIdentifier("gallery-menu-button")
                    WithMenuAnchor { anchor in
                        PillButton(icon: .arrowDownUp, label: "Sort") { anchor.present(sortMenu) }
                    }
                    Text("Right-click here")
                        .textStyle(.body)
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 200, height: 60)
                        .overlay { RoundedRectangle(cornerRadius: Radius.row).strokeBorder(Theme.surfaceStrong) }
                        .customContextMenu { cardMenu }
                        .accessibilityIdentifier("gallery-context-target")
                }
            }
        }
    }

    private var cards: some View {
        section("Media cards") {
            states("Placeholder") { card(image: nil).frame(width: Metrics.cardWidth * 0.75) }
            states("With a poster frame") { card(image: Self.sampleImage).frame(width: Metrics.cardWidth * 0.75) }
            live("Live: hover, ⋯, right-click, +N, tag links") {
                HStack(alignment: .top, spacing: Spacing.lg) {
                    card(image: nil, key: "Live").frame(width: Metrics.cardWidth)
                    card(image: Self.sampleImage, key: "Live2", tagLimit: 0).frame(width: Metrics.cardWidth)
                }
            }
        }
    }

    private var rows: some View {
        section("List rows, queue rows, tag rows") {
            labelled("Media list") {
                VStack(spacing: Spacing.xs) {
                    ColumnHeader()
                    mediaRow("season-1-episode-6.mp4 (hovered)", .video).environment(\.forcedInteractionState, InteractionState(isHovered: true))
                    mediaRow("season-1-episode-6.mp4 (selected)", .video).environment(\.forcedInteractionState, InteractionState(isSelected: true))
                    mediaRow("season-1-episode-7.mp4", .video)
                    mediaRow("recording.mp3", .audio)
                }
                .frame(width: 820)
            }
            states("Queue row", perRow: 3) {
                QueueRow(title: "season-1-episode-5.mp4", kind: .video, image: nil, tags: Self.tags, key: "q")
            }
            labelled("Queue row, current item, with a poster") {
                QueueRow(title: "season-1-episode-4.mp4", kind: .video, image: Self.sampleImage, tags: Self.tags,
                         isCurrent: true, key: "q2", onPlay: { lastAction = "Queue play" },
                         onPlayNext: { lastAction = "Queue play next" }, onRemove: { lastAction = "Queue remove" })
                    .frame(width: 520)
            }
            states("Tag row") {
                TagRow(name: "Publisher House B", count: 2, key: "B", menuItems: { tagMenu })
            }
        }
    }

    private var headersAndPlayer: some View {
        section("Headers, progress, volume") {
            labelled("Page header with back arrow and controls") {
                PageHeader(title: "Actor X", onBack: { lastAction = "Back" }) {
                    IconToggleGroup(options: [
                        .init(value: "grid", icon: .grid2x2, label: "Grid"),
                        .init(value: "list", icon: .rows2, label: "List"),
                    ], selection: $viewMode)
                } controls: {
                    HStack(spacing: Spacing.sm) {
                        PillButton(icon: .group, label: "Grouped by", value: "Publisher") {}
                        PillButton(icon: .arrowDownUp, label: "Sort") {}
                    }
                }
                .frame(width: 820)
            }
            labelled("Section headings") {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    SectionHeading(title: "Production House A")
                    SectionHeading(title: "Actor", count: 5) {
                        IconButton(.tagPlus, label: "Add tag", size: .small) {}
                        MenuButton(items: { categoryMenu })
                    }
                    .frame(width: 300)
                }
            }
            states("Progress line") {
                ProgressLine(progress: 0.25).frame(width: 160)
            }
            live("Progress (click or drag) and volume") {
                HStack(spacing: Spacing.xl) {
                    ProgressLine(progress: progress) { progress = $0 }.frame(width: 400)
                    VolumeSlider(value: $volume)
                    Text("\(Int(progress * 100)) % · volume \(Int(volume * 100)) %")
                        .textStyle(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
    }

    private var feedback: some View {
        section("Toast, subtitles and empty state") {
            labelled("Subtitles, over a white picture") {
                CaptionText(text: "Subtitles sit along the bottom,\non one line or more.")
                    .frame(width: 640, height: 360)
                    .background(Theme.text)
            }
            HStack(alignment: .top, spacing: Spacing.xl) {
                labelled("Toast") { Toast(message: "Added 14, 3 already in queue", onDismiss: { lastAction = "Dismiss" }) }
                labelled("Toast with progress") {
                    Toast(message: "Importing 12 of 40…", progress: 0.3, actionLabel: "Stop") { lastAction = "Stop" }
                }
            }
            labelled("Empty Library") {
                EmptyState(icon: .library, title: "Empty library",
                           detail: "Import audio and video files to start.",
                           actionIcon: .import, actionLabel: "Import Media…") { lastAction = "Import" }
                    .frame(width: 420, height: 260)
                    .overlay { RoundedRectangle(cornerRadius: Radius.row).strokeBorder(Theme.surface) }
            }
        }
    }

    // MARK: Samples

    private func card(image: NSImage?, key: String = "Sample", tagLimit: Int = 3) -> some View {
        MediaCard(
            title: "season-1-ep-5.mp4", kind: .video, image: image, duration: 3800, tags: Self.tags,
            tagLimit: tagLimit, key: key,
            onSelect: { lastAction = "Select card" }, onOpen: { lastAction = "Double-click card" },
            onPlay: { lastAction = "Play card" }, onAddToQueue: { lastAction = "Add card to queue" },
            menuItems: { cardMenu }, onTag: { lastAction = "Tag link: \($0.name)" }
        )
    }

    private func mediaRow(_ title: String, _ kind: MediaKind) -> some View {
        MediaListRow(
            title: title, kind: kind, tags: Self.tags, dateAdded: Self.addedAt, duration: kind == .video ? 3800 : 1220,
            key: title, onSelect: { lastAction = "Select \(title)" }, onPlay: { lastAction = "Play \(title)" },
            onAddToQueue: { lastAction = "Queue \(title)" }, menuItems: { cardMenu },
            onTag: { lastAction = "Tag link: \($0.name)" }
        )
    }

    private var cardMenu: [MenuItem] {
        [
            .action("Play now", icon: .play) { lastAction = "Menu: Play now" },
            .action("Add to queue", icon: .listPlus) { lastAction = "Menu: Add to queue" },
            .action("Show in Finder", icon: .folderOpen) { lastAction = "Menu: Show in Finder" },
            .separator,
            .action("Remove from library", icon: .trash2, destructive: true) { lastAction = "Menu: Remove" },
        ]
    }

    private var tagMenu: [MenuItem] {
        [
            .action("Show tagged", icon: .library) { lastAction = "Menu: Show tagged" },
            .action("Add to queue", icon: .listPlus) { lastAction = "Menu: Add to queue" },
            .action("Rename…", icon: .pencil) { lastAction = "Menu: Rename" },
            .submenu("Move to category", icon: .squareArrowUp, items: [
                .action("Publisher") { lastAction = "Menu: Move to Publisher" },
                .action("Genre") { lastAction = "Menu: Move to Genre" },
            ]),
            .submenu("Merge into", icon: .merge, items: [
                .action("Actor Y") { lastAction = "Menu: Merge into Actor Y" },
                .action("Actor Z") { lastAction = "Menu: Merge into Actor Z" },
            ]),
            .separator,
            .action("Delete tag", icon: .trash2, destructive: true) { lastAction = "Menu: Delete tag" },
        ]
    }

    private var categoryMenu: [MenuItem] {
        [
            .action("Rename…", icon: .pencil) { lastAction = "Menu: Rename category" },
            .action("Feature category", icon: .star) { lastAction = "Menu: Feature" },
            .action("Move left") { lastAction = "Menu: Move left" },
            .action("Move right", enabled: false) { lastAction = "Menu: Move right" },
            .separator,
            .action("Delete category", icon: .trash2, destructive: true) { lastAction = "Menu: Delete category" },
        ]
    }

    private var sortMenu: [MenuItem] {
        ["Title", "Added At", "Duration", "Date Created"].map { name in
            .action(name) { lastAction = "Sort: \(name)" }
        }
    }

    // MARK: Layout helpers

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            Text(title).textStyle(.heading).foregroundStyle(Theme.text)
            content()
        }
    }

    private func labelled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).textStyle(.caption).foregroundStyle(Theme.textMuted)
            content()
        }
    }

    private func live<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        labelled("Live · " + title, content: content)
    }

    /// The content once per state, forced, side by side; `perRow` wraps wide components onto more lines.
    private func states<Content: View>(
        _ title: String, perRow: Int = 6, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let samples: [(String, InteractionState)] = [
            ("idle", .idle),
            ("hover", InteractionState(isHovered: true)),
            ("pressed", InteractionState(isHovered: true, isPressed: true)),
            ("selected", InteractionState(isSelected: true)),
            ("focused", InteractionState(isFocused: true)),
            ("disabled", InteractionState(isEnabled: false)),
        ]
        return labelled(title) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(1300 / CGFloat(perRow) - Spacing.xl), spacing: Spacing.xl,
                                                         alignment: .topLeading), count: perRow),
                      alignment: .leading, spacing: Spacing.lg) {
                ForEach(samples, id: \.0) { name, state in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        content().environment(\.forcedInteractionState, state)
                        Text(name).textStyle(.caption).foregroundStyle(Theme.textMuted)
                    }
                }
            }
        }
    }
}
#endif
