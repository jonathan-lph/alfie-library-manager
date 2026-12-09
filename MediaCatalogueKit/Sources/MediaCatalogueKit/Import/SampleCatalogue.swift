import CoreGraphics
import Foundation

/// A large catalogue without media files, for checking by hand how the Library performs at size
/// (`UITEST_SCENARIO=large`). Every item is a video with a thumbnail and 3–5 tags across three categories.
/// `tagCounts` replaces those categories with generated ones of the given sizes (Actor, Keyword, Place, Studio).
/// The links point nowhere, so playing an item reports it missing. The same arguments always give the same
/// catalogue.
public enum SampleCatalogue {
    public static let defaultCount = 150

    static let categories: [(name: String, tags: [String])] = [
        ("Genre", ["Drama", "Comedy", "Thriller", "Documentary", "Western", "Animation", "Sci-Fi", "Romance"]),
        ("Actor", (1...20).map { "Actor \($0)" }),
        ("Mood", ["Chill", "Focus", "Upbeat", "Dark", "Cosy", "Epic"]),
    ]

    private static let generatedCategoryNames = ["Actor", "Keyword", "Place", "Studio"]

    static func categories(tagCounts: [Int]?) -> [(name: String, tags: [String])] {
        guard let tagCounts, !tagCounts.isEmpty else { return categories }
        return tagCounts.prefix(generatedCategoryNames.count).enumerated().map { index, count in
            let name = generatedCategoryNames[index]
            return (name, (1...max(count, 1)).map { "\(name) \($0)" })
        }
    }

    private static let words = [
        "Blue", "Night", "River", "Long", "Silent", "Golden", "Road", "Winter", "City", "Last", "Summer", "Distant",
        "Paper", "Glass", "Hidden", "Open", "Northern", "Small", "Second", "Wild",
    ]

    /// Adds `count` items and the categories to `store`. Call it on an empty catalogue.
    @MainActor
    public static func seed(into store: CatalogueStore, count: Int = defaultCount, tagCounts: [Int]? = nil) throws {
        var random = Generator(seed: 42)
        var tags: [Tag] = []
        for (name, names) in categories(tagCounts: tagCounts) {
            let category = try store.createCategory(named: name)
            for tagName in names {
                tags.append(try store.createTag(named: tagName, in: category))
            }
        }
        let thumbnails = (0..<8).compactMap { thumbnail(hue: Double($0) / 8) }
        var tagged: [UUID: [MediaItem]] = [:]
        let start = Date(timeIntervalSince1970: 1_262_304_000) // 1 January 2010
        for index in 1...max(count, 1) {
            let title = (0..<(2 + index % 3)).map { _ in words[random.next(below: words.count)] }
                .joined(separator: " ") + " \(index)"
            let item = store.addItem(
                title: title,
                kind: .video,
                duration: TimeInterval(60 + random.next(below: 7_200)),
                path: "/Alfie sample catalogue/\(String(format: "%04d", index)).mp4",
                bookmark: nil,
                thumbnail: thumbnails.isEmpty ? nil : thumbnails[index % thumbnails.count],
                dateCreated: start.addingTimeInterval(TimeInterval(random.next(below: 400_000_000)))
            )
            var chosen = Set<Int>()
            let tagCount = 3 + random.next(below: 3)
            while chosen.count < tagCount {
                chosen.insert(random.next(below: tags.count))
            }
            for tagIndex in chosen {
                tagged[tags[tagIndex].id, default: []].append(item)
            }
        }
        for tag in tags {
            store.setTag(tag, assigned: true, on: tagged[tag.id] ?? [])
        }
    }

    /// A 320×180 two-tone JPEG, so rows decode a real image as they would for imported videos.
    static func thumbnail(hue: Double) -> Data? {
        let (width, height) = (320, 180)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(red: hue, green: 0.5, blue: 1 - hue, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 1 - hue, green: hue, blue: 0.3, alpha: 1)
        context.fillEllipse(in: CGRect(x: 100, y: 30, width: 120, height: 120))
        return context.makeImage().flatMap(Thumbnail.jpeg(from:))
    }

    /// A small deterministic generator, so the same count always gives the same catalogue.
    struct Generator {
        var state: UInt64
        init(seed: UInt64) { state = seed }

        mutating func next(below bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
    }
}
