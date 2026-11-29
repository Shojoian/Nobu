import Foundation

/// A book series. Its chapters are the type a manga's are; only what they usually hold differs.
public struct Novel: Codable, Hashable, Identifiable, Sendable {
    public typealias Chapter = SourceKit.Chapter
    public typealias Status = PublicationStatus

    public var key: String
    public var title: String
    public var authors: [String]?
    public var artist: String?
    public var description: String?
    public var tags: [String]?
    public var cover: String?
    public var url: String?
    public var status: Status
    public var contentRating: ContentRating
    public var nsfw: Int
    public var chapters: [Chapter]?
    public var catalog: ChapterCatalog?

    public var id: String { key }

    public init(
        key: String,
        title: String,
        authors: [String]? = nil,
        artist: String? = nil,
        description: String? = nil,
        tags: [String]? = nil,
        cover: String? = nil,
        url: String? = nil,
        status: Status = .Unknown,
        contentRating: ContentRating = .Safe,
        nsfw: Int = 0,
        chapters: [Chapter]? = nil,
        catalog: ChapterCatalog? = nil
    ) {
        self.key = key
        self.title = title
        self.authors = authors
        self.artist = artist
        self.description = description
        self.tags = tags
        self.cover = cover
        self.url = url
        self.status = status
        self.contentRating = contentRating
        self.nsfw = nsfw
        self.chapters = chapters
        self.catalog = catalog
    }

    private enum CodingKeys: String, CodingKey {
        case key, title, authors, artist, description, tags, cover, url
        case status, contentRating, nsfw, chapters, catalog
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        key = try values.decode(String.self, forKey: .key)
        title = try values.decode(String.self, forKey: .title)
        authors = try values.decodeIfPresent([String].self, forKey: .authors)
        artist = try values.decodeIfPresent(String.self, forKey: .artist)
        description = try values.decodeIfPresent(String.self, forKey: .description)
        tags = try values.decodeIfPresent([String].self, forKey: .tags)
        cover = try values.decodeIfPresent(String.self, forKey: .cover)
        url = try values.decodeIfPresent(String.self, forKey: .url)
        status = try values.lenientValue(forKey: .status, default: .Unknown)
        contentRating = try values.lenientValue(forKey: .contentRating, default: .Safe)
        nsfw = try values.decodeIfPresent(Int.self, forKey: .nsfw) ?? 0
        chapters = try values.decodeIfPresent([Chapter].self, forKey: .chapters)
        catalog = try values.decodeIfPresent(ChapterCatalog.self, forKey: .catalog)
    }
}
