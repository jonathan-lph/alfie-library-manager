import AVKit
import MediaCatalogueKit
import SwiftUI

/// Transport, scrubber and volume, pinned to the bottom of the window.
struct PlayerBar: View {
    @Environment(AppModel.self) private var model
    @State private var scrubPosition: Double?
    @State private var isScrubbing = false
    @State private var isTargeted = false

    /// For audio the ring sits on the bar; for video it sits on the video surface instead.
    private var showsFocus: Bool {
        model.playerHasFocus && model.playback.hasItem && model.playback.currentItem?.kind != .video
    }

    var body: some View {
        let playback = model.playback
        let hasItem = playback.hasItem

        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 16) {
                HStack(spacing: 10) {
                    Button { playback.previous() } label: {
                        Image(systemName: "backward.fill")
                    }
                    .help("Previous")
                    .accessibilityLabel("Previous")
                    .accessibilityIdentifier("player-previous")

                    Button { model.playButton() } label: {
                        Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .frame(width: 24)
                    }
                    .help(playback.isPlaying ? "Pause" : "Play")
                    .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
                    .accessibilityIdentifier("player-play-pause")

                    Button { playback.next() } label: {
                        Image(systemName: "forward.fill")
                    }
                    .help("Next")
                    .accessibilityLabel("Next")
                    .accessibilityIdentifier("player-next")
                }
                .buttonStyle(.borderless)
                .disabled(!hasItem && model.queue.isEmpty)

                VStack(spacing: 2) {
                    Text(playback.currentItem?.title ?? "Not Playing")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(hasItem ? .primary : .secondary)
                        .lineLimit(1)
                        .accessibilityIdentifier("now-playing-title")
                    HStack(spacing: 8) {
                        Text(DurationFormatter.string(from: scrubPosition ?? playback.currentTime))
                            .accessibilityIdentifier("player-elapsed")
                        Slider(
                            value: Binding(
                                get: { scrubPosition ?? playback.currentTime },
                                set: { value in
                                    // While dragging, only preview; other changes (VoiceOver, scripting) seek now.
                                    if isScrubbing { scrubPosition = value } else { playback.seek(to: value) }
                                }
                            ),
                            in: 0...max(playback.duration, 0.1)
                        ) { editing in
                            isScrubbing = editing
                            if !editing, let position = scrubPosition {
                                playback.seek(to: position)
                                scrubPosition = nil
                            }
                        }
                        .controlSize(.small)
                        .accessibilityLabel("Position")
                        .accessibilityIdentifier("player-scrubber")
                        Text(DurationFormatter.string(from: playback.duration))
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .disabled(!hasItem)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 10) {
                    Button { playback.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .foregroundStyle(playback.isShuffled ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                    .help(playback.isShuffled ? "Shuffle: On" : "Shuffle: Off")
                    .accessibilityLabel("Shuffle")
                    .accessibilityValue(playback.isShuffled ? "On" : "Off")
                    .accessibilityIdentifier("player-shuffle")

                    Button { playback.cycleRepeatMode() } label: {
                        Image(systemName: playback.repeatMode == .one ? "repeat.1" : "repeat")
                            .foregroundStyle(playback.repeatMode == .off ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                    }
                    .help("Repeat: \(playback.repeatMode.rawValue.capitalized)")
                    .accessibilityLabel("Repeat")
                    .accessibilityValue(playback.repeatMode.rawValue.capitalized)
                    .accessibilityIdentifier("player-repeat")

                    Image(systemName: "speaker.fill")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Slider(
                        value: Binding(
                            get: { Double(playback.volume) },
                            set: { playback.setVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .controlSize(.small)
                    .frame(width: 80)
                    .accessibilityLabel("Volume")
                    .accessibilityIdentifier("player-volume")

                    if playback.currentItem?.kind == .video {
                        Button { model.video.toggle() } label: {
                            Image(systemName: model.video.isWatching
                                ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        }
                        .help(model.video.isWatching ? "Exit Full Screen" : "Watch Full Screen")
                        .accessibilityLabel(model.video.isWatching ? "Exit Full Screen" : "Watch Full Screen")
                        .accessibilityIdentifier("player-watch")
                    }

                    Button {
                        model.video.leave()
                        model.toggleQueue()
                    } label: {
                        Label("\(model.queue.count)", systemImage: "list.bullet.below.rectangle")
                            .labelStyle(.titleAndIcon)
                            .monospacedDigit()
                    }
                    .help(model.showsQueue ? "Hide Queue" : "Show Queue")
                    .accessibilityLabel("Queue, \(model.queue.count) items")
                    .accessibilityIdentifier("player-queue")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(isTargeted ? AnyShapeStyle(Color.accentColor.opacity(0.2)) : AnyShapeStyle(.bar))
        .playerFocusRing(showsFocus, cornerRadius: 4)
        .reportsPlayerFrame("bar")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player-bar")
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.addToQueue(payloads)
        } isTargeted: { isTargeted = $0 }
    }
}

/// A playing video fills the window, with the player bar beneath it. Esc or the bar's button leaves it.
struct VideoScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            VideoSurface(player: model.engine.player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
                // AVPlayerView without controls is not exposed to accessibility on its own.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Video: \(model.playback.currentItem?.title ?? "")")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("video-surface")
                .playerFocusRing(model.playerHasFocus, cornerRadius: 0)
                .reportsPlayerFrame("video")
            PlayerBar()
        }
        .background(.black)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("video-screen")
    }
}

/// Renders the engine's video. Transport lives in the player bar, so the view has no controls of its own.
struct VideoSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player {
            view.player = player
        }
    }
}
