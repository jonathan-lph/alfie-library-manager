import SwiftUI

/// Subtitles along the bottom of a video, sized to it. Fills the space it is given and takes no clicks.
struct CaptionText: View {
    let text: String
    var scale = 1.0
    /// The least room to leave below.
    var clearance: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            // In a tall narrow window the picture fills the width only, so the text follows that.
            let height = min(proxy.size.height, proxy.size.width / Metrics.thumbnailAspectRatio)
            let size = max(height * Metrics.captionShare, Metrics.captionMinSize) * scale
            Text(text)
                .font(FontFace.regular.font(size: size))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, size / 2)
                .padding(.vertical, size / 4)
                .background(Theme.black.opacity(Theme.captionOpacity), in: RoundedRectangle(cornerRadius: Radius.row))
                .accessibilityIdentifier("video-subtitles")
                .frame(maxWidth: proxy.size.width * Metrics.captionMaxWidthShare)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, max(size, clearance))
        }
        .allowsHitTesting(false)
    }
}
