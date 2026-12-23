import Foundation

// The data Aidoku sources exchange with the app (aidoku-rs's structs, in postcard), the files in a
// source package (`source.json`, `filters.json`, `settings.json`), and how both become the app's
// extension models (ExtensionModels.swift).

nonisolated struct AidokuTitle: Sendable, Equatable {
    var key: String
    var title: String
    var cover: String?
    var artists: [String]?
    var authors: [String]?
    var description: String?
    var url: String?
    var tags: [String]?
    var status = 0
    var contentRating = 0
    var viewer = 0
    var updateStrategy = 0
    var nextUpdateTime: Int64?
    var chapters: [AidokuChapter]?

    init(key: String, title: String) {
        self.key = key
        self.title = title
    }

    func encode(into writer: inout PostcardWriter) {
        writer.string(key)
        writer.string(title)
        writer.optional(cover) { $0.string($1) }
        writer.optional(artists) { $0.strings($1) }
        writer.optional(authors) { $0.strings($1) }
        writer.optional(description) { $0.string($1) }
        writer.optional(url) { $0.string($1) }
        writer.optional(tags) { $0.strings($1) }
        writer.varint(UInt64(status))
        writer.varint(UInt64(contentRating))
        writer.varint(UInt64(viewer))
        writer.varint(UInt64(updateStrategy))
        writer.optional(nextUpdateTime) { $0.long($1) }
        writer.optional(chapters) { writer, chapters in writer.list(chapters) { $1.encode(into: &$0) } }
    }

    static func decode(_ reader: inout PostcardReader) throws -> AidokuTitle {
        var manga = AidokuTitle(key: try reader.string(), title: try reader.string())
        manga.cover = try reader.optional { try $0.string() }
        manga.artists = try reader.optional { try $0.strings() }
        manga.authors = try reader.optional { try $0.strings() }
        manga.description = try reader.optional { try $0.string() }
        manga.url = try reader.optional { try $0.string() }
        manga.tags = try reader.optional { try $0.strings() }
        manga.status = Int(try reader.varint())
        manga.contentRating = Int(try reader.varint())
        manga.viewer = Int(try reader.varint())
        manga.updateStrategy = Int(try reader.varint())
        manga.nextUpdateTime = try reader.optional { try $0.long() }
        manga.chapters = try reader.optional { try $0.list { try AidokuChapter.decode(&$0) } }
        return manga
    }
}

nonisolated struct AidokuChapter: Sendable, Equatable, Codable {
    var key: String
    var title: String?
    var chapterNumber: Float?
    var volumeNumber: Float?
    var dateUploaded: Int64?
    var scanlators: [String]?
    var url: String?
    var language: String?
    var thumbnail: String?
    var locked = false

    init(key: String) {
        self.key = key
    }

    func encode(into writer: inout PostcardWriter) {
        writer.string(key)
        writer.optional(title) { $0.string($1) }
        writer.optional(chapterNumber) { $0.float($1) }
        writer.optional(volumeNumber) { $0.float($1) }
        writer.optional(dateUploaded) { $0.long($1) }
        writer.optional(scanlators) { $0.strings($1) }
        writer.optional(url) { $0.string($1) }
        writer.optional(language) { $0.string($1) }
        writer.optional(thumbnail) { $0.string($1) }
        writer.bool(locked)
    }

    static func decode(_ reader: inout PostcardReader) throws -> AidokuChapter {
        var chapter = AidokuChapter(key: try reader.string())
        chapter.title = try reader.optional { try $0.string() }
        chapter.chapterNumber = try reader.optional { try $0.float() }
        chapter.volumeNumber = try reader.optional { try $0.float() }
        chapter.dateUploaded = try reader.optional { try $0.long() }
        chapter.scanlators = try reader.optional { try $0.strings() }
        chapter.url = try reader.optional { try $0.string() }
        chapter.language = try reader.optional { try $0.string() }
        chapter.thumbnail = try reader.optional { try $0.string() }
        chapter.locked = try reader.bool()
        return chapter
    }
}

nonisolated struct AidokuMangaPage: Sendable {
    let entries: [AidokuTitle]
    let hasNextPage: Bool

    static func decode(_ reader: inout PostcardReader) throws -> AidokuMangaPage {
        AidokuMangaPage(entries: try reader.list { try AidokuTitle.decode(&$0) }, hasNextPage: try reader.bool())
    }
}

/// One page of a chapter: an image address, or a novel's text (Markdown). Pages drawn by the source
/// (a canvas) and pages inside a zip are left out.
nonisolated struct AidokuPage: Sendable {
    let url: String?
    let context: [String: String]?
    var text: String?

    static func decode(_ reader: inout PostcardReader) throws -> AidokuPage {
        var url: String?
        var context: [String: String]?
        var text: String?
        switch try reader.varint() {
        case 0:
            url = try reader.string()
            context = try reader.optional { try $0.map() }
        case 1:
            text = try reader.string()
        case 2:
            _ = try reader.int()
        case 3:
            _ = try reader.string()
            _ = try reader.string()
        default:
            throw PostcardReader.Failure.invalid
        }
        _ = try reader.optional { try $0.string() } // thumbnail
        _ = try reader.bool() // has_description
        _ = try reader.optional { try $0.string() } // description
        return AidokuPage(url: url, context: context, text: text)
    }
}

nonisolated struct AidokuListing: Codable, Sendable, Hashable {
    let id: String
    let name: String
    var kind: Int?

    func encode(into writer: inout PostcardWriter) {
        writer.string(id)
        writer.string(name)
        writer.varint(UInt64(kind ?? 0))
    }
}

/// A filter's value as a source reads it (aidoku-rs's FilterValue).
nonisolated enum AidokuFilterValue: Sendable, Equatable {
    case text(id: String, value: String)
    case sort(id: String, index: Int32, ascending: Bool)
    case check(id: String, value: Int32)
    case select(id: String, value: String)
    case multiSelect(id: String, included: [String], excluded: [String])
    case range(id: String, from: Float?, to: Float?)

    func encode(into writer: inout PostcardWriter) {
        switch self {
        case let .text(id, value):
            writer.varint(0)
            writer.string(id)
            writer.string(value)
        case let .sort(id, index, ascending):
            writer.varint(1)
            writer.string(id)
            writer.int(index)
            writer.bool(ascending)
        case let .check(id, value):
            writer.varint(2)
            writer.string(id)
            writer.int(value)
        case let .select(id, value):
            writer.varint(3)
            writer.string(id)
            writer.string(value)
        case let .multiSelect(id, included, excluded):
            writer.varint(4)
            writer.string(id)
            writer.strings(included)
            writer.strings(excluded)
        case let .range(id, from, to):
            writer.varint(5)
            writer.string(id)
            writer.optional(from) { $0.float($1) }
            writer.optional(to) { $0.float($1) }
        }
    }
}

// MARK: - Package files

/// `source.json` in a source package, and the source list's entry for it.
nonisolated struct AidokuSourceManifest: Codable, Sendable {
    nonisolated struct Info: Codable, Sendable {
        let id: String
        let name: String
        let version: Int
        var url: String?
        var urls: [String]?
        var contentRating: Int?
        var languages: [String]?
        var minAppVersion: String?
    }

    let info: Info
    var listings: [AidokuListing]?

    var baseURL: String? { info.url ?? info.urls?.first }
}

/// A source list (an Aidoku repository's `index.min.json`).
nonisolated struct AidokuSourceList: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let id: String
        let name: String
        let version: Int
        var iconURL: String?
        let downloadURL: String
        var languages: [String]?
        var contentRating: Int?
        var baseURL: String?
    }

    var name: String?
    let sources: [Item]
}

/// One entry of `filters.json`: any of Aidoku's filter kinds, with the keys each kind uses.
nonisolated struct AidokuFilterDefinition: Decodable, Sendable {
    nonisolated struct SortDefault: Decodable, Sendable {
        var index: Int?
        var ascending: Bool?
    }

    let type: String
    var id: String?
    var title: String?
    var name: String?
    var placeholder: String?
    var text: String?
    var options: [String]?
    var ids: [String]?
    var canAscend: Bool?
    var canExclude: Bool?
    var isGenre: Bool?
    var defaultSort: SortDefault?
    var defaultText: String?
    var defaultBool: Bool?
    var defaultIncluded: [String]?
    var defaultExcluded: [String]?
    var min: Float?
    var max: Float?

    private nonisolated enum CodingKeys: String, CodingKey {
        case type, id, title, name, placeholder, text, options, ids, canAscend, canExclude, isGenre
        case defaultValue = "default"
        case defaultIncluded, defaultExcluded, min, max
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        id = try? container.decodeIfPresent(String.self, forKey: .id)
        title = try? container.decodeIfPresent(String.self, forKey: .title)
        name = try? container.decodeIfPresent(String.self, forKey: .name)
        placeholder = try? container.decodeIfPresent(String.self, forKey: .placeholder)
        text = try? container.decodeIfPresent(String.self, forKey: .text)
        options = try? container.decodeIfPresent([String].self, forKey: .options)
        ids = try? container.decodeIfPresent([String].self, forKey: .ids)
        canAscend = try? container.decodeIfPresent(Bool.self, forKey: .canAscend)
        canExclude = try? container.decodeIfPresent(Bool.self, forKey: .canExclude)
        isGenre = try? container.decodeIfPresent(Bool.self, forKey: .isGenre)
        defaultSort = try? container.decodeIfPresent(SortDefault.self, forKey: .defaultValue)
        defaultText = try? container.decodeIfPresent(String.self, forKey: .defaultValue)
        defaultBool = try? container.decodeIfPresent(Bool.self, forKey: .defaultValue)
        defaultIncluded = try? container.decodeIfPresent([String].self, forKey: .defaultIncluded)
        defaultExcluded = try? container.decodeIfPresent([String].self, forKey: .defaultExcluded)
        min = try? container.decodeIfPresent(Float.self, forKey: .min)
        max = try? container.decodeIfPresent(Float.self, forKey: .max)
    }

    /// The id the source sees: Aidoku falls back to the title when a filter has none.
    func identifier(at index: Int) -> String {
        id ?? title ?? name ?? "filter\(index)"
    }

    var label: String { title ?? name ?? id ?? "" }
}

// MARK: - The app's models

nonisolated enum AidokuConvert {
    /// Aidoku's statuses (unknown, ongoing, completed, cancelled, hiatus) as Mihon's numbers.
    static func status(_ value: Int) -> Int {
        switch value {
        case 1: return 1
        case 2: return 2
        case 3: return 5
        case 4: return 6
        default: return 0
        }
    }

    static func joined(_ names: [String]?) -> String? {
        let list = (names ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return list.isEmpty ? nil : list.joined(separator: ", ")
    }

    static func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    static func entry(_ manga: AidokuTitle, initialized: Bool) -> ExtensionEntry {
        ExtensionEntry(
            url: manga.key,
            title: manga.title.trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailUrl: nonEmpty(manga.cover),
            author: joined(manga.authors),
            artist: joined(manga.artists),
            description: nonEmpty(manga.description),
            genres: (manga.tags ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty },
            status: status(manga.status),
            initialized: initialized,
            // The title's own address on the site, for Open in Browser.
            memo: nonEmpty(manga.url)
        )
    }

    /// A chapter's name the way Aidoku shows it: "Vol. 2 Ch. 10 - Title".
    static func chapterName(_ chapter: AidokuChapter) -> String {
        var parts: [String] = []
        if let volume = chapter.volumeNumber, volume >= 0 { parts.append("Vol. \(number(volume))") }
        if let number = chapter.chapterNumber, number >= 0 { parts.append("Ch. \(Self.number(number))") }
        let numbered = parts.joined(separator: " ")
        let title = nonEmpty(chapter.title)
        switch (numbered.isEmpty, title) {
        case (true, nil): return String(localized: "Chapter")
        case (true, let title?): return title
        case (false, nil): return numbered
        case (false, let title?): return "\(numbered) - \(title)"
        }
    }

    static func number(_ value: Float) -> String {
        value.rounded() == value ? String(Int(value)) : String(value)
    }

    /// What an item keeps for later calls: the whole chapter and the title it belongs to, as the
    /// app passes back only a chapter's own fields.
    nonisolated struct ItemMemo: Codable, Sendable {
        let chapter: AidokuChapter
        let manga: String
        var mangaURL: String?
    }

    static func item(_ chapter: AidokuChapter, of manga: AidokuTitle) -> ExtensionItem {
        let memo = ItemMemo(chapter: chapter, manga: manga.key, mangaURL: manga.url)
        return ExtensionItem(
            url: chapter.key,
            name: chapterName(chapter),
            number: chapter.chapterNumber ?? -1,
            // Aidoku dates are in seconds; the app's are in milliseconds.
            dateUpload: (chapter.dateUploaded ?? 0) > 0 ? (chapter.dateUploaded ?? 0) * 1000 : 0,
            scanlator: joined(chapter.scanlators),
            summary: nil,
            previewUrl: nonEmpty(chapter.thumbnail),
            filler: false,
            memo: (try? JSONEncoder().encode(memo)).flatMap { String(bytes: $0, encoding: .utf8) }
        )
    }

    /// The chapter and its title back from the app's item (see `item`).
    static func itemMemo(from params: [String: String]) -> ItemMemo {
        if let memo = params["memo"], let data = memo.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ItemMemo.self, from: data) {
            return decoded
        }
        var chapter = AidokuChapter(key: params["url"] ?? "")
        chapter.title = params["name"]
        chapter.chapterNumber = params["number"].flatMap(Float.init)
        return ItemMemo(chapter: chapter, manga: "")
    }

    static func manga(from params: [String: String]) -> AidokuTitle {
        var manga = AidokuTitle(key: params["url"] ?? "", title: params["title"] ?? "")
        if let memo = params["memo"], memo.hasPrefix("http") { manga.url = memo }
        return manga
    }

    /// A page's address carries its context, as the app only passes the address back to load it.
    static func page(_ page: AidokuPage, index: Int) -> ExtensionPage? {
        guard let url = page.url, !url.isEmpty else { return nil }
        var address = url
        if let context = page.context, !context.isEmpty,
           let data = try? JSONSerialization.data(withJSONObject: ["u": url, "c": context], options: [.sortedKeys]),
           let text = String(bytes: data, encoding: .utf8) {
            address = text
        }
        return ExtensionPage(index: index, url: address, imageUrl: url, headers: [:])
    }

    /// The image address and context in a page's address (see `page`).
    static func pageAddress(_ address: String) -> (url: String, context: [String: String]?) {
        guard address.hasPrefix("{"), let data = address.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let url = object["u"] as? String else { return (address, nil) }
        return (url, object["c"] as? [String: String])
    }
}
