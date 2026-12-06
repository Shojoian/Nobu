// Sora (Sulfur) modules: a JSON manifest (sourceName, baseUrl, searchBaseUrl, scriptUrl, asyncJS,
// streamAsyncJS, softsub, novel) and a script with global functions searchResults,
// extractDetails, extractEpisodes and extractStreamUrl (extractChapters and extractText for
// novels). In the default mode the app downloads each page and passes its HTML; in async mode
// the functions get the keyword or address and fetch for themselves. Modules can only search.

import * as convert from '../convert.js';
import { httpRequest } from '../web/fetch.js';
import { ModuleStore } from '../store.js';

/** A response that is also its text, for modules that use the old fetch as a string. */
function textResponse(result) {
  const text = new String(result.text ?? '');
  const headers = {};
  for (const [name, value] of result.headers || []) headers[name] = headers[name] ? `${headers[name]}, ${value}` : value;
  Object.defineProperties(text, {
    status: { value: result.status },
    ok: { value: result.status >= 200 && result.status < 300 },
    url: { value: result.url },
    headers: { value: headers },
    text: { value: () => Promise.resolve(String(result.text ?? '')) },
    json: { value: () => Promise.resolve(JSON.parse(result.text ?? '')) },
  });
  return text;
}

// Scraping helpers Sora offers to modules, by name.
const tagPattern = (tag) => new RegExp(`<${tag}\\b[^>]*>([\\s\\S]*?)<\\/${tag}>`, 'gi');
const entities = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', '#39': "'" };
function htmlEntityDecode(text) {
  return String(text ?? '').replace(/&(#x[0-9a-f]+|#\d+|[a-z]+\d*);/gi, (whole, name) => {
    if (name[0] === '#') {
      const code = name[1] === 'x' || name[1] === 'X' ? parseInt(name.slice(2), 16) : parseInt(name.slice(1), 10);
      return Number.isFinite(code) ? String.fromCodePoint(code) : whole;
    }
    return entities[name.toLowerCase()] ?? whole;
  });
}
const helpers = {
  getElementsByTag: (html, tag) => String(html ?? '').match(tagPattern(tag)) || [],
  getAttribute(html, tag, attribute) {
    const element = new RegExp(`<${tag}\\b[^>]*>`, 'i').exec(String(html ?? ''));
    if (!element) return null;
    const value = new RegExp(`\\b${attribute}\\s*=\\s*(["'])([\\s\\S]*?)\\1`, 'i').exec(element[0]);
    return value ? value[2] : null;
  },
  getInnerText: (html) => htmlEntityDecode(String(html ?? '').replace(/<[^>]*>/g, '')).trim(),
  extractBetween(text, start, end) {
    const value = String(text ?? '');
    const from = value.indexOf(start);
    if (from < 0) return '';
    const to = value.indexOf(end, from + start.length);
    return to < 0 ? '' : value.slice(from + start.length, to);
  },
  stripHtml: (html) => String(html ?? '').replace(/<[^>]*>/g, ''),
  normalizeWhitespace: (text) => String(text ?? '').replace(/\s+/g, ' ').trim(),
  urlEncode: (text) => encodeURIComponent(String(text ?? '')),
  urlDecode: (text) => decodeURIComponent(String(text ?? '').replace(/\+/g, ' ')),
  htmlEntityDecode,
  transformResponse: (response, transform) => (typeof transform === 'function' ? transform(response) : response),
};

/** A module's answer: JSON text, an object, or an array. */
function parse(value) {
  if (typeof value !== 'string') return value;
  try { return JSON.parse(value); } catch { return value; }
}

const isAddress = (text) => /^(https?:)?\/\//i.test(String(text || '').trim());

/** The streams in what extractStreamUrl returns, in every form Sora accepts. */
function streams(result, fallbackHeaders) {
  const value = parse(result);
  const subtitles = [];
  const videos = [];
  const addSubtitle = (url, label) => { if (url && isAddress(url)) subtitles.push(convert.track(url, label || 'Subtitles')); };
  const addVideo = (url, title, headers) => {
    if (!url || !isAddress(url)) return;
    videos.push(convert.video({ url: url.startsWith('//') ? 'https:' + url : url, quality: title || 'Video', headers: headers || fallbackHeaders }));
  };
  if (typeof value === 'string') {
    addVideo(value.trim(), 'Video');
    return { videos, subtitles };
  }
  if (!value || typeof value !== 'object') return { videos, subtitles };
  const list = Array.isArray(value) ? value : value.streams ?? (value.stream !== undefined ? [value.stream] : []);
  if (Array.isArray(list) && list.every((item) => typeof item === 'string')) {
    // Either addresses, or title and address in turn.
    const paired = list.length % 2 === 0 && list.length > 0 && list.every((item, i) => (i % 2 === 1) === isAddress(item));
    if (paired) for (let i = 0; i < list.length; i += 2) addVideo(list[i + 1], list[i]);
    else list.forEach((url, i) => addVideo(url, list.length > 1 ? `Stream ${i + 1}` : 'Video'));
  } else if (Array.isArray(list)) {
    for (const item of list) {
      if (!item || typeof item !== 'object') continue;
      addVideo(item.streamUrl || item.url || item.file, item.title || item.quality || item.name, item.headers);
      if (item.subtitle) addSubtitle(item.subtitle, item.title);
    }
  }
  const subs = value.subtitles ?? value.subtitle;
  if (typeof subs === 'string') addSubtitle(subs, 'Subtitles');
  else if (Array.isArray(subs)) {
    subs.forEach((sub, i) => {
      if (typeof sub === 'string') addSubtitle(sub, subs.length > 1 ? `Subtitles ${i + 1}` : 'Subtitles');
      else if (sub) addSubtitle(sub.url || sub.file, sub.label || sub.lang || sub.language);
    });
  }
  return { videos, subtitles };
}

export function load({ record, code, storePath, scope, userAgent }) {
  const meta = record.manifest;
  new ModuleStore(storePath); // Sora modules keep no settings; the store makes the folder.
  const asyncMode = Boolean(meta.asyncJS);
  const baseUrl = String(meta.baseUrl || '');
  const defaultHeaders = { 'User-Agent': userAgent || 'Mozilla/5.0' };

  const send = (url, headers, method, body, redirect, encoding) => {
    const options = { url: String(url), method: String(method || 'GET').toUpperCase(), headers: { ...defaultHeaders, ...(headers || {}) }, followRedirects: redirect !== false, timeout: 60 };
    if (encoding && !/^utf-?8$/i.test(encoding)) options.encoding = encoding;
    if (options.method !== 'GET' && body !== undefined && body !== null) {
      options.body = typeof body === 'object' ? JSON.stringify(body) : String(body);
    }
    return httpRequest(options, scope);
  };
  const fetchv2 = async (url, headers = {}, method = 'GET', body = null, redirect = true, encoding) =>
    textResponse(await send(url, headers, method, body, redirect, encoding));
  const fetch = async (url, options) => {
    // The old Sora fetch takes headers as its second argument; a standard init has `headers` or `method`.
    const init = options && (options.headers || options.method || options.body) ? options : { headers: options };
    return textResponse(await send(url, init.headers, init.method, init.body, init.redirect !== 'manual'));
  };

  const globals = { fetch, fetchv2, ...helpers };
  const names = Object.keys(globals);
  const exported = ['searchResults', 'extractDetails', 'extractEpisodes', 'extractStreamUrl', 'extractChapters', 'extractText'];
  const factory = new Function(...names, `${code}\n;return {${exported.map((name) => `${name}: typeof ${name} === 'function' ? ${name} : null`).join(', ')}};`);
  const module = factory(...names.map((name) => globals[name]));
  if (!module.searchResults) throw new Error('The module has no searchResults function.');

  const page = async (url) => (await send(url)).text ?? '';
  const call = async (name, input, passesHtml) => {
    const fn = module[name];
    if (!fn) throw new Error(`The module has no ${name} function.`);
    return parse(await fn(passesHtml ? await page(input) : input));
  };
  const absolute = (url) => convert.absoluteUrl(String(url || '').startsWith('//') ? 'https:' + url : url, baseUrl);
  const novel = Boolean(meta.novel);

  return {
    kind: novel ? 'manga' : 'anime',
    novel,
    supportsLatest: false,
    searchOnly: true,
    headers: {},

    async popular() { return convert.page([], false); },
    async latest() { return convert.page([], false); },
    async search(query, pageNumber) {
      const keyword = String(query || '').trim();
      if (!keyword || pageNumber > 1) return convert.page([], false);
      const searchUrl = String(meta.searchBaseUrl || '').replace('%s', encodeURIComponent(keyword));
      const results = asyncMode || !searchUrl ? await call('searchResults', keyword, false) : await call('searchResults', searchUrl, true);
      const entries = (Array.isArray(results) ? results : [])
        .filter((r) => r && r.href && r.title && r.title !== 'Error')
        .map((r) => convert.entry({ url: r.href, title: helpers.htmlEntityDecode(r.title), thumbnailUrl: r.image ? absolute(r.image) : null }));
      return convert.page(entries, false);
    },
    filters() { return []; },

    async details(params) {
      let found = {};
      try {
        const details = await call('extractDetails', params.url, !asyncMode);
        found = (Array.isArray(details) ? details[0] : details) || {};
      } catch { /* details are optional */ }
      const extra = [found.aliases, found.airdate].filter((part) => part && !/^(n\/a|unknown)$/i.test(String(part).trim()));
      const description = [found.description, ...extra].filter(Boolean).join('\n\n');
      return convert.entry({ url: params.url, title: params.title, description, initialized: true });
    },
    async items(params) {
      if (novel) {
        const chapters = await call('extractChapters', params.url, false);
        return convert.newestFirst((Array.isArray(chapters) ? chapters : []).filter((c) => c && c.href).map((c) => convert.item({ url: c.href, name: c.title || `Chapter ${c.number}`, number: Number(c.number) })));
      }
      const episodes = await call('extractEpisodes', params.url, !asyncMode);
      const items = (Array.isArray(episodes) ? episodes : []).filter((e) => e && e.href).map((e) => convert.item({
        url: e.href,
        name: e.title ? String(e.title) : `Episode ${e.number}`,
        number: Number(e.number),
      }));
      return convert.newestFirst(items);
    },
    async text(params) { return String((await module.extractText?.(params.url)) ?? ''); },
    async videos(params) {
      const result = await module.extractStreamUrl(asyncMode ? params.url : await page(params.url));
      const { videos, subtitles } = streams(result, baseUrl ? { Referer: baseUrl } : {});
      for (const video of videos) if (!video.subtitles.length) video.subtitles = subtitles;
      if (!videos.length) throw new Error("The module didn't find a video for this episode.");
      return [convert.hoster(record.name, params.url, videos)];
    },

    preferences() { return []; },
    setPreference() { throw new Error('This module has no settings.'); },
    webUrl(params) { return absolute(params.url); },
    imageRequest(params) { return { url: absolute(params.imageUrl || params.url), headers: {} }; },
    coverRequest(url) { return { url: absolute(url), headers: baseUrl ? { Referer: baseUrl } : {} }; },
  };
}

function isManifest(item) {
  return item && typeof item === 'object' && typeof item.sourceName === 'string' && typeof item.scriptUrl === 'string';
}

/** Repository entries from a Sora module manifest, or a list of them. */
export function fromIndex(data, url) {
  const list = Array.isArray(data) ? data : [data];
  return list.filter(isManifest).map((item) => ({
    flavor: 'sora',
    id: `${String(item.sourceName).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')}-${hash(item.scriptUrl)}`,
    name: String(item.sourceName),
    lang: convert.languageCode(String(item.language || '').replace(/\s*\(.*\)\s*/, '')),
    kind: item.novel ? 'MANGA' : 'ANIME',
    novel: Boolean(item.novel),
    nsfw: false,
    version: String(item.version ?? '0'),
    iconUrl: item.iconUrl || null,
    baseUrl: item.baseUrl || null,
    codeUrl: item.scriptUrl,
    manifestUrl: Array.isArray(data) ? null : url,
    manifest: item,
  }));
}

export function isIndex(data) {
  return isManifest(data) || (Array.isArray(data) && data.length > 0 && data.every(isManifest));
}

/** A short, stable id from text (FNV-1a). */
export function hash(text) {
  let value = 0x811c9dc5;
  for (const char of String(text)) {
    value ^= char.codePointAt(0);
    value = Math.imul(value, 0x01000193) >>> 0;
  }
  return value.toString(36);
}
