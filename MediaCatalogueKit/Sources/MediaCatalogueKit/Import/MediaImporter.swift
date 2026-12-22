import AVFoundation
import Foundation

public struct MediaMetadata: Equatable, Sendable {
    public var title: String?
    public var duration: TimeInterval
    /// JPEG data: embedded artwork, or a frame of the video.
    public var thumbnail: Data?
    /// When the recording was made, if the file says.
    public var dateCreated: Date?
    /// Whether AVFoundation can play the file. Its extension does not say: an MKV is a movie, but not one it opens.
    public var isPlayable: Bool

    public init(
        title: String? = nil, duration: TimeInterval = 0, thumbnail: Data? = nil, dateCreated: Date? = nil,
        isPlayable: Bool = true
    ) {
        self.title = title
        self.duration = duration
        self.thumbnail = thumbnail
        self.dateCreated = dateCreated
        self.isPlayable = isPlayable
    }
}

public protocol MediaMetadataReading: Sendable {
    func metadata(for url: URL) async -> MediaMetadata
    /// Only the creation date, for items imported before it was recorded.
    func dateCreated(for url: URL) async -> Date?
}

public extension MediaMetadataReading {
    func dateCreated(for url: URL) async -> Date? {
        await metadata(for: url).dateCreated
    }
}

/// Reads the embedded title, the duration and a thumbnail with AVFoundation, and whether it can play the file.
public struct AVMetadataReader: MediaMetadataReading {
    public init() {}

    public func metadata(for url: URL) async -> MediaMetadata {
        let asset = AVURLAsset(url: url)
        guard (try? await asset.load(.isPlayable)) == true else { return MediaMetadata(isPlayable: false) }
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
        result.dateCreated = await Self.creationDate(of: asset)
        return result
    }

    public func dateCreated(for url: URL) async -> Date? {
        await Self.creationDate(of: AVURLAsset(url: url))
    }

    /// The embedded creation date (QuickTime/MP4 creation date, ID3 recording date and the like).
    private static func creationDate(of asset: AVURLAsset) async -> Date? {
        guard let item = try? await asset.load(.creationDate) else { return nil }
        if let date = try? await item.load(.dateValue) { return date }
        // Some files store it only as text.
        guard let text = try? await item.load(.stringValue) else { return nil }
        return parseDate(text)
    }

    static func parseDate(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: trimmed) { return date }
        iso.formatOptions = [.withFullDate]
        if let date = iso.date(from: String(trimmed.prefix(10))) { return date }
        return nil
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
    /// The import was stopped before every file was looked at; what was imported stays.
    public var cancelled = false

    public init(imported: Int = 0, duplicates: Int = 0, unsupported: Int = 0, cancelled: Bool = false) {
        self.imported = imported
        self.duplicates = duplicates
        self.unsupported = unsupported
        self.cancelled = cancelled
    }

    public var message: String {
        var parts = ["Imported \(imported) \(imported == 1 ? "item" : "items")"]
        if duplicates > 0 { parts.append("\(duplicates) already in the catalogue") }
        if unsupported > 0 { parts.append("\(unsupported) not playable media") }
        let text = parts.joined(separator: ", ")
        return cancelled ? "Import stopped. \(text)" : text
    }
}

/// How far an import has got: files looked at out of all the files found.
public struct ImportProgress: Equatable, Sendable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }

    public var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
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

    /// Imported items are saved in batches of this many, and at the end.
    public static let batchSize = 50

    /// Links the files, and the media inside folders, into the catalogue.
    ///
    /// `onProgress` is told how far it has got before the first file and after each one. Cancelling the
    /// task stops between files: what was imported so far is saved and stays, and the summary says it was
    /// stopped.
    @discardableResult
    public func importMedia(
        from urls: [URL], onProgress: ((ImportProgress) -> Void)? = nil
    ) async -> ImportSummary {
        let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }

        let files = urls.flatMap(Self.files(in:)).map(\.standardizedFileURL)
        var summary = ImportSummary()
        var unsaved = 0
        onProgress?(ImportProgress(done: 0, total: files.count))
        for (index, file) in files.enumerated() {
            if Task.isCancelled {
                summary.cancelled = true
                break
            }
            defer { onProgress?(ImportProgress(done: index + 1, total: files.count)) }
            guard let kind = MediaKind(url: file) else {
                summary.unsupported += 1
                continue
            }
            guard !store.containsItem(atPath: file.path) else {
                summary.duplicates += 1
                continue
            }
            let metadata = await metadataReader.metadata(for: file)
            guard metadata.isPlayable else {
                summary.unsupported += 1
                continue
            }
            store.addItem(
                title: metadata.title ?? file.deletingPathExtension().lastPathComponent,
                kind: kind,
                duration: metadata.duration,
                path: file.path,
                bookmark: bookmarks.bookmark(for: file),
                thumbnail: metadata.thumbnail,
                dateCreated: metadata.dateCreated,
                saving: false
            )
            summary.imported += 1
            unsaved += 1
            if unsaved == Self.batchSize {
                store.save()
                unsaved = 0
            }
        }
        if unsaved > 0 { store.save() }
        return summary
    }

    /// Reads the creation date of items imported before it was recorded. Each item is read once; files that
    /// cannot be reached are tried again next time.
    public func backfillDateCreated(locator: any MediaLocator) async {
        for item in store.items() where !item.dateCreatedChecked {
            guard let url = try? locator.open(item) else { continue }
            let date = await metadataReader.dateCreated(for: url)
            locator.close(url)
            store.setDateCreated(date, for: item)
        }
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

