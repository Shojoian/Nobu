import Foundation

/// A named list of titles a source offers for browsing.
public struct Listing: Hashable, Sendable {
    public var id: String
    public var name: String
    /// The source's own code for the list.
    public var kind: Int32

    public init(id: String, name: String, kind: Int32) {
        self.id = id
        self.name = name
        self.kind = kind
    }
}

/// A source's front page.
public struct HomeLayout: Hashable, Sendable {
    public var components: [HomeComponent]

    public init(components: [HomeComponent]) {
        self.components = components
    }
}

/// One section of a front page.
public struct HomeComponent: Hashable, Sendable {
    public var title: String?
    public var subtitle: String?
    public var value: HomeComponentValue

    public init(title: String? = nil, subtitle: String? = nil, value: HomeComponentValue) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
    }
}

/// What a section shows.
///
/// - Scrollers hold their titles and the listing that has more of them.
/// - Big scrollers hold their titles and the seconds between automatic advances.
/// - Lists hold whether they are ranked, how many rows make a page, their titles and the listing.
/// - Chapter and episode lists hold how many rows make a page, their rows and the listing.
public enum HomeComponentValue: Hashable, Sendable {
    case scroller([Manga], Listing?)
    case bigScroller([Manga], Double?)
    case mangaList(Bool, Int32?, [Manga], Listing?)
    case mangaChapterList(Int32?, [MangaRelease], Listing?)

    case animeScroller([Anime], Listing?)
    case animeBigScroller([Anime], Double?)
    case animeList(Bool, Int32?, [Anime], Listing?)
    case animeEpisodeList(Int32?, [AnimeRelease], Listing?)

    case novelScroller([Novel], Listing?)
    case novelBigScroller([Novel], Double?)
    case novelList(Bool, Int32?, [Novel], Listing?)
    case novelChapterList(Int32?, [NovelRelease], Listing?)

    case mediaScroller([MediaEntry], Listing?)
    case mediaBigScroller([MediaEntry], Double?)
    case mediaList(Bool, Int32?, [MediaEntry], Listing?)

    case links([Link])
    /// A section this version can't show.
    case unsupported
}

extension HomeComponentValue {
    /// A manga and its newest chapter.
    public struct MangaRelease: Hashable, Sendable {
        public var manga: Manga
        public var chapter: Chapter

        public init(manga: Manga, chapter: Chapter) {
            self.manga = manga
            self.chapter = chapter
        }
    }

    /// An anime and its newest episode.
    public struct AnimeRelease: Hashable, Sendable {
        public var anime: Anime
        public var episode: Anime.Episode

        public init(anime: Anime, episode: Anime.Episode) {
            self.anime = anime
            self.episode = episode
        }
    }

    /// A novel and its newest chapter.
    public struct NovelRelease: Hashable, Sendable {
        public var novel: Novel
        public var chapter: Chapter

        public init(novel: Novel, chapter: Chapter) {
            self.novel = novel
            self.chapter = chapter
        }
    }

    public struct Link: Hashable, Sendable {
        public var title: String

        public init(title: String) {
            self.title = title
        }
    }
}
