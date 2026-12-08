import MediaCatalogueKit
import SwiftUI

/// The toast above the player bar (D13), which replaces the old status bar: an import's progress with Stop
/// while one runs, otherwise the latest message ("Added 14, 3 already in queue") until it times out.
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

/// Covers the window while files are dragged over it (D12): dropping them imports them.
struct FileDropOverlay: View {
    var body: some View {
        ZStack {
            Theme.base.opacity(0.85)
            RoundedRectangle(cornerRadius: Radius.thumbnail)
                .strokeBorder(Theme.text, style: StrokeStyle(lineWidth: Metrics.outline * 2, dash: [8, 6]))
                .padding(Spacing.lg)
            EmptyState(icon: .import, title: "Drop to import",
                       detail: "Accepting audio, video, or folders.",
                       identifier: "file-drop-overlay")
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}
