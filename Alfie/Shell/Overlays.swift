import AppKit
import MediaCatalogueKit
import SwiftUI

/// The toast above the player bar: an import's progress with Stop while one runs, otherwise the latest
/// message until it times out or is dismissed.
struct ToastHost: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if let progress = model.importProgress {
                Toast(message: "Importing \(progress.done) of \(progress.total)", progress: progress.fraction,
                      actionLabel: "Stop", action: model.cancelImport)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let message = model.toastMessage {
                Toast(message: message.text, onDismiss: { model.toastMessage = nil })
                    .id(message.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: message.id) {
                        try? await Task.sleep(for: Motion.toastDuration)
                        if model.toastMessage?.id == message.id { model.toastMessage = nil }
                    }
            }
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.bottom, Spacing.lg)
        .animation(Motion.toast, value: model.toastMessage)
        .animation(Motion.toast, value: model.importProgress == nil)
    }
}

/// Files being dragged over the window. The details panel has a target of its own inside the window's, so
/// only one of the two is targeted at a time.
@MainActor
@Observable
final class FileDrag {
    var isOverWindow = false { didSet { if isOverWindow { readFiles() } } }
    var isOverDetails = false { didSet { if isOverDetails { readFiles() } } }
    private var isOnlyCaptions = false

    var offersImport: Bool { (isOverWindow || isOverDetails) && !isOnlyCaptions }
    /// Subtitles alone are never offered for import; a video's details offer to take them instead.
    var offersCaptions: Bool { (isOverWindow || isOverDetails) && isOnlyCaptions }

    /// SwiftUI gives a drop target the files only once they are dropped.
    private func readFiles() {
        let files = NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self],
                                                          options: [.urlReadingFileURLsOnly: true])
        isOnlyCaptions = CaptionDrop(files as? [URL] ?? []).isOnlyCaptions
    }
}

/// Over the whole window while files that can be imported are dragged on it. Its own view, so a drag does not
/// redraw the window.
struct ImportDropOverlay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if model.fileDrag.offersImport { FileDropOverlay() }
        }
        .animation(Motion.hover, value: model.fileDrag.offersImport)
    }
}

/// Over a video's details while subtitles are dragged anywhere on the window, to show where they go.
struct DetailsDropOverlay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if model.fileDrag.offersCaptions {
                FileDropOverlay(icon: .captions, title: "Drop to add subtitles", detail: "Accepting SRT or VTT.",
                                identifier: "details-drop-overlay")
            }
        }
        .animation(Motion.hover, value: model.fileDrag.offersCaptions)
    }
}

/// Shown over what a dragged file would be dropped on.
struct FileDropOverlay: View {
    var icon: Icon = .import
    var title = "Drop to import"
    var detail = "Accepting audio, video, or folders."
    var identifier = "file-drop-overlay"

    var body: some View {
        ZStack {
            Theme.base.opacity(0.85)
            RoundedRectangle(cornerRadius: Radius.thumbnail)
                .strokeBorder(Theme.text, style: StrokeStyle(lineWidth: Metrics.outline * 2, dash: [8, 6]))
                .padding(Spacing.lg)
            EmptyState(icon: icon, title: title, detail: detail, identifier: identifier)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}
