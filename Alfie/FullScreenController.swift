import AppKit
import MediaCatalogueKit
import Observation

/// Full screen for a video (D7): only the player bar's button enters it. The window shows the video and the
/// player bar alone, and, outside UI tests, goes into macOS full screen. Esc, the button again, or leaving
/// macOS full screen returns to the playing screen; so does playback moving on to audio or stopping.
@MainActor
@Observable
final class FullScreenController {
    /// The video fills the window, with only the player bar beneath it.
    private(set) var isFullScreen = false
    /// Whether this put the window into macOS full screen, so it only takes it out again in that case.
    @ObservationIgnored private var enteredWindowFullScreen = false
    @ObservationIgnored private let playback: PlaybackController
    @ObservationIgnored private let usesWindowFullScreen: Bool
    /// Called as full screen begins, so the app can show the playing screen under it and focus the player.
    @ObservationIgnored var onEnter: (() -> Void)?

    /// `usesWindowFullScreen` false keeps the window as it is (UI tests: full-screen transitions move it to
    /// another Space).
    init(playback: PlaybackController, usesWindowFullScreen: Bool) {
        self.playback = playback
        self.usesWindowFullScreen = usesWindowFullScreen
        NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.windowDidExitFullScreen() }
        }
    }

    /// Called when the current item changes.
    func playbackDidChange() {
        if playback.currentItem?.kind != .video { exit() }
    }

    /// The player bar's full-screen button.
    func toggle() {
        if isFullScreen { exit() } else { enter() }
    }

    func enter() {
        guard !isFullScreen, playback.currentItem?.kind == .video else { return }
        onEnter?()
        isFullScreen = true
        guard usesWindowFullScreen, let window = mainWindow, !window.styleMask.contains(.fullScreen) else { return }
        enteredWindowFullScreen = true
        window.toggleFullScreen(nil)
    }

    /// Back to the window as it was. Playback carries on.
    func exit() {
        guard isFullScreen else { return }
        isFullScreen = false
        if enteredWindowFullScreen {
            enteredWindowFullScreen = false
            if let window = mainWindow, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }

    private func windowDidExitFullScreen() {
        guard enteredWindowFullScreen else { return }
        enteredWindowFullScreen = false
        isFullScreen = false
    }

    private var mainWindow: NSWindow? {
        NSApp.mainWindow ?? NSApp.windows.first {
            $0.isVisible && $0.canBecomeMain && $0.identifier?.rawValue != "com_apple_SwiftUI_Settings_window"
        }
    }
}
