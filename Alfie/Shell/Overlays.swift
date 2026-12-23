import MediaCatalogueKit
import SwiftUI

/// The toast above the player bar: an import's progress with Stop while one runs, otherwise the latest
/// message until it times out.
struct ToastHost: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if let progress = model.importProgress {
                Toast(message: "Importing \(progress.done) of \(progress.total)", progress: progress.fraction,
                      actionLabel: "Stop", action: model.cancelImport)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let message = model.toastMessage {
                Toast(message: message.text)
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
