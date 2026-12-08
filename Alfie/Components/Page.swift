import SwiftUI

/// A button beside a page's title, shown while the title is hovered (like a group heading's Add to queue).
struct PageTitleAction {
    let icon: Icon
    let label: String
    let identifier: String
    let action: () -> Void
}

/// A page's header (pages 8, 13, 15): optional back arrow, the title (with an optional hover button beside
/// it), trailing controls (grid / list), and a row of controls below (pills).
struct PageHeader<Trailing: View, Controls: View>: View {
    let title: String
    var onBack: (() -> Void)?
    /// The number of items the page lists. Not drawn (the design shows none); VoiceOver reads it with the
    /// title, and the UI tests count with it.
    var count: Int? = nil
    var titleAction: PageTitleAction? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var controls: Controls

    @State private var isTitleHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                titleGroup
                Spacer(minLength: Spacing.lg)
                trailing
            }
            controls
        }
    }

    @ViewBuilder private var titleGroup: some View {
        let row = HStack(spacing: Spacing.md) {
            if let onBack {
                IconButton(.arrowLeft, label: "Back", size: .medium, action: onBack)
                    .accessibilityIdentifier("page-back")
            }
            Text(title)
                .textStyle(.display)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityValue(count.map { "\($0) \($0 == 1 ? "item" : "items")" } ?? "")
                .accessibilityIdentifier("page-title")
            if let titleAction {
                // Only while the title is hovered; VoiceOver reaches it through the title's action.
                IconButton(titleAction.icon, label: titleAction.label, size: .medium, action: titleAction.action)
                    .opacity(isTitleHovered ? 1 : 0)
                    .allowsHitTesting(isTitleHovered)
                    .accessibilityIdentifier(titleAction.identifier)
            }
        }
        if let titleAction {
            row
                .contentShape(Rectangle())
                .trackingHover($isTitleHovered)
                .accessibilityElement(children: .contain)
                .accessibilityAction(named: titleAction.label, titleAction.action)
                .accessibilityIdentifier("page-title-group")
        } else {
            row
        }
    }
}

extension PageHeader where Controls == EmptyView {
    init(title: String, onBack: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, onBack: onBack, trailing: trailing, controls: { EmptyView() })
    }
}

/// A group or category heading ("Production House A", "Publisher" with its count), pages 8 and 15.
struct SectionHeading<Trailing: View>: View {
    let title: String
    var count: Int?
    /// A category's featured star before the count (D8): hollow, filled once featured; a click toggles it.
    /// `nil` draws no star.
    var isStarred: Bool?
    /// Whether a hollow star shows: the caller passes the heading's hover. A filled star always shows.
    var showsHollowStar = true
    var onStar: () -> Void = {}
    /// Identifier of the star button.
    var starIdentifier = "section-star"
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text(title)
                .textStyle(.heading)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            trailing
            Spacer(minLength: Spacing.sm)
            if let isStarred {
                // The same plain icon button either way; only the icon changes.
                IconButton(isStarred ? .starFilled : .star,
                           label: isStarred ? "Unfeature category" : "Feature category", size: .small,
                           action: onStar)
                    .opacity(isStarred || showsHollowStar ? 1 : 0)
                    .allowsHitTesting(isStarred || showsHollowStar)
                    .accessibilityAddTraits(isStarred ? .isSelected : [])
                    .accessibilityIdentifier(starIdentifier)
            }
            if let count {
                Text("\(count)")
                    .font(FontFace.regular.monospacedDigitFont(size: TextStyle.body.size))
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

extension SectionHeading where Trailing == EmptyView {
    init(title: String, count: Int? = nil) {
        self.init(title: title, count: count, trailing: { EmptyView() })
    }
}

/// The seekable line on the player bar's top edge (page 3, A20): click or drag to seek; it thickens under
/// the pointer.
struct ProgressLine: View {
    /// 0...1
    let progress: Double
    var onSeek: (Double) -> Void = { _ in }

    @State private var isHovered = false
    @State private var dragProgress: Double?
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let thick = (forced?.isHovered ?? isHovered) || dragProgress != nil
        let shown = min(max(dragProgress ?? progress, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.surfaceStrong)
                Rectangle().fill(Theme.text).frame(width: proxy.size.width * shown)
            }
            .frame(height: thick ? Metrics.progressLineHoverHeight : Metrics.progressLineHeight)
            .frame(maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragProgress = fraction($0.location.x, of: proxy.size.width) }
                    .onEnded {
                        onSeek(fraction($0.location.x, of: proxy.size.width))
                        dragProgress = nil
                    }
            )
        }
        .frame(height: Metrics.progressLineHoverHeight)
        .animation(Motion.hover, value: thick)
        .onHover { isHovered = $0 }
        // A real slider to accessibility, so VoiceOver and UI tests can set it like any other.
        .accessibilityRepresentation {
            Slider(value: Binding(get: { progress }, set: { onSeek($0) }), in: 0...1)
                .accessibilityLabel("Position")
        }
        .accessibilityIdentifier("player-progress")
    }

    private func fraction(_ x: CGFloat, of width: CGFloat) -> Double {
        width > 0 ? min(max(Double(x / width), 0), 1) : 0
    }
}

/// The volume bar in the player bar (page 3): a thin track filled to the level; click or drag to set it.
struct VolumeSlider: View {
    /// 0...1
    @Binding var value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surfaceStrong)
                Capsule().fill(Theme.text).frame(width: proxy.size.width * min(max(value, 0), 1))
            }
            .frame(height: Metrics.volumeSliderHeight)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged {
                    value = proxy.size.width > 0 ? min(max(Double($0.location.x / proxy.size.width), 0), 1) : 0
                }
            )
        }
        .frame(width: Metrics.volumeSliderWidth, height: Metrics.chipHeight)
        .accessibilityRepresentation {
            Slider(value: $value, in: 0...1).accessibilityLabel("Volume")
        }
        .accessibilityIdentifier("player-volume")
    }
}

/// A short message above the player bar (D13), optionally with progress and a button (import: Stop).
/// Not in the design; proposed.
struct Toast: View {
    let message: String
    /// 0...1, or `nil` for no progress line.
    var progress: Double?
    var actionLabel: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.md) {
                Text(message)
                    .textStyle(.body)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .accessibilityIdentifier("toast-message")
                if let actionLabel {
                    Spacer(minLength: Spacing.sm)
                    OutlineButton(icon: .x, label: actionLabel, action: action)
                        .accessibilityIdentifier("toast-action")
                }
            }
            if let progress {
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceStrong)
                    GeometryReader { proxy in
                        Capsule().fill(Theme.text).frame(width: proxy.size.width * min(max(progress, 0), 1))
                    }
                }
                .frame(height: Metrics.volumeSliderHeight)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: Metrics.toastMaxWidth, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.thumbnail))
        .menuElevation()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toast")
    }
}

/// What an empty page or panel shows (D4): an icon on a tile, a title, a muted line saying what to do, and
/// optionally a button. Centred in the space it is given. Not in the design; proposed.
struct EmptyState: View {
    let icon: Icon
    let title: String
    var detail: String?
    var actionIcon: Icon = .squarePlus
    var actionLabel: String?
    var identifier = "empty-state"
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: Spacing.lg) {
            IconView(icon, size: .medium)
                .foregroundStyle(Theme.textMuted)
                .frame(width: Metrics.emptyStateIconSize, height: Metrics.emptyStateIconSize)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.button))
                .accessibilityHidden(true)
            VStack(spacing: Spacing.xs) {
                Text(title)
                    .textStyle(.subheading)
                    .foregroundStyle(Theme.textMuted)
                if let detail {
                    Text(detail)
                        .textStyle(.body)
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: Metrics.emptyStateTextWidth)
            .fixedSize(horizontal: false, vertical: true)
            if let actionLabel {
                OutlineButton(icon: actionIcon, label: actionLabel, action: action)
                    .accessibilityIdentifier("empty-action")
            }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}
