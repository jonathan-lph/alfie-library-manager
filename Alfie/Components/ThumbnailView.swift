import AppKit
import MediaCatalogueKit
import SwiftUI

/// A 16:9 poster frame or artwork with an optional duration badge (pages 4 and 6). Video frames are fitted
/// on black so a vertical video shows whole; artwork fills the frame; without an image, the placeholder.
struct ThumbnailView: View {
    let image: NSImage?
    let kind: MediaKind
    var duration: TimeInterval?
    var cornerRadius = Radius.thumbnail

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Rectangle().fill(image != nil && kind == .video ? Theme.black : Theme.placeholder)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: kind == .video ? .fit : .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let duration {
                DurationBadge(duration: duration, overImage: image != nil)
                    .padding(Spacing.sm)
            }
        }
        .aspectRatio(Metrics.thumbnailAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        // One element with nothing to say of its own; callers name it (a card, the player bar's button).
        .accessibilityElement(children: .ignore)
    }

    /// The colour for an icon drawn straight onto this thumbnail.
    static func bareIconColor(hasImage: Bool) -> Color { hasImage ? Theme.text : Theme.black }
}

/// "1:03:20" in a thumbnail's corner: black on the placeholder, as drawn; white on a backing over an image,
/// where black would not read (not in the design; proposed).
private struct DurationBadge: View {
    let duration: TimeInterval
    let overImage: Bool

    var body: some View {
        Text(DurationFormatter.string(from: duration))
            .font(FontFace.regular.monospacedDigitFont(size: TextStyle.caption.size))
            .foregroundStyle(overImage ? Theme.text : Theme.black)
            .padding(.horizontal, overImage ? Spacing.xs : 0)
            .padding(.vertical, overImage ? Spacing.xxs : 0)
            .background {
                if overImage {
                    RoundedRectangle(cornerRadius: Radius.chip).fill(Theme.black.opacity(Theme.overlayOpacity))
                }
            }
    }
}
