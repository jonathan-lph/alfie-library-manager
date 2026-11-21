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
            MainActor.assumeIsolated {
                self?.onFailed?("“\(url.lastPathComponent)” could not be played.")
            }
        })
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
        if item.status == .failed {
            let reason = item.error?.localizedDescription ?? "The file could not be played."
            removeItemObservers()
            player.replaceCurrentItem(with: nil)
            onFailed?(reason)
            return
        }
        let duration = item.duration.seconds
        onProgress?(max(time.seconds, 0), duration.isFinite ? duration : 0)
    }

    private func removeItemObservers() {
        for observer in itemObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        itemObservers = []
    }
}
