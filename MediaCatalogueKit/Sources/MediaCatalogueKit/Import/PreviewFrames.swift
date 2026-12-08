@preconcurrency import AVFoundation
import Foundation

/// The frames a grid card steps through while the pointer rests on it (D19, A24). Frames are made the first
/// time an item is hovered, off the main thread, at thumbnail size, and kept on disk in `directory` (never in
/// the media folder): one folder per item, one JPEG per frame. A later hover reads them back.
public struct PreviewFrames: Sendable {
    /// How many frames a preview has: one every `duration / frameCount` seconds.
    public static let frameCount = 30
    /// How long the pointer rests before the preview starts.
    public static let startDelay: Duration = .milliseconds(300)
    /// How long each frame shows (about 4 frames a second).
    public static let frameInterval: Duration = .milliseconds(250)

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The default store: `Previews` in the app's caches folder.
    public static func inCaches(bundleID: String = Bundle.main.bundleIdentifier ?? "Alfie") -> PreviewFrames {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return PreviewFrames(directory: caches.appending(path: bundleID).appending(path: "Previews"))
    }

    /// When each frame is taken: the middle of each of `count` equal slices, so the first frame is not the
    /// (often black) first picture and the last is not past the end.
    public static func frameTimes(duration: TimeInterval, count: Int = frameCount) -> [TimeInterval] {
        guard duration > 0, count > 0 else { return [] }
        let step = duration / Double(count)
        return (0..<count).map { (Double($0) + 0.5) * step }
    }

    public func folder(for itemID: UUID) -> URL {
        directory.appending(path: itemID.uuidString)
    }

    public func frameURL(for itemID: UUID, index: Int) -> URL {
        folder(for: itemID).appending(path: String(format: "%02d.jpg", index))
    }

    /// The preview's frames as JPEG data, in order, each as soon as it is read from disk or made. A file that
    /// is missing or cannot be read yields no frames. Cancelling the consuming task (the pointer left) stops
    /// the work; frames already made stay on disk for next time.
    public func frames(for itemID: UUID, source: URL, duration: TimeInterval) -> AsyncStream<Data> {
        let times = Self.frameTimes(duration: duration)
        let directory = folder(for: itemID)
        let urls = times.indices.map { frameURL(for: itemID, index: $0) }
        return AsyncStream { continuation in
            let task = Task.detached(priority: .utility) {
                await Self.produce(times: times, urls: urls, directory: directory, source: source,
                                   continuation: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Removes every stored preview (for tests, or when the item leaves the library).
    public func removeFrames(for itemID: UUID) {
        try? FileManager.default.removeItem(at: folder(for: itemID))
    }

    private static func produce(
        times: [TimeInterval], urls: [URL], directory: URL, source: URL,
        continuation: AsyncStream<Data>.Continuation
    ) async {
        var generator: AVAssetImageGenerator?
        var scoped = false
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        for (time, url) in zip(times, urls) {
            if Task.isCancelled { return }
            if let data = try? Data(contentsOf: url) {
                continuation.yield(data)
                continue
            }
            if generator == nil {
                scoped = source.startAccessingSecurityScopedResource()
                guard FileManager.default.isReadableFile(atPath: source.path) else { return }
                let made = AVAssetImageGenerator(asset: AVURLAsset(url: source))
                made.appliesPreferredTrackTransform = true
                made.maximumSize = CGSize(width: Thumbnail.maxPixelSize, height: Thumbnail.maxPixelSize)
                // Near enough is fine for a preview, and much faster than exact frames.
                made.requestedTimeToleranceBefore = CMTime(seconds: 1, preferredTimescale: 600)
                made.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
                generator = made
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            guard let generator,
                  let image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image,
                  let data = Thumbnail.jpeg(from: image)
            else { return }
            if Task.isCancelled { return }
            try? data.write(to: url, options: .atomic)
            continuation.yield(data)
        }
    }
}
