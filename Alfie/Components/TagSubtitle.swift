import AppKit
import SwiftUI

/// A tag named in a subtitle.
struct SubtitleTag: Identifiable, Hashable {
    let id: UUID
    let name: String
}

/// The grey line of tag names under a title ("Actor X, Actor Y, Actor Z, +3"), D8, D17, A22.
///
/// Each name is a link (when `onTag` is set) that opens the tag's page; clicking one never selects or plays
/// the item. "+N" expands the line in place to show every tag, wrapping; it collapses again when the user
/// clicks anywhere else.
struct TagSubtitle: View {
    let tags: [SubtitleTag]
    /// How many names show before "+N". 0 shows all.
    var limit: Int
    /// Opens a tag's page. `nil` draws plain names.
    var onTag: ((SubtitleTag) -> Void)?
    /// Identifier of the line; "+N" is `<identifier>-more`, each name `<identifier>-<name>`.
    var identifier: String?

    @State private var isExpanded = false
    @State private var anchor = MenuAnchor()
    @State private var watcher = ClickOutsideWatcher()

    var body: some View {
        Group {
            if isExpanded || limit == 0 {
                FlowLayout(spacing: 0) {
                    ForEach(Array(tags.enumerated()), id: \.element.id) { index, tag in
                        link(tag, isLast: index == tags.count - 1)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, tag in
                        link(tag, isLast: index == shown.count - 1 && hiddenCount == 0)
                            .layoutPriority(Double(shown.count - index))
                    }
                    if hiddenCount > 0 {
                        Button("+\(hiddenCount)") { expand() }
                            .buttonStyle(SubtitleLinkStyle())
                            .fixedSize()
                            .layoutPriority(Double(shown.count + 1))
                            .accessibilityLabel("\(hiddenCount) more tags")
                            .accessibilityIdentifier(identifier.map { "\($0)-more" } ?? "subtitle-more")
                    }
                }
                .lineLimit(1)
            }
        }
        .textStyle(.caption)
        .foregroundStyle(Theme.textMuted)
        .background(MenuAnchorTarget(anchor: anchor))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier ?? "subtitle")
        .onDisappear { watcher.stop() }
    }

    private var shown: [SubtitleTag] { limit > 0 ? Array(tags.prefix(limit)) : tags }
    private var hiddenCount: Int { tags.count - shown.count }

    @ViewBuilder
    private func link(_ tag: SubtitleTag, isLast: Bool) -> some View {
        let separator = isLast ? "" : ", "
        if let onTag {
            HStack(spacing: 0) {
                Button(tag.name) { onTag(tag) }
                    .buttonStyle(SubtitleLinkStyle())
                    .accessibilityIdentifier(identifier.map { "\($0)-\(tag.name)" } ?? tag.name)
                Text(separator)
            }
        } else {
            Text(tag.name + separator)
        }
    }

    private func expand() {
        isExpanded = true
        watcher.start { location in
            guard let rect = anchor.screenRect else { return true }
            return !rect.contains(location)
        } onOutside: {
            isExpanded = false
        }
    }
}

/// A subtitle link: muted, white and underlined under the pointer.
private struct SubtitleLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration)
    }

    private struct Styled: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(isHovered ? Theme.text : Theme.textMuted)
                .underline(isHovered)
                .opacity(configuration.isPressed ? StateStyle.pressedOpacity : 1)
                .onHover { isHovered = $0 }
        }
    }
}

/// Text form of a subtitle, for places where names are not links (search suggestions, A22).
enum SubtitleText {
    static func summary(_ names: [String], limit: Int) -> String {
        let shown = limit > 0 ? Array(names.prefix(limit)) : names
        let hidden = names.count - shown.count
        return (shown + (hidden > 0 ? ["+\(hidden)"] : [])).joined(separator: ", ")
    }
}

/// Calls back once on the next click outside a region, then stops.
@MainActor
final class ClickOutsideWatcher {
    private var monitor: Any?

    func start(isOutside: @escaping @MainActor (NSPoint) -> Bool, onOutside: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if isOutside(NSEvent.mouseLocation) {
                    onOutside()
                    self?.stop()
                }
            }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

