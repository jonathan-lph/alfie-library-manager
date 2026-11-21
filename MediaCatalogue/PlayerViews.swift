import AVKit
import MediaCatalogueKit
import SwiftUI

/// Transport, scrubber and volume, pinned to the bottom of the window.
struct PlayerBar: View {
    @Environment(AppModel.self) private var model
    @State private var scrubPosition: Double?
    @State private var isTargeted = false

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

                    Button { playback.togglePlayPause() } label: {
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
                                set: { scrubPosition = $0 }
                            ),
                            in: 0...max(playback.duration, 0.1)
                        ) { editing in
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

                    Button { model.show(.queue) } label: {
                        Label("\(model.queue.count)", systemImage: "list.bullet.below.rectangle")
                            .labelStyle(.titleAndIcon)
                            .monospacedDigit()
                    }
                    .help("Show Queue")
                    .accessibilityLabel("Queue, \(model.queue.count) items")
                    .accessibilityIdentifier("player-queue")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(isTargeted ? AnyShapeStyle(Color.accentColor.opacity(0.2)) : AnyShapeStyle(.bar))
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.addToQueue(payloads)
        } isTargeted: { isTargeted = $0 }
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

/// Details and tag editing for the current selection.
struct InspectorView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let tags: [Tag]

    var body: some View {
        if items.isEmpty {
            ContentUnavailableView(
                "No Selection",
                systemImage: "sidebar.trailing",
                description: Text("Select media to see its details and edit its tags.")
            )
        } else {
            Form {
                Section("Details") {
                    if let item = items.first, items.count == 1 {
                        LabeledContent("Title", value: item.title)
                        LabeledContent("Kind", value: item.kind == .audio ? "Audio" : "Video")
                        LabeledContent("Duration", value: DurationFormatter.string(from: item.duration))
                        LabeledContent("Location") {
                            Text(item.path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    } else {
                        LabeledContent("Selection", value: "\(items.count) items")
                        LabeledContent(
                            "Total Duration",
                            value: DurationFormatter.string(from: items.reduce(0) { $0 + $1.duration })
                        )
                    }
                }

                Section("Tags") {
                    ForEach(tags) { tag in
                        Toggle(isOn: TagAssignment.binding(for: tag, on: items, store: model.store)) {
                            Label {
                                Text(tag.name)
                            } icon: {
                                Image(systemName: "tag.fill").foregroundStyle(tag.color.color)
                            }
                        }
                        .accessibilityIdentifier("inspector-tag-\(tag.name)")
                    }
                    Button("New Tag…") { model.prompt(.newTag(categoryID: nil, assignTo: items.map(\.id))) }
                        .accessibilityIdentifier("inspector-new-tag")
                }
            }
            .formStyle(.grouped)
            .accessibilityIdentifier("inspector")
        }
    }
}
