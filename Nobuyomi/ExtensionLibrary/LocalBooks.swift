import CoreGraphics
import Foundation
import UIKit
import ZIPFoundation

/// Books among the local files: EPUBs, as text or as pictures, and PDFs.
nonisolated enum LocalBooks {
    static let epubType = "epub"
    static let pdfType = "pdf"

    // MARK: - EPUB

    /// The parts of an EPUB in reading order, and the pictures they show.
    nonisolated struct Book: Sendable {
        /// Paths of its pages (XHTML) inside the file.
        let parts: [String]
        /// Paths of its pictures, in the order they come.
        let images: [String]
        /// Pictures and next to no text: a comic.
        let isComic: Bool
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: Book] = [:]

    static func book(_ file: URL) throws -> Book {
        let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        let key = "\(file.path)|\(date)"
        if let known = lock.withLock({ cache[key] }) { return known }
        let made = try read(file)
        lock.withLock { cache[key] = made }
        return made
    }

    private static func read(_ file: URL) throws -> Book {
        let archive = try Archive(url: file, accessMode: .read)
        let container = try text("META-INF/container.xml", in: archive)
        guard let package = attribute("full-path", ofFirst: "rootfile", in: container) else { throw CocoaError(.fileReadCorruptFile) }
        let opf = try text(package, in: archive)
        let base = (package as NSString).deletingLastPathComponent

        var pages: [String: String] = [:]
        var pictures: [String: String] = [:]
        for item in tags("item", in: opf) {
            guard let id = attribute("id", in: item), let href = attribute("href", in: item), let type = attribute("media-type", in: item) else { continue }
            let path = resolve(href, from: base)
            if type.contains("html") { pages[id] = path }
            if type.hasPrefix("image/") { pictures[id] = path }
        }
        let parts = tags("itemref", in: opf).compactMap { attribute("idref", in: $0) }.compactMap { pages[$0] }

        var images: [String] = []
        var letters = 0
        let known = Set(pictures.values)
        for part in parts {
            guard let html = try? text(part, in: archive) else { continue }
            letters += HTMLText.plain(html).count
            let folder = (part as NSString).deletingLastPathComponent
            for tag in tags("img", in: html) + tags("image", in: html) {
                guard let source = attribute("src", in: tag) ?? attribute("xlink:href", in: tag) ?? attribute("href", in: tag) else { continue }
                let path = resolve(source, from: folder)
                if known.contains(path) { images.append(path) }
            }
        }
        return Book(parts: parts, images: images, isComic: images.count >= 4 && letters < images.count * 120)
    }

    /// The book's text, one piece a part.
    static func text(of file: URL) throws -> [String] {
        let archive = try Archive(url: file, accessMode: .read)
        return try book(file).parts
            .compactMap { try? text($0, in: archive) }
            .map { HTMLText.plain($0) }
            .filter { !$0.isEmpty }
    }

    private static func text(_ path: String, in archive: Archive) throws -> String {
        guard let entry = archive[path] else { throw CocoaError(.fileNoSuchFile) }
        var data = Data()
        _ = try archive.extract(entry) { data.append($0) }
        return String(bytes: data, encoding: .utf8) ?? String(bytes: data, encoding: .isoLatin1) ?? ""
    }

    private static func resolve(_ href: String, from folder: String) -> String {
        let plain = (href.components(separatedBy: "#").first ?? href).removingPercentEncoding ?? href
        var pieces = folder.isEmpty ? [] : folder.components(separatedBy: "/")
        for piece in plain.components(separatedBy: "/") {
            switch piece {
            case "", ".": continue
            case "..": if !pieces.isEmpty { pieces.removeLast() }
            default: pieces.append(piece)
            }
        }
        return pieces.joined(separator: "/")
    }

    private static func tags(_ name: String, in xml: String) -> [String] {
        guard let pattern = try? NSRegularExpression(pattern: "<(?:[a-zA-Z0-9]+:)?\(name)\\b[^>]*>", options: [.caseInsensitive]) else { return [] }
        let range = NSRange(xml.startIndex..., in: xml)
        return pattern.matches(in: xml, range: range).compactMap { Range($0.range, in: xml).map { String(xml[$0]) } }
    }

    private static func attribute(_ name: String, ofFirst tag: String, in xml: String) -> String? {
        tags(tag, in: xml).first.flatMap { attribute(name, in: $0) }
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        guard let pattern = try? NSRegularExpression(pattern: "\\s\(escaped)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')", options: [.caseInsensitive]),
              let match = pattern.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        for group in [2, 3] {
            if let range = Range(match.range(at: group), in: tag) { return HTMLText.unescaped(String(tag[range])) }
        }
        return nil
    }

    // MARK: - PDF

    static func pageCount(ofPDF file: URL) -> Int {
        CGPDFDocument(file as CFURL)?.numberOfPages ?? 0
    }

    /// One page of a PDF, drawn for the screen.
    static func image(page: Int, ofPDF file: URL) throws -> Data {
        guard let document = CGPDFDocument(file as CFURL), let page = document.page(at: page + 1) else { throw CocoaError(.fileNoSuchFile) }
        let box = page.getBoxRect(.cropBox)
        let turned = page.rotationAngle % 180 != 0
        let natural = turned ? CGSize(width: box.height, height: box.width) : box.size
        guard natural.width > 0, natural.height > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let scale = min(1600 / natural.width, 4)
        let size = CGSize(width: (natural.width * scale).rounded(), height: (natural.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let canvas = context.cgContext
            canvas.translateBy(x: 0, y: size.height)
            canvas.scaleBy(x: scale, y: -scale)
            canvas.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: natural), rotate: 0, preserveAspectRatio: true))
            canvas.drawPDFPage(page)
        }
    }
}

/// Text out of HTML, for the text reader.
nonisolated enum HTMLText {
    static func plain(_ html: String) -> String {
        var text = html
        let replacements: [(String, String)] = [
            (#"(?is)<(script|style|head)\b.*?</\1>"#, ""),
            (#"(?s)<!--.*?-->"#, ""),
            (#"[\t\r\n ]+"#, " "),
            (#"(?i)<br\s*/?>"#, "\n"),
            (#"(?i)<hr\s*/?>"#, "\n\n* * *\n\n"),
            (#"(?i)</(p|div|h[1-6]|li|tr|blockquote|section)>"#, "\n\n"),
            (#"<[^>]+>"#, "")
        ]
        for (pattern, replacement) in replacements {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return unescaped(text)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func unescaped(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        let named = [
            "nbsp": "\u{00A0}", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "mdash": "—", "ndash": "–", "hellip": "…",
            "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»", "copy": "©", "eacute": "é"
        ]
        for (name, character) in named {
            result = result.replacingOccurrences(of: "&\(name);", with: character)
        }
        if let pattern = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]{1,6});") {
            for match in pattern.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
                guard let whole = Range(match.range, in: result), let hex = Range(match.range(at: 1), in: result),
                      let digits = Range(match.range(at: 2), in: result),
                      let value = UInt32(result[digits], radix: result[hex].isEmpty ? 10 : 16), let scalar = Unicode.Scalar(value) else { continue }
                result.replaceSubrange(whole, with: String(Character(scalar)))
            }
        }
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }
}
