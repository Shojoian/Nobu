import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRuntime } from './harness.mjs';
import { fakeFetch } from './fixtures/site.mjs';

async function runtime() {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nobu-modules-'));
  const requests = [];
  const rt = await createRuntime({ dataDir, fetchImpl: fakeFetch(requests) });
  return { rt, requests, dataDir };
}

test('an address that is not a module repository is refused', async () => {
  const { rt } = await runtime();
  const answer = await rt.raw('repo', { url: 'https://repo.example/not-modules.json' });
  assert.equal(answer.type, 'NotModuleRepository');
});

test('Mangayomi sources: repository, install, browse, details, chapters, pages, settings', async () => {
  const { rt, requests } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/mangayomi/index.json' });
  assert.deepEqual(repo.extensions.map((e) => e.packageName), ['js:mangayomi:1001', 'js:mangayomi:1002'], 'Dart sources are listed, torrent ones are not');
  const ext = repo.extensions[0];
  assert.equal(ext.kind, 'MANGA');
  const installed = await rt.call('install', { repo: repo.baseUrl, package: ext.packageName });
  assert.equal(installed.versionName, '0.0.1');
  const [source] = await rt.call('sources');
  assert.equal(source.supportsLatest, false);
  assert.deepEqual(source.headers, { Referer: 'https://site.example' });

  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.equal(popular.entries.length, 2);
  assert.equal(popular.hasNextPage, true);
  assert.equal(popular.entries[0].url, '/title/one');
  assert.equal(popular.entries[0].thumbnailUrl, 'https://site.example/covers/one.jpg');
  assert.equal(popular.entries[1].thumbnailUrl, 'https://cdn.site.example/two.jpg');

  const entry = popular.entries[0];
  const details = await rt.call('details', { source: source.id, url: entry.url, title: entry.title });
  assert.equal(details.title, 'Title One');
  assert.equal(details.description, 'A story & more.');
  assert.deepEqual(details.genres, ['Action', 'Drama']);
  assert.equal(details.status, 1);
  const before = requests.length;
  const chapters = await rt.call('chapters', { source: source.id, url: entry.url, title: entry.title });
  assert.equal(requests.length, before, 'details and chapters share one page load');
  assert.deepEqual(chapters.map((c) => c.number), [2, 1]);
  assert.equal(chapters[1].dateUpload, Date.parse('2026-01-01'));

  const pages = await rt.call('pages', { source: source.id, url: '/title/one/1', name: 'Chapter 1' });
  assert.deepEqual(pages.map((p) => p.imageUrl), ['https://site.example/pages/1.jpg', 'https://site.example/pages/2.jpg']);
  const image = await rt.call('imageRequest', { source: source.id, url: pages[0].url, imageUrl: pages[0].imageUrl });
  assert.deepEqual(image, { url: 'https://site.example/pages/1.jpg', headers: { Referer: 'https://site.example' } });

  const filters = await rt.call('filters', { source: source.id });
  assert.equal(filters[0].type, 'select');
  assert.equal(filters[0].index, 1);
  assert.equal(filters[1].index, 0);
  const searched = await rt.call('search', { source: source.id, query: 'one', page: '1' });
  assert.equal(searched.entries.length, 2);
  let prefs = await rt.call('preferences', { source: source.id });
  assert.equal(prefs[0].value, 'high');
  prefs = await rt.call('setPreference', { source: source.id, key: 'quality', value: 'low' });
  assert.equal(prefs[0].value, 'low');
  assert.equal(await rt.call('webUrl', { source: source.id, url: '/title/one' }), 'https://site.example/title/one');
});

test('Mangayomi Dart sources: install, browse, search with filters, details, chapters, pages, videos, settings', async () => {
  const { rt, requests } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/mangayomi/index.json' });
  const installed = await rt.call('install', { repo: repo.baseUrl, package: 'js:mangayomi:1002' });
  assert.equal(installed.versionName, '0.0.2');
  const source = (await rt.call('sources')).find((s) => s.id === 'js:mangayomi:1002');
  assert.equal(source.supportsLatest, false);
  assert.deepEqual(source.headers, { Referer: 'https://site.example' });

  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.deepEqual(popular.entries.map((e) => e.title), ['Title One', 'Title Two']);
  assert.equal(popular.entries[0].thumbnailUrl, 'https://site.example/covers/one.jpg');
  assert.equal(popular.hasNextPage, true);

  const filters = await rt.call('filters', { source: source.id });
  assert.equal(filters[0].type, 'sort');
  assert.equal(filters[0].index, 1);
  const searched = await rt.call('search', { source: source.id, query: 'one', page: '1' });
  assert.equal(searched.entries.length, 2);

  const details = await rt.call('details', { source: source.id, url: '/title/one' });
  assert.equal(details.title, 'Title One');
  assert.equal(details.author, 'Someone');
  assert.deepEqual(details.genres, ['Action', 'Drama']);
  assert.equal(details.status, 1, 'ongoing');
  const before = requests.length;
  const chapters = await rt.call('chapters', { source: source.id, url: '/title/one' });
  assert.equal(requests.length, before, 'details and chapters share one page load');
  assert.deepEqual(chapters.map((c) => c.name), ['Chapter 2', 'Chapter 1']);
  assert.equal(chapters[1].dateUpload, new Date(2026, 0, 1).getTime());

  const pages = await rt.call('pages', { source: source.id, url: '/title/one/1' });
  assert.deepEqual(pages.map((p) => p.imageUrl), ['https://site.example/pages/1.jpg', 'https://site.example/pages/2.jpg']);
  const image = await rt.call('imageRequest', { source: source.id, url: pages[0].url, imageUrl: pages[0].imageUrl });
  assert.equal(image.headers.Referer, 'https://site.example', 'images carry the source headers');
  const [hoster] = await rt.call('videos', { source: source.id, url: '/watch/one' });
  assert.deepEqual(hoster.videos.map((v) => v.quality), ['1080p'], 'magnet links are left out');

  let prefs = await rt.call('preferences', { source: source.id });
  assert.equal(prefs[0].value, 'high');
  prefs = await rt.call('setPreference', { source: source.id, key: 'quality', value: 'low' });
  assert.equal(prefs[0].value, 'low');
});

test('Paperback 0.8 sources: a repository folder, home sections, paging, tag search, chapters, pages, settings', async () => {
  const { rt } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/paperback/0.8/' });
  assert.deepEqual(repo.extensions.map((e) => e.packageName), ['js:paperback:TestPaperback']);
  assert.equal(repo.extensions[0].iconUrl, 'https://repo.example/paperback/0.8/TestPaperback/includes/icon.png');
  await rt.call('install', { repo: repo.baseUrl, package: 'js:paperback:TestPaperback' });
  const source = (await rt.call('sources'))[0];

  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.deepEqual(popular.entries.map((e) => e.url), ['one', 'two']);
  assert.equal(popular.hasNextPage, true);
  const second = await rt.call('popular', { source: source.id, page: '2' });
  assert.deepEqual(second.entries.map((e) => e.url), ['three']);
  assert.equal(second.hasNextPage, false);

  const filters = await rt.call('filters', { source: source.id });
  assert.equal(filters[0].type, 'group');
  assert.deepEqual(filters[0].children.map((c) => c.name), ['Action', 'Drama']);
  filters[0].children[1].checked = true;
  const searched = await rt.call('search', { source: source.id, query: 'one', page: '1', filters: JSON.stringify(filters) });
  assert.deepEqual(searched.entries.map((e) => e.title), ['Title One']);

  const details = await rt.call('details', { source: source.id, url: 'one' });
  assert.equal(details.title, 'Title One');
  assert.equal(details.status, 1, 'ongoing');
  assert.deepEqual(details.genres, ['Action', 'Drama']);
  const chapters = await rt.call('chapters', { source: source.id, url: 'one' });
  assert.deepEqual(chapters.map((c) => c.number), [2, 1]);
  const pages = await rt.call('pages', { source: source.id, url: chapters[1].url });
  assert.deepEqual(pages.map((p) => p.imageUrl), ['https://site.example/pages/1.jpg', 'https://site.example/pages/2.jpg']);
  assert.deepEqual(pages[0].headers, { referer: 'https://site.example/' }, "the source's interceptor gives image headers");
  assert.equal(await rt.call('webUrl', { source: source.id, url: 'one' }), 'https://site.example/title/one');

  let prefs = await rt.call('preferences', { source: source.id });
  assert.deepEqual(prefs.map((p) => [p.key, p.type, p.checked]), [['covers', 'switch', true]]);
  prefs = await rt.call('setPreference', { source: source.id, key: 'covers', value: 'false' });
  assert.equal(prefs[0].checked, false);
});

test('Paperback 0.9 extensions: discover sections, search, details, chapters, pages', async () => {
  const { rt } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/paperback/0.9/versioning.json' });
  assert.deepEqual(repo.extensions.map((e) => e.packageName), ['js:paperback:TestNine']);
  await rt.call('install', { repo: repo.baseUrl, package: 'js:paperback:TestNine' });
  const source = (await rt.call('sources'))[0];
  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.deepEqual(popular.entries.map((e) => e.title), ['Title One', 'Title Two']);
  assert.equal(popular.hasNextPage, true);
  const second = await rt.call('popular', { source: source.id, page: '2' });
  assert.deepEqual(second.entries.map((e) => e.url), ['three']);
  const searched = await rt.call('search', { source: source.id, query: 'one', page: '1' });
  assert.deepEqual(searched.entries.map((e) => e.url), ['one']);
  const details = await rt.call('details', { source: source.id, url: 'one' });
  assert.equal(details.title, 'Title One');
  const chapters = await rt.call('chapters', { source: source.id, url: 'one' });
  assert.deepEqual(chapters.map((c) => c.number), [2, 1]);
  const pages = await rt.call('pages', { source: source.id, url: chapters[1].url });
  assert.deepEqual(pages.map((p) => p.imageUrl), ['https://site.example/pages/1.jpg', 'https://site.example/pages/2.jpg']);
  assert.deepEqual(pages[0].headers, { referer: 'https://site.example/' });
  assert.equal(await rt.call('webUrl', { source: source.id, url: 'one' }), 'https://site.example/title/one');
});

test('installed modules survive a restart', async () => {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nobu-modules-'));
  const first = await createRuntime({ dataDir, fetchImpl: fakeFetch() });
  await first.call('repo', { url: 'https://repo.example/mangayomi/index.json' });
  await first.call('install', { repo: 'https://repo.example/mangayomi/index.json', package: 'js:mangayomi:1001' });
  await first.call('setPreference', { source: 'js:mangayomi:1001', key: 'quality', value: 'low' });
  const second = await createRuntime({ dataDir, fetchImpl: fakeFetch() });
  assert.equal((await second.call('installed')).length, 1);
  const prefs = await second.call('preferences', { source: 'js:mangayomi:1001' });
  assert.equal(prefs[0].value, 'low');
  assert.equal(await second.call('uninstall', { package: 'js:mangayomi:1001' }), true);
  assert.equal((await second.call('installed')).length, 0);
});

test('LNReader plugins: novels, chapters, text, filters and settings', async () => {
  const { rt } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/lnreader/plugins.json' });
  const ext = repo.extensions[0];
  assert.equal(ext.packageName, 'js:lnreader:testnovels');
  assert.equal(ext.sources[0].lang, 'en');
  await rt.call('install', { repo: repo.baseUrl, package: ext.packageName });
  const [source] = await rt.call('sources');
  assert.equal(source.novel, true);
  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.equal(popular.entries.length, 2);
  const details = await rt.call('details', { source: source.id, url: '/title/one', title: 'Title One' });
  assert.deepEqual(details.genres, ['Action', 'Drama']);
  assert.equal(details.status, 1);
  const chapters = await rt.call('chapters', { source: source.id, url: '/title/one', title: 'Title One' });
  assert.deepEqual(chapters.map((c) => c.name), ['Chapter 2', 'Chapter 1'], 'newest first');
  const text = await rt.call('text', { source: source.id, url: '/title/one/1', name: 'Chapter 1' });
  assert.match(text, /<p>First line\.<\/p>/);
  const filters = await rt.call('filters', { source: source.id });
  assert.equal(filters[0].type, 'select');
  const search = await rt.call('search', { source: source.id, query: '', page: '1', filters: JSON.stringify(filters) });
  assert.equal(search.entries.length, 2);
  const prefs = await rt.call('setPreference', { source: source.id, key: 'hideLocked', value: 'true' });
  assert.equal(prefs[0].checked, true);
  assert.equal(await rt.call('webUrl', { source: source.id, url: '/title/one' }), 'https://site.example/title/one');
});

test('Sora modules: search, details, episodes and streams with subtitles', async () => {
  const { rt } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/sora/module.json' });
  assert.equal(repo.name, 'Test Module');
  const ext = repo.extensions[0];
  assert.equal(ext.kind, 'ANIME');
  await rt.call('install', { repo: repo.baseUrl, package: ext.packageName });
  const [source] = await rt.call('sources');
  assert.equal(source.searchOnly, true);
  const popular = await rt.call('popular', { source: source.id, page: '1' });
  assert.equal(popular.entries.length, 0);
  const search = await rt.call('search', { source: source.id, query: 'one', page: '1' });
  assert.equal(search.entries[0].url, 'https://site.example/title/one');
  const details = await rt.call('details', { source: source.id, url: search.entries[0].url, title: 'Title One' });
  assert.match(details.description, /About it/);
  const episodes = await rt.call('episodes', { source: source.id, url: search.entries[0].url, title: 'Title One' });
  assert.deepEqual(episodes.map((e) => e.number), [2, 1]);
  const [hoster] = await rt.call('videos', { source: source.id, url: episodes[1].url, name: 'Episode 1' });
  assert.equal(hoster.videos[0].url, 'https://video.site.example/one-1/master.m3u8');
  assert.equal(hoster.videos[0].quality, 'Main');
  assert.equal(hoster.videos[0].subtitles[0].url, 'https://video.site.example/one-1/en.vtt');
});

test('Seanime providers: TypeScript, servers loaded on demand, dub setting', async () => {
  const { rt } = await runtime();
  const repo = await rt.call('repo', { url: 'https://repo.example/seanime/provider.json' });
  const ext = repo.extensions[0];
  assert.equal(ext.packageName, 'js:seanime:test-provider');
  await rt.call('install', { repo: repo.baseUrl, package: ext.packageName });
  const [source] = await rt.call('sources');
  const search = await rt.call('search', { source: source.id, query: 'one', page: '1' });
  assert.equal(search.entries[0].url, 'one');
  const episodes = await rt.call('episodes', { source: source.id, url: 'one', title: 'Title One' });
  assert.equal(episodes.length, 2);
  const episode = episodes.find((e) => e.number === 1);
  const hosters = await rt.call('videos', { source: source.id, url: episode.url, memo: episode.memo, name: episode.name, number: String(episode.number) });
  assert.equal(hosters.length, 2);
  assert.equal(hosters[0].videos[0].headers.Referer, 'https://site.example/');
  assert.equal(hosters[1].videos.length, 0);
  const backup = await rt.call('hoster', { source: source.id, hoster: hosters[1].lazyKey });
  assert.equal(backup.videos[0].quality, '720p');
  const prefs = await rt.call('preferences', { source: source.id });
  assert.deepEqual(prefs.map((p) => p.key), ['__dub', 'region']);
  assert.equal(prefs[1].value, 'us');
  assert.equal(await rt.call('webUrl', { source: source.id, url: episode.url, memo: episode.memo, item: 'true' }), 'https://site.example/watch/one-1');
});

test('a Cloudflare check becomes an error the app can pass', async () => {
  const { rt } = await runtime();
  await rt.call('repo', { url: 'https://repo.example/sora/module.json' });
  const [ext] = (await rt.call('repo', { url: 'https://repo.example/sora/module.json' })).extensions;
  await rt.call('install', { repo: 'https://repo.example/sora/module.json', package: ext.packageName });
  const answer = await rt.raw('details', { source: ext.packageName, url: 'https://site.example/blocked', title: 'Blocked' });
  // Details are optional for Sora modules, so a challenge there still shows the title.
  assert.ok(answer.result || answer.type === 'CloudflareChallengeException');
  const episodes = await rt.raw('episodes', { source: ext.packageName, url: 'https://site.example/blocked', title: 'Blocked' });
  assert.equal(episodes.type, 'CloudflareChallengeException');
});

test('web APIs modules rely on are there', async () => {
  const { rt } = await runtime();
  const check = (code) => rt.context.eval ? null : vmEval(rt, code);
  const results = vmEval(rt, `JSON.stringify([
    new URL('../b?x=1#h', 'https://a.example/p/q').href,
    new URLSearchParams({ a: '1 2', b: '~' }).toString(),
    btoa('hi'), atob('aGk='),
    new TextDecoder().decode(new TextEncoder().encode('héllo')),
    Buffer.from('hello').toString('base64'),
    typeof setTimeout, typeof AbortController, typeof structuredClone,
    'a-b-c'.substringAfter('-'), 'a-b-c'.substringBeforeLast('-'), 'x[y]z'.substringBetween('[', ']'),
  ])`);
  assert.deepEqual(JSON.parse(results), [
    'https://a.example/b?x=1#h', 'a=1+2&b=%7E', 'aGk=', 'hi', 'héllo', 'aGVsbG8=', 'function', 'function', 'function', 'b-c', 'a-b', 'y',
  ]);
});

import vm from 'node:vm';
function vmEval(rt, code) { return vm.runInContext(code, rt.context); }
