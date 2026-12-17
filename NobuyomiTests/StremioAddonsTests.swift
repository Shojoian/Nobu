import Foundation
import Testing
@testable import Nobuyomi

struct StremioAddonsTests {
    private let manifestJSON = #"""
    {"id":"org.example.addon","name":"Example","version":"1.4.2","types":["movie","series"],
     "idPrefixes":["tt"],
     "resources":["catalog",{"name":"meta","types":["series"],"idPrefixes":["tt"]},"stream"],
     "catalogs":[
       {"type":"movie","id":"top","name":"Top","extra":[{"name":"skip"},{"name":"search"}]},
       {"type":"series","id":"new"},
       {"type":"movie","id":"find","extra":[{"name":"search","isRequired":true}]}
     ],
     "behaviorHints":{"configurable":true,"adult":false}}
    """#

    private func manifest() throws -> StremioAddons.Manifest {
        try JSONDecoder().decode(StremioAddons.Manifest.self, from: Data(manifestJSON.utf8))
    }

    @Test("A manifest reads resources given as names and as objects")
    func manifestDecodes() throws {
        let manifest = try manifest()
        #expect(manifest.name == "Example")
        #expect(manifest.resources.map(\.name) == ["catalog", "meta", "stream"])
        #expect(manifest.catalogs.count == 3)
        #expect(manifest.behaviorHints?.configurable == true)
    }

    @Test("A manifest with only an id still reads")
    func sparseManifestDecodes() throws {
        let manifest = try JSONDecoder().decode(StremioAddons.Manifest.self, from: Data(#"{"id":"x"}"#.utf8))
        #expect(manifest.name == "x")
        #expect(manifest.catalogs.isEmpty)
        #expect(StremioAddons.versionCode(manifest.version) == 0)
    }

    @Test("An addon serves a resource only for its types and id prefixes")
    func servesMatchesTypesAndPrefixes() throws {
        let manifest = try manifest()
        #expect(manifest.serves("stream", type: "movie", id: "tt123"))
        #expect(!manifest.serves("stream", type: "movie", id: "kitsu:1"))
        #expect(manifest.serves("meta", type: "series", id: "tt9"))
        #expect(!manifest.serves("meta", type: "movie", id: "tt9"))
        #expect(!manifest.serves("subtitles", type: "movie", id: "tt9"))
    }

    @Test("Catalogs that need a search are only searched, not browsed")
    func catalogFlags() throws {
        let catalogs = try manifest().catalogs
        #expect(catalogs[0].isBrowsable && catalogs[0].supportsSearch && catalogs[0].supportsSkip)
        #expect(catalogs[1].isBrowsable && !catalogs[1].supportsSearch)
        #expect(!catalogs[2].isBrowsable && catalogs[2].onlySearch)
    }

    @Test("Manifest addresses open as https and resources hang from their folder")
    func addresses() {
        #expect(StremioAddons.isManifestAddress("stremio://addon.example.org/abc/manifest.json"))
        #expect(StremioAddons.isManifestAddress("https://addon.example.org/manifest.json"))
        #expect(!StremioAddons.isManifestAddress("https://example.org/index.min.json"))
        #expect(StremioAddons.manifestAddress("stremio://addon.example.org/abc/manifest.json") == "https://addon.example.org/abc/manifest.json")
        #expect(StremioAddons.manifestAddress("https://addon.example.org/abc/") == "https://addon.example.org/abc/manifest.json")
    }

    @Test("Resource addresses escape ids and searches")
    func resourceURLs() throws {
        let manifest = try manifest()
        let addon = StremioAddons.Addon(manifestURL: "https://addon.example.org/cfg/manifest.json", manifest: manifest, streams: true)
        #expect(addon.base == "https://addon.example.org/cfg")
        #expect(addon.packageName == "stremio.org.example.addon")
        let search = StremioAddons.resourceURL(base: addon.base, resource: "catalog", type: "movie", id: "top", extra: [("search", "a/b c")])
        #expect(search?.absoluteString == "https://addon.example.org/cfg/catalog/movie/top/search=a%2Fb%20c.json")
        let stream = StremioAddons.resourceURL(base: addon.base, resource: "stream", type: "series", id: "tt1:2:3")
        #expect(stream?.absoluteString == "https://addon.example.org/cfg/stream/series/tt1:2:3.json")
    }

    @Test("Versions compare in order")
    func versionCodes() {
        #expect(StremioAddons.versionCode("1.4.2") == 1_004_002)
        #expect(StremioAddons.versionCode("1.10.0") > StremioAddons.versionCode("1.9.9"))
        #expect(StremioAddons.versionCode("2.0.0-beta") == 2_000_000)
    }

    @Test("A stream keeps its headers, subtitles and resolution")
    func streamBecomesVideo() throws {
        let json = #"""
        {"url":"https://cdn.example.org/v.m3u8","name":"Example\n1080p","title":"Episode file",
         "subtitles":[{"url":"https://cdn.example.org/en.vtt","lang":"eng"}],
         "behaviorHints":{"proxyHeaders":{"request":{"Referer":"https://example.org/"}}}}
        """#
        let stream = try JSONDecoder().decode(StremioAddons.Stream.self, from: Data(json.utf8))
        let video = StremioAddons.video(stream, url: stream.url!)
        #expect(video.headers["Referer"] == "https://example.org/")
        #expect(video.subtitles.first?.lang == "eng")
        #expect(video.resolution == 1080)
        #expect(video.quality == "Example 1080p · Episode file")
    }

    @Test("A title's address splits into its type and id")
    func entryAddresses() {
        let url = StremioAddons.entryURL(type: "series", id: "tt1:1:2")
        #expect(StremioAddons.titleParts(url)?.type == "series")
        #expect(StremioAddons.titleParts(url)?.id == "tt1:1:2")
        #expect(StremioAddons.titleParts("nothing") == nil)
    }

    @Test("Torrent-only streams say they need a torrent service")
    func torrentMessage() {
        let message = StremioAddons.Failure.needsTorrentService.errorDescription ?? ""
        #expect(message.contains("torrent service"))
    }
}
