import CoreGraphics
import Foundation
import Testing
@testable import Nobuyomi

@Suite("Aidoku data format")
struct AidokuPostcardTests {
    @Test func integersAreZigzaggedVarints() throws {
        var writer = PostcardWriter()
        writer.int(-1)
        writer.int(1)
        writer.int(300)
        writer.long(-3)
        writer.int(Int32.min)
        #expect(Array(writer.bytes.prefix(4)) == [1, 2, 0xD8, 0x04])
        var reader = PostcardReader(writer.bytes)
        #expect(try reader.int() == -1)
        #expect(try reader.int() == 1)
        #expect(try reader.int() == 300)
        #expect(try reader.long() == -3)
        #expect(try reader.int() == Int32.min)
        #expect(reader.isAtEnd)
    }

    @Test func stringsListsMapsAndOptionalsRoundTrip() throws {
        var writer = PostcardWriter()
        writer.string("蔵 Kura")
        writer.optional(String?.none) { $0.string($1) }
        writer.optional(Float(2.5)) { $0.float($1) }
        writer.strings(["a", "b"])
        writer.map(["Referer": "https://example.org/"])
        writer.bool(true)
        var reader = PostcardReader(writer.bytes)
        #expect(try reader.string() == "蔵 Kura")
        #expect(try reader.optional { try $0.string() } == nil)
        #expect(try reader.optional { try $0.float() } == 2.5)
        #expect(try reader.strings() == ["a", "b"])
        #expect(try reader.map() == ["Referer": "https://example.org/"])
        #expect(try reader.bool())
    }

    @Test func aTruncatedValueIsAnErrorNotACrash() {
        var reader = PostcardReader([5, 0x61])
        #expect((try? reader.string()) == nil)
        var list = PostcardReader([200])
        #expect((try? list.strings()) == nil)
    }

    @Test func aTitleWithChaptersRoundTrips() throws {
        var manga = AidokuTitle(key: "/series/1", title: "Title")
        manga.cover = "https://example.org/c.jpg"
        manga.authors = ["A", "B"]
        manga.tags = ["Action"]
        manga.status = 2
        manga.nextUpdateTime = 1_700_000_000
        var chapter = AidokuChapter(key: "/c/1")
        chapter.chapterNumber = 10.5
        chapter.volumeNumber = 2
        chapter.dateUploaded = 1_600_000_000
        chapter.scanlators = ["Group"]
        manga.chapters = [chapter]
        var writer = PostcardWriter()
        manga.encode(into: &writer)
        var reader = PostcardReader(writer.bytes)
        #expect(try AidokuTitle.decode(&reader) == manga)
        #expect(reader.isAtEnd)
    }

    @Test func pagesKeepImageAddressesAndSkipTheRest() throws {
        var writer = PostcardWriter()
        writer.varint(3)
        // An address with its context.
        writer.varint(0)
        writer.string("https://example.org/1.jpg")
        writer.optional(["key": "value"]) { $0.map($1) }
        writer.optional(String?.none) { $0.string($1) }
        writer.bool(false)
        writer.optional(String?.none) { $0.string($1) }
        // A picture the source drew, then text.
        writer.varint(2)
        writer.int(7)
        writer.optional(String?.none) { $0.string($1) }
        writer.bool(false)
        writer.optional(String?.none) { $0.string($1) }
        writer.varint(1)
        writer.string("words")
        writer.optional(String?.none) { $0.string($1) }
        writer.bool(true)
        writer.optional("about") { $0.string($1) }
        var reader = PostcardReader(writer.bytes)
        let pages = try reader.list { try AidokuPage.decode(&$0) }
        #expect(pages.map(\.url) == ["https://example.org/1.jpg", nil, nil])
        #expect(pages[0].context == ["key": "value"])
        #expect(reader.isAtEnd)
    }
}

@Suite("Aidoku home pages")
struct AidokuHomeTests {
    @Test func aHomePageKeepsItsTitlesAndListings() throws {
        var writer = PostcardWriter()
        let first = AidokuTitle(key: "/m/1", title: "One")
        let second = AidokuTitle(key: "/m/2", title: "Two")
        writer.varint(4) // four sections
        // Popular: a scroller with a title link, a web link and its listing.
        writer.optional("Popular") { $0.string($1) }
        writer.optional(String?.none) { $0.string($1) }
        writer.varint(2)
        writer.varint(2)
        writer.string("One")
        writer.optional(String?.none) { $0.string($1) }
        writer.optional("https://example.org/c.jpg") { $0.string($1) }
        writer.varint(1)
        writer.varint(2)
        first.encode(into: &writer)
        writer.string("Site")
        writer.optional(String?.none) { $0.string($1) }
        writer.optional(String?.none) { $0.string($1) }
        writer.varint(1)
        writer.varint(0)
        writer.string("https://example.org")
        writer.varint(1)
        AidokuListing(id: "popular", name: "Popular", kind: 0).encode(into: &writer)
        // A banner with nothing in it.
        writer.optional(String?.none) { $0.string($1) }
        writer.optional(String?.none) { $0.string($1) }
        writer.varint(0)
        writer.varint(0)
        writer.optional(Float?.none) { $0.float($1) }
        writer.optional(Int32?.none) { $0.int($1) }
        writer.optional(Int32?.none) { $0.int($1) }
        // Latest Updates: titles with their newest chapter.
        writer.optional("Latest Updates") { $0.string($1) }
        writer.optional("Today") { $0.string($1) }
        writer.varint(4)
        writer.optional(Int32(10)) { $0.int($1) }
        writer.varint(1)
        second.encode(into: &writer)
        AidokuChapter(key: "/c/9").encode(into: &writer)
        writer.optional(AidokuListing?.none) { $1.encode(into: &$0) }
        // Genres: filter shortcuts.
        writer.optional("Genres") { $0.string($1) }
        writer.optional(String?.none) { $0.string($1) }
        writer.varint(5)
        writer.varint(1)
        writer.string("Action")
        writer.varint(1)
        writer.varint(1)
        AidokuFilterValue.select(id: "genre", value: "action").encode(into: &writer)

        var reader = PostcardReader(writer.bytes)
        let sections = try AidokuHome.decode(&reader)
        #expect(sections.map(\.title) == ["Popular", nil, "Latest Updates", "Genres"])
        #expect(sections[0].entries.map(\.key) == ["/m/1"])
        #expect(sections[0].listing?.id == "popular")
        #expect(sections[2].entries.map(\.key) == ["/m/2"])
        #expect(sections[2].listing == nil)
        #expect(sections[3].entries.isEmpty)
        let titles = sections.filter { !$0.entries.isEmpty || $0.listing != nil }.compactMap(\.title)
        #expect(AidokuHome.section(titles, matching: AidokuHome.latestWords) == "Latest Updates")
        #expect(AidokuHome.section(titles, matching: AidokuHome.popularWords) == "Popular")
        #expect(AidokuHome.section(nil, matching: AidokuHome.popularWords) == nil)
    }
}

@Suite("Aidoku sources in the app")
struct AidokuConvertTests {
    @Test func statusesBecomeMihonsNumbers() {
        #expect(AidokuConvert.status(1) == 1)
        #expect(AidokuConvert.status(2) == 2)
        #expect(AidokuConvert.status(3) == 5)
        #expect(AidokuConvert.status(4) == 6)
        #expect(AidokuConvert.status(9) == 0)
    }

    @Test func chapterNamesReadLikeAidokus() {
        var chapter = AidokuChapter(key: "k")
        #expect(AidokuConvert.chapterName(chapter) == String(localized: "Chapter"))
        chapter.chapterNumber = 12
        #expect(AidokuConvert.chapterName(chapter) == "Ch. 12")
        chapter.volumeNumber = 3
        chapter.chapterNumber = 12.5
        chapter.title = "The End"
        #expect(AidokuConvert.chapterName(chapter) == "Vol. 3 Ch. 12.5 - The End")
    }

    @Test func aChapterComesBackWholeFromItsItem() {
        var chapter = AidokuChapter(key: "/c/9")
        chapter.url = "https://example.org/c/9"
        chapter.language = "en"
        chapter.dateUploaded = 100
        var manga = AidokuTitle(key: "/m/1", title: "M")
        manga.url = "https://example.org/m/1"
        let item = AidokuConvert.item(chapter, of: manga)
        #expect(item.dateUpload == 100_000)
        let memo = AidokuConvert.itemMemo(from: ["url": item.url, "memo": item.memo ?? ""])
        #expect(memo.chapter == chapter)
        #expect(memo.manga == "/m/1")
        #expect(memo.mangaURL == "https://example.org/m/1")
    }

    @Test func aPageAddressCarriesItsContext() {
        let page = AidokuConvert.page(AidokuPage(url: "https://example.org/p.jpg", context: ["a": "b"]), index: 4)
        #expect(page?.index == 4)
        #expect(page?.imageUrl == "https://example.org/p.jpg")
        let back = AidokuConvert.pageAddress(page?.url ?? "")
        #expect(back.url == "https://example.org/p.jpg")
        #expect(back.context == ["a": "b"])
        #expect(AidokuConvert.pageAddress("https://example.org/q.jpg").context == nil)
    }

    @Test func filtersBecomeTheAppsAndComeBackAsValues() throws {
        let json = """
        [
          {"type": "text", "id": "author", "title": "Author"},
          {"type": "sort", "name": "Sort", "canAscend": true, "options": ["Best", "Newest"], "default": {"index": 1, "ascending": false}},
          {"type": "multi-select", "id": "genre", "title": "Tags", "canExclude": true, "options": ["Action", "Drama"]},
          {"type": "multi-select", "title": "Status", "options": ["Ongoing", "Done"], "ids": ["&s=on", "&s=done"]},
          {"type": "select", "id": "type", "title": "Type", "options": ["Any", "Manga"], "ids": ["", "manga"]},
          {"type": "check", "id": "official", "title": "Official", "canExclude": true},
          {"type": "note", "text": "A note"}
        ]
        """
        let definitions = try JSONDecoder().decode([AidokuFilterDefinition].self, from: Data(json.utf8))
        var filters = AidokuFilters.appFilters(definitions)
        #expect(filters.map(\.type) == ["text", "sort", "group", "group", "select", "tristate", "header"])
        #expect(filters[1].index == 1)
        #expect(filters[6].name == "A note")
        filters[0].text = "Someone"
        filters[2].children[0].index = 1
        filters[2].children[1].index = 2
        filters[3].children[1].checked = true
        filters[4].index = 1
        filters[5].index = 2
        let values = AidokuFilters.values(definitions, chosen: filters)
        #expect(values == [
            .text(id: "author", value: "Someone"),
            .sort(id: "Sort", index: 1, ascending: false),
            .multiSelect(id: "genre", included: ["Action"], excluded: ["Drama"]),
            .multiSelect(id: "Status", included: ["&s=done"], excluded: []),
            .select(id: "type", value: "manga"),
            .check(id: "official", value: 0)
        ])
    }

    @Test func settingsHaveDefaultsAndSaveWhatThePersonPicks() throws {
        let json = """
        [
          {"type": "group", "title": "Content", "items": [
            {"type": "multi-select", "key": "languages", "title": "Languages", "values": ["en", "fr"], "titles": ["English", "French"], "default": ["en"]},
            {"type": "switch", "key": "nsfw", "title": "Adult", "default": true}
          ]},
          {"type": "select", "key": "server", "title": "Server", "values": ["a", "b"]},
          {"type": "button", "key": "logout", "title": "Log Out"}
        ]
        """
        let settings = AidokuSettings(data: Data(json.utf8))
        #expect(settings.settings.map(\.key) == ["languages", "nsfw", "server"])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aidoku-defaults-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let defaults = AidokuDefaults(file: file, fallback: settings.defaults)
        var preferences = settings.preferences(defaults)
        #expect(preferences.map(\.type) == ["multiSelect", "switch", "list"])
        #expect(preferences[0].values == ["en"])
        #expect(preferences[0].entries == ["English", "French"])
        #expect(preferences[1].checked == true)
        #expect(preferences[2].value == "a")
        settings.set("languages", #"["fr","en"]"#, in: defaults)
        settings.set("nsfw", "false", in: defaults)
        preferences = settings.preferences(AidokuDefaults(file: file, fallback: settings.defaults))
        #expect(preferences[0].values == ["fr", "en"])
        #expect(preferences[1].checked == false)
    }

    @Test func aidokuSourcesGoToTheirOwnRuntime() {
        #expect(AidokuRuntime.handles(["source": "aidoku:en.example"]))
        #expect(AidokuRuntime.handles(["package": "aidoku:en.example"]))
        #expect(!AidokuRuntime.handles(["source": "js:mangayomi:x"]))
        #expect(!AidokuRuntime.handles(["source": "1234"]))
    }

    @Test func latestIsTheListingNamedSo() {
        let record = AidokuRuntime.Record(
            id: "x", name: "X", version: 1, languages: ["en"], nsfw: false, baseURL: nil, repoURL: nil, iconURL: nil,
            listings: [AidokuListing(id: "popular", name: "Popular"), AidokuListing(id: "hot", name: "Latest Updates")]
        )
        #expect(record.latestListing?.id == "hot")
        #expect(record.popularListing?.id == "popular")
        #expect(record.lang == "en")
    }
}

/// Memory for the host to read and write, as a source's WebAssembly memory would be.
private final class TestMemory: AidokuMemory {
    var bytes = [UInt8](repeating: 0, count: 1 << 16)
    var next: Int32 = 64

    func read(_ pointer: Int32, _ count: Int32) -> [UInt8]? {
        guard pointer >= 0, count >= 0, Int(pointer) + Int(count) <= bytes.count else { return nil }
        return Array(bytes[Int(pointer)..<(Int(pointer) + Int(count))])
    }

    func write(_ data: [UInt8], at pointer: Int32) -> Bool {
        guard pointer >= 0, Int(pointer) + data.count <= bytes.count else { return false }
        bytes.replaceSubrange(Int(pointer)..<(Int(pointer) + data.count), with: data)
        return true
    }

    /// Puts a string in memory and returns its pointer and length, as the host's arguments.
    func put(_ text: String) -> [Double] {
        let data = Array(text.utf8)
        let pointer = next
        _ = write(data, at: pointer)
        next += Int32(data.count) + 8
        return [Double(pointer), Double(data.count)]
    }
}

private extension AidokuHost.Answer {
    func isFloat(_ expected: Double) -> Bool {
        if case let .float(value) = self { return value == expected }
        return false
    }
}

@Suite("Aidoku host functions")
struct AidokuHostTests {
    private func makeHost(_ memory: TestMemory) -> AidokuHost {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aidoku-host-\(UUID().uuidString).json")
        let host = AidokuHost(sourceID: "test", defaults: AidokuDefaults(file: file, fallback: [:]), userAgent: "Kura", session: .shared)
        host.memory = memory
        return host
    }

    private func id(_ answer: AidokuHost.Answer) -> Double {
        if case let .int(value) = answer { return Double(value) }
        return -100
    }

    private func text(_ host: AidokuHost, _ answer: AidokuHost.Answer) -> String? {
        guard case let .int(value) = answer, case let .bytes(bytes)? = host.item(Int32(value)) else { return nil }
        return String(bytes: bytes, encoding: .utf8)
    }

    @Test func aSourceRunsJavaScript() {
        let memory = TestMemory()
        let host = makeHost(memory)
        let context = id(host.call("js", "context_create", []))
        #expect(context > 0)
        #expect(text(host, host.call("js", "context_eval", [context] + memory.put("var key = [1, 2, 3].map(n => n * 2).join('-'); key"))) == "2-4-6")
        #expect(text(host, host.call("js", "context_get", [context] + memory.put("key"))) == "2-4-6")
        #expect(text(host, host.call("js", "context_eval_async", [context] + memory.put("return await Promise.resolve(40 + 2)"))) == "42")
        #expect(id(host.call("js", "context_eval", [context] + memory.put("throw new Error('no')"))) == -1)
        #expect(id(host.call("js", "context_get", [context] + memory.put("missing"))) == -1)
        #expect(id(host.call("js", "context_eval", [9999] + memory.put("1"))) == -2)
    }

    /// An image from rows of RGBA pixels, top row first.
    private func picture(_ rows: [[UInt32]]) -> CGImage? {
        let width = rows.first?.count ?? 0
        var bytes: [UInt8] = []
        for row in rows {
            for pixel in row { bytes += [UInt8(pixel >> 24), UInt8((pixel >> 16) & 0xff), UInt8((pixel >> 8) & 0xff), UInt8(pixel & 0xff)] }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: rows.count, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    /// The red channel of each pixel, top row first.
    private func reds(_ image: CGImage) -> [[UInt8]] {
        guard let data = image.dataProvider?.data as Data? else { return [] }
        return (0..<image.height).map { row in
            (0..<image.width).map { column in data[row * image.bytesPerRow + column * 4] }
        }
    }

    @Test func aSourcePutsACutUpPageBackTogether() throws {
        let memory = TestMemory()
        let host = makeHost(memory)
        // Red on top, then dark below; the source swaps the two halves.
        let page = try #require(picture([[0xff0000ff, 0xff0000ff], [0x100000ff, 0x100000ff]]))
        let png = Array(try #require(AidokuCanvas.png(page)))
        let pointer = memory.next
        #expect(memory.write(png, at: pointer))
        let image = id(host.call("canvas", "new_image", [Double(pointer), Double(png.count)]))
        #expect(image > 0)
        #expect(host.call("canvas", "get_image_width", [image]).isFloat(2))
        let canvas = id(host.call("canvas", "new_context", [2, 2]))
        #expect(id(host.call("canvas", "copy_image", [canvas, image, 0, 0, 2, 1, 0, 1, 2, 1])) == 0)
        #expect(id(host.call("canvas", "copy_image", [canvas, image, 0, 1, 2, 1, 0, 0, 2, 1])) == 0)
        let result = id(host.call("canvas", "get_image", [canvas]))
        guard case let .image(made)? = host.item(Int32(result)) else {
            Issue.record("No image came back")
            return
        }
        let rows = reds(made)
        #expect(rows.count == 2)
        #expect(rows.first?.allSatisfy { $0 < 0x40 } == true)
        #expect(rows.last?.allSatisfy { $0 > 0xf0 } == true)
        #expect(id(host.call("canvas", "copy_image", [9999, image, 0, 0, 1, 1, 0, 0, 1, 1])) == -1)
        #expect(id(host.call("canvas", "copy_image", [canvas, 9999, 0, 0, 1, 1, 0, 0, 1, 1])) == -2)
    }

    @Test func aSourceSelectsAndReadsHTML() throws {
        let memory = TestMemory()
        let host = makeHost(memory)
        let html = """
        <article><section><a href="/series/1">  One   Piece </a><img src="/c/1.jpg"></section></article>
        <article><section><a href="https://example.org/series/2">Two</a></section></article>
        <article>no section</article>
        """
        let document = id(host.call("html", "parse", memory.put(html) + memory.put("https://example.org/search")))
        #expect(document > 0)
        let articles = id(host.call("html", "select", [document] + memory.put("article:has(section)")))
        #expect(id(host.call("html", "size", [articles])) == 2)
        let first = id(host.call("html", "first", [articles]))
        let link = id(host.call("html", "select_first", [first] + memory.put("a")))
        #expect(text(host, host.call("html", "text", [link])) == "One Piece")
        #expect(text(host, host.call("html", "attr", [link] + memory.put("abs:href"))) == "https://example.org/series/1")
        #expect(text(host, host.call("html", "attr", [link] + memory.put("href"))) == "/series/1")
        #expect(id(host.call("html", "attr", [link] + memory.put("title"))) == -5)
        let second = id(host.call("html", "get", [articles, 1]))
        #expect(id(host.call("html", "select_first", [second] + memory.put("img"))) == -5)
        #expect(id(host.call("html", "kind", [document])) == 7)
        #expect(id(host.call("html", "kind", [articles])) == 6)
    }

    @Test func aSourceReadsWhatTheHostHandsIt() throws {
        let memory = TestMemory()
        let host = makeHost(memory)
        let handed = host.store("query")
        #expect(id(host.call("std", "buffer_len", [Double(handed)])) == 5)
        #expect(id(host.call("std", "read_buffer", [Double(handed), 4000, 5])) == 0)
        #expect(String(bytes: memory.bytes[4000..<4005], encoding: .utf8) == "query")
        #expect(id(host.call("std", "read_buffer", [Double(handed), 4000, 50])) == -3)
        host.remove(handed)
        #expect(id(host.call("std", "buffer_len", [Double(handed)])) == -1)
    }

    @Test func aSourceKeepsItsSettings() throws {
        let memory = TestMemory()
        let host = makeHost(memory)
        var writer = PostcardWriter()
        writer.string("value")
        // A value as the source hands it over: its length with an 8-byte header, then the bytes.
        let length = Int32(writer.bytes.count + 8)
        let header = withUnsafeBytes(of: length.littleEndian) { Array($0) } + [0, 0, 0, 0]
        _ = memory.write(header + writer.bytes, at: 6000)
        let key = memory.put("server")
        #expect(id(host.call("defaults", "set", key + [4, 6000])) == 0)
        let stored = host.call("defaults", "get", key)
        guard case let .int(value) = stored, case let .bytes(bytes)? = host.item(Int32(value)) else {
            Issue.record("The setting wasn't kept.")
            return
        }
        var reader = PostcardReader(bytes)
        #expect(try reader.string() == "value")
        #expect(id(host.call("defaults", "get", memory.put("missing"))) == -2)
    }

    @Test func datesParseInTheFormatTheSourceGives() {
        let date = AidokuHost.parseDate("2024-01-02", format: "yyyy-MM-dd", locale: "", timeZone: "UTC")
        #expect(date == 1_704_153_600)
        #expect(AidokuHost.parseDate("nonsense", format: "yyyy-MM-dd", locale: "", timeZone: "UTC") == nil)
    }
}

@Suite("Aidoku sources run in WebAssembly")
struct AidokuSourceTests {
    /// A tiny source written for this test (WebAssembly text in the comment of `testSource`):
    /// its search returns one title named after the query, its update fails with a message and
    /// its page list isn't implemented.
    private static let testSource = """
    AGFzbQEAAAABHwZgAX8Bf2ADf39/AX9gAn9/AGAAAGABfwBgAn9/AX8CMAMDc3RkCmJ1ZmZlcl9sZW4AAANzdGQLcmVhZF9idWZmZXIAAQNlbnYF\
    cHJpbnQAAgMGBQMEAQEFBQMBAAEHWwYGbWVtb3J5AgAFc3RhcnQAAwtmcmVlX3Jlc3VsdAAEFWdldF9zZWFyY2hfbWFuZ2FfbGlzdAAFEGdldF9t\
    YW5nYV91cGRhdGUABg1nZXRfcGFnZV9saXN0AAcKxwEFCQBBuBdBBxACCwIAC5QBAQN/IAAQACEDQYgIQQE6AABBiQhBAToAAEGKCEHrADoAAEGL\
    CCADOgAAIABBjAggAxABGkGMCCADaiEEQQAhBQJAA0AgBUEMTw0BIAQgBWpBADoAACAFQQFqIQUMAAsLIARBDGohBCAEIAFBAUY6AAAgBEEBaiEE\
    QYAIIARBgAhrNgIAQYQIIARBgAhrNgIAQYAICx0AQYAQQX82AgBBhBBBEDYCAEGIEEEQNgIAQYAQCwQAQX4LCxgCAEGMEAsEbm9wZQBBuBcLB3N0\
    YXJ0ZWQAVQRuYW1lASEDAApidWZmZXJfbGVuAQtyZWFkX2J1ZmZlcgIFcHJpbnQCGgEFBgABcQEEcGFnZQIBZgMDbGVuBAFwBQFpAw8BBQIABGRv\
    bmUBBHplcm8=
    """

    private func makeSource() throws -> AidokuSource {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("aidoku-source-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let code = try #require(Data(base64Encoded: Self.testSource))
        try code.write(to: folder.appendingPathComponent("main.wasm"))
        let manifest = AidokuSourceManifest(info: .init(id: "test.source", name: "Test", version: 1))
        let defaults = AidokuDefaults(file: folder.appendingPathComponent("defaults.json"), fallback: [:])
        return try AidokuSource(folder: folder, manifest: manifest, defaults: defaults, userAgent: "Kura", session: .shared)
    }

    @Test func aSearchRunsTheSourceAndReadsItsAnswer() throws {
        let source = try makeSource()
        let page = try source.search(query: "Hello", page: 1, filters: [.text(id: "a", value: "b")])
        #expect(page.entries.map(\.key) == ["k"])
        #expect(page.entries.map(\.title) == ["Hello"])
        #expect(page.hasNextPage)
        #expect(try source.search(query: "Hi", page: 2, filters: []).hasNextPage == false)
    }

    @Test func aSourcesErrorsReachTheApp() throws {
        let source = try makeSource()
        do {
            _ = try source.update(AidokuTitle(key: "k", title: "t"), details: true, chapters: false)
            Issue.record("The update should have failed.")
        } catch let AidokuSource.Failure.message(text) {
            #expect(text == "nope")
        }
        do {
            _ = try source.pages(AidokuTitle(key: "k", title: "t"), AidokuChapter(key: "c"))
            Issue.record("The page list should have failed.")
        } catch let AidokuSource.Failure.code(code) {
            #expect(code == -2)
        }
        #expect(source.dynamicListings() == nil)
    }
}

/// A real source from a real list, run end to end. Only where the list and source are given, as
/// a GitHub workflow outside the main branch does (TEST_RUNNER_KURA_AIDOKU_LIST and _SOURCE).
@Suite("A real Aidoku source", .serialized)
struct AidokuLiveTests {
    private static let list = ProcessInfo.processInfo.environment["KURA_AIDOKU_LIST"]
    private static let sourceID = ProcessInfo.processInfo.environment["KURA_AIDOKU_SOURCE"]

    private func log(_ line: String) {
        print("AIDOKU-LIVE: \(line)")
    }

    @Test(.enabled(if: AidokuLiveTests.list != nil && AidokuLiveTests.sourceID != nil), .timeLimit(.minutes(3)))
    func aSourceInstallsBrowsesAndReads() async throws {
        let list = try #require(Self.list)
        let sourceID = try #require(Self.sourceID)
        let runtime = AidokuRuntime.shared
        let repo = try await runtime.repo(list)
        log("list: \(repo.extensions.count) sources")
        let package = AidokuRuntime.prefix + sourceID
        #expect(repo.extensions.contains { $0.packageName == package })
        let installed = try await runtime.install(repo: list, package: package)
        log("installed: \(installed.name) \(installed.versionName)")
        defer { _ = runtime.uninstall(package) }
        let source = try #require(runtime.sources().first { $0.id == package })
        log("listings: latest \(source.supportsLatest)")

        let popular: ExtensionEntriesPage = try await runtime.call("popular", ["source": package, "page": "1"])
        log("popular: \(popular.entries.count) titles, next page \(popular.hasNextPage), first \(popular.entries.first?.title ?? "-")")
        #expect(!popular.entries.isEmpty)
        let search: ExtensionEntriesPage = try await runtime.call("search", ["source": package, "page": "1", "query": "the"])
        log("search: \(search.entries.count) titles")
        let filters: [ExtensionFilter] = try await runtime.call("filters", ["source": package])
        log("filters: \(filters.map(\.type).joined(separator: ","))")

        let entry = try #require(popular.entries.first)
        var params = ["source": package, "url": entry.url, "title": entry.title]
        if let memo = entry.memo { params["memo"] = memo }
        let details: ExtensionEntry = try await runtime.call("details", params)
        log("details: \(details.title), \(details.genres.count) tags, status \(details.status), cover \(details.thumbnailUrl != nil)")
        let chapters: [ExtensionItem] = try await runtime.call("chapters", params)
        log("chapters: \(chapters.count), first \(chapters.first?.name ?? "-")")
        #expect(!chapters.isEmpty)

        let chapter = try #require(chapters.first)
        var itemParams = ["source": package, "url": chapter.url, "name": chapter.name, "number": String(chapter.number)]
        if let memo = chapter.memo { itemParams["memo"] = memo }
        let pages: [ExtensionPage] = try await runtime.call("pages", itemParams)
        log("pages: \(pages.count)")
        #expect(!pages.isEmpty)
        let page = try #require(pages.first)
        let image: ExtensionImage = try await runtime.call("image", ["source": package, "url": page.url, "index": "0"])
        log("image: \(image.size) bytes, \(image.contentType ?? "-")")
        #expect(image.size > 1000)
        let web: String = try await runtime.call("webUrl", params)
        log("web: \(web.hasPrefix("http"))")
    }
}
