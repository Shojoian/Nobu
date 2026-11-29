import Foundation

/// Reads a subtitle file in any of the formats extensions serve: WebVTT, SubRip (SRT) and Advanced
/// SubStation Alpha (ASS/SSA). Cues come back sorted by start time.
nonisolated enum SubtitleParser {
    static func parse(_ text: String) -> [VTTCue] {
        let body = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let cues = isSubStationAlpha(body) ? parseSubStationAlpha(body) : VTTParser.parse(body)
        return cues
            .map { VTTCue(start: $0.start, end: $0.end, text: decodeEntities($0.text)) }
            .filter { !$0.text.isEmpty && $0.end >= $0.start }
            .sorted { $0.start < $1.start }
    }

    private static func isSubStationAlpha(_ text: String) -> Bool {
        text.contains("[Script Info]") || text.contains("[Events]") || text.contains("\nDialogue:")
            || text.hasPrefix("Dialogue:")
    }

    // MARK: - ASS / SSA

    /// `Dialogue:` lines of the `[Events]` section, laid out by its `Format:` line (Text is always last
    /// and may contain commas).
    private static func parseSubStationAlpha(_ text: String) -> [VTTCue] {
        var startIndex = 1
        var endIndex = 2
        var fieldCount = 10
        var cues: [VTTCue] = []
        let lines = text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        for line in lines {
            if line.hasPrefix("Format:") {
                let fields = line.dropFirst("Format:".count)
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                if let start = fields.firstIndex(of: "start"), let end = fields.firstIndex(of: "end"),
                   fields.last == "text" {
                    startIndex = start
                    endIndex = end
                    fieldCount = fields.count
                }
                continue
            }
            guard line.hasPrefix("Dialogue:") else { continue }
            let values = line.dropFirst("Dialogue:".count)
                .split(separator: ",", maxSplits: fieldCount - 1, omittingEmptySubsequences: false)
                .map(String.init)
            guard values.count == fieldCount,
                  let start = assTime(values[startIndex]),
                  let end = assTime(values[endIndex]) else { continue }
            let cueText = assText(values[fieldCount - 1])
            if !cueText.isEmpty {
                cues.append(VTTCue(start: start, end: end, text: cueText))
            }
        }
        return cues
    }

    /// "0:01:02.50" (hours, minutes, seconds and hundredths).
    private static func assTime(_ value: String) -> Double? {
        let parts = value.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 3,
              let hours = Double(parts[0]),
              let minutes = Double(parts[1]),
              let seconds = Double(parts[2]) else { return nil }
        return hours * 3600 + minutes * 60 + seconds
    }

    /// The text without override blocks (`{\i1}`), with ASS line breaks. Drawings (`{\p1}`) are dropped.
    private static func assText(_ raw: String) -> String {
        if raw.range(of: #"\\p[1-9]"#, options: .regularExpression) != nil { return "" }
        let stripped = raw.replacingOccurrences(of: #"\{[^}]*\}"#, with: "", options: .regularExpression)
        return stripped
            .replacingOccurrences(of: #"\N"#, with: "\n")
            .replacingOccurrences(of: #"\n"#, with: "\n")
            .replacingOccurrences(of: #"\h"#, with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Text

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}
