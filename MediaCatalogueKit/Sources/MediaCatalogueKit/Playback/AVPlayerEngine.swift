import AVFoundation
import Foundation

/// `PlayerEngine` backed by `AVPlayer`. The player is exposed so a view can render video from it.
@MainActor
public final class AVPlayerEngine: PlayerEngine {
    public let player = AVPlayer()

    public var onProgress: ((TimeInterval, TimeInterval) -> Void)?
    public var onFinished: (() -> Void)?
    public var onFailed: ((String) -> Void)?

    public var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }

    private var timeObserver: Any?
    private var itemObservers: [NSObjectProtocol] = []
    /// A file that cannot be opened is reported only through its item's status: its clock never starts, so
    /// neither the periodic observer nor the end notifications ever fire.
    private var statusObserver: NSKeyValueObservation?

    public init() {
        player.actionAtItemEnd = .pause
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
