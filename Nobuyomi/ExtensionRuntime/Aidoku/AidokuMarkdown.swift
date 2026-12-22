import Foundation

/// The Markdown Aidoku novel sources give for a chapter's text, as the HTML Kura's novel reader shows:
/// paragraphs, headings, emphasis, line breaks and rules. Anything else is kept as plain text.
nonisolated enum AidokuMarkdown {
    static func html(_ markdown: String) -> String {
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        var blocks: [String] = []
        var paragraph: [String] = []

        func flush() {
            guard !paragraph.isEmpty else { return }
            blocks.append("<p>" + paragraph.map(inline).joined(separator: "<br/>") + "</p>")
            paragraph.removeAll()
        }

        for rawLine in normalized.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
            } else if line == "---" || line == "***" || line == "___" {
                flush()
                blocks.append("<hr/>")
            } else if let level = heading(line) {
                flush()
                let text = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
                blocks.append("<h\(level)>\(inline(text))</h\(level)>")
            } else if line.hasPrefix("> ") {
                flush()
                blocks.append("<blockquote>\(inline(String(line.dropFirst(2))))</blockquote>")
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks.joined(separator: "\n")
    }

    /// The heading level of a line that starts with one to six "#" and a space.
    private static func heading(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }

    /// Escapes the text, then turns **bold**, *italic* and _italic_ into tags.
    private static func inline(_ text: String) -> String {
        var html = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        html = replace(html, pattern: #"\*\*(.+?)\*\*"#, with: "<b>$1</b>")
        html = replace(html, pattern: #"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])"#, with: "<i>$1</i>")
        html = replace(html, pattern: #"(?<!\w)_(?!\s)(.+?)(?<!\s)_(?!\w)"#, with: "<i>$1</i>")
        html = html.replacingOccurrences(of: "\\*", with: "*").replacingOccurrences(of: "\\_", with: "_")
        return html
    }

    private static func replace(_ text: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
