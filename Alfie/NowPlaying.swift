import MediaCatalogueKit
import MediaPlayer

/// Media keys (⏯ ⏭ ⏮) and the system Now Playing display. Works regardless of player focus.
@MainActor
final class NowPlayingBridge {
    private let playback: PlaybackController
    private var lastItemID: UUID?

    init(playback: PlaybackController, onPlay: @escaping @MainActor () -> Void) {
        self.playback = playback
        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.run { $0.togglePlayPause(); onPlay() } ?? .commandFailed }
        center.playCommand.addTarget { [weak self] _ in self?.run { $0.play(); onPlay() } ?? .commandFailed }
        center.pauseCommand.addTarget { [weak self] _ in self?.run { $0.pause() } ?? .commandFailed }
        center.nextTrackCommand.addTarget { [weak self] _ in self?.run { $0.next() } ?? .commandFailed }
        center.previousTrackCommand.addTarget { [weak self] _ in self?.run { $0.previous() } ?? .commandFailed }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            return self?.run { $0.seek(to: event.positionTime) } ?? .commandFailed
        }
        observe()
    }

    private nonisolated func run(_ body: @MainActor @escaping (PlaybackController) -> Void) -> MPRemoteCommandHandlerStatus {
        MainActor.assumeIsolated {
            body(playback)
            return .success
        }
    }

    /// Re-publishes Now Playing whenever the item or play state changes.
    private func observe() {
        withObservationTracking {
            _ = playback.currentItem
            _ = playback.isPlaying
            _ = playback.duration
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.observe()
            }
        }
        update()
    }

    private func update() {
        let info = MPNowPlayingInfoCenter.default()
        guard let item = playback.currentItem else {
            info.nowPlayingInfo = nil
            info.playbackState = .stopped
            lastItemID = nil
            return
        }
        info.nowPlayingInfo = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyPlaybackDuration: playback.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: playback.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: playback.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: (item.kind == .video
                ? MPNowPlayingInfoMediaType.video : .audio).rawValue,
        ]
        info.playbackState = playback.isPlaying ? .playing : .paused
        lastItemID = item.id
    }
}
