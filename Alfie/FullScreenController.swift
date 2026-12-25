import AppKit
import MediaCatalogueKit
import Observation

@MainActor
@Observable
final class FullScreenController {
    private(set) var isFullScreen = false {
        didSet {
            guard isFullScreen != oldValue else { return }
            if isFullScreen { playerBar.start(pointer: NSEvent.mouseLocation) } else { playerBar.stop() }
        }
    }
    let playerBar = AutoHide()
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

    func playbackDidChange() {
        if playback.currentItem?.kind != .video { exit() }
    }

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
