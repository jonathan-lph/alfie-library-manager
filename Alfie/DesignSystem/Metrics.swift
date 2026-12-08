import SwiftUI

/// Spacing on a 4 pt grid.
enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48

    static let all: [(name: String, value: CGFloat)] = [
        ("xxs", xxs), ("xs", xs), ("sm", sm), ("md", md), ("lg", lg), ("xl", xl), ("xxl", xxl), ("xxxl", xxxl),
    ]
}

/// Corner radii. Pills are capsules.
enum Radius {
    /// Tag chips.
    static let chip: CGFloat = 4
    /// Rows, menus and menu rows.
    static let row: CGFloat = 6
    /// Thumbnails and icon buttons.
    static let thumbnail: CGFloat = 8
    static let button: CGFloat = 8

    static let all: [(name: String, value: CGFloat)] = [
        ("chip", chip), ("row", row), ("thumbnail", thumbnail), ("button", button),
    ]
}

/// Sizes of icon glyphs.
enum IconSize: CGFloat, CaseIterable {
    /// Inside chips and the small search field.
    case xsmall = 12
    case small = 16
    case medium = 20
    case large = 24
    /// Only in large icon buttons.
    case xlarge = 28
}

/// Sizes of the square icon buttons (design page 1), each with the glyph it carries.
enum IconButtonSize: CGFloat, CaseIterable {
    case small = 24
    case medium = 32
    case large = 48

    var glyph: IconSize {
        switch self {
        case .small: return .small
        case .medium: return .medium
        case .large: return .xlarge
        }
    }

    /// Small buttons have tighter corners.
    var radius: CGFloat { self == .small ? Radius.row : Radius.button }
}

/// Fixed sizes of the window's regions and items.
enum Metrics {
    static let railWidth: CGFloat = 56
    /// The search field with `Spacing.sm` above and below (shorter than the design's 72, the user's call).
    static let topBarHeight: CGFloat = searchFieldLargeHeight + 2 * Spacing.sm
    static let playerBarHeight: CGFloat = 68
    /// The right panel opens at 35% of the window (`RightPanelWidth`) and resizes between this and half it.
    static let rightPanelMinWidth: CGFloat = 360
    /// The Settings window (M12): its width, least height, a row's least height, a shortcut key cap's width.
    static let settingsWidth: CGFloat = 560
    static let settingsMinHeight: CGFloat = 460
    static let settingsRowHeight: CGFloat = 40
    static let shortcutWidth: CGFloat = 120
    static let cardWidth: CGFloat = 250
    /// A card's thumbnail in the small grid: two thirds of the grid's.
    static let smallCardWidth: CGFloat = 166
    static let thumbnailAspectRatio: CGFloat = 16 / 9
    static let divider: CGFloat = 1
    /// Outlines of controls (search field, idle pill, outlined chip).
    static let outline: CGFloat = 1

    // Components (sampled from the design pages at 1.8 pt per frame unit).
    static let pillHeight: CGFloat = 28
    static let chipHeight: CGFloat = 22
    static let searchFieldLargeHeight: CGFloat = 34
    static let searchFieldLargeWidth: CGFloat = 490
    static let searchFieldSmallHeight: CGFloat = 22
    static let searchFieldSmallWidth: CGFloat = 160
    /// A tad taller than a tag row (`tagRowHeight`), so the new-tag field reads as one.
    static let searchFieldMediumHeight: CGFloat = 28
    static let menuRowHeight: CGFloat = 22
    static let menuMinWidth: CGFloat = 160
    static let menuMaxWidth: CGFloat = 280
    /// The tallest any dropdown grows (menus, submenus, search suggestions, the add-tag dropdown); more rows
    /// scroll.
    static let dropdownMaxHeight: CGFloat = 240
    static let suggestionRowHeight: CGFloat = 40
    static let listRowHeight: CGFloat = 44
    static let listKindColumnWidth: CGFloat = 24
    static let listAddedAtWidth: CGFloat = 100
    static let listDurationWidth: CGFloat = 64
    /// The title column's room in a list row before the Added At and duration columns start to narrow.
    static let listTitleComfortWidth: CGFloat = 200
    /// The player's focus ring (on the bar, or the video while it shows).
    static let focusRingWidth: CGFloat = 2
    static let listActionsWidth: CGFloat = 64
    static let tagRowHeight: CGFloat = 26
    static let tagCountWidth: CGFloat = 16
    /// A category's column on the Tags page, and the Create category tile (page 15).
    static let tagColumnWidth: CGFloat = 280
    static let createCategoryHeight: CGFloat = 40
    static let queueThumbnailWidth: CGFloat = 120
    /// Audio artwork on the playing screen, at most.
    static let playingArtworkWidth: CGFloat = 480
    static let playerThumbnailWidth: CGFloat = 80
    static let progressLineHeight: CGFloat = 4
    static let progressLineHoverHeight: CGFloat = 8
    static let volumeSliderWidth: CGFloat = 112
    static let volumeSliderHeight: CGFloat = 4
    static let toastMaxWidth: CGFloat = 420
    static let emptyStateIconSize: CGFloat = 40
    /// Empty-state text wraps at this width, so a wide page does not stretch it into one long line.
    static let emptyStateTextWidth: CGFloat = 360
    /// The strip over the right panel's leading edge that resizes it.
    static let resizeHandleWidth: CGFloat = 8
    /// The window's close button's distance from the left edge, and the step to the next button. The
    /// buttons are 14 pt, so a step of 24 leaves a 10 pt gap (wider than the system's 9).
    static let trafficLightInset: CGFloat = 20
    static let trafficLightSpacing: CGFloat = 24
}

/// The shadow under menus and dropdowns, the only raised surfaces: very light, x 0, y 0, blur 8, 10% black.
enum Elevation {
    /// Figma's blur 8; SwiftUI's shadow radius is half the blur.
    static let menuBlur: CGFloat = 8
    static let menuOpacity = 0.1
}

extension View {
    /// The shadow under a menu or dropdown.
    func menuElevation() -> some View {
        shadow(color: Theme.black.opacity(Elevation.menuOpacity), radius: Elevation.menuBlur / 2)
    }
}

/// Animations.
enum Motion {
    /// The right panel opening and closing.
    static let panel = Animation.easeInOut(duration: 0.2)
    /// Hover backgrounds and hover-only buttons appearing.
    static let hover = Animation.easeOut(duration: 0.12)
    /// The toast sliding up above the player bar and away.
    static let toast = Animation.easeOut(duration: 0.2)
    /// How long a message stays in the toast.
    static let toastDuration: Duration = .seconds(5)
}
