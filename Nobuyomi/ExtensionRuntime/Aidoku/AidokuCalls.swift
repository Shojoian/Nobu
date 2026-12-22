import Foundation

/// The app's calls (the extension host's method names and parameters) on an Aidoku source, run on
/// its worker's thread. Each answer is the JSON the app decodes, and whether it came back empty
/// (an empty answer while a Cloudflare check stopped a request means the check is to blame).
nonisolated enum AidokuCalls {
    static func answer(
        _ method: String, _ params: [String: String], source: AidokuSource, record: AidokuRuntime.Record, folder: URL
    ) throws -> (Data, Bool) {
        let encoder = JSONEncoder()
        let page = max(1, Int(params["page"] ?? "") ?? 1)
        switch method {
        case "popular", "latest", "search":
            let result = try list(method, params, page: page, source: source, record: record, folder: folder)
            let entries = result.entries.map { AidokuConvert.entry($0, initialized: false) }.filter { !$0.url.isEmpty }
            let answer = ExtensionEntriesPage(entries: entries, hasNextPage: result.hasNextPage && !entries.isEmpty)
            return (try encoder.encode(answer), entries.isEmpty)
        case "filters":
            return (try encoder.encode(AidokuFilters.appFilters(filterDefinitions(folder))), false)
        case "details":
            var manga = try source.update(AidokuConvert.manga(from: params), details: true, chapters: false)
            if manga.title.isEmpty { manga.title = params["title"] ?? "" }
            if manga.key.isEmpty { manga.key = params["url"] ?? "" }
            return (try encoder.encode(AidokuConvert.entry(manga, initialized: true)), false)
        case "deepLink":
            guard let key = try source.deepLink(params["link"] ?? ""), !key.isEmpty else {
                return (try encoder.encode(ExtensionEntry?.none), true)
            }
            var manga = try source.update(AidokuTitle(key: key, title: ""), details: true, chapters: false)
            if manga.key.isEmpty { manga.key = key }
            return (try encoder.encode(AidokuConvert.entry(manga, initialized: true)), false)
        case "chapters":
            let asked = AidokuConvert.manga(from: params)
            let manga = try source.update(asked, details: false, chapters: true)
            var owner = manga
            if owner.key.isEmpty { owner.key = asked.key }
            let items = (manga.chapters ?? []).filter { !$0.locked && !$0.key.isEmpty }.map { AidokuConvert.item($0, of: owner) }
            return (try encoder.encode(items), items.isEmpty)
        case "seasons":
            return (try encoder.encode([ExtensionEntry]()), false)
        case "pages":
            let memo = AidokuConvert.itemMemo(from: params)
            var manga = AidokuTitle(key: memo.manga, title: "")
            manga.url = memo.mangaURL
            let pages = try source.pages(manga, memo.chapter)
            var converted: [ExtensionPage] = []
            for found in pages {
                if let page = AidokuConvert.page(found, index: converted.count) { converted.append(page) }
            }
            if converted.isEmpty, pages.contains(where: { $0.text != nil }) { throw TextPages() }
            if converted.isEmpty, !pages.isEmpty {
                throw AidokuSource.Failure.message(String(localized: "This chapter's pages are a kind Kura can't show yet."))
            }
            return (try encoder.encode(converted), converted.isEmpty)
        case "text":
            let memo = AidokuConvert.itemMemo(from: params)
            var manga = AidokuTitle(key: memo.manga, title: "")
            manga.url = memo.mangaURL
            let texts = try source.pages(manga, memo.chapter).compactMap(\.text).filter { !$0.isEmpty }
            if texts.isEmpty { throw AidokuSource.Failure.message(String(localized: "This chapter has no text.")) }
            return (try encoder.encode(texts.map(AidokuMarkdown.html).joined(separator: "\n<hr/>\n")), false)
        case "webUrl":
            return (try encoder.encode(webURL(params, record: record)), false)
        case "preferences":
            let settings = AidokuSettings(data: try? Data(contentsOf: folder.appendingPathComponent("settings.json")))
            return (try encoder.encode(settings.preferences(source.host.defaults)), false)
        case "setPreference":
            let settings = AidokuSettings(data: try? Data(contentsOf: folder.appendingPathComponent("settings.json")))
            settings.set(params["key"] ?? "", params["value"] ?? "", in: source.host.defaults)
            return (try encoder.encode(settings.preferences(source.host.defaults)), false)
        default:
            throw ExtensionRuntime.RuntimeError.host(
                message: String(localized: "Aidoku sources don't support \(method)."), type: "UnsupportedOperationException"
            )
        }
    }

    /// A chapter whose pages are text: its source is a novel source, read with `text`.
    struct TextPages: Error {}

    private static func filterDefinitions(_ folder: URL) -> [AidokuFilterDefinition] {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("filters.json")) else { return [] }
        return (try? JSONDecoder().decode([AidokuFilterDefinition].self, from: data)) ?? []
    }

    /// Popular and Latest are the source's listings with those names when it has them; otherwise
    /// Popular is a search for everything, as the source sorts it by default.
    private static func list(
        _ method: String, _ params: [String: String], page: Int, source: AidokuSource, record: AidokuRuntime.Record, folder: URL
    ) throws -> AidokuMangaPage {
        switch method {
        case "latest":
            if let listing = record.latestListing { return try source.list(listing, page: page) }
            guard let section = record.latestHomeSection else { throw AidokuSource.Failure.unsupported("latest") }
            return try homeList(section, page: page, source: source)
        case "popular":
            if let listing = record.popularListing, source.exports.contains("get_manga_list") {
                return try source.list(listing, page: page)
            }
            // A home page section that opens a listing pages through it; one that only shows a few titles
            // stands in for a search for everything only where that search finds nothing.
            if let section = record.popularHomeSection, let home = try source.home()?.first(where: { $0.title == section }) {
                if let listing = home.listing, source.exports.contains("get_manga_list") { return try source.list(listing, page: page) }
                let everything = try source.search(query: nil, page: page, filters: [])
                return everything.entries.isEmpty && page == 1 ? AidokuMangaPage(entries: home.entries, hasNextPage: false) : everything
            }
            return try source.search(query: nil, page: page, filters: [])
        default:
            let definitions = filterDefinitions(folder)
            var chosen: [ExtensionFilter] = []
            if let json = params["filters"], let data = json.data(using: .utf8) {
                chosen = (try? JSONDecoder().decode([ExtensionFilter].self, from: data)) ?? []
            }
            let values = chosen.isEmpty ? [] : AidokuFilters.values(definitions, chosen: chosen)
            let query = (params["query"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return try source.search(query: query.isEmpty ? nil : query, page: page, filters: values)
        }
    }

    /// A section of the source's home page: the listing it opens, page by page, or else its titles.
    private static func homeList(_ title: String, page: Int, source: AidokuSource) throws -> AidokuMangaPage {
        guard let section = try source.home()?.first(where: { $0.title == title }) else {
            return AidokuMangaPage(entries: [], hasNextPage: false)
        }
        if let listing = section.listing, source.exports.contains("get_manga_list") {
            return try source.list(listing, page: page)
        }
        return AidokuMangaPage(entries: page == 1 ? section.entries : [], hasNextPage: false)
    }

    /// The title's (or a chapter's) page on the site.
    private static func webURL(_ params: [String: String], record: AidokuRuntime.Record) -> String {
        if params["item"] == "true" {
            let memo = AidokuConvert.itemMemo(from: params)
            if let url = memo.chapter.url, url.hasPrefix("http") { return url }
            if let url = memo.mangaURL, url.hasPrefix("http") { return url }
            return absolute(memo.chapter.key, base: record.baseURL)
        }
        if let memo = params["memo"], memo.hasPrefix("http") { return memo }
        return absolute(params["url"] ?? "", base: record.baseURL)
    }

    private static func absolute(_ key: String, base: String?) -> String {
        if key.hasPrefix("http") { return key }
        guard let base, let baseURL = URL(string: base) else { return key }
        return URL(string: key, relativeTo: baseURL)?.absoluteString ?? base
    }
}
