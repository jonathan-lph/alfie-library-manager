import Foundation

/// Reads SRT and WebVTT. Both are blocks of a timing line and the text under it, so one reader does for both.
/// It takes what it can: anything that is not a cue is skipped, and a file with none gives an empty track.
public enum CaptionParser {
    public static func track(from data: Data) -> CaptionTrack {
        guard let text = text(from: data) else { return CaptionTrack(cues: []) }
        // "\r\n" is a single Character, so all three endings split the same way.
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var cues: [CaptionCue] = []
        var index = 0
        while index < lines.count {
            defer { index += 1 }
            guard isTiming(lines[index]) else { continue }
            let times = times(in: lines[index])
            var body: [String] = []
            while index + 1 < lines.count, !lines[index + 1].isEmpty {
                if isTiming(lines[index + 1]) {
                    // The blank line between two cues is missing, so the last line read is the next one's number.
                    if let last = body.last, last.allSatisfy(\.isNumber) { body.removeLast() }
                    break
                }
                index += 1
                body.append(lines[index])
            }
            guard let times else { continue }
            let text = body.map(plain).filter { !$0.isEmpty }.joined(separator: "\n")
            cues.append(CaptionCue(start: times.start, end: times.end, text: text))
        }
        return CaptionTrack(cues: cues)
    }

    // MARK: Encoding

    /// UTF-8 when it is valid, otherwise the encoding Foundation finds likeliest: older files say nothing
    /// about theirs.
    private static func text(from data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        if let text = String(data: data, encoding: .utf8) {
            // UTF-16 without a mark is also valid UTF-8, with a zero in every other byte.
            guard text.contains("\0") else { return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text }
            return String(data: data, encoding: data.first == 0 ? .utf16BigEndian : .utf16LittleEndian)
        }
        var text: NSString?
        _ = NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &text, usedLossyConversion: nil)
        return text as String?
    }

    // MARK: Timing

    private static func isTiming(_ line: String) -> Bool { line.contains("-->") }

    private static func times(in line: String) -> (start: TimeInterval, end: TimeInterval)? {
        guard let arrow = line.range(of: "-->") else { return nil }
        // WebVTT puts the cue's position after its end time.
        let after = line[arrow.upperBound...].split(whereSeparator: \.isWhitespace).first
        guard let start = seconds(line[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)),
              let end = after.flatMap({ seconds(String($0)) }) else { return nil }
        return (start, end)
    }

    /// "01:02:03,500", "02:03.500" or "02:03", in seconds.
    private static func seconds(_ text: String) -> TimeInterval? {
        let parts = text.replacingOccurrences(of: ",", with: ".").split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        var total: TimeInterval = 0
        for part in parts {
            guard part.first?.isNumber == true, part.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        return total.isFinite ? total : nil
    }

    // MARK: Text

    /// Tags (`<i>`, `</font>`, `<v Bob>`, `<00:01.000>`) and SRT's `{\an8}`. "1 < 2" is not one.
    private static let styling = try! NSRegularExpression(pattern: #"</?[A-Za-z][^<>]*>|<[0-9:.]+>|\{\\[^}]*\}"#)

    private static func plain(_ line: String) -> String {
        var text = line
        if text.contains("<") || text.contains("{") {
            text = styling.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        }
        if text.contains("&") {
            // "&amp;" last, so "&amp;lt;" reads "&lt;".
            for (entity, character) in [("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&lrm;", ""), ("&rlm;", ""), ("&amp;", "&")] {
                text = text.replacingOccurrences(of: entity, with: character)
            }
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
