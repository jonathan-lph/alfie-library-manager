import AVFoundation
import Foundation

public struct MediaMetadata: Equatable, Sendable {
    public var title: String?
    public var duration: TimeInterval
    /// JPEG data: embedded artwork, or a frame of the video.
    public var thumbnail: Data?

    public init(title: String? = nil, duration: TimeInterval = 0, thumbnail: Data? = nil) {
        self.title = title
        self.duration = duration
        self.thumbnail = thumbnail
    }
}

public protocol MediaMetadataReading: Sendable {
    func metadata(for url: URL) async -> MediaMetadata
}

/// Reads the embedded title, the duration and a thumbnail with AVFoundation.
public struct AVMetadataReader: MediaMetadataReading {
    public init() {}

    public func metadata(for url: URL) async -> MediaMetadata {
        let asset = AVURLAsset(url: url)
        var result = MediaMetadata()
        if let duration = try? await asset.load(.duration), duration.seconds.isFinite {
            result.duration = max(duration.seconds, 0)
        }
        let items = (try? await asset.load(.commonMetadata)) ?? []
        if let titleItem = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .commonIdentifierTitle).first,
           let title = try? await titleItem.load(.stringValue),
           !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result.title = title
        }
        if let artwork = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .commonIdentifierArtwork).first,
           let data = try? await artwork.load(.dataValue) {
            result.thumbnail = Thumbnail.jpeg(fromImageData: data)
        }
        if result.thumbnail == nil {
            result.thumbnail = await Self.posterFrame(of: asset, duration: result.duration)
        }
        return result
    }

    /// A frame from early in the video; `nil` for audio-only files.
    private static func posterFrame(of asset: AVURLAsset, duration: TimeInterval) async -> Data? {
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Thumbnail.maxPixelSize, height: Thumbnail.maxPixelSize)
        let time = CMTime(seconds: min(duration * 0.1, 5), preferredTimescale: 600)
        guard let frame = try? await generator.image(at: time) else { return nil }
        return Thumbnail.jpeg(from: frame.image)
    }
}

public protocol BookmarkCreating: Sendable {
    func bookmark(for url: URL) -> Data?
}

/// Security-scoped when the sandbox allows it, a plain bookmark otherwise.
public struct FileBookmarks: BookmarkCreating {
    public init() {}

    public func bookmark(for url: URL) -> Data? {
        if let scoped = try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return scoped
        }
        return try? url.bookmarkData()
    }
}

public struct ImportSummary: Equatable, Sendable {
    public var imported = 0
    public var duplicates = 0
    public var unsupported = 0

    public init(imported: Int = 0, duplicates: Int = 0, unsupported: Int = 0) {
        self.imported = imported
        self.duplicates = duplicates
        self.unsupported = unsupported
    }

    public var message: String {
        var parts = ["Imported \(imported) \(imported == 1 ? "item" : "items")"]
        if duplicates > 0 { parts.append("\(duplicates) already in the catalogue") }
        if unsupported > 0 { parts.append("\(unsupported) not playable media") }
        return parts.joined(separator: ", ")
    }
}

/// Links files (and the media inside folders) into the catalogue.
@MainActor
public final class MediaImporter {
    private let store: CatalogueStore
    private let metadataReader: any MediaMetadataReading
    private let bookmarks: any BookmarkCreating

    public init(
        store: CatalogueStore,
        metadataReader: any MediaMetadataReading = AVMetadataReader(),
        bookmarks: any BookmarkCreating = FileBookmarks()
    ) {
        self.store = store
        self.metadataReader = metadataReader
        self.bookmarks = bookmarks
    }

    @discardableResult
    public func importMedia(from urls: [URL]) async -> ImportSummary {
        var summary = ImportSummary()
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            for file in Self.files(in: url) {
                let file = file.standardizedFileURL
                guard let kind = MediaKind(url: file) else {
                    summary.unsupported += 1
                    continue
                }
                guard !store.containsItem(atPath: file.path) else {
                    summary.duplicates += 1
                    continue
                }
                let metadata = await metadataReader.metadata(for: file)
                store.addItem(
                    title: metadata.title ?? file.deletingPathExtension().lastPathComponent,
                    kind: kind,
                    duration: metadata.duration,
                    path: file.path,
                    bookmark: bookmarks.bookmark(for: file),
                    thumbnail: metadata.thumbnail
                )
                summary.imported += 1
            }
        }
        return summary
    }

    /// A file yields itself; a folder yields every regular file beneath it, in a stable order.
    static func files(in url: URL) -> [URL] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return [] }
        guard isDirectory.boolValue else { return [url] }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var files: [URL] = []
        while let next = enumerator.nextObject() as? URL {
            if (try? next.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                files.append(next)
            }
        }
        return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}

