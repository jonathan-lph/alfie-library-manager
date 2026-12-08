import AVKit
import MediaCatalogueKit
import SwiftData
import SwiftUI

/// The bar along the bottom of the window (design page 3): the seekable progress line on its top edge; the
/// current item's thumbnail, title and tags; the transport in the middle; shuffle, repeat, volume, the
/// queue and full screen on the right. Dropping files or tags on it adds them to the queue.
struct PlayerBar: View {
    @Environment(AppModel.self) private var model
    @State private var isTargeted = false

    /// The ring sits on the video surface while it shows; otherwise on the bar.
    private var showsFocus: Bool {
        let showsVideo = model.playback.currentItem?.kind == .video
            && (model.route == .playing || model.fullScreen.isFullScreen)
        return model.playerHasFocus && model.playback.hasItem && !showsVideo
    }

    var body: some View {
        let playback = model.playback
        ZStack(alignment: .top) {
            // The sides take what the transport leaves, so the transport stays centred in the window.
            HStack(spacing: Spacing.lg) {
                PlayerNowPlaying()
                    .frame(maxWidth: .infinity, alignment: .leading)
                PlayerTransport()
                    .fixedSize()
                PlayerOptions()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, Spacing.lg)
            .frame(height: Metrics.playerBarHeight)
            .frame(maxHeight: .infinity)

            ProgressLine(progress: playback.duration > 0 ? playback.currentTime / playback.duration : 0) {
                playback.seek(to: $0 * playback.duration)
            }
            .disabled(!playback.hasItem)
        }
        .frame(height: Metrics.playerBarHeight)
        .background(isTargeted ? Theme.surface : Theme.base)
        .playerFocusRing(showsFocus, cornerRadius: 4)
        .reportsPlayerFrame("bar")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player-bar")
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.addToQueue(payloads)
        } isTargeted: { isTargeted = $0 }
    }
}

/// The current item: its thumbnail (click to see it playing, D20), title and tags (A22).
private struct PlayerNowPlaying: View {
    @Environment(AppModel.self) private var model
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue
    /// Featured categories, if any: the subtitle then shows only their tags, as cards do.
    @Query(filter: #Predicate<TagCategory> { $0.isFeatured }) private var featured: [TagCategory]

    var body: some View {
        let item = model.playback.currentItem
        HStack(spacing: Spacing.md) {
            Button { model.showPlayingScreen() } label: {
                ThumbnailView(image: item.flatMap(ThumbnailCache.shared.image(for:)), kind: item?.kind ?? .video)
                    .frame(width: Metrics.playerThumbnailWidth)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(item == nil)
            .help("Show Playing Screen")
            .accessibilityLabel("Show Playing Screen")
            .accessibilityIdentifier("player-thumbnail")

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(item?.title ?? "Not Playing")
                    .textStyle(.body)
                    .foregroundStyle(item == nil ? Theme.textMuted : Theme.text)
                    .lineLimit(1)
                    .accessibilityIdentifier("now-playing-title")
                if let item, case let tags = SubtitleTags.tags(of: item, anyFeatured: !featured.isEmpty),
                   !tags.isEmpty {
                    TagSubtitle(
                        tags: tags.map { SubtitleTag(id: $0.id, name: $0.name) },
                        limit: tagLimit,
                        onTag: { model.open(.tag($0.id)) },
                        identifier: "player-subtitle"
                    )
                }
            }
        }
    }
}

/// Elapsed, rewind, previous, play / pause, next, fast-forward, total.
private struct PlayerTransport: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let playback = model.playback
        let canPlay = playback.hasItem || !model.queue.isEmpty
        HStack(spacing: Spacing.sm) {
            time(playback.currentTime)
                .accessibilityIdentifier("player-elapsed")
                .padding(.trailing, Spacing.xs)
            IconButton(.skipBack, label: "Previous") { playback.previous() }
                .disabled(!canPlay)
                .accessibilityIdentifier("player-previous")
            IconButton(.rewind, label: "Rewind") { model.perform(.rewind) }
                .disabled(!playback.hasItem)
                .accessibilityIdentifier("player-rewind")
            IconButton(playback.isPlaying ? .pauseFilled : .playFilled,
                       label: playback.isPlaying ? "Pause" : "Play", size: .large) { model.playButton() }
                .disabled(!canPlay)
                .accessibilityIdentifier("player-play-pause")
            IconButton(.fastForward, label: "Fast Forward") { model.perform(.fastForward) }
                .disabled(!playback.hasItem)
                .accessibilityIdentifier("player-fast-forward")
            IconButton(.skipForward, label: "Next") { playback.next() }
                .disabled(!canPlay)
                .accessibilityIdentifier("player-next")
            time(playback.duration)
                .accessibilityIdentifier("player-total")
                .padding(.leading, Spacing.xs)
        }
    }

    private func time(_ seconds: TimeInterval) -> some View {
        Text(DurationFormatter.string(from: seconds))
            .font(FontFace.regular.monospacedDigitFont(size: TextStyle.caption.size))
            .foregroundStyle(Theme.textMuted)
            .opacity(model.playback.hasItem ? 1 : 0)
    }
}

/// Shuffle, repeat, volume, the queue and full screen. Small buttons, smaller than design page 3 draws them,
/// so the transport stands out.
private struct PlayerOptions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let playback = model.playback
        HStack(spacing: Spacing.sm) {
            IconButton(.shuffle, label: playback.isShuffled ? "Shuffle: On" : "Shuffle: Off",
                       size: .small, isToggled: playback.isShuffled) { playback.toggleShuffle() }
                .accessibilityIdentifier("player-shuffle")
            IconButton(playback.repeatMode == .one ? .repeat1 : .repeat,
                       label: "Repeat: \(playback.repeatMode.rawValue.capitalized)",
                       size: .small, isToggled: playback.repeatMode != .off) { playback.cycleRepeatMode() }
                .accessibilityIdentifier("player-repeat")
            IconButton(volumeIcon, label: playback.isMuted ? "Unmute" : "Mute",
                       size: .small) { playback.toggleMute() }
                .accessibilityIdentifier("player-mute")
            VolumeSlider(value: Binding(
                get: { playback.isMuted ? 0 : Double(playback.volume) },
                set: { playback.setVolume(Float($0)) }
            ))
            .padding(.trailing, Spacing.sm)
            IconButton(.listVideo, label: model.showsQueue ? "Hide Queue" : "Show Queue",
                       size: .small, isToggled: model.showsQueue) { model.toggleQueue() }
            // The label carries the length: the bar no longer shows it.
            .accessibilityLabel("Queue, \(model.queue.count) items")
            .accessibilityIdentifier("player-queue")
            IconButton(model.fullScreen.isFullScreen ? .minimize : .maximize,
                       label: model.fullScreen.isFullScreen ? "Exit Full Screen" : "Full Screen",
                       size: .small) { model.fullScreen.toggle() }
                .disabled(playback.currentItem?.kind != .video)
                .accessibilityIdentifier("player-full-screen")
        }
    }

    private var volumeIcon: Icon {
        let playback = model.playback
        if playback.isMuted || playback.volume == 0 { return .volumeX }
        return playback.volume < 0.5 ? .volume1 : .volume2
    }
}

/// The playing screen (D20, page 14) in the content area: the current video on black, or for audio its
/// artwork (or the placeholder). A click on the video gives the player focus.
struct PlayingScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let item = model.playback.currentItem
        ZStack {
            Color.black
            if let item, item.kind == .video {
                // Full screen shows the video in a view of its own; one surface at a time.
                if !model.fullScreen.isFullScreen {
                    VideoPlayerSurface()
                }
            } else if let item {
                ThumbnailView(image: ThumbnailCache.shared.image(for: item), kind: item.kind)
                    .frame(maxWidth: Metrics.playingArtworkWidth)
                    .padding(Spacing.xxl)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Artwork: \(item.title)")
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("playing-artwork")
            } else {
                EmptyState(icon: .play, title: "Nothing playing",
                           detail: "Play something from the Library or the queue.")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("playing-screen")
    }
}

/// A full-screen video fills the window, with the player bar beneath it. Esc or the bar's button leaves it.
struct VideoScreen: View {
    var body: some View {
        VStack(spacing: 0) {
            VideoPlayerSurface()
            PlayerBar()
        }
        .background(.black)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("video-screen")
    }
}

/// The engine's video, with the player's focus ring and frame reporting.
private struct VideoPlayerSurface: View {
    @Environment(AppModel.self) private var model

    var body: some View {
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
