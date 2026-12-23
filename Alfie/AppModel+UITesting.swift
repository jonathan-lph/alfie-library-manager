import AppKit
import Foundation
import MediaCatalogueKit
import SwiftData

/// The seeded catalogue for `-ui-testing` runs, kept apart from the model it fills.
extension AppModel {
    /// In memory, so each run starts empty. `UITEST_STORE=new` starts an empty store on disk instead, and
    /// `UITEST_STORE=keep` opens the one the last launch left: for what must survive quitting.
    static func uiTestingContainer() throws -> ModelContainer {
        guard let store = ProcessInfo.processInfo.environment["UITEST_STORE"] else {
            return try CatalogueContainer.make(inMemory: true)
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "UITestStore")
        if store == "new", FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try CatalogueContainer.make(at: folder.appending(path: "catalogue.store"))
    }

    /// In `-ui-testing` runs, link generated media through the real import pipeline.
    /// Delta carries a creation date of 17 May 2020. `UITEST_SCENARIO=tagged` also adds category Mood:
    /// Chill on Alpha and Bravo, Focus on Bravo and Charlie. `UITEST_SCENARIO=large` instead seeds
    /// `SampleCatalogue` (no media files) for checking performance by hand: 150 items, or
    /// `UITEST_ITEM_COUNT`, with `UITEST_TAG_COUNTS` (such as `400,100`) for generated categories of those
    /// sizes. `UITEST_QUEUE=all` starts with every item queued, in title order (for looking at
    /// the Queue panel by hand). `UITEST_SCENARIO=empty` seeds nothing: the empty states.
    /// `UITEST_SCENARIO=broken` adds Broken, a video no player can open, linked directly because import
    /// refuses such files. `UITEST_SCENARIO=subtitled` links a subtitle file to Delta: "Hello from Delta" for its
    /// first 20 seconds, "Later on" after that. `UITEST_KEYBOARD_NAVIGATION=on` runs as if Keyboard navigation
    /// were on in System Settings, but only for the outlines: Tab still follows the Mac's setting.
    func seedForUITestingIfNeeded() async {
        guard isUITesting, store.items().isEmpty else { return }
        let environment = ProcessInfo.processInfo.environment
        if environment["UITEST_SCENARIO"] == "empty" { return }
        if environment["UITEST_SCENARIO"] == "large" {
            let count = environment["UITEST_ITEM_COUNT"].flatMap(Int.init) ?? SampleCatalogue.defaultCount
            let tagCounts = environment["UITEST_TAG_COUNTS"]?.split(separator: ",").compactMap { Int($0) }
            do {
                try SampleCatalogue.seed(into: store, count: count, tagCounts: tagCounts)
            } catch {
                errorMessage = "Could not create the sample catalogue: \(error.localizedDescription)"
            }
            return
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestMedia-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in ["Alpha", "Bravo", "Charlie"] {
                try SilentWAV.write(to: folder.appendingPathComponent("\(name).wav"), seconds: 30)
            }
            // 17 May 2020, 12:00 UTC: the E2E tests look for it in the Date Created column.
            try await TestVideo.write(to: folder.appendingPathComponent("Delta.mp4"), seconds: 30,
                                      creationDate: Date(timeIntervalSince1970: 1_589_716_800))
        } catch {
            errorMessage = "Could not create UI-test media: \(error.localizedDescription)"
            return
        }
        await importer.importMedia(from: [folder])
        if environment["UITEST_SCENARIO"] == "broken" {
            let file = folder.appendingPathComponent("Broken.mp4")
            try? Data("not a video".utf8).write(to: file)
            store.addItem(title: "Broken", kind: .video, duration: 0, path: file.path, bookmark: nil)
        }
        if environment["UITEST_SCENARIO"] == "subtitled", let delta = store.items().first(where: { $0.title == "Delta" }) {
            let file = folder.appendingPathComponent("Delta.srt")
            let text = "1\n00:00:00,000 --> 00:00:20,000\nHello from <i>Delta</i>\n\n"
                + "2\n00:00:20,000 --> 00:00:30,000\nLater on\n"
            do {
                try Data(text.utf8).write(to: file)
                try captions.link(file, to: delta)
            } catch {
                errorMessage = "Could not create UI-test subtitles: \(error.localizedDescription)"
            }
        }
        if environment["UITEST_QUEUE"] == "all" { queue.enqueue(items: store.items()) }

        guard ProcessInfo.processInfo.environment["UITEST_SCENARIO"] == "tagged" else { return }
        let byTitle = Dictionary(store.items().map { ($0.title, $0) }, uniquingKeysWith: { first, _ in first })
        if let mood = try? store.createCategory(named: "Mood"),
           let chill = try? store.createTag(named: "Chill", in: mood),
           let focus = try? store.createTag(named: "Focus", in: mood) {
            store.setTag(chill, assigned: true, on: ["Alpha", "Bravo"].compactMap { byTitle[$0] })
            store.setTag(focus, assigned: true, on: ["Bravo", "Charlie"].compactMap { byTitle[$0] })
        }
    }

    /// Typing hides the pointer until the mouse moves, and the moves XCUITest makes do not count: no view sees
    /// the pointer arrive, so hover buttons never draw. In UI-test runs the pointer stays shown after each key.
    static func keepPointerShownWhileTyping() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            DispatchQueue.main.async { NSCursor.setHiddenUntilMouseMoves(false) }
            return event
        }
    }
}
