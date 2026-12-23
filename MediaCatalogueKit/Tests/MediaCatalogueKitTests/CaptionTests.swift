import Foundation
import Testing
@testable import MediaCatalogueKit

@Suite struct CaptionTrackTests {
    @Test func showsACueFromItsStartUntilItsEnd() {
        let track = CaptionTrack(cues: [CaptionCue(start: 1, end: 2, text: "One"), CaptionCue(start: 3, end: 4, text: "Two")])
        #expect(track.text(at: 0.9) == nil)
        #expect(track.text(at: 1) == "One")
        #expect(track.text(at: 2) == nil)
        #expect(track.text(at: 3.5) == "Two")
        #expect(track.text(at: 99) == nil)
    }

    @Test func overlappingCuesShowTogetherInStartOrder() {
        let track = CaptionTrack(cues: [CaptionCue(start: 2, end: 4, text: "Late"), CaptionCue(start: 1, end: 5, text: "Early")])
        #expect(track.text(at: 3) == "Early\nLate")
        #expect(track.text(at: 4.5) == "Early")
        #expect(track.boundaries == [1, 2, 4, 5])
    }

    @Test func cuesThatCannotShowAreDropped() {
        let track = CaptionTrack(cues: [CaptionCue(start: 2, end: 2, text: "Zero"), CaptionCue(start: 3, end: 1, text: "Back"),
                                        CaptionCue(start: 1, end: 2, text: "")])
        #expect(track.isEmpty)
        #expect(track.boundaries.isEmpty)
    }
}

@Suite struct CaptionParserTests {
    private func cues(_ text: String) -> [CaptionCue] { CaptionParser.track(from: Data(text.utf8)).cues }

    @Test func readsSRT() {
        #expect(cues("1\n00:00:01,000 --> 00:00:02,500\nHello\nthere\n\n2\n01:00:03,250 --> 01:00:04,000\nSecond\n") == [
            CaptionCue(start: 1, end: 2.5, text: "Hello\nthere"),
            CaptionCue(start: 3603.25, end: 3604, text: "Second"),
        ])
    }

    @Test func readsWebVTT() {
        let text = """
        WEBVTT - A title

        STYLE
        ::cue { color: red }

        NOTE a comment
        over two lines

        intro
        00:01.000 --> 00:02.500 align:start position:10%
        <v Bob>Tom &amp; <b>Jerry</b></v>

        00:00:03.000 --> 00:00:04.000
        <00:00:03.500>&lt;ok&gt;
        """
        #expect(cues(text) == [
            CaptionCue(start: 1, end: 2.5, text: "Tom & Jerry"),
            CaptionCue(start: 3, end: 4, text: "<ok>"),
        ])
    }

    @Test(arguments: ["\n", "\r\n", "\r"]) func readsEveryLineEnding(_ ending: String) {
        let text = ["1", "00:00:01,000 --> 00:00:02,000", "A", "B", "", "2", "00:00:03,000 --> 00:00:04,000", "C"]
        #expect(cues(text.joined(separator: ending)).map(\.text) == ["A\nB", "C"])
    }

    @Test func forgivesSloppyFiles() {
        #expect(cues("\u{FEFF}00:00:01.5 --> 00:00:02\nNo number") == [CaptionCue(start: 1.5, end: 2, text: "No number")])
        // No blank line between two cues.
        #expect(cues("1\n0:00:01,0 --> 0:00:02,0\nA\n2\n0:00:03,0 --> 0:00:04,0\nB").map(\.text) == ["A", "B"])
        // Broken cues are skipped, the rest kept.
        #expect(cues("1\nxx --> 00:00:02,000\nBad\n\n2\n00:00:03,000 -->\nBad\n\n3\n00:00:05,000 --> 00:00:06,000\nGood")
            .map(\.text) == ["Good"])
    }

    @Test func stripsStylingButKeepsOrdinaryBrackets() {
        #expect(cues("1\n00:00:01,000 --> 00:00:02,000\n{\\an8}<font color=\"#fff\"><i>Hi</i></font> 1 < 2 > 0 {ok}").map(\.text)
            == ["Hi 1 < 2 > 0 {ok}"])
    }

    @Test func aNumberThatIsTheTextIsKept() {
        #expect(cues("1\n00:00:01,000 --> 00:00:02,000\n42\n\n2\n00:00:03,000 --> 00:00:04,000\nB").map(\.text) == ["42", "B"])
    }

    @Test(arguments: ["", "Just a text file\nwith lines", "WEBVTT\n"]) func aFileWithoutCuesIsEmpty(_ text: String) {
        #expect(cues(text).isEmpty)
    }

    @Test(arguments: [
        ("Où est l’été ? Ça va très bien, déjà vu.", String.Encoding.windowsCP1252),
        ("Привет, мир. Как дела сегодня?", .windowsCP1251),
        ("こんにちは、世界。今日はいい天気ですね。", .shiftJIS),
        ("Hello in UTF-16", .utf16),
        ("Hello without a mark", .utf16LittleEndian),
        ("Zażółć gęślą jaźń", .utf8),
    ])
    func readsOtherEncodings(_ line: String, _ encoding: String.Encoding) throws {
        let data = try #require("1\n00:00:01,000 --> 00:00:02,000\n\(line)\n".data(using: encoding))
        #expect(CaptionParser.track(from: data).cues.map(\.text) == [line])
    }

    @Test func dataThatIsNotTextHasNoCues() {
        #expect(CaptionParser.track(from: Data([0, 159, 146, 150, 255, 0, 1])).isEmpty)
    }
}

@Suite struct CaptionDropTests {
    private func drop(_ names: String...) -> CaptionDrop { CaptionDrop(names.map { URL(fileURLWithPath: "/x/\($0)") }) }

    @Test func subtitlesAreToldFromMedia() {
        let mixed = drop("Movie.SRT", "Movie.mp4", "folder")
        #expect(mixed.captions.map(\.lastPathComponent) == ["Movie.SRT"])
        #expect(mixed.others.map(\.lastPathComponent) == ["Movie.mp4", "folder"])
        #expect(drop("a.vtt", "b.ass").captions.count == 2, "formats Alfie can't read are still subtitles")
        #expect(drop("a.mp4").captions.isEmpty)
    }

    @Test func onlySubtitlesMeansNothingToImport() {
        #expect(drop("a.srt").isOnlyCaptions)
        #expect(drop("a.srt", "b.ass").isOnlyCaptions)
        #expect(!drop("a.srt", "a.mp4").isOnlyCaptions)
        #expect(!drop("folder").isOnlyCaptions)
        #expect(!drop().isOnlyCaptions)
    }

    @Test func exactlyOneReadableFileIsAccepted() throws {
        #expect(try drop("a.srt", "a.mp4").caption() == URL(fileURLWithPath: "/x/a.srt"))
        #expect(try drop("a.mp4").caption() == nil)
        #expect(throws: CaptionError.unsupported("a.ass")) { try drop("a.ass").caption() }
        #expect(throws: CaptionError.several) { try drop("a.srt", "b.srt").caption() }
    }
}
