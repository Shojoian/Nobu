// Made-up Mangayomi Dart sources and Paperback extensions for the tests, reading the made-up site
// in site.mjs. Nothing here is fetched from the network.

/** A Mangayomi source written in Dart, as Mangayomi's Dart sources are. */
export const mangayomiDartSource = `
import 'package:mangayomi/bridge_lib.dart';
import 'dart:convert';

class TestDart extends MProvider {
  TestDart({required this.source});

  MSource source;

  final Client client = Client();

  @override
  bool get supportsLatest => false;

  @override
  Map<String, String> get headers => {"Referer": source.baseUrl};

  @override
  Future<MPages> getPopular(int page) async {
    final res = (await client.get(Uri.parse("\${source.baseUrl}/popular?page=\$page"))).body;
    final document = parseHtml(res);
    List<MManga> list = [];
    for (final el in document.select("div.item")) {
      MManga manga = MManga();
      manga.name = el.selectFirst("span.name").text;
      manga.link = el.selectFirst("a").getHref;
      manga.imageUrl = el.selectFirst("img").getSrc;
      list.add(manga);
    }
    return MPages(list, document.selectFirst("a.next")?.text != null);
  }

  @override
  Future<MPages> search(String query, int page, FilterList filterList) async {
    final sort = filterList.filters.firstWhere((f) => f.type == "SortFilter");
    if (sort.values[sort.state.index].value != "new") throw "Unexpected filter state";
    final videos = await streamTapeExtractor("https://host.example/v/1", null);
    if (videos.isNotEmpty) throw "Unexpected video host answer";
    return getPopular(page);
  }

  @override
  Future<MManga> getDetail(String url) async {
    final res = await client.get(Uri.parse("\${source.baseUrl}\$url"));
    final document = parseHtml(res.body);
    MManga manga = MManga();
    manga.name = document.selectFirst("h1").text;
    manga.author = document.selectFirst("p.author").text;
    manga.description = document.selectFirst("p.summary").text;
    manga.status = parseStatus(document.selectFirst("span.status").text, [{"Ongoing": 0, "Completed": 1}]);
    manga.genre = document.select("a.genre").map((e) => e.text).toList();
    List<MChapter> chapters = [];
    for (final li in document.select("ul.chapters li")) {
      MChapter chapter = MChapter();
      chapter.name = li.selectFirst("a").text;
      chapter.url = li.selectFirst("a").getHref;
      chapter.dateUpload = parseDates([li.selectFirst("time").text], "yyyy-MM-dd", "en")[0];
      chapters.add(chapter);
    }
    manga.chapters = chapters;
    return manga;
  }

  @override
  Future<List<String>> getPageList(String url) async {
    final res = (await client.get(Uri.parse("\${source.baseUrl}\$url"))).body;
    return parseHtml(res).select("div.reader img").map((img) => img.attr("src") ?? img.attr("data-src")).toList();
  }

  @override
  Future<List<MVideo>> getVideoList(String url) async {
    return [
      MVideo("https://video.site.example/one.m3u8", "1080p", url),
      MVideo("magnet:?xt=urn:btih:abc", "Torrent", url),
    ];
  }

  @override
  List<dynamic> getFilterList() {
    return [
      SortFilter("SortFilter", "Sort", SortState(1, false), [
        SelectFilterOption("Popular", "pop"),
        SelectFilterOption("New", "new"),
      ]),
    ];
  }

  @override
  List<dynamic> getSourcePreferences() {
    return [
      ListPreference(
        key: "quality",
        title: "Quality",
        summary: "",
        valueIndex: 0,
        entries: ["High", "Low"],
        entryValues: ["high", "low"],
      ),
    ];
  }
}

TestDart main(MSource source) {
  return TestDart(source: source);
}
`;

/** A Paperback 0.8 source, bundled the way Paperback's toolchain bundles them. */
export const paperback08Source = `"use strict";
var _Sources = (() => {
  const DOMAIN = 'https://site.example';
  const TestPaperbackInfo = { version: '1.0.0', name: 'Test Paperback', icon: 'icon.png', author: 'Tester', description: '', contentRating: 'EVERYONE', websiteBaseURL: DOMAIN, intents: 37 };
  class TestPaperback {
    constructor(cheerio) {
      this.cheerio = cheerio;
      this.stateManager = App.createSourceStateManager();
      this.requestManager = App.createRequestManager({
        requestsPerSecond: 4,
        interceptor: {
          interceptRequest: async (request) => { request.headers = { ...(request.headers ?? {}), referer: DOMAIN + '/' }; return request; },
          interceptResponse: async (response) => response,
        },
      });
    }
    async getSourceMenu() {
      return App.createDUISection({ id: 'main', header: 'Settings', isHidden: false, rows: async () => [
        App.createDUISwitch({ id: 'covers', label: 'Show covers', value: App.createDUIBinding({
          get: async () => (await this.stateManager.retrieve('covers')) ?? true,
          set: async (value) => this.stateManager.store('covers', value),
        }) }),
      ] });
    }
    parseList($) {
      return $('div.item').toArray().map((el) => App.createPartialSourceManga({
        mangaId: $('a', el).attr('href').replace('/title/', ''),
        title: $('span.name', el).text(),
        image: new URL($('img', el).attr('src'), DOMAIN).href,
      }));
    }
    async getHomePageSections(sectionCallback) {
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/popular?page=1', method: 'GET' }), 1);
      const $ = this.cheerio.load(response.data);
      sectionCallback(App.createHomeSection({ id: 'popular', title: 'Popular', type: 'singleRowNormal', containsMoreItems: true, items: this.parseList($) }));
    }
    async getViewMoreItems(homepageSectionId, metadata) {
      const page = metadata?.page ?? 2;
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/popular?page=' + page, method: 'GET' }), 1);
      const $ = this.cheerio.load(response.data);
      return App.createPagedResults({ results: this.parseList($), metadata: $('a.next').length ? { page: page + 1 } : undefined });
    }
    async getSearchTags() {
      return [App.createTagSection({ id: 'genres', label: 'Genres', tags: [App.createTag({ id: 'action', label: 'Action' }), App.createTag({ id: 'drama', label: 'Drama' })] })];
    }
    async getSearchResults(query, metadata) {
      if (query.title !== 'one' || query.includedTags.map((t) => t.id).join() !== 'drama') throw new Error('Unexpected search');
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/api/search?q=' + encodeURIComponent(query.title), method: 'GET' }), 1);
      const data = JSON.parse(response.data);
      return App.createPagedResults({ results: data.results.map((r) => App.createPartialSourceManga({ mangaId: r.id, title: r.name, image: r.poster })) });
    }
    async getMangaDetails(mangaId) {
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/title/' + mangaId, method: 'GET' }), 1);
      const $ = this.cheerio.load(response.data);
      return App.createSourceManga({ id: mangaId, mangaInfo: App.createMangaInfo({
        titles: [$('h1').text()], image: DOMAIN + '/covers/' + mangaId + '.jpg', author: $('p.author').text(), desc: $('p.summary').text(), status: $('span.status').text(),
        tags: [App.createTagSection({ id: '0', label: 'genres', tags: $('a.genre').toArray().map((e) => App.createTag({ id: $(e).text().toLowerCase(), label: $(e).text() })) })],
      }) });
    }
    async getChapters(mangaId) {
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/title/' + mangaId, method: 'GET' }), 1);
      const $ = this.cheerio.load(response.data);
      return $('ul.chapters li').toArray().map((li) => App.createChapter({
        id: $('a', li).attr('href').split('/').pop(), name: '', chapNum: Number($('a', li).text().replace('Chapter ', '')), time: new Date($('time', li).text()), langCode: 'en',
      }));
    }
    async getChapterDetails(mangaId, chapterId) {
      const response = await this.requestManager.schedule(App.createRequest({ url: DOMAIN + '/title/' + mangaId + '/' + chapterId, method: 'GET' }), 1);
      const $ = this.cheerio.load(response.data);
      return App.createChapterDetails({ id: chapterId, mangaId, pages: $('div.reader img').toArray().map((img) => DOMAIN + ($(img).attr('src') || $(img).attr('data-src'))) });
    }
    getMangaShareUrl(mangaId) { return DOMAIN + '/title/' + mangaId; }
  }
  return { TestPaperback, TestPaperbackInfo };
})();
this.Sources = _Sources; if (typeof exports === 'object' && typeof module !== 'undefined') {module.exports.Sources = this.Sources;}
`;

/** A Paperback 0.9 extension, bundled the way Paperback's toolchain bundles them. */
export const paperback09Extension = `var source = (function (e) {
  const DOMAIN = 'https://site.example';
  const text = async (url) => {
    const [response, data] = await Application.scheduleRequest({ url, method: 'GET' });
    if (response.status !== 200) throw new Error('HTTP ' + response.status);
    return Application.arrayBufferToUTF8String(data);
  };
  e.TestNine = new class {
    async initialise() {
      Application.registerInterceptor('main', Application.Selector(this, 'interceptRequest'), Application.Selector(this, 'interceptResponse'));
    }
    async interceptRequest(request) { request.headers = { ...(request.headers ?? {}), referer: DOMAIN + '/' }; return request; }
    async interceptResponse(request, response, data) { return data; }
    async getDiscoverSections() { return [{ id: 'popular', title: 'Popular', type: 'simpleCarouselItem' }]; }
    async getDiscoverSectionItems(section, metadata) {
      const page = metadata?.page ?? 1;
      const html = await text(DOMAIN + '/popular?page=' + page);
      const items = [...html.matchAll(/href="\\/title\\/([a-z]+)"><img src="([^"]+)"><span class="name">([^<]+)/g)]
        .map((m) => ({ type: 'simpleCarouselItem', mangaId: m[1], imageUrl: new URL(m[2], DOMAIN).href, title: m[3] }));
      return { items, metadata: html.includes('class="next"') ? { page: page + 1 } : undefined };
    }
    async getSearchResults(query, metadata) {
      const data = JSON.parse(await text(DOMAIN + '/api/search?q=' + encodeURIComponent(query.title)));
      return { items: data.results.map((r) => ({ mangaId: r.id, title: r.name, imageUrl: r.poster })) };
    }
    async getMangaDetails(mangaId) {
      const html = await text(DOMAIN + '/title/' + mangaId);
      return { mangaId, mangaInfo: { primaryTitle: /<h1>([^<]+)/.exec(html)[1], secondaryTitles: [], thumbnailUrl: DOMAIN + '/covers/' + mangaId + '.jpg',
        synopsis: 'A story', contentRating: 'SAFE', status: 'ONGOING', shareUrl: DOMAIN + '/title/' + mangaId } };
    }
    async getChapters(sourceManga) {
      const html = await text(DOMAIN + '/title/' + sourceManga.mangaId);
      return [...html.matchAll(/href="\\/title\\/[a-z]+\\/(\\d+)">Chapter (\\d+)/g)].map((m) => ({ chapterId: m[1], sourceManga, langCode: 'en', chapNum: Number(m[2]) }));
    }
    async getChapterDetails(chapter) {
      const html = await text(DOMAIN + '/title/' + chapter.sourceManga.mangaId + '/' + chapter.chapterId);
      return { id: chapter.chapterId, mangaId: chapter.sourceManga.mangaId, pages: [...html.matchAll(/(?:src|data-src)="(\\/pages\\/[^"]+)"/g)].map((m) => DOMAIN + m[1]) };
    }
  }();
  return e;
})({});`;

export const formatFiles = {
  'https://repo.example/paperback/0.8/versioning.json': JSON.stringify({
    buildTime: '2026-01-01T00:00:00.000Z', builtWith: { toolchain: '0.8.7', types: '0.8.7' },
    sources: [{ id: 'TestPaperback', name: 'Test Paperback', author: 'Tester', desc: '', contentRating: 'EVERYONE', version: '1.0.0', icon: 'icon.png', tags: [], websiteBaseURL: 'https://site.example', intents: 37 }],
  }),
  'https://repo.example/paperback/0.8/TestPaperback/source.js': paperback08Source,
  'https://repo.example/paperback/0.9/versioning.json': JSON.stringify({
    buildTime: '2026-01-01T00:00:00.000Z', builtWith: { toolchain: '1.0.0-alpha.89', types: '1.0.0-alpha.89' },
    sources: [{ id: 'TestNine', name: 'Test Nine', version: '1.0', icon: 'icon.png', developers: [], description: '', contentRating: 'SAFE', badges: [], capabilities: [1, 2, 4] }],
  }),
  'https://repo.example/paperback/0.9/TestNine/index.js': paperback09Extension,
  'https://repo.example/mangayomi/source.dart': mangayomiDartSource,
};
