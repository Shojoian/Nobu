// Seanime providers: a JSON manifest (id, name, version, type, language, lang, payload or
// payloadURI, userConfig) and a TypeScript or JavaScript `class Provider`. Manga providers have
// search, findChapters and findChapterPages; online streaming providers have search,
// findEpisodes, findEpisodeServer and getSettings. Both can only search.

import { transform } from 'sucrase';
import * as convert from '../convert.js';
import { Doc, LoadDoc } from '../dom.js';
import { CryptoJS } from '../helpers.js';
import { httpRequest } from '../web/fetch.js';
import { URLSearchParams } from '../web/url.js';
import { Buffer, bytesToBase64, toBytes, utf8Decode, utf8Encode } from '../web/encoding.js';
import { ModuleStore, parsePreferenceValue, preference } from '../store.js';

export const TYPES = { 'manga-provider': 'manga', 'onlinestream-provider': 'anime' };

/** TypeScript to JavaScript; JavaScript passes through. */
export function compile(code, language) {
  if (String(language).toLowerCase() !== 'typescript') return code;
  return transform(code, { transforms: ['typescript'], disableESTransforms: true }).code;
}

/** Seanime's CryptoJS takes keys and IVs as text or bytes, where crypto-js wants word arrays. */
function seanimeCrypto() {
  const words = (value) => {
    if (value === undefined || value === null || typeof value === 'string' || value.words) return value;
    return CryptoJS.lib.WordArray.create(toBytes(value));
  };
  const options = (cfg) => (cfg && cfg.iv ? { ...cfg, iv: words(cfg.iv) } : cfg);
  const encoder = (enc) => ({
    stringify: (input) => enc.stringify(words(input)),
    parse: (input) => enc.parse(input),
  });
  return {
    ...CryptoJS,
    AES: {
      encrypt: (message, key, cfg) => CryptoJS.AES.encrypt(words(message), words(key), options(cfg)),
      decrypt: (message, key, cfg) => CryptoJS.AES.decrypt(message, words(key), options(cfg)),
    },
    enc: {
      ...CryptoJS.enc,
      Utf8: encoder(CryptoJS.enc.Utf8),
      Base64: encoder(CryptoJS.enc.Base64),
      Hex: encoder(CryptoJS.enc.Hex),
      Latin1: encoder(CryptoJS.enc.Latin1),
      Utf16: encoder(CryptoJS.enc.Utf16),
      Utf16LE: encoder(CryptoJS.enc.Utf16LE),
    },
  };
}

/** Seanime's fetch: its response's text() and json() answer at once, not as promises. */
function makeSeanimeFetch(scope, userAgent) {
  return async function fetch(url, init = {}) {
    const headers = { 'User-Agent': userAgent || 'Mozilla/5.0', ...(init.headers || {}) };
    const options = { url: String(url), method: String(init.method || 'GET').toUpperCase(), headers, followRedirects: init.redirect !== 'manual', timeout: init.timeout || 35 };
    const body = init.body;
    if (body !== undefined && body !== null) {
      if (typeof body === 'string') options.body = body;
      else if (body instanceof Uint8Array || body instanceof ArrayBuffer) options.bodyBase64 = bytesToBase64(toBytes(body));
      else if (body instanceof URLSearchParams) options.body = body.toString();
      else {
        options.body = JSON.stringify(body);
        if (!Object.keys(headers).some((name) => name.toLowerCase() === 'content-type')) headers['Content-Type'] = 'application/json';
      }
    }
    const result = await httpRequest(options, scope);
    const flat = {};
    const raw = {};
    const cookies = {};
    for (const [name, value] of result.headers || []) {
      flat[name] = flat[name] ? `${flat[name]}, ${value}` : value;
      (raw[name] ||= []).push(value);
      if (name.toLowerCase() === 'set-cookie') {
        const pair = /^([^=;]+)=([^;]*)/.exec(value);
        if (pair) cookies[pair[1].trim()] = pair[2];
      }
    }
    const lookup = (name) => Object.entries(flat).find(([key]) => key.toLowerCase() === name)?.[1] || '';
    const text = String(result.text ?? '');
    return {
      status: result.status,
      statusText: result.statusText || '',
      method: options.method,
      rawHeaders: raw,
      ok: result.status >= 200 && result.status < 300,
      url: result.url || options.url,
      headers: flat,
      cookies,
      redirected: Boolean(result.redirected),
      contentType: lookup('content-type'),
      contentLength: Number(lookup('content-length')) || text.length,
      text: () => text,
      json: () => JSON.parse(text),
    };
  };
}

/** Seanime's $store: values kept while the app runs. */
function makeStore() {
  const values = new Map();
  const watchers = new Map();
  return {
    set(key, value) {
      values.set(key, value);
      for (const watcher of watchers.get(key) || []) { try { watcher(value); } catch { /* ignored */ } }
    },
    get: (key) => values.get(key),
    has: (key) => values.has(key),
    getOrSet(key, make) {
      if (!values.has(key)) values.set(key, typeof make === 'function' ? make() : make);
      return values.get(key);
    },
    setIfLessThanOrEqualLength(key, value) { values.set(key, value); },
    unmarshalJSON(data) { for (const [key, value] of Object.entries(JSON.parse(data))) values.set(key, value); },
    marshalJSON: (value) => JSON.stringify(value),
    reset() { values.clear(); },
    values: () => [...values.values()],
    valuesUnsafe: () => [...values.values()],
    getAll: () => Object.fromEntries(values),
    getAllUnsafe: () => Object.fromEntries(values),
    watch(key, callback) { (watchers.get(key) || watchers.set(key, []).get(key)).push(callback); return () => {}; },
  };
}

export function load({ record, code, storePath, scope, userAgent }) {
  const meta = record.manifest;
  const store = new ModuleStore(storePath);
  const kind = TYPES[meta.type] || 'manga';
  const fields = meta.userConfig?.fields || [];
  const userPreference = (key) => {
    if (Object.prototype.hasOwnProperty.call(store.prefs, key)) return String(store.prefs[key]);
    const field = fields.find((f) => f.name === key);
    return field && field.default !== undefined ? String(field.default) : undefined;
  };
  const unsupported = (name) => () => { throw new Error(`${name} isn't supported in Nobuyomi.`); };

  const globals = {
    fetch: makeSeanimeFetch(scope, userAgent),
    LoadDoc,
    Doc,
    CryptoJS: seanimeCrypto(),
    Buffer,
    __isOffline__: false,
    $store: makeStore(),
    $getUserPreference: userPreference,
    $toString: (value) => (value instanceof Uint8Array || value instanceof ArrayBuffer ? utf8Decode(toBytes(value)) : String(value ?? '')),
    $toBytes: (value) => (typeof value === 'string' ? utf8Encode(value) : toBytes(value)),
    $clone: (value) => structuredClone(value),
    $replace: (target, value) => {
      if (target && typeof target === 'object') {
        for (const key of Object.keys(target)) delete target[key];
        Object.assign(target, value);
      }
    },
    $arrayOf: () => [],
    $unmarshalJSON: (data, target) => Object.assign(target, typeof data === 'string' ? JSON.parse(data) : data),
    $sleep: () => {},
    $await: () => {},
    $shared: { define: () => {}, use: unsupported('$shared') },
    ChromeDP: { newBrowser: unsupported('ChromeDP') },
  };
  const names = Object.keys(globals);
  const factory = new Function(...names, `${compile(code, meta.language)}\n;return typeof Provider === 'undefined' ? null : Provider;`);
  const Provider = factory(...names.map((name) => globals[name]));
  if (!Provider) throw new Error('The provider has no Provider class.');
  const provider = new Provider();

  const settings = (() => {
    try { return (typeof provider.getSettings === 'function' && provider.getSettings()) || {}; } catch { return {}; }
  })();
  const dub = () => store.prefs.__dub === true;
  const media = (query) => ({ id: 0, synonyms: [], isAdult: false, englishTitle: query, romajiTitle: query, status: '', format: '' });

  const search = async (query) => {
    const keyword = String(query || '').trim();
    if (!keyword) return [];
    const options = kind === 'anime' ? { media: media(keyword), query: keyword, dub: dub() } : { query: keyword };
    return (await provider.search(options)) || [];
  };

  const memo = (value) => JSON.stringify(value);
  const fromMemo = (text) => {
    try { return JSON.parse(text); } catch { return null; }
  };

  const serverVideos = async (episode, server) => {
    const found = (await provider.findEpisodeServer(episode, server)) || {};
    const headers = found.headers || {};
    return (found.videoSources || []).filter((s) => s && s.url).map((s) => convert.video({
      url: s.url,
      quality: s.label ? `${s.quality || ''} ${s.label}`.trim() : s.quality || s.type || 'Video',
      headers,
      subtitles: (s.subtitles || []).filter((t) => t && t.url).map((t) => convert.track(t.url, t.language)),
      preferred: false,
    }));
  };

  const preferenceList = () => {
    const list = fields.map((field) => {
      const value = userPreference(field.name);
      switch (field.type) {
        case 'switch': return preference({ key: field.name, type: 'switch', title: field.label, checked: value === 'true' });
        case 'select': return preference({
          key: field.name, type: 'list', title: field.label,
          entries: (field.options || []).map((o) => o.label), entryValues: (field.options || []).map((o) => o.value), value,
        });
        default: return preference({ key: field.name, type: 'text', title: field.label, value: value ?? '' });
      }
    });
    if (kind === 'anime' && settings.supportsDub) {
      list.unshift(preference({ key: '__dub', type: 'switch', title: 'Dubbed', summary: 'Search for dubbed versions.', checked: dub() }));
    }
    return list;
  };

  return {
    kind,
    novel: false,
    supportsLatest: false,
    searchOnly: true,
    headers: {},

    async popular() { return convert.page([], false); },
    async latest() { return convert.page([], false); },
    async search(query, pageNumber) {
      if (pageNumber > 1) return convert.page([], false);
      const results = await search(query);
      const entries = results.filter((r) => r && r.id !== undefined && r.title).map((r) => convert.entry({
        url: String(r.id),
        title: r.title,
        thumbnailUrl: r.image || null,
        memo: r.url ? memo({ url: r.url }) : null,
      }));
      return convert.page(entries, false);
    },
    filters() { return []; },

    async details(params) {
      return convert.entry({ url: params.url, title: params.title, memo: params.memo, initialized: true });
    },
    async items(params) {
      if (kind === 'anime') {
        const episodes = (await provider.findEpisodes(params.url)) || [];
        return convert.newestFirst(episodes.filter((e) => e && e.id !== undefined).map((e) => convert.item({
          url: String(e.id),
          name: e.title || `Episode ${e.number}`,
          number: Number(e.number),
          memo: memo(e),
        })));
      }
      const chapters = (await provider.findChapters(params.url)) || [];
      const items = chapters.filter((c) => c && c.id !== undefined).map((c) => convert.item({
        url: String(c.id),
        name: c.title || `Chapter ${c.chapter}`,
        number: parseFloat(c.chapter),
        dateUpload: convert.parseDate(c.updatedAt),
        scanlator: [c.scanlator, c.language].filter(Boolean).join(' · ') || null,
        memo: c.url ? memo({ url: c.url }) : null,
      }));
      // Seanime lists chapters by `index`, oldest first.
      return convert.newestFirst(items);
    },
    async pages(params) {
      const pages = (await provider.findChapterPages(params.url)) || [];
      return pages
        .filter((p) => p && p.url)
        .sort((a, b) => (a.index ?? 0) - (b.index ?? 0))
        .map((p, i) => convert.imagePage(i, p.url, p.headers || {}));
    },
    async videos(params) {
      const episode = fromMemo(params.memo) || { id: params.url, number: Number(params.number) || 0, url: '' };
      const servers = (settings.episodeServers && settings.episodeServers.length ? settings.episodeServers : ['default']).map(String);
      const hosters = [];
      for (const [i, server] of servers.entries()) {
        if (i > 0) {
          hosters.push({ name: server, url: episode.url || '', videos: [], lazyKey: memo({ episode, server }) });
          continue;
        }
        try {
          hosters.push(convert.hoster(server, episode.url, await serverVideos(episode, server)));
        } catch (error) {
          hosters.push(convert.hoster(server, episode.url, [], error?.message || String(error)));
        }
      }
      return hosters;
    },
    async hoster(key) {
      const { episode, server } = JSON.parse(key);
      return convert.hoster(server, episode.url, await serverVideos(episode, server));
    },

    preferences: preferenceList,
    setPreference(key, value) {
      if (key === '__dub') {
        store.setPref(key, value === 'true');
        return preferenceList();
      }
      const field = fields.find((f) => f.name === key);
      if (!field) throw new Error(`The provider has no setting ${key}.`);
      store.setPref(key, parsePreferenceValue(field.type === 'switch' ? 'switch' : 'text', value));
      return preferenceList();
    },

    webUrl(params) {
      const saved = fromMemo(params.memo);
      return saved?.url || meta.website || '';
    },
    imageRequest(params) { return convert.imageRequest(params.url, params.imageUrl); },
    coverRequest(url) { return { url, headers: {} }; },
  };
}

function isManifest(item) {
  return item && typeof item === 'object' && typeof item.id === 'string' && TYPES[item.type] !== undefined &&
    (typeof item.payload === 'string' || typeof item.payloadURI === 'string');
}

/** Repository entries from a Seanime manifest, or a list of them. Other provider types are left out. */
export function fromIndex(data, url) {
  const list = Array.isArray(data) ? data : [data];
  return list.filter(isManifest).map((item) => ({
    flavor: 'seanime',
    id: String(item.id),
    name: String(item.name || item.id),
    lang: convert.languageCode(item.lang),
    kind: TYPES[item.type] === 'anime' ? 'ANIME' : 'MANGA',
    novel: false,
    nsfw: false,
    version: String(item.version ?? '0'),
    iconUrl: item.icon || null,
    baseUrl: item.website || null,
    codeUrl: item.payload ? null : item.payloadURI,
    code: item.payload || null,
    manifestUrl: Array.isArray(data) ? item.manifestURI || null : url,
    manifest: { ...item, payload: undefined },
  }));
}

export function isIndex(data) {
  const list = Array.isArray(data) ? data : [data];
  return list.length > 0 && list.some(isManifest) && list.every((item) => item && typeof item === 'object' && 'type' in item && 'id' in item);
}
