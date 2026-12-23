import AppKit
import SwiftUI

struct SubtitleTag: Identifiable, Hashable {
    let id: UUID
    let name: String
}

/// The grey line of tag names under a title ("Actor X, Actor Y, Actor Z, +3").
struct TagSubtitle: View {
    let tags: [SubtitleTag]
    /// How many names show before "+N". 0 shows all.
    var limit: Int
    /// Opens a tag's page. `nil` draws plain names.
    var onTag: ((SubtitleTag) -> Void)?
    /// Identifier of the line; "+N" is `<identifier>-more`, each name `<identifier>-<name>`.
    var identifier: String?
    /// False draws the tag names and "+N" as plain text, not buttons. Rows and cards pass their hover state: every
    /// button in a lazy stack makes each new row slower to add (SwiftUI's accessibility walks them all).
    var isInteractive = true

    @State private var isExpanded = false
    @State private var watcher = NextClickWatcher()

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
                        more
                            .fixedSize()
                            .layoutPriority(Double(shown.count + 1))
                            .accessibilityLabel("\(hiddenCount) more tags")
                            .accessibilityIdentifier(identifier.map { "\($0)-more" } ?? "subtitle-more")
                    }
                }
                .lineLimit(1)
            }
        }
        // The card's hover animation would cross-fade the plain names with the links that replace them, which
        // look the same: a flicker.
        .transaction(value: interactive) { $0.animation = nil }
        .textStyle(.caption)
        .foregroundStyle(Theme.textMuted)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier ?? "subtitle")
        .onDisappear { watcher.stop() }
    }

    private var shown: [SubtitleTag] { limit > 0 ? Array(tags.prefix(limit)) : tags }
    private var hiddenCount: Int { tags.count - shown.count }
    private var interactive: Bool { isInteractive || isExpanded }

    @ViewBuilder private var more: some View {
        if interactive {
            Button("+\(hiddenCount)") { expand() }.buttonStyle(SubtitleLinkStyle())
        } else {
            Text("+\(hiddenCount)")
        }
    }

    @ViewBuilder
    private func link(_ tag: SubtitleTag, isLast: Bool) -> some View {
        let separator = isLast ? "" : ", "
        if let onTag, interactive {
            HStack(spacing: 0) {
                Button(tag.name) { onTag(tag) }
                    .buttonStyle(SubtitleLinkStyle())
                    .accessibilityIdentifier(identifier.map { "\($0)-\(tag.name)" } ?? tag.name)
                Text(separator)
            }
        } else if onTag != nil {
            HStack(spacing: 0) {
                Text(tag.name)
                    .accessibilityIdentifier(identifier.map { "\($0)-\(tag.name)" } ?? tag.name)
                Text(separator)
            }
        } else {
            Text(tag.name + separator)
        }
    }

    /// The next click anywhere folds the line again, once it has done its own work: a tag clicked in the
    /// expanded line still opens its page.
    private func expand() {
        isExpanded = true
        watcher.start { isExpanded = false }
    }
}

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
                .labelFocusOutline()
                .opacity(configuration.isPressed ? StateStyle.pressedOpacity : 1)
                .onHover { isHovered = $0 }
        }
    }
}

/// Text form of a subtitle, for places where names are not links (search suggestions).
enum SubtitleText {
    static func summary(_ names: [String], limit: Int) -> String {
        let shown = limit > 0 ? Array(names.prefix(limit)) : names
        let hidden = names.count - shown.count
        return (shown + (hidden > 0 ? ["+\(hidden)"] : [])).joined(separator: ", ")
    }
}

/// Calls back once after the next click (left or right) has been handled, wherever it lands, then stops.
/// Waiting for the click to end matters: folding on mouse-down would take away a button before its mouse-up.
@MainActor
final class NextClickWatcher {
    private var monitor: Any?

    func start(_ onClick: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.stop() }
            DispatchQueue.main.async { onClick() }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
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

