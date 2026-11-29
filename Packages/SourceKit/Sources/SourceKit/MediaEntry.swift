import Foundation

/// A title of any kind. Frozen as JSON with each download, so the case names are part of the format.
public enum MediaEntry: Codable, Hashable, Sendable {
    case manga(Manga)
    case anime(Anime)
    case novel(Novel)

    public var kind: MediaKind {
        switch self {
        case .manga: .manga
        case .anime: .anime
        case .novel: .novel
        }
    }

    public var key: String {
        switch self {
        case .manga(let manga): manga.key
        case .anime(let anime): anime.key
        case .novel(let novel): novel.key
        }
    }

    /// What `chapter` is made of: what it says itself, or what this title's chapters usually are.
    public func contentKind(of chapter: Chapter) -> ContentKind {
        chapter.kind ?? kind.defaultContentKind
    }
}

/// One page of search or listing results.
public struct MediaPageResult: Hashable, Sendable {
    public var entries: [MediaEntry]
    public var hasNextPage: Bool

    public init(entries: [MediaEntry], hasNextPage: Bool) {
        self.entries = entries
        self.hasNextPage = hasNextPage
    }
}
