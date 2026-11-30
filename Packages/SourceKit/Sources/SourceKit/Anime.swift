import Foundation

/// A video series.
public struct Anime: Codable, Hashable, Identifiable, Sendable {
    public typealias Status = PublicationStatus

    public var key: String
    public var title: String
    public var studios: [String]?
    public var description: String?
    public var tags: [String]?
    public var cover: String?
    public var url: String?
    public var status: Status
    public var contentRating: ContentRating
    public var nsfw: Int
    public var episodes: [Episode]?
    public var seasons: [Season]?

    public var id: String { key }

    public init(
        key: String,
        title: String,
        studios: [String]? = nil,
        description: String? = nil,
        tags: [String]? = nil,
        cover: String? = nil,
        url: String? = nil,
        status: Status = .Unknown,
        contentRating: ContentRating = .Safe,
        nsfw: Int = 0,
        episodes: [Episode]? = nil,
        seasons: [Season]? = nil
    ) {
        self.key = key
        self.title = title
        self.studios = studios
        self.description = description
        self.tags = tags
        self.cover = cover
        self.url = url
        self.status = status
        self.contentRating = contentRating
        self.nsfw = nsfw
        self.episodes = episodes
        self.seasons = seasons
    }

    private enum CodingKeys: String, CodingKey {
        case key, title, studios, description, tags, cover, url
        case status, contentRating, nsfw, episodes, seasons
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        key = try values.decode(String.self, forKey: .key)
        title = try values.decode(String.self, forKey: .title)
        studios = try values.decodeIfPresent([String].self, forKey: .studios)
        description = try values.decodeIfPresent(String.self, forKey: .description)
        tags = try values.decodeIfPresent([String].self, forKey: .tags)
        cover = try values.decodeIfPresent(String.self, forKey: .cover)
        url = try values.decodeIfPresent(String.self, forKey: .url)
        status = try values.lenientValue(forKey: .status, default: .Unknown)
        contentRating = try values.lenientValue(forKey: .contentRating, default: .Safe)
        nsfw = try values.decodeIfPresent(Int.self, forKey: .nsfw) ?? 0
        episodes = try values.decodeIfPresent([Episode].self, forKey: .episodes)
        seasons = try values.decodeIfPresent([Season].self, forKey: .seasons)
    }
}

extension Anime {
    public struct Episode: Codable, Hashable, Identifiable, Sendable {
        public var key: String
        public var title: String?
        public var episode: Float?
        /// Seconds since 1970.
        public var dateUpdated: Double?
        public var url: String?
        public var lang: String?
        public var paywalled: Bool?

        public var id: String { key }

        public init(
            key: String,
            title: String? = nil,
            episode: Float? = nil,
            dateUpdated: Double? = nil,
            url: String? = nil,
            lang: String? = nil,
            paywalled: Bool? = nil
        ) {
            self.key = key
            self.title = title
            self.episode = episode
            self.dateUpdated = dateUpdated
            self.url = url
            self.lang = lang
            self.paywalled = paywalled
        }
    }

    /// A part of a series whose episodes are listed on their own.
    public struct Season: Codable, Hashable, Sendable {
        public var key: String
        public var title: String
        /// The season the series' own episodes belong to.
        public var isCurrent: Bool

        public init(key: String, title: String, isCurrent: Bool = false) {
            self.key = key
            self.title = title
            self.isCurrent = isCurrent
        }
    }
}

// MARK: - Playback

extension Anime {
    /// One stream of an episode.
    public struct Video: Hashable, Sendable {
        /// A stretch of the video that can be skipped, in seconds.
        public struct Segment: Hashable, Sendable {
            public enum Kind: Hashable, Sendable {
                case opening
                case ending
                case recap
            }

            public var kind: Kind
            public var start: Double
            public var end: Double

            public init(kind: Kind, start: Double, end: Double) {
                self.kind = kind
                self.start = start
                self.end = end
            }
        }

        public var url: String
        /// The stream's name in the quality menu.
        public var quality: String
        /// Sent with the stream's requests.
        public var headers: [String: String]?
        public var audioTracks: [AudioTrack]?
        public var subtitles: [Subtitle]?
        public var segments: [Segment]?
        /// The source's own choice among the streams.
        public var isPreferred: Bool
        /// Player options the source asks for, by mpv's names.
        public var options: [String: String]?

        public init(
            url: String,
            quality: String,
            headers: [String: String]? = nil,
            audioTracks: [AudioTrack]? = nil,
            subtitles: [Subtitle]? = nil,
            segments: [Segment]? = nil,
            isPreferred: Bool = false,
            options: [String: String]? = nil
        ) {
            self.url = url
            self.quality = quality
            self.headers = headers
            self.audioTracks = audioTracks
            self.subtitles = subtitles
            self.segments = segments
            self.isPreferred = isPreferred
            self.options = options
        }
    }

    public struct AudioTrack: Hashable, Sendable {
        public var url: String
        public var language: String

        public init(url: String, language: String) {
            self.url = url
            self.language = language
        }
    }

    public struct Subtitle: Hashable, Sendable {
        public var url: String
        public var language: String
        /// The file format, such as `vtt`.
        public var format: String
        /// Already drawn into the video.
        public var isHardsub: Bool

        public init(url: String, language: String, format: String, isHardsub: Bool = false) {
            self.url = url
            self.language = language
            self.format = format
            self.isHardsub = isHardsub
        }
    }
}
