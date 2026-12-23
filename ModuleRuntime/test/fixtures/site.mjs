// A made-up site and module repositories for the tests. Nothing here is fetched from the network.

import { formatFiles } from './formats.mjs';

const html = (body) => `<!doctype html><html><head><title>Test</title></head><body>${body}</body></html>`;

const pages = {
  'https://site.example/popular?page=1': html(`
    <div class="item"><a href="/title/one"><img src="/covers/one.jpg"><span class="name">Title One</span></a></div>
    <div class="item"><a href="/title/two"><img src="//cdn.site.example/two.jpg"><span class="name">Title Two</span></a></div>
    <a class="next" href="?page=2">Next</a>`),
  'https://site.example/popular?page=2': html(`<div class="item"><a href="/title/three"><img src="/covers/three.jpg"><span class="name">Title Three</span></a></div>`),
  'https://site.example/title/one': html(`
    <h1>Title One</h1><p class="author">Someone</p><p class="summary">A story &amp; more.</p>
    <span class="status">Ongoing</span><a class="genre">Action</a><a class="genre">Drama</a>
    <ul class="chapters">
      <li><a href="/title/one/2">Chapter 2</a><time>2026-01-02</time></li>
      <li><a href="/title/one/1">Chapter 1</a><time>2026-01-01</time></li>
    </ul>`),
  'https://site.example/title/one/1': html(`<div class="reader"><img src="/pages/1.jpg"><img data-src="/pages/2.jpg"></div><div class="text"><p>First line.</p><p>Second line.</p></div>`),
  'https://site.example/api/search?q=one': JSON.stringify({ results: [{ id: 'one', name: 'Title One', poster: 'https://site.example/covers/one.jpg' }] }),
  'https://site.example/api/episodes/one': JSON.stringify([{ id: 'one-1', number: 1, title: 'Pilot' }, { id: 'one-2', number: 2 }]),
  'https://site.example/api/stream/one-1': JSON.stringify({ file: 'https://video.site.example/one-1/master.m3u8', subtitle: 'https://video.site.example/one-1/en.vtt' }),
  'https://site.example/blocked': '<html><head><title>Just a moment...</title></head><body>cf-chl</body></html>',
};

const mangayomiSource = `
const mangayomiSources = [{ name: 'Test Source', lang: 'en', baseUrl: 'https://site.example', id: 1001, itemType: 0, version: '0.0.1' }];
class DefaultExtension extends MProvider {
  get supportsLatest() { return false; }
  getHeaders(url) { return { Referer: this.source.baseUrl }; }
  async getPopular(page) {
    const res = await new Client().get(this.source.baseUrl + '/popular?page=' + page);
    const doc = new Document(res.body);
    const list = doc.select('div.item').map((el) => ({
      name: el.selectFirst('span.name').text,
      link: el.selectFirst('a').getHref,
      imageUrl: el.selectFirst('img').getSrc,
    }));
    return { list, hasNextPage: doc.selectFirst('a.next').text !== '' };
  }
  async search(query, page, filters) {
    // A select filter without a state starts at its first value, as in Mangayomi.
    if (filters[1].values[filters[1].state].value !== 'any') throw new Error('Unexpected filter state');
    // A built-in video host reader this runtime doesn't have answers with nothing.
    const extra = await sampleHostExtractor('https://host.example/v/1');
    if (!Array.isArray(extra) || extra.length) throw new Error('Unexpected extractor answer');
    return this.getPopular(page);
  }
  async getDetail(url) {
    const res = await new Client().get(this.source.baseUrl + url);
    const doc = new Document(res.body);
    return {
      name: doc.selectFirst('h1').text,
      author: doc.selectFirst('p.author').text,
      description: doc.selectFirst('p.summary').text,
      status: 0,
      genre: doc.select('a.genre').map((e) => e.text),
      chapters: doc.select('ul.chapters li').map((li) => ({
        name: li.selectFirst('a').text,
        url: li.selectFirst('a').getHref,
        dateUpload: String(new Date(li.selectFirst('time').text).valueOf()),
      })),
    };
  }
  async getPageList(url) {
    const res = await new Client().get(this.source.baseUrl + url);
    const doc = new Document(res.body);
    return doc.select('div.reader img').map((img) => img.attr('src') || img.attr('data-src'));
  }
  getFilterList() {
    return [
      { type_name: 'SelectFilter', name: 'Sort', state: 1, values: [{ type_name: 'SelectOption', name: 'Popular', value: 'pop' }, { type_name: 'SelectOption', name: 'New', value: 'new' }] },
      { type_name: 'SelectFilter', name: 'Length', values: [{ type_name: 'SelectOption', name: 'Any', value: 'any' }, { type_name: 'SelectOption', name: 'Long', value: 'long' }] },
    ];
  }
  getSourcePreferences() {
    return [{ key: 'quality', listPreference: { title: 'Quality', summary: '', valueIndex: 0, entries: ['High', 'Low'], entryValues: ['high', 'low'] } }];
  }
}`;

const lnreaderPlugin = `"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const cheerio_1 = require("cheerio");
const fetch_1 = require("@libs/fetch");
const novelStatus_1 = require("@libs/novelStatus");
const storage_1 = require("@libs/storage");
const filterInputs_1 = require("@libs/filterInputs");
class TestPlugin {
  constructor() {
    this.id = 'testnovels';
    this.name = 'Test Novels';
    this.icon = '';
    this.site = 'https://site.example/';
    this.version = '1.0.0';
    this.hideLocked = storage_1.storage.get('hideLocked');
    this.pluginSettings = { hideLocked: { value: '', label: 'Hide locked', type: 'Switch' } };
    this.filters = { sort: { label: 'Sort', value: 'pop', options: [{ label: 'Popular', value: 'pop' }, { label: 'New', value: 'new' }], type: filterInputs_1.FilterTypes.Picker } };
  }
  async popularNovels(page, { showLatestNovels, filters }) {
    const body = await (await (0, fetch_1.fetchApi)(this.site + 'popular?page=' + page)).text();
    const $ = (0, cheerio_1.load)(body);
    return $('div.item').map((i, el) => ({ name: $(el).find('span.name').text(), path: $(el).find('a').attr('href'), cover: $(el).find('img').attr('src') })).get();
  }
  async parseNovel(path) {
    const $ = (0, cheerio_1.load)(await (0, fetch_1.fetchText)(this.site + path.replace(/^\\//, '')));
    return {
      path, name: $('h1').text(), author: $('p.author').text(), summary: $('p.summary').text(),
      status: novelStatus_1.NovelStatus.Ongoing, genres: $('a.genre').map((i, e) => $(e).text()).get().join(', '),
      chapters: $('ul.chapters li').map((i, li) => ({ name: $(li).find('a').text(), path: $(li).find('a').attr('href'), releaseTime: $(li).find('time').text() })).get().reverse(),
    };
  }
  async parseChapter(path) {
    const $ = (0, cheerio_1.load)(await (0, fetch_1.fetchText)(this.site + path.replace(/^\\//, '')));
    return $('div.text').html();
  }
  async searchNovels(term, page) { return this.popularNovels(page, { filters: undefined }); }
}
exports.default = new TestPlugin();
`;

const soraScript = `
async function searchResults(keyword) {
  const res = await fetchv2('https://site.example/api/search?q=' + encodeURIComponent(keyword));
  const data = await res.json();
  return JSON.stringify(data.results.map((r) => ({ title: r.name, image: r.poster, href: 'https://site.example/title/' + r.id })));
}
async function extractDetails(url) {
  return JSON.stringify([{ description: 'About it', aliases: 'Other name', airdate: '2026' }]);
}
async function extractEpisodes(url) {
  const id = url.split('/').pop();
  const list = JSON.parse(await fetch('https://site.example/api/episodes/' + id));
  return JSON.stringify(list.map((e) => ({ href: 'https://site.example/api/stream/' + e.id, number: e.number })));
}
async function extractStreamUrl(url) {
  const data = await (await fetchv2(url)).json();
  return JSON.stringify({ streams: ['Main', data.file], subtitles: data.subtitle });
}`;

const seanimeProvider = `
type SearchResult = { id: string; title: string; url: string; subOrDub: string }
class Provider {
  private api: string = 'https://site.example/api'
  getSettings(): Settings { return { episodeServers: ['main', 'backup'], supportsDub: true } }
  async search(opts: SearchOptions): Promise<SearchResult[]> {
    const res = await fetch(this.api + '/search?q=' + encodeURIComponent(opts.query))
    const data = res.json() as { results: { id: string; name: string }[] }
    return data.results.map((r) => ({ id: r.id, title: r.name, url: 'https://site.example/title/' + r.id, subOrDub: opts.dub ? 'dub' : 'sub' }))
  }
  async findEpisodes(id: string): Promise<EpisodeDetails[]> {
    const list = (await fetch(this.api + '/episodes/' + id)).json() as { id: string; number: number; title?: string }[]
    return list.map((e) => ({ id: e.id, number: e.number, url: 'https://site.example/watch/' + e.id, title: e.title }))
  }
  async findEpisodeServer(episode: EpisodeDetails, server: string): Promise<EpisodeServer> {
    const data = (await fetch(this.api + '/stream/' + episode.id)).json()
    return { server, headers: { Referer: 'https://site.example/' }, videoSources: [{ url: data.file, type: 'm3u8', quality: server === 'backup' ? '720p' : '1080p', subtitles: [{ id: '1', url: data.subtitle, language: 'English', isDefault: true }] }] }
  }
}`;

const files = {
  'https://repo.example/mangayomi/index.json': JSON.stringify([
    { name: 'Test Source', id: 1001, baseUrl: 'https://site.example', lang: 'en', typeSource: 'single', iconUrl: '', isNsfw: false, version: '0.0.1', isManga: true, itemType: 0, isFullData: false, appMinVerReq: '0.5.0', sourceCodeLanguage: 1, sourceCodeUrl: 'https://repo.example/mangayomi/source.js' },
    { name: 'Dart Source', id: 1002, baseUrl: 'https://site.example', lang: 'en', version: '0.0.2', itemType: 0, dateFormat: 'yyyy-MM-dd', dateFormatLocale: 'en', sourceCodeLanguage: 0, sourceCodeUrl: 'https://repo.example/mangayomi/source.dart' },
    { name: 'Nyaa', id: 1003, baseUrl: 'https://nyaa.example', lang: 'all', version: '0.0.1', itemType: 1, sourceCodeLanguage: 0, sourceCodeUrl: 'https://repo.example/mangayomi/nyaa.dart' },
  ]),
  'https://repo.example/mangayomi/source.js': mangayomiSource,
  'https://repo.example/lnreader/plugins.json': JSON.stringify([{ id: 'testnovels', name: 'Test Novels', site: 'https://site.example/', lang: 'English', version: '1.0.0', url: 'https://repo.example/lnreader/test.js', iconUrl: '' }]),
  'https://repo.example/lnreader/test.js': lnreaderPlugin,
  'https://repo.example/sora/module.json': JSON.stringify({ sourceName: 'Test Module', iconUrl: '', author: { name: 'Tester', icon: '' }, version: '1.0.0', language: 'English (SUB)', streamType: 'HLS', quality: '1080p', baseUrl: 'https://site.example/', searchBaseUrl: 'https://site.example/api/search?q=%s', scriptUrl: 'https://repo.example/sora/module.js', asyncJS: true, type: 'anime' }),
  'https://repo.example/sora/module.js': soraScript,
  'https://repo.example/seanime/provider.json': JSON.stringify({ id: 'test-provider', name: 'Test Provider', description: '', manifestURI: 'https://repo.example/seanime/provider.json', version: '1.0.0', author: 'Tester', type: 'onlinestream-provider', language: 'typescript', lang: 'en', payload: seanimeProvider, userConfig: { version: 1, fields: [{ name: 'region', label: 'Region', type: 'text', default: 'us' }] } }),
  'https://repo.example/not-modules.json': JSON.stringify({ hello: 'world' }),
  ...formatFiles,
};

/** A fetch that answers from the pages above, and counts what was asked. */
export function fakeFetch(requests = []) {
  return async (url, init = {}) => {
    requests.push({ url, init });
    const key = String(url);
    if (key.includes('/blocked')) {
      return new Response(pages['https://site.example/blocked'], { status: 403, headers: { server: 'cloudflare', 'content-type': 'text/html' } });
    }
    const body = pages[key] ?? files[key];
    if (body === undefined) return new Response('Not found', { status: 404 });
    const type = key.endsWith('.json') || key.includes('/api/') ? 'application/json' : 'text/html; charset=utf-8';
    return new Response(body, { status: 200, headers: { 'content-type': type } });
  };
}
