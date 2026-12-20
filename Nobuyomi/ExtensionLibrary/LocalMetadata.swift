import Foundation
import ZIPFoundation

/// Details for your own files, from the files other readers write next to them: a series' details.json
/// (Mihon's local format) or ComicInfo.xml, and a chapter's ComicInfo.xml inside its archive or folder.
nonisolated enum LocalMetadata {
    /// What a ComicInfo.xml says, by element name (Series, Title, Number, Writer, Summary, Genre ...).
    nonisolated struct ComicInfo: Equatable {
        var fields: [String: String]

        subscript(_ name: String) -> String? {
            let value = fields[name]?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }

        var genres: [String] {
            [self["Genre"], self["Tags"]].compactMap { $0 }
                .flatMap { $0.split(separator: ",") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }

        /// Mihon's status code from the Tachiyomi extension field ComicInfo carries, if any.
        var status: Int? {
            switch self["PublishingStatusTachiyomi"]?.lowercased() {
            case "ongoing": 1
            case "completed": 2
            case "licensed": 3
            case "publishing finished": 4
            case "cancelled": 5
            case "on hiatus": 6
            default: nil
            }
        }
    }

    /// Mihon's details.json for a local series.
    nonisolated struct Details: Decodable, Equatable {
        var title: String?
        var author: String?
        var artist: String?
        var description: String?
        var genre: [String]?
        var status: String?
    }

    static func parseComicInfo(_ data: Data) -> ComicInfo? {
        let reader = ComicInfoReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse(), reader.sawRoot else { return nil }
        return ComicInfo(fields: reader.fields)
    }

    static func parseDetails(_ data: Data) -> Details? {
        try? JSONDecoder().decode(Details.self, from: data)
    }

    /// The series' entry with what its folder's details.json or ComicInfo.xml says on top.
    static func series(_ entry: ExtensionEntry, folder: URL, firstChapter: URL?) -> ExtensionEntry {
        if let data = try? Data(contentsOf: folder.appendingPathComponent("details.json")), let details = parseDetails(data) {
            return ExtensionEntry(
                url: entry.url, title: details.title?.nonEmpty ?? entry.title, thumbnailUrl: entry.thumbnailUrl,
                author: details.author?.nonEmpty, artist: details.artist?.nonEmpty, description: details.description?.nonEmpty,
                genres: details.genre ?? [], status: details.status.flatMap { Int($0) } ?? 0, initialized: true, memo: nil
            )
        }
        let info = (try? Data(contentsOf: folder.appendingPathComponent("ComicInfo.xml"))).flatMap(parseComicInfo)
            ?? firstChapter.flatMap(comicInfo(of:))
        guard let info else { return entry }
        return ExtensionEntry(
            url: entry.url, title: info["Series"] ?? entry.title, thumbnailUrl: entry.thumbnailUrl,
            author: info["Writer"], artist: info["Penciller"], description: info["Summary"],
            genres: info.genres, status: info.status ?? 0, initialized: true, memo: nil
        )
    }

    /// A chapter's ComicInfo.xml: at the top of its archive, or in its folder.
    static func comicInfo(of chapter: URL) -> ComicInfo? {
        let type = chapter.pathExtension.lowercased()
        if type.isEmpty || (try? chapter.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return (try? Data(contentsOf: chapter.appendingPathComponent("ComicInfo.xml"))).flatMap(parseComicInfo)
        }
        if SystemArchive.types.contains(type) {
            guard let name = (try? SystemArchive.names(in: chapter))?
                .first(where: { $0.caseInsensitiveCompare("ComicInfo.xml") == .orderedSame }) else { return nil }
            return (try? SystemArchive.data(of: name, in: chapter)).flatMap(parseComicInfo)
        }
        guard ["cbz", "zip"].contains(type), let archive = try? Archive(url: chapter, accessMode: .read),
              let entry = archive.first(where: { $0.path.caseInsensitiveCompare("ComicInfo.xml") == .orderedSame }) else { return nil }
        var data = Data()
        guard (try? archive.extract(entry) { data.append($0) }) != nil else { return nil }
        return parseComicInfo(data)
    }

    nonisolated private final class ComicInfoReader: NSObject, XMLParserDelegate {
        var fields: [String: String] = [:]
        var sawRoot = false
        private var depth = 0
        private var current: String?
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            depth += 1
            if depth == 1 {
                sawRoot = elementName == "ComicInfo"
            } else if depth == 2 {
                current = elementName
                text = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if current != nil { text += string }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            if depth == 2, let current { fields[current] = text }
            if depth == 2 { current = nil }
            depth -= 1
        }
    }
}

private extension String {
    nonisolated var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
