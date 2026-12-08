import AppKit
import SwiftUI

/// The Lucide icons the app uses (D3, A3). Each case is a template SVG in `Assets.xcassets/Icons`, named
/// `lucide-<raw value>`. Add an icon by adding its SVG from lucide-static and a case here; the launch check
/// in debug builds fails if one is missing. The `…Filled` cases are copies with the fill set, for the shapes
/// the design draws solid.
enum Icon: String, CaseIterable {
    // Rail
    case library, tags
    // Top bar and search
    case search, tag, film
    case audioLines = "audio-lines"
    // Page header
    case group
    case arrowDownUp = "arrow-down-up"
    case grid2x2 = "grid-2x2"
    case grid3x3 = "grid-3x3"
    case rows2 = "rows-2"
    case arrowLeft = "arrow-left"
    // Rows and cards
    case play, ellipsis, clock, x
    case listPlus = "list-plus"
    // Player bar
    case rewind, pause, shuffle, `repeat`, maximize, minimize
    case playFilled = "play-filled"
    case pauseFilled = "pause-filled"
    case skipBack = "skip-back"
    case skipForward = "skip-forward"
    case fastForward = "fast-forward"
    case repeat1 = "repeat-1"
    case volume1 = "volume-1"
    case volume2 = "volume-2"
    case volumeX = "volume-x"
    case listVideo = "list-video"
    // Panels
    case panelRightClose = "panel-right-close"
    case listStart = "list-start"
    case listMinus = "list-minus"
    case listX = "list-x"
    // Menus
    case pencil, star, merge, check
    case folderOpen = "folder-open"
    case trash2 = "trash-2"
    case squareArrowUp = "square-arrow-up"
    case chevronRight = "chevron-right"
    case chevronDown = "chevron-down"
    // Settings
    case settings, keyboard
    case rotateCcw = "rotate-ccw"
    case starFilled = "star-filled"
    // Tags page
    case tagPlus = "tag-plus"
    case bookPlus = "book-plus"
    case squarePlus = "square-plus"
    // Import
    case `import`

    var assetName: String { "lucide-\(rawValue)" }

    /// The icon as a template image; colour it with `foregroundStyle`.
    var image: Image { Image(assetName) }

    /// Cases whose asset is missing from the bundle.
    static func missingAssets() -> [Icon] {
        allCases.filter { NSImage(named: $0.assetName) == nil }
    }
}

/// An icon at one of the design's sizes, in the current foreground style.
struct IconView: View {
    let icon: Icon
    var size: IconSize = .medium

    init(_ icon: Icon, size: IconSize = .medium) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        icon.image
            .resizable()
            .renderingMode(.template)
            .interpolation(.high)
            .frame(width: size.rawValue, height: size.rawValue)
            .accessibilityHidden(true)
    }
}
