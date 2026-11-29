import Foundation
import Nuke
import SourceKit

// Bridges extension sources (run by the extension host) to the app's reader and player, which
// work with SourceKit's models (Manga, Anime, Chapter, Page, Anime.Video) and loader protocols.

/// The plugin ID the reader, player, progress and history use for an extension source.
nonisolated enum ExtensionPluginID {
    static let prefix = "nobuext."

    static func make(_ source: ExtensionSource) -> String { prefix + source.id }

    /// The extension source behind a plugin ID, if it is one.
    static func sourceID(_ pluginID: String) -> String? {
        pluginID.hasPrefix(prefix) ? String(pluginID.dropFirst(prefix.count)) : nil
    }
}

extension ExtensionEntry {
    /// As a manga, with the source's chapters for the reader's previous/next navigation.
    func asManga(chapters: [ExtensionItem]) -> Manga {
        Manga(
            key: url,
            title: title,
            authors: author.map { [$0] },
            artist: artist,
            description: description,
            tags: genres,
            cover: thumbnailUrl,
            url: url,
            status: Manga.Status(extensionStatus: status),
            chapters: chapters.map(\.asChapter)
        )
    }

    func asAnime(episodes: [ExtensionItem]) -> Anime {
        Anime(
            key: url,
            title: title,
            studios: author.map { [$0] },
            description: description,
            tags: genres,
            cover: thumbnailUrl,
            url: url,
            status: Anime.Status(rawValue: Manga.Status(extensionStatus: status).rawValue) ?? .Unknown,
            episodes: episodes.map(\.asEpisode)
        )
    }
}

private extension Manga.Status {
    /// Mihon's SManga status codes.
    init(extensionStatus: Int) {
        switch extensionStatus {
        case 1: self = .Ongoing
        case 2, 4: self = .Completed
        case 5: self = .Cancelled
        case 6: self = .Hiatus
        default: self = .Unknown
        }
    }
}

extension ExtensionItem {
    var asChapter: Chapter {
        Chapter(
            key: url,
            title: name,
            chapter: number >= 0 ? Double(number) : nil,
            dateUpdated: dateUpload > 0 ? Double(dateUpload) / 1000 : nil,
            scanlator: scanlator,
            url: url,
            kind: .images
        )
    }

    var asEpisode: Anime.Episode {
        Anime.Episode(
            key: url,
            title: name,
            episode: number >= 0 ? number : nil,
            dateUpdated: dateUpload > 0 ? Double(dateUpload) / 1000 : nil,
            url: url
        )
    }
}

/// Loads a chapter's pages from an extension source for the app's manga reader.
@MainActor
final class ExtensionMangaPageLoader: MangaPageLoading {
    private let source: ExtensionSource
    /// The chapters as the source listed them, by key: the reader passes back only the key, but
    /// sources need the whole chapter (name, scanlator, memo).
    private let chapters: [String: ExtensionItem]

    init(source: ExtensionSource, chapters: [ExtensionItem]) {
        self.source = source
        self.chapters = Dictionary(chapters.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func pages(for entry: MediaEntry, chapter: Chapter, operation: PluginNetworkOperation) async throws -> [Page] {
        // A downloaded chapter reads from the device, with or without a connection.
        if let files = ExtensionDownloads.shared.localPages(source, chapterURL: chapter.key) {
            return files.enumerated().map { index, file in
                Page(index: Int32(index), content: .url(ExtensionImageURL.local(file).absoluteString))
            }
        }
        let item = chapters[chapter.key] ?? ExtensionItem(
            url: chapter.key, name: chapter.title ?? "", number: Float(chapter.chapter ?? -1),
            dateUpload: 0, scanlator: chapter.scanlator, summary: nil, previewUrl: nil, filler: false, memo: nil
        )
        if source.isLocal {
            return LocalLibrary.pages(of: item).enumerated().map { index, url in
                Page(index: Int32(index), content: .url(url.absoluteString))
            }
        }
        let pages = try await ExtensionStore.shared.pages(source, chapter: item)
        return pages.map { page in
            Page(index: Int32(page.index), content: .url(ExtensionImageURL.make(source: source, page: page).absoluteString))
        }
    }
}

/// Loads an episode's videos from an extension source for the app's player.
@MainActor
final class ExtensionVideoStreamLoader: VideoStreamLoading {
    private let source: ExtensionSource
    private let episodes: [String: ExtensionItem]

    init(source: ExtensionSource, episodes: [ExtensionItem]) {
        self.source = source
        self.episodes = Dictionary(episodes.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func videos(for anime: Anime, episode: Anime.Episode, operation: PluginNetworkOperation) async throws -> [Anime.Video] {
        // A downloaded episode plays from the device, with or without a connection.
        if let local = ExtensionDownloads.shared.localVideo(source, episodeURL: episode.key) {
            return [Anime.Video(
                url: local.video.absoluteString,
                quality: String(localized: "Downloaded"),
                subtitles: local.subtitles.isEmpty ? nil : local.subtitles.map { file, language in
                    Anime.Subtitle(url: file.absoluteString, language: language, format: Self.subtitleFormat(file.absoluteString))
                },
                segments: local.segments
            )]
        }
        let item = episodes[episode.key] ?? ExtensionItem(
            url: episode.key, name: episode.title ?? "", number: episode.episode ?? -1,
            dateUpload: 0, scanlator: nil, summary: nil, previewUrl: nil, filler: false, memo: nil
        )
        if source.isLocal { return LocalLibrary.videos(of: item) }
        let hosters = try await ExtensionStore.shared.videos(source, episode: item)
        return hosters.flatMap { hoster in
            hoster.videos.map { video in
                let label = hoster.name == "no_hoster_list" || hoster.name.isEmpty
                    ? video.quality
                    : "\(hoster.name) · \(video.quality)"
                return Anime.Video(
                    url: video.url,
                    quality: label,
                    headers: video.headers.isEmpty ? nil : video.headers,
                    audioTracks: video.audio.isEmpty ? nil : video.audio.map { Anime.AudioTrack(url: $0.url, language: $0.lang) },
                    subtitles: video.subtitles.isEmpty ? nil : video.subtitles.map {
                        Anime.Subtitle(url: $0.url, language: $0.lang, format: Self.subtitleFormat($0.url))
                    },
                    segments: video.timestamps?.compactMap(\.asSegment)
                )
            }
        }
    }

    static func subtitleFormat(_ url: String) -> String {
        let ext = URL(string: url)?.pathExtension.lowercased() ?? ""
        return ["vtt", "srt", "ass", "ssa"].contains(ext) ? ext : "vtt"
    }
}

/// `nobuext://page?...` image URLs: a page the image pipeline downloads through the extension,
/// which many sources need (they pick servers, sign requests or unscramble images).
nonisolated enum ExtensionImageURL {
    static let scheme = "nobuext"

    /// A downloaded page, read from `file`.
    static func local(_ file: URL) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "page"
        components.queryItems = [URLQueryItem(name: "file", value: file.path)]
        return components.url ?? URL(string: "\(scheme)://page")!
    }

    /// A title's cover, loaded with the extension's headers or through the extension.
    static func cover(sourceID: String, url: String) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "cover"
        components.queryItems = [URLQueryItem(name: "source", value: sourceID), URLQueryItem(name: "url", value: url)]
        return components.url ?? URL(string: "\(scheme)://cover")!
    }

    static func make(source: ExtensionSource, page: ExtensionPage) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "page"
        components.queryItems = [
            URLQueryItem(name: "source", value: source.id),
            URLQueryItem(name: "index", value: String(page.index)),
            URLQueryItem(name: "url", value: page.url),
            URLQueryItem(name: "imageUrl", value: page.imageUrl)
        ]
        return components.url ?? URL(string: "\(scheme)://page")!
    }

    /// Loads one page for Nuke: the host downloads it into its cache, then the file is read.
    static func load(
        _ url: URL,
        didReceiveData: @escaping @Sendable (Data, URLResponse) -> Void,
        completion: @escaping @Sendable (Error?) -> Void
    ) -> Cancellable {
        let task = Task {
            do {
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                var params: [String: String] = [:]
                for item in items {
                    if let value = item.value { params[item.name] = value }
                }
                let data: Data
                let mimeType: String?
                if let file = params["file"] {
                    data = try Data(contentsOf: URL(fileURLWithPath: file))
                    mimeType = nil
                } else if url.host() == "cover" {
                    data = try await ExtensionCovers.load(sourceID: params["source"] ?? "", url: params["url"] ?? "")
                    mimeType = nil
                } else if let entry = params["archive"] {
                    data = try LocalLibrary.page(archive: entry, name: params["name"] ?? "")
                    mimeType = nil
                } else {
                    let image: ExtensionImage = try await ExtensionRuntime.shared.call("image", params)
                    data = try Data(contentsOf: URL(fileURLWithPath: image.path))
                    mimeType = image.contentType
                }
                try Task.checkCancellation()
                let response = URLResponse(
                    url: url,
                    mimeType: mimeType ?? "image/jpeg",
                    expectedContentLength: data.count,
                    textEncodingName: nil
                )
                didReceiveData(data, response)
                completion(nil)
            } catch {
                completion(error)
            }
        }
        return TaskCancellable(task: task)
    }

    private final class TaskCancellable: Cancellable, @unchecked Sendable {
        let task: Task<Void, Never>
        init(task: Task<Void, Never>) { self.task = task }
        func cancel() { task.cancel() }
    }
}
