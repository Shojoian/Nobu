import Foundation

/// Stremio addons as sources: web catalogs that answer JSON over HTTP (`manifest.json`, then
/// `catalog`, `meta` and `stream` resources). Each installed addon is one anime-kind source that lists
/// its catalogs. A title's details come from the first addon that serves its kind of id, and its
/// streams from every addon that does, as in Stremio.
///
/// An addon is added like a repository, by its manifest address (`https://…/manifest.json` or
/// `stremio://…/manifest.json`), and installed from there.
enum StremioAddons {
    /// Package names and source ids of addons start with this.
    nonisolated static let prefix = "stremio."
    /// Catalog pages are asked in steps of this many titles.
    nonisolated static let pageSize = 100

    // MARK: - Models

    nonisolated struct Manifest: Codable, Sendable, Hashable {
        let id: String
        let name: String
        let version: String
        let description: String?
        let logo: String?
        let types: [String]
        let catalogs: [Catalog]
        let resources: [Resource]
        let idPrefixes: [String]?
        let behaviorHints: Hints?

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            name = try container.decodeIfPresent(String.self, forKey: .name) ?? id
            version = try container.decodeIfPresent(String.self, forKey: .version) ?? "0.0.0"
            description = try container.decodeIfPresent(String.self, forKey: .description)
            logo = try container.decodeIfPresent(String.self, forKey: .logo)
            types = try container.decodeIfPresent([String].self, forKey: .types) ?? []
            catalogs = try container.decodeIfPresent([Catalog].self, forKey: .catalogs) ?? []
            resources = try container.decodeIfPresent([Resource].self, forKey: .resources) ?? []
            idPrefixes = try container.decodeIfPresent([String].self, forKey: .idPrefixes)
            behaviorHints = try container.decodeIfPresent(Hints.self, forKey: .behaviorHints)
        }

        /// Whether this addon answers `resource` for titles of `type` whose id is `id`.
        func serves(_ resource: String, type: String, id: String) -> Bool {
            guard let match = resources.first(where: { $0.name == resource }) else { return false }
            let types = match.types ?? self.types
            guard types.isEmpty || types.contains(type) else { return false }
            guard let prefixes = match.idPrefixes ?? idPrefixes, !prefixes.isEmpty else { return true }
            return prefixes.contains { id.hasPrefix($0) }
        }
    }

    nonisolated struct Catalog: Codable, Sendable, Hashable {
        let type: String
        let id: String
        let name: String?
        let extra: [Extra]?
        let extraSupported: [String]?
        let extraRequired: [String]?

        private func supports(_ name: String) -> Bool {
            extra?.contains { $0.name == name } == true || extraSupported?.contains(name) == true
        }

        private func requires(_ name: String) -> Bool {
            extra?.contains { $0.name == name && $0.isRequired == true } == true || extraRequired?.contains(name) == true
        }

        var supportsSearch: Bool { supports("search") }
        var supportsSkip: Bool { supports("skip") }
        /// A list that opens without a search or another required choice.
        var isBrowsable: Bool {
            let required = Set((extra ?? []).filter { $0.isRequired == true }.map(\.name) + (extraRequired ?? []))
            return required.isEmpty
        }
        var onlySearch: Bool { requires("search") }
    }

    nonisolated struct Extra: Codable, Sendable, Hashable {
        let name: String
        let isRequired: Bool?
    }

    /// A resource is either its name alone or an object that narrows it to some types and ids.
    nonisolated struct Resource: Codable, Sendable, Hashable {
        let name: String
        let types: [String]?
        let idPrefixes: [String]?

        private enum CodingKeys: String, CodingKey {
            case name, types, idPrefixes
        }

        init(from decoder: any Decoder) throws {
            if let name = try? decoder.singleValueContainer().decode(String.self) {
                self.name = name
                types = nil
                idPrefixes = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            types = try container.decodeIfPresent([String].self, forKey: .types)
            idPrefixes = try container.decodeIfPresent([String].self, forKey: .idPrefixes)
        }
    }

    nonisolated struct Hints: Codable, Sendable, Hashable {
        let adult: Bool?
        let configurable: Bool?
        let configurationRequired: Bool?
    }

    /// An installed addon: where its manifest is, the manifest as it was last read, and whether its
    /// streams are asked for.
    nonisolated struct Addon: Codable, Sendable, Hashable, Identifiable {
        var manifestURL: String
        var manifest: Manifest
        var streams: Bool

        var id: String { manifest.id }
        var packageName: String { StremioAddons.prefix + manifest.id }
        /// The address the resources hang from: the manifest's folder.
        var base: String {
            var base = manifestURL
            if base.hasSuffix("/manifest.json") { base.removeLast("/manifest.json".count) }
            while base.hasSuffix("/") { base.removeLast() }
            return base
        }
    }

    nonisolated struct MetaPreview: Decodable, Sendable {
        let id: String
        let type: String?
        let name: String?
        let poster: String?
        let description: String?
        let genres: [String]?
    }

    nonisolated struct Meta: Decodable, Sendable {
        let id: String
        let type: String?
        let name: String?
        let poster: String?
        let description: String?
        let genres: [String]?
        let director: [String]?
        let cast: [String]?
        let videos: [Video]?
        let behaviorHints: MetaHints?
    }

    nonisolated struct MetaHints: Decodable, Sendable {
        let defaultVideoId: String?
    }

    nonisolated struct Video: Decodable, Sendable {
        let id: String
        let title: String?
        let name: String?
        let season: Int?
        let episode: Int?
        let released: String?
        let thumbnail: String?
        let overview: String?
    }

    nonisolated struct Stream: Decodable, Sendable {
        let url: String?
        let ytId: String?
        let infoHash: String?
        let externalUrl: String?
        let name: String?
        let title: String?
        let description: String?
        let subtitles: [Subtitle]?
        let behaviorHints: StreamHints?
    }

    nonisolated struct Subtitle: Decodable, Sendable {
        let url: String
        let lang: String?
    }

    nonisolated struct StreamHints: Decodable, Sendable {
        let proxyHeaders: ProxyHeaders?
        let notWebReady: Bool?
    }

    nonisolated struct ProxyHeaders: Decodable, Sendable {
        let request: [String: String]?
    }

    private nonisolated struct CatalogResponse: Decodable, Sendable { let metas: [MetaPreview]? }
    private nonisolated struct MetaResponse: Decodable, Sendable { let meta: Meta? }
    private nonisolated struct StreamResponse: Decodable, Sendable { let streams: [Stream]? }

    nonisolated enum Failure: LocalizedError, Equatable {
        case notAnAddon
        case notInstalled
        case needsTorrentService
        case noStreams
        case needsConfiguration(String)

        var errorDescription: String? {
            switch self {
            case .notAnAddon:
                String(localized: "This address isn't a Stremio addon's manifest.")
            case .notInstalled:
                String(localized: "This Stremio addon isn't installed anymore.")
            case .needsTorrentService:
                String(localized: "These streams are torrents, which need a torrent service. Nobuyomi doesn't support one yet.")
            case .noStreams:
                String(localized: "None of your Stremio addons has a stream for this.")
            case .needsConfiguration(let name):
                String(localized: "\(name) has to be set up on its website first. Open its settings to set it up.")
            }
        }
    }

    // MARK: - Addresses

    /// Whether `url` looks like a Stremio addon's manifest rather than an extension repository.
    nonisolated static func isManifestAddress(_ url: String) -> Bool {
        let lower = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("stremio://") || lower.hasSuffix("/manifest.json")
    }

    /// The manifest's https address: `stremio://` links open as https, and a folder gets
    /// `manifest.json` added.
    nonisolated static func manifestAddress(_ url: String) -> String {
        var address = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if address.lowercased().hasPrefix("stremio://") {
            address = "https://" + address.dropFirst("stremio://".count)
        }
        if !address.lowercased().hasSuffix("/manifest.json") {
            while address.hasSuffix("/") { address.removeLast() }
            address += "/manifest.json"
        }
        return address
    }

    /// One path part of a resource address, with `/` and other reserved characters escaped.
    nonisolated static func pathPart(_ text: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#%")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    /// `base/resource/type/id[/extra].json`.
    nonisolated static func resourceURL(
        base: String, resource: String, type: String, id: String, extra: [(String, String)] = []
    ) -> URL? {
        var address = "\(base)/\(resource)/\(pathPart(type))/\(pathPart(id))"
        if !extra.isEmpty {
            address += "/" + extra.map { "\(pathPart($0.0))=\(pathPart($0.1))" }.joined(separator: "&")
        }
        return URL(string: address + ".json")
    }

    /// A version like `1.2.3` as a number that grows with it, for update checks.
    nonisolated static func versionCode(_ version: String) -> Int64 {
        let parts = version.split(separator: ".").prefix(3).map { Int64($0.prefix { $0.isNumber }) ?? 0 }
        let padded = parts + Array(repeating: 0, count: 3 - parts.count)
        return padded[0] * 1_000_000 + padded[1] * 1_000 + padded[2]
    }

    // MARK: - Installed addons

    private static var cache: [Addon]?

    private static var fileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Stremio", isDirectory: true).appendingPathComponent("addons.json")
    }

    static var addons: [Addon] {
        if let cache { return cache }
        let loaded = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode([Addon].self, from: $0) } ?? []
        cache = loaded
        return loaded
    }

    private static func save(_ addons: [Addon]) {
        cache = addons
        let folder = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(addons) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    static func installedAddon(_ source: ExtensionSource) -> Addon? {
        addons.first { $0.packageName == source.packageName }
    }

    /// Installs the addon at `url`, or reads its manifest again if it is installed.
    @discardableResult
    static func install(_ url: String) async throws -> Addon {
        let address = manifestAddress(url)
        let manifest = try await fetchManifest(address)
        var all = addons
        if let index = all.firstIndex(where: { $0.manifest.id == manifest.id }) {
            all[index].manifest = manifest
            all[index].manifestURL = address
        } else {
            all.append(Addon(manifestURL: address, manifest: manifest, streams: true))
        }
        save(all)
        return all.first { $0.manifest.id == manifest.id }!
    }

    static func remove(packageName: String) {
        save(addons.filter { $0.packageName != packageName })
    }

    static func fetchManifest(_ address: String) async throws -> Manifest {
        guard let url = URL(string: address), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            throw Failure.notAnAddon
        }
        do {
            return try await fetch(Manifest.self, from: url)
        } catch is DecodingError {
            throw Failure.notAnAddon
        }
    }

    /// The addon at `url` as a repository with one extension, so it lists and installs like one.
    static func repo(_ url: String) async throws -> ExtensionRepo {
        let address = manifestAddress(url)
        let manifest = try await fetchManifest(address)
        let base = Addon(manifestURL: address, manifest: manifest, streams: true).base
        let ext = RepoExtension(
            name: manifest.name,
            packageName: prefix + manifest.id,
            kind: .anime,
            versionName: manifest.version,
            versionCode: versionCode(manifest.version),
            libVersion: 0,
            nsfw: manifest.behaviorHints?.adult == true,
            torrent: false,
            apkUrl: address,
            jarUrl: nil,
            iconUrl: manifest.logo,
            sources: [RepoSource(id: prefix + manifest.id, name: manifest.name, lang: "all", baseUrl: base)]
        )
        return ExtensionRepo(baseUrl: address, name: manifest.name, signingKey: nil, extensions: [ext])
    }

    static var installed: [InstalledExtension] {
        addons.map { addon in
            InstalledExtension(
                packageName: addon.packageName,
                name: addon.manifest.name,
                kind: .anime,
                versionName: addon.manifest.version,
                versionCode: versionCode(addon.manifest.version),
                libVersion: 0,
                repoBaseUrl: addon.manifestURL,
                nsfw: addon.manifest.behaviorHints?.adult == true
            )
        }
    }

    /// One source for each addon that has catalogs.
    static var sources: [ExtensionSource] {
        addons.filter { !$0.manifest.catalogs.isEmpty }.map { addon in
            let browsable = addon.manifest.catalogs.filter(\.isBrowsable)
            return ExtensionSource(
                id: addon.packageName,
                name: addon.manifest.name,
                lang: "all",
                kind: .anime,
                packageName: addon.packageName,
                supportsLatest: browsable.count > 1,
                baseUrl: addon.base,
                headers: nil,
                novel: nil,
                searchOnly: browsable.isEmpty
            )
        }
    }

    // MARK: - Browsing

    static func browse(
        _ source: ExtensionSource, mode: ExtensionStore.BrowseMode, query: String, page: Int
    ) async throws -> ExtensionEntriesPage {
        guard let addon = installedAddon(source) else { throw Failure.notInstalled }
        if addon.manifest.behaviorHints?.configurationRequired == true { throw Failure.needsConfiguration(addon.manifest.name) }
        let catalogs: [Catalog]
        switch mode {
        case .search:
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return ExtensionEntriesPage(entries: [], hasNextPage: false) }
            catalogs = addon.manifest.catalogs.filter(\.supportsSearch)
            guard page == 1 else { return ExtensionEntriesPage(entries: [], hasNextPage: false) }
            // One catalog that turns the search down (some answer 400 for a search they list) leaves
            // the others' results; only when every one fails does the search.
            let answers = await withTaskGroup(of: Result<[ExtensionEntry], any Error>.self) { group in
                for catalog in catalogs {
                    group.addTask {
                        do { return .success(try await catalogEntries(addon, catalog, extra: [("search", trimmed)])) } catch { return .failure(error) }
                    }
                }
                var all: [Result<[ExtensionEntry], any Error>] = []
                for await answer in group { all.append(answer) }
                return all
            }
            let found = answers.compactMap { try? $0.get() }
            if found.isEmpty, case .failure(let error)? = answers.first { throw error }
            return ExtensionEntriesPage(entries: unique(found.flatMap { $0 }), hasNextPage: false)
        case .popular, .latest:
            let browsable = addon.manifest.catalogs.filter(\.isBrowsable)
            let index = mode == .latest && browsable.count > 1 ? 1 : 0
            guard browsable.indices.contains(index) else { return ExtensionEntriesPage(entries: [], hasNextPage: false) }
            catalogs = [browsable[index]]
        }
        let catalog = catalogs[0]
        if page > 1 && !catalog.supportsSkip { return ExtensionEntriesPage(entries: [], hasNextPage: false) }
        let extra = page > 1 ? [("skip", String((page - 1) * pageSize))] : []
        let entries = try await catalogEntries(addon, catalog, extra: extra)
        return ExtensionEntriesPage(entries: entries, hasNextPage: catalog.supportsSkip && entries.count >= 20)
    }

    private static func catalogEntries(_ addon: Addon, _ catalog: Catalog, extra: [(String, String)]) async throws -> [ExtensionEntry] {
        guard let url = resourceURL(base: addon.base, resource: "catalog", type: catalog.type, id: catalog.id, extra: extra) else {
            return []
        }
        let response = try await fetch(CatalogResponse.self, from: url)
        return (response.metas ?? []).map { meta in
            ExtensionEntry(
                url: entryURL(type: meta.type ?? catalog.type, id: meta.id),
                title: meta.name ?? meta.id,
                thumbnailUrl: meta.poster,
                author: nil,
                artist: nil,
                description: meta.description,
                genres: meta.genres ?? [],
                status: 0,
                initialized: false,
                memo: nil
            )
        }
    }

    private static func unique(_ entries: [ExtensionEntry]) -> [ExtensionEntry] {
        var seen = Set<String>()
        return entries.filter { seen.insert($0.url).inserted }
    }

    /// A title's or a video's address: `type/id`.
    nonisolated static func entryURL(type: String, id: String) -> String { "\(type)/\(id)" }

    nonisolated static func titleParts(_ url: String) -> (type: String, id: String)? {
        guard let slash = url.firstIndex(of: "/") else { return nil }
        let type = String(url[..<slash])
        let id = String(url[url.index(after: slash)...])
        return type.isEmpty || id.isEmpty ? nil : (type, id)
    }

    // MARK: - Titles

    /// The addons to ask for `resource` of this title, the source's own first.
    private static func providers(_ resource: String, type: String, id: String, first: Addon?) -> [Addon] {
        var ordered = addons.filter { $0.manifest.serves(resource, type: type, id: id) }
        if let first, let index = ordered.firstIndex(of: first) {
            ordered.insert(ordered.remove(at: index), at: 0)
        }
        return ordered
    }

    private static func fetchMeta(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> Meta? {
        guard let parts = titleParts(entry.url) else { return nil }
        let (type, id) = parts
        for addon in providers("meta", type: type, id: id, first: installedAddon(source)) {
            guard let url = resourceURL(base: addon.base, resource: "meta", type: type, id: id) else { continue }
            if let meta = try? await fetch(MetaResponse.self, from: url).meta { return meta }
        }
        return nil
    }

    static func details(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> ExtensionEntry {
        guard let meta = try await fetchMeta(source, entry: entry) else { return entry }
        let people = (meta.director ?? []).joined(separator: ", ")
        return ExtensionEntry(
            url: entry.url,
            title: meta.name ?? entry.title,
            thumbnailUrl: meta.poster ?? entry.thumbnailUrl,
            author: people.isEmpty ? nil : people,
            artist: meta.cast.map { $0.prefix(5).joined(separator: ", ") },
            description: meta.description ?? entry.description,
            genres: meta.genres ?? entry.genres,
            status: 0,
            initialized: true,
            memo: nil
        )
    }

    /// A movie is one item; a series lists its videos by season and episode, specials last, newest first.
    static func items(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> [ExtensionItem] {
        guard let parts = titleParts(entry.url) else { return [] }
        let (type, id) = parts
        let meta = try await fetchMeta(source, entry: entry)
        let videos = (meta?.videos ?? []).sorted { lhs, rhs in
            let left = (lhs.season == 0 ? Int.max : lhs.season ?? 0, lhs.episode ?? 0)
            let right = (rhs.season == 0 ? Int.max : rhs.season ?? 0, rhs.episode ?? 0)
            return left < right
        }
        guard !videos.isEmpty else {
            let videoID = meta?.behaviorHints?.defaultVideoId ?? id
            return [ExtensionItem(
                url: entryURL(type: type, id: videoID), name: meta?.name ?? entry.title, number: 1,
                dateUpload: 0, scanlator: nil, summary: nil, previewUrl: nil, filler: false, memo: nil
            )]
        }
        let dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plainDates = ISO8601DateFormatter()
        return videos.enumerated().map { index, video in
            let title = video.title ?? video.name
            var name = ""
            if let season = video.season, let episode = video.episode {
                name = season == 0 ? String(localized: "Special \(episode)") : String(localized: "S\(season) E\(episode)")
            }
            if let title, !title.isEmpty { name = name.isEmpty ? title : "\(name) · \(title)" }
            if name.isEmpty { name = String(localized: "Episode \(index + 1)") }
            let released = video.released.flatMap { dates.date(from: $0) ?? plainDates.date(from: $0) }
            return ExtensionItem(
                url: entryURL(type: type, id: video.id),
                name: name,
                number: Float(index + 1),
                dateUpload: released.map { Int64($0.timeIntervalSince1970 * 1000) } ?? 0,
                scanlator: nil,
                summary: video.overview,
                previewUrl: video.thumbnail,
                filler: false,
                memo: nil
            )
        }.reversed()
    }

    // MARK: - Streams

    /// Every stream addon's links for the item, one server each. Torrents and outside links are
    /// left out; when only torrents were found, says that they need a torrent service.
    static func videos(_ source: ExtensionSource, item: ExtensionItem) async throws -> [ExtensionHoster] {
        guard let parts = titleParts(item.url) else { throw Failure.noStreams }
        let (type, id) = parts
        let asked = providers("stream", type: type, id: id, first: installedAddon(source)).filter(\.streams)
        let results = await withTaskGroup(of: (Int, Addon, [Stream]).self) { group in
            for (order, addon) in asked.enumerated() {
                group.addTask {
                    guard let url = resourceURL(base: addon.base, resource: "stream", type: type, id: id),
                          let response = try? await fetch(StreamResponse.self, from: url) else { return (order, addon, []) }
                    return (order, addon, response.streams ?? [])
                }
            }
            var all: [(Int, Addon, [Stream])] = []
            for await result in group { all.append(result) }
            return all.sorted { $0.0 < $1.0 }
        }
        var torrents = 0
        var hosters: [ExtensionHoster] = []
        for (_, addon, streams) in results {
            var videos: [ExtensionVideo] = []
            for stream in streams {
                guard let url = stream.url, let scheme = URL(string: url)?.scheme?.lowercased(),
                      scheme == "https" || scheme == "http" else {
                    if stream.infoHash != nil || stream.url?.lowercased().hasPrefix("magnet:") == true { torrents += 1 }
                    continue
                }
                videos.append(video(stream, url: url))
            }
            if !videos.isEmpty {
                hosters.append(ExtensionHoster(name: addon.manifest.name, url: addon.base, videos: videos))
            }
        }
        if hosters.isEmpty { throw torrents > 0 ? Failure.needsTorrentService : Failure.noStreams }
        return hosters
    }

    nonisolated static func video(_ stream: Stream, url: String) -> ExtensionVideo {
        let label = [stream.name, stream.title ?? stream.description]
            .compactMap { $0?.split(separator: "\n").map(String.init).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        let height = [stream.name, stream.title, stream.description].compactMap { $0 }.joined(separator: " ")
        return ExtensionVideo(
            url: url,
            quality: label.isEmpty ? String(localized: "Stream") : label,
            resolution: resolution(in: height),
            headers: stream.behaviorHints?.proxyHeaders?.request ?? [:],
            subtitles: (stream.subtitles ?? []).map { ExtensionTrack(url: $0.url, lang: $0.lang ?? "") },
            audio: [],
            preferred: false,
            timestamps: nil
        )
    }

    /// 2160, 1080, 720 or 480 when the label names it.
    nonisolated static func resolution(in text: String) -> Int? {
        let lower = text.lowercased()
        if lower.contains("2160") || lower.contains("4k") { return 2160 }
        for height in [1440, 1080, 720, 576, 480, 360] where lower.contains("\(height)") { return height }
        return nil
    }

    // MARK: - Settings

    /// The addon's settings: its manifest address (change it after setting the addon up again on its
    /// website) and whether its streams are asked for.
    static func preferences(_ source: ExtensionSource) throws -> [ExtensionPreference] {
        guard let addon = installedAddon(source) else { throw Failure.notInstalled }
        return [
            ExtensionPreference(
                key: "manifest", type: "text", title: String(localized: "Addon Address"),
                summary: addon.manifestURL, enabled: true, entries: [], entryValues: [],
                value: addon.manifestURL, checked: nil, values: []
            ),
            ExtensionPreference(
                key: "streams", type: "switch", title: String(localized: "Use for Streams"),
                summary: String(localized: "Ask this addon for streams of every title, from any addon."),
                enabled: true, entries: [], entryValues: [], value: nil, checked: addon.streams, values: []
            )
        ]
    }

    static func setPreference(_ source: ExtensionSource, key: String, value: String) async throws -> [ExtensionPreference] {
        guard var addon = installedAddon(source) else { throw Failure.notInstalled }
        switch key {
        case "streams":
            addon.streams = value == "true"
            save(addons.map { $0.id == addon.id ? addon : $0 })
        case "manifest":
            let address = manifestAddress(value)
            let manifest = try await fetchManifest(address)
            addon.manifestURL = address
            addon.manifest = manifest
            save(addons.map { $0.id == addon.id ? addon : $0 })
        default:
            break
        }
        return try preferences(source)
    }

    /// The addon's own setup page, when it has one.
    static func configureURL(_ source: ExtensionSource) -> URL? {
        guard let addon = installedAddon(source), addon.manifest.behaviorHints?.configurable == true else { return nil }
        return URL(string: addon.base + "/configure")
    }

    // MARK: - Network

    nonisolated private static func fetch<Value: Decodable & Sendable>(_ type: Value.Type, from url: URL) async throws -> Value {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ExtensionRuntime.RuntimeError.host(message: "HTTP error \(http.statusCode)", type: "HttpException")
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }
}

extension ExtensionSource {
    /// A Stremio addon rather than an extension.
    nonisolated var isStremio: Bool { packageName.hasPrefix(StremioAddons.prefix) }
}
