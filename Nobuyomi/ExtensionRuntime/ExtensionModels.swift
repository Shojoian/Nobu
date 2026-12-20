import Foundation
import SourceKit

// The JSON the extension host returns (ExtensionHost/host/src/main/kotlin/nobuyomi/host/api/Dto.kt,
// RepoIndex.kt and ExtensionRegistry.kt). Keep these in step with those files.

nonisolated enum ExtensionKind: String, Codable, Sendable {
    case manga = "MANGA"
    case anime = "ANIME"
}

nonisolated struct ExtensionRepo: Codable, Sendable {
    let baseUrl: String
    let name: String
    let signingKey: String?
    let extensions: [RepoExtension]
}

nonisolated struct RepoExtension: Codable, Sendable, Identifiable, Hashable {
    var id: String { packageName }
    let name: String
    let packageName: String
    let kind: ExtensionKind
    let versionName: String
    let versionCode: Int64
    let libVersion: Double
    let nsfw: Bool
    let torrent: Bool
    let apkUrl: String
    let jarUrl: String?
    let iconUrl: String?
    let sources: [RepoSource]

    /// The languages the extension's sources cover, e.g. "en" or "all".
    var languages: String {
        let langs = Set(sources.map(\.lang))
        return langs.count > 3 ? "all" : langs.sorted().joined(separator: ", ")
    }
}

nonisolated struct RepoSource: Codable, Sendable, Hashable {
    let id: String
    let name: String
    let lang: String
    let baseUrl: String?
}

nonisolated struct InstalledExtension: Codable, Sendable, Identifiable, Hashable {
    var id: String { packageName }
    let packageName: String
    let name: String
    let kind: ExtensionKind
    let versionName: String
    let versionCode: Int64
    let libVersion: Double
    let repoBaseUrl: String?
    let nsfw: Bool
    /// Installed from a file the person picked, not from a repository.
    var fromFile: Bool? = nil
}

nonisolated struct ExtensionSource: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let lang: String
    let kind: ExtensionKind
    let packageName: String
    let supportsLatest: Bool
    let baseUrl: String?
    /// Headers for loading covers (Referer, user agent).
    var headers: [String: String]?
    /// Its chapters are text.
    var novel: Bool?
    /// It can only search: it has no popular or latest list (JavaScript modules made for search).
    var searchOnly: Bool?

    var isNovel: Bool { novel == true }
    var isSearchOnly: Bool { searchOnly == true }
}

nonisolated struct ExtensionEntry: Codable, Sendable, Identifiable, Hashable {
    var id: String { url }
    let url: String
    let title: String
    let thumbnailUrl: String?
    let author: String?
    let artist: String?
    let description: String?
    let genres: [String]
    let status: Int
    let initialized: Bool
    /// Data the extension keeps with the entry; passed back unchanged (extension-lib 1.6).
    let memo: String?
    /// The anime has seasons, each an entry of its own with the episodes.
    var hasSeasons: Bool?
    var seasonNumber: Double?
}

nonisolated struct ExtensionEntriesPage: Codable, Sendable {
    let entries: [ExtensionEntry]
    let hasNextPage: Bool

    init(entries: [ExtensionEntry], hasNextPage: Bool) {
        self.entries = entries
        self.hasNextPage = hasNextPage
    }

    /// One entry the app can't read is left out instead of failing the whole page.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var list = try container.nestedUnkeyedContainer(forKey: .entries)
        var entries: [ExtensionEntry] = []
        while !list.isAtEnd {
            if let entry = try? list.decode(ExtensionEntry.self) {
                entries.append(entry)
            } else if (try? list.decode(SkippedValue.self)) == nil {
                break
            }
        }
        self.entries = entries
        hasNextPage = try container.decodeIfPresent(Bool.self, forKey: .hasNextPage) ?? false
    }

    /// Reads any one value, to step past an entry that didn't decode.
    private nonisolated struct SkippedValue: Decodable {
        init(from decoder: any Decoder) throws {}
    }
}

/// A manga chapter or an anime episode.
nonisolated struct ExtensionItem: Codable, Sendable, Identifiable, Hashable {
    var id: String { url }
    let url: String
    let name: String
    let number: Float
    let dateUpload: Int64
    let scanlator: String?
    let summary: String?
    let previewUrl: String?
    let filler: Bool
    /// Data the extension keeps with the chapter; passed back unchanged (extension-lib 1.6).
    let memo: String?
}

nonisolated struct ExtensionPage: Codable, Sendable, Identifiable, Hashable {
    var id: Int { index }
    let index: Int
    let url: String
    let imageUrl: String?
    let headers: [String: String]
}

nonisolated struct ExtensionImage: Codable, Sendable {
    let path: String
    let contentType: String?
    let size: Int64
}

nonisolated struct ExtensionTrack: Codable, Sendable, Hashable {
    let url: String
    let lang: String
}

/// A part of an episode, in seconds: Opening, Ending, Recap, MixedOp or Other.
nonisolated struct ExtensionTimestamp: Codable, Sendable, Hashable {
    let start: Double
    let end: Double
    let name: String
    let type: String

    var asSegment: Anime.Video.Segment? {
        let kind: Anime.Video.Segment.Kind
        switch type {
        case "Opening", "MixedOp": kind = .opening
        case "Ending": kind = .ending
        case "Recap": kind = .recap
        default: return nil
        }
        return end > start ? Anime.Video.Segment(kind: kind, start: start, end: end) : nil
    }
}

nonisolated struct ExtensionVideo: Codable, Sendable, Identifiable, Hashable {
    var id: String { url + quality }
    let url: String
    let quality: String
    let resolution: Int?
    let headers: [String: String]
    let subtitles: [ExtensionTrack]
    let audio: [ExtensionTrack]
    let preferred: Bool
    let timestamps: [ExtensionTimestamp]?
    /// Player options the extension asks for, by mpv's names.
    var playerOptions: [String: String]?
}

nonisolated struct ExtensionHoster: Codable, Sendable, Identifiable, Hashable {
    var id: String { name + url }
    let name: String
    let url: String
    let videos: [ExtensionVideo]
    /// Why this server gave no videos.
    var error: String?
    /// A server that is only asked when picked.
    var lazyKey: String?
}

/// One of a source's settings (ExtensionHost's PreferenceDto).
nonisolated struct ExtensionPreference: Codable, Sendable, Identifiable, Hashable {
    var id: String { key }
    let key: String
    /// "list", "multiSelect", "switch", "checkbox" or "text".
    let type: String
    let title: String
    let summary: String?
    let enabled: Bool
    let entries: [String]
    let entryValues: [String]
    let value: String?
    let checked: Bool?
    let values: [String]
}

/// One of a source's search filters (ExtensionHost's FilterDto), with the value chosen for it.
nonisolated struct ExtensionFilter: Codable, Sendable, Hashable {
    /// "header", "separator", "select", "text", "checkbox", "tristate", "sort" or "group".
    let type: String
    let name: String
    let values: [String]
    /// A select's or sort's choice; a tristate's 0 (any), 1 (include) or 2 (exclude).
    var index: Int?
    var text: String?
    /// A checkbox's value; for a sort, ascending.
    var checked: Bool?
    var children: [ExtensionFilter]
}
