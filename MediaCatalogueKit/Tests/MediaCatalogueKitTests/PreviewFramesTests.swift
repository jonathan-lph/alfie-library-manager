import Foundation
import MediaCatalogueKit
import Testing

@Suite struct PreviewFramesTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "previews-\(UUID().uuidString)")

    @Test func frameTimesSplitTheLengthIntoEqualSlices() {
        #expect(PreviewFrames.frameTimes(duration: 30, count: 3) == [5, 15, 25])
        #expect(PreviewFrames.frameTimes(duration: 60).count == PreviewFrames.frameCount)
        #expect(PreviewFrames.frameTimes(duration: 0).isEmpty)
    }

    @Test func makesEveryFrameOnceThenReadsThemBack() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let video = root.appending(path: "clip.mp4")
        try await TestVideo.write(to: video, seconds: 3)
        let store = PreviewFrames(directory: root.appending(path: "cache"))
        let id = UUID()

        var made = 0
        for await data in store.frames(for: id, source: video, duration: 3) {
            #expect(!data.isEmpty)
            made += 1
        }
        #expect(made == PreviewFrames.frameCount)
        let files = try FileManager.default.contentsOfDirectory(atPath: store.folder(for: id).path)
        #expect(files.count == PreviewFrames.frameCount)

        // Stored beside the other previews, not beside the media.
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "00.jpg").path))

        // The second hover reads the frames back, even with the file gone.
        try FileManager.default.removeItem(at: video)
        var read = 0
        for await _ in store.frames(for: id, source: video, duration: 3) { read += 1 }
        #expect(read == PreviewFrames.frameCount)
    }

    @Test func aMissingFileYieldsNoFrames() async {
        let store = PreviewFrames(directory: root)
        defer { try? FileManager.default.removeItem(at: root) }
        var count = 0
        for await _ in store.frames(for: UUID(), source: root.appending(path: "gone.mp4"), duration: 10) {
            count += 1
        }
        #expect(count == 0)
    }

    @Test func leavingStopsTheWork() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let video = root.appending(path: "clip.mp4")
        try await TestVideo.write(to: video, seconds: 3)
        let store = PreviewFrames(directory: root.appending(path: "cache"))
        let id = UUID()

        // Take the first frame, then stop listening, as when the pointer leaves the card.
        for await _ in store.frames(for: id, source: video, duration: 3) { break }
        try await Task.sleep(for: .milliseconds(500))
        let files = try FileManager.default.contentsOfDirectory(atPath: store.folder(for: id).path)
        #expect(files.count < PreviewFrames.frameCount)
        #expect(!files.isEmpty)
    }
}
