import AppKit
import MediaCatalogueKit
import Observation

/// The full-window video screen and, outside UI tests, macOS full screen with it.
///
/// Full screen is entered only by the user (a Play button or the bar's full-screen button). It ends by
/// itself when playback moves to audio or stops, and leaving it any other way pauses the video.
@MainActor
@Observable
final class VideoScreenController {
    /// A video is playing in the full-window video screen.
    private(set) var isWatching = false
    /// Whether this put the window into full screen, so it only takes it out again in that case.
    @ObservationIgnored private var enteredFullScreen = false
    @ObservationIgnored private let playback: PlaybackController
    @ObservationIgnored private let usesFullScreen: Bool
    /// Called as the screen opens, so the app can show the Queue page under it and give the player focus.
    @ObservationIgnored var onWatch: (() -> Void)?

    /// `usesFullScreen` false keeps the window as it is (UI tests: full-screen transitions move it to
    /// another Space).
    init(playback: PlaybackController, usesFullScreen: Bool) {
        self.playback = playback
        self.usesFullScreen = usesFullScreen
        NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.windowDidExitFullScreen() }
        }
    }

    /// Called when the current item changes.
    func playbackDidChange() {
        if playback.currentItem?.kind != .video { stop() }
    }

    /// The player bar's full-screen button.
    func toggle() {
        if isWatching { leave() } else if playback.currentItem?.kind == .video { watch() }
    }

    func watch() {
        onWatch?()
        isWatching = true
        mainWindow?.toolbar?.isVisible = false
        guard usesFullScreen, let window = mainWindow, !window.styleMask.contains(.fullScreen) else { return }
        enteredFullScreen = true
        window.toggleFullScreen(nil)
    }

    /// The user leaves the video (Esc, the bar's buttons, or leaving full screen): it pauses.
    func leave() {
        guard isWatching else { return }
        playback.pause()
        stop()
    }

    func stop() {
        guard isWatching else { return }
        isWatching = false
        mainWindow?.toolbar?.isVisible = true
        if enteredFullScreen {
            enteredFullScreen = false
            if let window = mainWindow, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }

    private func windowDidExitFullScreen() {
        guard enteredFullScreen else { return }
        enteredFullScreen = false
        leave()
    }

    private var mainWindow: NSWindow? {
        NSApp.mainWindow ?? NSApp.windows.first {
            $0.isVisible && $0.canBecomeMain && $0.identifier?.rawValue != "com_apple_SwiftUI_Settings_window"
        }
    }
}
