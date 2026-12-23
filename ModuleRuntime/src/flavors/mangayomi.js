// Mangayomi's sources. JavaScript ones: `class DefaultExtension extends MProvider` with getPopular,
// getLatestUpdates, search, getDetail, getPageList, getVideoList, getHtmlContent, getFilterList
// and getSourcePreferences. Their globals: Client, Document, Element, SharedPreferences and a few
// helpers (see helpers.js). Dart ones (`sourceCodeLanguage` 0) run in the Dart runtime
// (mangayomi-dart.js) and answer the same methods with the same results.

import * as convert from '../convert.js';
import { MDocument, MElement } from '../dom.js';
import { httpRequest } from '../web/fetch.js';
import { console } from '../web/globals.js';
import { ModuleStore, parsePreferenceValue, preference } from '../store.js';
import * as helpers from '../helpers.js';
import { dartExtension } from './mangayomi-dart.js';

export const ITEM_TYPES = { 0: 'manga', 1: 'anime', 2: 'novel' };

/** Mangayomi's statuses (0 ongoing, 1 complete, 2 hiatus, 3 canceled, 4 publishing finished). */
function status(value) {
  switch (Number(value)) {
    case 0: return convert.Status.ongoing;
    case 1: return convert.Status.completed;
    case 2: return convert.Status.onHiatus;
    case 3: return convert.Status.cancelled;
    case 4: return convert.Status.publishingFinished;
    default: return convert.Status.unknown;
  }
}

function formBody(body) {
  return Object.entries(body)
    .map(([name, value]) => encodeURIComponent(name) + '=' + encodeURIComponent(value === null || value === undefined ? '' : String(value)))
    .join('&');
}

function makeClient(scope) {
  return class Client {
    constructor(options) {
      this.reqcopyWith = options || {};
    }
    async _send(method, url, headers, body) {
      const sent = { ...(headers || {}) };
      const options = {
        url: String(url),
        method,
        headers: sent,
        followRedirects: this.reqcopyWith.followRedirects !== false && !this.reqcopyWith.noFollowRedirects,
        timeout: 60,
      };
      const type = Object.keys(sent).find((name) => name.toLowerCase() === 'content-type');
      if (body !== undefined && body !== null) {
        if (typeof body === 'string') {
          options.body = body;
        } else if (type && /json/i.test(sent[type])) {
          options.body = JSON.stringify(body);
        } else if (Array.isArray(body)) {
          options.bodyBase64 = helpers.CryptoJS.enc.Base64.stringify(helpers.CryptoJS.lib.WordArray.create(Uint8Array.from(body)));
        } else {
          options.body = formBody(body);
          if (!type) sent['Content-Type'] = 'application/x-www-form-urlencoded; charset=utf-8';
        }
      }
      const result = await httpRequest(options, scope);
      const responseHeaders = {};
      for (const [name, value] of result.headers || []) {
        responseHeaders[name] = responseHeaders[name] ? responseHeaders[name] + ', ' + value : value;
      }
      return {
        body: result.text ?? '',
        statusCode: result.status,
        headers: responseHeaders,
        isRedirect: result.status >= 300 && result.status < 400,
        persistentConnection: true,
        reasonPhrase: result.statusText || '',
        contentLength: (result.text || '').length,
        request: { url: result.url || String(url), method, headers: sent, followRedirects: options.followRedirects },
      };
    }
    head(url, headers) { return this._send('HEAD', url, headers); }
    get(url, headers) { return this._send('GET', url, headers); }
    post(url, headers, body) { return this._send('POST', url, headers, body); }
    put(url, headers, body) { return this._send('PUT', url, headers, body); }
    delete(url, headers, body) { return this._send('DELETE', url, headers, body); }
    patch(url, headers, body) { return this._send('PATCH', url, headers, body); }
  };
}

/** The default value of each setting the source declares, as SharedPreferences.get returns it. */
function defaultValue(definition) {
  if (definition.listPreference) {
    const list = definition.listPreference;
    return (list.entryValues || [])[Math.max(0, list.valueIndex || 0)] ?? null;
  }
  if (definition.switchPreferenceCompat) return Boolean(definition.switchPreferenceCompat.value);
  if (definition.checkBoxPreference) return Boolean(definition.checkBoxPreference.value);
  if (definition.multiSelectListPreference) return definition.multiSelectListPreference.values || [];
  if (definition.editTextPreference) return definition.editTextPreference.value ?? definition.editTextPreference.text ?? '';
  return null;
}

function preferenceType(definition) {
  if (definition.listPreference) return 'list';
  if (definition.switchPreferenceCompat) return 'switch';
  if (definition.checkBoxPreference) return 'checkbox';
  if (definition.multiSelectListPreference) return 'multiSelect';
  if (definition.editTextPreference) return 'text';
  return null;
}

// ---- Filters ----

/** Filters as Mangayomi passes them: a filter that leaves out its state starts at the default. */
function normalizeFilters(filters) {
  return (Array.isArray(filters) ? filters : []).filter(Boolean).map((filter) => {
    const copy = { ...filter };
    if (copy.state === undefined || copy.state === null) {
      switch (copy.type_name) {
        case 'SelectFilter': case 'TriState': copy.state = 0; break;
        case 'CheckBox': copy.state = false; break;
        case 'TextFilter': copy.state = ''; break;
        case 'SortFilter': copy.state = { type_name: 'SortState', index: 0, ascending: false }; break;
        case 'GroupFilter': copy.state = []; break;
        default: break;
      }
    }
    if (copy.type_name === 'GroupFilter') copy.state = normalizeFilters(copy.state);
    return copy;
  });
}

/**
 * Functions a source calls or wraps but doesn't define, named like Mangayomi's built-in video host
 * readers (`somethingExtractor`). Nobuyomi doesn't have those: each answers with no videos, so
 * the source still offers the servers it reads itself.
 */
function missingExtractors(code, known) {
  const declared = new Set();
  for (const match of code.matchAll(/(?:function\s*\*?\s+|class\s+|(?:const|let|var)\s+)([A-Za-z_$][\w$]*)/g)) declared.add(match[1]);
  const missing = new Set();
  for (const match of code.matchAll(/(?<![.\w$])([a-z][\w$]*Extractor)(?![\w$])/g)) {
    if (!declared.has(match[1]) && !known.has(match[1])) missing.add(match[1]);
  }
  return [...missing];
}

function toAppFilter(filter) {
  const name = String(filter.name ?? '');
  switch (filter.type_name) {
    case 'HeaderFilter': return { type: 'header', name, values: [], children: [] };
    case 'SeparatorFilter': return { type: 'separator', name, values: [], children: [] };
    case 'TextFilter': return { type: 'text', name, values: [], text: String(filter.state ?? ''), children: [] };
    case 'CheckBox': return { type: 'checkbox', name, values: [], checked: Boolean(filter.state), children: [] };
    case 'TriState': return { type: 'tristate', name, values: [], index: Number(filter.state) || 0, children: [] };
    case 'SelectFilter':
      return { type: 'select', name, values: (filter.values || []).map((v) => String(v.name)), index: Number(filter.state) || 0, children: [] };
    case 'SortFilter': {
      const state = filter.state || {};
      return {
        type: 'sort', name, values: (filter.values || []).map((v) => String(v.name)),
        index: state.index ?? 0, checked: state.ascending ?? false, children: [],
      };
    }
    case 'GroupFilter':
      return { type: 'group', name, values: [], children: (filter.state || []).map(toAppFilter) };
    default:
      return { type: 'header', name, values: [], children: [] };
  }
}

/** The source's filters with the values chosen in the app (same order as toAppFilter's). */
function applyAppFilters(filters, chosen) {
  return filters.map((filter, i) => {
    const app = chosen[i];
    if (!app) return filter;
    const copy = JSON.parse(JSON.stringify(filter));
    switch (copy.type_name) {
      case 'TextFilter': copy.state = app.text ?? ''; break;
      case 'CheckBox': copy.state = Boolean(app.checked); break;
      case 'TriState':
      case 'SelectFilter': copy.state = app.index ?? 0; break;
      case 'SortFilter': copy.state = { type_name: 'SortState', index: app.index ?? 0, ascending: Boolean(app.checked) }; break;
      case 'GroupFilter': copy.state = applyAppFilters(copy.state || [], app.children || []); break;
      default: break;
    }
    return copy;
  });
}

// ---- The module ----

/** Whether an index entry is one of Mangayomi's Dart sources. */
export const isDart = (item) => Number(item && item.sourceCodeLanguage) === 0;

function javascriptExtension(code, globals, source) {
  const all = { ...globals };
  for (const name of missingExtractors(code, new Set(Object.keys(all)))) {
    all[name] = async () => {
      console.warn(`${source.name}: a video host this source reads with ${name} isn't supported.`);
      return [];
    };
  }
  const names = Object.keys(all);
  const factory = new Function(...names, `${code}\n;return typeof DefaultExtension === 'undefined' ? null : DefaultExtension;`);
  const Extension = factory(...names.map((name) => all[name]));
  if (!Extension) throw new Error('The source has no DefaultExtension class.');
  return new Extension();
}

export function load({ record, code, storePath, scope }) {
  const meta = record.manifest;
  const store = new ModuleStore(storePath);
  const source = {
    id: meta.id,
    name: meta.name,
    baseUrl: meta.baseUrl,
    lang: meta.lang,
    isFullData: meta.isFullData ?? false,
    hasCloudflare: meta.hasCloudflare ?? false,
    dateFormat: meta.dateFormat ?? '',
    dateFormatLocale: meta.dateFormatLocale ?? '',
    apiUrl: meta.apiUrl ?? '',
    additionalParams: meta.additionalParams ?? '',
    notes: meta.notes ?? '',
    iconUrl: meta.iconUrl ?? '',
    isNsfw: meta.isNsfw ?? false,
    itemType: meta.itemType ?? 0,
    version: meta.version ?? '',
  };
  let definitions = null;

  class MProvider {
    get source() { return source; }
    get supportsLatest() { throw new Error('supportsLatest not implemented'); }
    getHeaders() { throw new Error('getHeaders not implemented'); }
    async getPopular() { throw new Error('getPopular not implemented'); }
    async getLatestUpdates() { throw new Error('getLatestUpdates not implemented'); }
    async search() { throw new Error('search not implemented'); }
    async getDetail() { throw new Error('getDetail not implemented'); }
    async getPageList() { throw new Error('getPageList not implemented'); }
    async getVideoList() { throw new Error('getVideoList not implemented'); }
    async getHtmlContent() { throw new Error('getHtmlContent not implemented'); }
    async cleanHtmlContent() { throw new Error('cleanHtmlContent not implemented'); }
    getFilterList() { throw new Error('getFilterList not implemented'); }
    getSourcePreferences() { throw new Error('getSourcePreferences not implemented'); }
  }

  class SharedPreferences {
    get(key) {
      if (Object.prototype.hasOwnProperty.call(store.prefs, key)) return store.prefs[key];
      const definition = (definitions || []).find((d) => d.key === key);
      return definition ? defaultValue(definition) : null;
    }
    getString(key, fallback) {
      return Object.prototype.hasOwnProperty.call(store.strings, key) ? store.strings[key] : fallback;
    }
    setString(key, value) {
      store.strings[key] = value;
      store.save();
    }
  }

  const unsupported = (name) => async () => { throw new Error(`${name} isn't supported in Nobuyomi.`); };
  const globals = {
    MProvider,
    Client: makeClient(scope),
    Document: MDocument,
    Element: MElement,
    SharedPreferences,
    console,
    unpackJs: helpers.unpackJs,
    unpackJsAndCombine: helpers.unpackJsAndCombine,
    cryptoHandler: helpers.cryptoHandler,
    encryptAESCryptoJS: helpers.encryptAESCryptoJS,
    decryptAESCryptoJS: helpers.decryptAESCryptoJS,
    decryptAESGCM: helpers.decryptAESGCM,
    deobfuscateJsPassword: (text) => text,
    parseDates: (values, format, locale) =>
      (values || []).filter((v) => v !== null && v !== undefined && String(v).trim()).map((v) => String(convert.parseWithPattern(v, format || source.dateFormat, locale) || Date.now())),
    evaluateJavascriptViaWebview: unsupported('evaluateJavascriptViaWebview'),
    createHlsProxyUrl: async (url) => url,
    parseEpub: unsupported('parseEpub'),
    parseEpubChapter: unsupported('parseEpubChapter'),
  };

  const extension = isDart(meta)
    ? dartExtension({
      code,
      source,
      store,
      scope,
      preference: (key) => new SharedPreferences().get(key),
    })
    : javascriptExtension(code, globals, source);

  const safe = (call, fallback) => {
    try {
      const value = call();
      return value === undefined || value === null ? fallback : value;
    } catch {
      return fallback;
    }
  };
  const loadDefinitions = () => {
    if (definitions === null) definitions = safe(() => extension.getSourcePreferences(), []);
    return definitions;
  };
  loadDefinitions();

  const headers = (url) => {
    const found = safe(() => extension.getHeaders(url || source.baseUrl), {});
    return typeof found === 'object' ? found : {};
  };
  const kind = ITEM_TYPES[meta.itemType ?? 0] || 'manga';
  const absolute = (url) => convert.absoluteUrl(url, source.baseUrl);

  // getDetail returns the details and the chapters together; keep it briefly for the second call.
  const details = new Map();
  const getDetail = async (url) => {
    const cached = details.get(url);
    if (cached && Date.now() - cached.at < 60000) return cached.value;
    const value = (await extension.getDetail(url)) || {};
    details.set(url, { value, at: Date.now() });
    if (details.size > 20) details.delete(details.keys().next().value);
    return value;
  };

  const listPage = (result) => {
    const list = (result && result.list) || [];
    const entries = list
      .filter((item) => item && item.link)
      .map((item) => convert.entry({ url: item.link, title: item.name, thumbnailUrl: item.imageUrl ? absolute(item.imageUrl) : null }));
    return convert.page(entries, result && result.hasNextPage);
  };

  let filterDefinitions = null;
  const filterList = () => {
    if (filterDefinitions === null) filterDefinitions = normalizeFilters(safe(() => extension.getFilterList(), []));
    return Array.isArray(filterDefinitions) ? filterDefinitions : [];
  };

  return {
    kind,
    novel: kind === 'novel',
    supportsLatest: safe(() => extension.supportsLatest, true) !== false,
    headers: headers(source.baseUrl),

    async popular(page) { return listPage(await extension.getPopular(page)); },
    async latest(page) { return listPage(await extension.getLatestUpdates(page)); },
    async search(query, page, chosen) {
      const filters = chosen && chosen.length ? applyAppFilters(filterList(), chosen) : filterList();
      return listPage(await extension.search(query, page, filters));
    },
    filters() { return filterList().map(toAppFilter); },

    async details(params) {
      const detail = await getDetail(params.url);
      return convert.entry({
        url: params.url,
        title: detail.name || params.title,
        thumbnailUrl: detail.imageUrl ? absolute(detail.imageUrl) : null,
        author: detail.author,
        artist: detail.artist,
        description: detail.description,
        genres: detail.genre || [],
        status: status(detail.status),
        initialized: true,
      });
    },
    async items(params) {
      const detail = await getDetail(params.url);
      const chapters = detail.chapters || detail.episodes || [];
      return chapters.filter((c) => c && c.url).map((c) => convert.item({
        url: c.url,
        name: c.name,
        dateUpload: convert.parseDate(c.dateUpload),
        scanlator: c.scanlator,
        filler: c.isFiller,
        previewUrl: c.thumbnailUrl,
        summary: c.description,
      }));
    },
    async pages(params) {
      const list = (await extension.getPageList(params.url)) || [];
      const seen = new Set();
      const pages = [];
      for (const page of list) {
        if (!page) continue;
        const url = typeof page === 'string' ? page.trim() : String(page.url || '').trim();
        if (!url || seen.has(url)) continue;
        seen.add(url);
        const pageHeaders = typeof page === 'object' && page.headers ? page.headers : headers(url);
        pages.push(convert.imagePage(pages.length, absolute(url), pageHeaders));
      }
      return pages;
    },
    async text(params) {
      let html = await extension.getHtmlContent(params.name || '', params.url);
      if (MProvider.prototype.cleanHtmlContent !== extension.cleanHtmlContent) {
        try { html = await extension.cleanHtmlContent(html); } catch { /* keep it as it came */ }
      }
      return String(html ?? '');
    },
    async videos(params) {
      const list = (await extension.getVideoList(params.url)) || [];
      const videos = list
        .filter((v) => v && v.url && !isTorrent(v.url) && !isTorrent(v.originalUrl))
        .map((v) => convert.video({
          url: v.url,
          quality: v.quality,
          headers: v.headers || {},
          subtitles: (v.subtitles || []).map((t) => convert.track(t.file, t.label)),
          audio: (v.audios || []).map((t) => convert.track(t.file, t.label)),
        }));
      return [convert.hoster(source.name, params.url, videos)];
    },

    preferences() {
      return loadDefinitions().map((definition) => {
        const type = preferenceType(definition);
        if (!type) return null;
        const body = definition[{ list: 'listPreference', switch: 'switchPreferenceCompat', checkbox: 'checkBoxPreference', multiSelect: 'multiSelectListPreference', text: 'editTextPreference' }[type]];
        const saved = Object.prototype.hasOwnProperty.call(store.prefs, definition.key) ? store.prefs[definition.key] : defaultValue(definition);
        return preference({
          key: definition.key,
          type,
          title: body.title,
          summary: body.summary,
          entries: body.entries,
          entryValues: body.entryValues,
          value: type === 'list' || type === 'text' ? saved : null,
          checked: type === 'switch' || type === 'checkbox' ? Boolean(saved) : undefined,
          values: type === 'multiSelect' ? saved || [] : [],
        });
      }).filter(Boolean);
    },
    setPreference(key, value) {
      const definition = loadDefinitions().find((d) => d.key === key);
      if (!definition) throw new Error(`The source has no setting ${key}.`);
      store.setPref(key, parsePreferenceValue(preferenceType(definition), value));
      return this.preferences();
    },

    webUrl(params) { return absolute(params.url); },
    imageRequest(params) {
      // Mangayomi loads page images with the source's own headers (often a Referer the image host checks).
      const request = convert.imageRequest(params.url, params.imageUrl);
      return { url: request.url, headers: { ...headers(request.url), ...request.headers } };
    },
    coverRequest(url) { return { url: absolute(url), headers: headers(url) }; },
  };
}

/** Torrent and magnet links, which Kura leaves out. */
export function isTorrent(url) {
  const text = String(url ?? '').trim().toLowerCase();
  return text.startsWith('magnet:') || /\.torrent(?:[?#]|$)/.test(text);
}

/** Sources whose videos are torrents only (torrent search sites), which Kura doesn't list. */
const TORRENT_SOURCES = /(?:^|[^a-z])(?:nyaa|animetosho|subsplease|tokyotosho|anidex|torrent)/i;

function torrentSource(item) {
  return TORRENT_SOURCES.test(String(item.name ?? '')) || TORRENT_SOURCES.test(String(item.sourceCodeUrl ?? '').split('/').slice(-2).join('/'));
}

/** Repository entries from a Mangayomi index: its JavaScript and Dart sources, without torrent ones. */
export function fromIndex(list) {
  return list
    .filter((item) => item && item.sourceCodeUrl && [0, 1].includes(Number(item.sourceCodeLanguage ?? 1)) && !torrentSource(item))
    .map((item) => {
      const itemType = item.itemType ?? (item.isManga === false ? 1 : 0);
      return {
        flavor: 'mangayomi',
        id: String(item.id),
        name: String(item.name),
        lang: convert.languageCode(item.lang),
        kind: itemType === 1 ? 'ANIME' : 'MANGA',
        novel: itemType === 2,
        nsfw: Boolean(item.isNsfw),
        version: String(item.version ?? '0'),
        iconUrl: item.iconUrl || null,
        baseUrl: item.baseUrl || null,
        codeUrl: item.sourceCodeUrl,
        manifest: { ...item, itemType },
      };
    });
}

export function isIndex(data) {
  return Array.isArray(data) && data.length > 0 && data.some((item) => item && typeof item === 'object' && 'sourceCodeUrl' in item);
}
