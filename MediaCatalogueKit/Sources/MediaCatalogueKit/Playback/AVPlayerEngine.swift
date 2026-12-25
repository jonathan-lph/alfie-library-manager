import AVFoundation
import Foundation

/// `PlayerEngine` backed by `AVPlayer`. The player is exposed so a view can render video from it.
@MainActor
public final class AVPlayerEngine: PlayerEngine {
    public let player = AVPlayer()

    public var onProgress: ((TimeInterval, TimeInterval) -> Void)?
    public var onFinished: (() -> Void)?
    public var onFailed: ((String) -> Void)?
    public var onBoundary: ((TimeInterval) -> Void)?

    public var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }

    public var hidesEmbeddedCaptions = false {
        didSet { if hidesEmbeddedCaptions != oldValue { selectEmbeddedCaptions() } }
    }

    private var timeObserver: Any?
    private var boundaryObserver: Any?
    private var itemObservers: [NSObjectProtocol] = []
    /// A file that cannot be opened is reported only through its item's status: its clock never starts, so
    /// neither the periodic observer nor the end notifications ever fire.
    private var statusObserver: NSKeyValueObservation?

    public init() {
        player.actionAtItemEnd = .pause
        // Off by default on macOS. Audio and a paused video still let the display sleep.
        player.preventsDisplaySleepDuringVideoPlayback = true
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                self?.report(time)
            }
        }
    }

    public func load(_ url: URL) {
        removeItemObservers()
        setBoundaries([])
        hidesEmbeddedCaptions = false
        let item = AVPlayerItem(url: url)
        let center = NotificationCenter.default
        itemObservers.append(center.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onFinished?() }
        })
        itemObservers.append(center.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.fail(url) }
        })
        statusObserver = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let failed = ObjectIdentifier(item)
            // Sent on any thread, and maybe while the item is being replaced.
            Task { @MainActor in
                guard let self, let current = self.player.currentItem, ObjectIdentifier(current) == failed else { return }
                self.fail(url)
            }
        }
        player.replaceCurrentItem(with: item)
    }

    public func setBoundaries(_ times: [TimeInterval]) {
        if let boundaryObserver { player.removeTimeObserver(boundaryObserver) }
        boundaryObserver = nil
        // Subtitle files give milliseconds. The player refuses times too large to count.
        let times = times.map { CMTime(seconds: $0, preferredTimescale: 1000) }.filter(\.isNumeric)
        guard !times.isEmpty else { return }
        boundaryObserver = player.addBoundaryTimeObserver(
            forTimes: times.map { NSValue(time: $0) }, queue: .main
        ) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onBoundary?(self.player.currentTime().seconds)
            }
        }
    }

    /// macOS can turn a file's own subtitles on by itself, following the user's accessibility settings.
    private func selectEmbeddedCaptions() {
        guard let item = player.currentItem else { return }
        Task { [weak self] in
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .legible),
                  let self, self.player.currentItem === item else { return }
            if self.hidesEmbeddedCaptions {
                item.select(nil, in: group)
            } else {
                item.selectMediaOptionAutomatically(in: group)
            }
        }
    }

    public func play() {
        player.play()
    }

    public func pause() {
        player.pause()
    }

    public func seek(to seconds: TimeInterval) {
        player.seek(
            to: CMTime(seconds: seconds, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    public func unload() {
        player.pause()
        removeItemObservers()
        setBoundaries([])
        player.replaceCurrentItem(with: nil)
    }

    private func report(_ time: CMTime) {
        guard let item = player.currentItem else { return }
        let duration = item.duration.seconds
        onProgress?(max(time.seconds, 0), duration.isFinite ? duration : 0)
    }

    private func fail(_ url: URL) {
        removeItemObservers()
        player.replaceCurrentItem(with: nil)
        onFailed?("“\(url.lastPathComponent)” could not be played.")
    }

    private func removeItemObservers() {
        statusObserver = nil
        for observer in itemObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        itemObservers = []
    }
}
