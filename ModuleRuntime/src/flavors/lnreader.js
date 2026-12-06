// LNReader plugins: TypeScript compiled to CommonJS, `exports.default = new Plugin()` with
// popularNovels, searchNovels, parseNovel, parsePage, parseChapter and resolveUrl. They `require`
// a small set of libraries (fetch, storage, filters, statuses, errors, AES, cheerio, dayjs,
// htmlparser2), which this file provides.

import * as cheerio from 'cheerio';
import * as htmlparser2 from 'htmlparser2';
import dayjs from 'dayjs';
import * as convert from '../convert.js';
import { gcm } from '../helpers.js';
import { Headers, makeFetch } from '../web/fetch.js';
import { Buffer, TextDecoder } from '../web/encoding.js';
import { ModuleStore, parsePreferenceValue, preference } from '../store.js';

const NovelStatus = {
  Unknown: 'Unknown',
  Ongoing: 'Ongoing',
  Completed: 'Completed',
  Licensed: 'Licensed',
  PublishingFinished: 'Publishing Finished',
  Cancelled: 'Cancelled',
  OnHiatus: 'On Hiatus',
  STUB: 'STUB',
  Inactive: 'Inactive',
};

const PluginError = {
  Captcha: 'Captcha error, please open in webview',
  Cloudflare: 'Cloudflare is blocking requests. Try again later.',
  RateLimited: 'Too many requests (429). Please try again later.',
  NotFound: 'Content not found (404), it may have been removed from this source.',
  NovelNotFound: 'Novel not found (404), it may have been removed from this source.',
  ChapterNotFound: 'Chapter not found (404), it may have been removed from this source.',
  AuthRequired: 'Authentication required. Please log in via WebView.',
  EmptyContent: 'No readable content was found.',
  InvalidResponse: 'Invalid response from source.',
  NetworkError: 'Could not reach site, please try to open in webview.',
};

const FilterTypes = {
  TextInput: 'Text',
  Picker: 'Picker',
  CheckboxGroup: 'Checkbox',
  Switch: 'Switch',
  ExcludableCheckboxGroup: 'XCheckbox',
  MultiText: 'MultiText',
};

const STATUS_CODES = { 401: PluginError.AuthRequired, 403: PluginError.Cloudflare, 404: PluginError.NotFound, 429: PluginError.RateLimited, 503: PluginError.Cloudflare };
const CHALLENGE_TITLES = ['bot verification', 'you are being redirected...', 'un instant...', 'one moment...', 'just a moment...', 'redirecting...', 'attention required! | cloudflare'];

function createPluginError(code, options = {}) {
  const error = new Error(options.message || code);
  error.name = 'PluginError';
  error.code = code;
  if (options.status !== undefined) error.status = options.status;
  if (options.url) error.url = options.url;
  return error;
}

function hostBase(url) {
  const match = /^https?:\/\/([^/?#]+)/i.exec(String(url || ''));
  const parts = (match ? match[1] : '').toLowerCase().replace(/^www\./, '').split('.');
  if (parts.length > 1) parts.pop();
  return parts.join('.');
}

function isChallengeHtml(html, requestUrl, responseUrl) {
  if (requestUrl && responseUrl && hostBase(requestUrl) && hostBase(responseUrl) && hostBase(requestUrl) !== hostBase(responseUrl)) return true;
  const title = (/<title[^>]*>([^<]*)<\/title>/i.exec(String(html || '')) || [])[1];
  const lower = title ? title.trim().toLowerCase() : '';
  return Boolean(lower) && (CHALLENGE_TITLES.includes(lower) || /\bcloudflare\b/i.test(lower));
}

const pluginErrorLibrary = {
  PluginError,
  createPluginError,
  httpError(status, message, url) {
    const code = STATUS_CODES[status] || PluginError.NetworkError;
    const fallback = code === PluginError.NetworkError && status ? `Could not reach site (${status}), please try to open in webview.` : code;
    return createPluginError(code, { status, message: message || fallback, url });
  },
  checkResponse(response, options = {}) {
    if (response.ok || (options.search && response.status === 404)) return response;
    if (response.status === 404 && options.notFoundCode) {
      throw createPluginError(options.notFoundCode, { status: response.status, message: options.message, url: response.url || undefined });
    }
    throw pluginErrorLibrary.httpError(response.status, options.message, response.url || undefined);
  },
  isChallengeHtml,
  assertNoChallenge(html, requestUrl, responseUrl, message) {
    if (isChallengeHtml(html, requestUrl, responseUrl)) {
      throw createPluginError(PluginError.Captcha, { status: 403, message, url: responseUrl || requestUrl });
    }
  },
  isPluginError(error) {
    return error instanceof Error && Object.values(PluginError).includes(error.code);
  },
};

function isUrlAbsolute(url) {
  if (!url) return false;
  if (url.indexOf('//') === 0) return true;
  if (url.indexOf('://') === -1 || url.indexOf('.') === -1 || url.indexOf('/') === -1) return false;
  if (url.indexOf(':') > url.indexOf('/')) return false;
  return url.indexOf('://') < url.indexOf('.');
}

/** LNReader's storage: values with an optional expiry, kept in the module's store. */
class PluginStorage {
  constructor(store) { this._store = store; }
  set(key, value, expires) {
    this._store.storage[key] = { created: new Date().toISOString(), value, expires: expires instanceof Date ? expires.getTime() : expires };
    this._store.save();
  }
  get(key, raw) {
    const item = this._store.storage[key];
    if (item && item.expires && Date.now() > item.expires) {
      this.delete(key);
      return undefined;
    }
    return raw ? item : item?.value;
  }
  getAllKeys() { return Object.keys(this._store.storage); }
  delete(key) {
    delete this._store.storage[key];
    this._store.save();
  }
  clearAll() {
    this._store.storage = {};
    this._store.save();
  }
}

// ---- Filters ----

function toAppFilters(filters) {
  return Object.entries(filters || {}).map(([key, filter]) => {
    const name = String(filter.label ?? key);
    const options = filter.options || [];
    switch (filter.type) {
      case FilterTypes.Picker:
        return {
          type: 'select', name, values: options.map((o) => String(o.label)),
          index: Math.max(0, options.findIndex((o) => o.value === filter.value)), children: [],
        };
      case FilterTypes.Switch:
        return { type: 'checkbox', name, values: [], checked: Boolean(filter.value), children: [] };
      case FilterTypes.CheckboxGroup: {
        const chosen = filter.value || [];
        return {
          type: 'group', name, values: [],
          children: options.map((o) => ({ type: 'checkbox', name: String(o.label), values: [], checked: chosen.includes(o.value), children: [] })),
        };
      }
      case FilterTypes.ExcludableCheckboxGroup: {
        const included = filter.value?.include || [];
        const excluded = filter.value?.exclude || [];
        return {
          type: 'group', name, values: [],
          children: options.map((o) => ({
            type: 'tristate', name: String(o.label), values: [],
            index: included.includes(o.value) ? 1 : excluded.includes(o.value) ? 2 : 0, children: [],
          })),
        };
      }
      case FilterTypes.MultiText:
        return { type: 'text', name, values: [], text: (filter.value || []).join(', '), children: [] };
      default:
        return { type: 'text', name, values: [], text: String(filter.value ?? ''), children: [] };
    }
  });
}

/** The values popularNovels takes: `{key: {type, value}}`, from the app's choices or the defaults. */
function filterValues(filters, chosen) {
  const out = {};
  Object.entries(filters || {}).forEach(([key, filter], i) => {
    const app = chosen ? chosen[i] : null;
    const options = filter.options || [];
    let value = filter.value;
    if (app) {
      switch (filter.type) {
        case FilterTypes.Picker: value = options[app.index ?? 0]?.value ?? filter.value; break;
        case FilterTypes.Switch: value = Boolean(app.checked); break;
        case FilterTypes.CheckboxGroup:
          value = options.filter((o, j) => app.children?.[j]?.checked).map((o) => o.value);
          break;
        case FilterTypes.ExcludableCheckboxGroup:
          value = {
            include: options.filter((o, j) => app.children?.[j]?.index === 1).map((o) => o.value),
            exclude: options.filter((o, j) => app.children?.[j]?.index === 2).map((o) => o.value),
          };
          break;
        case FilterTypes.MultiText:
          value = String(app.text || '').split(',').map((part) => part.trim()).filter(Boolean);
          break;
        default: value = String(app.text ?? '');
      }
    }
    out[key] = { type: filter.type, value };
  });
  return out;
}

// ---- The module ----

export function load({ record, code, storePath, scope, userAgent }) {
  const store = new ModuleStore(storePath);
  const storage = new PluginStorage(store);
  const fetch = makeFetch(scope);

  const defaults = () => ({
    Connection: 'keep-alive',
    Accept: '*/*',
    'Accept-Language': '*',
    'Sec-Fetch-Mode': 'cors',
    'User-Agent': userAgent || 'Mozilla/5.0',
  });
  const withDefaults = (init = {}) => {
    const out = { ...(init || {}) };
    if (out.headers instanceof Headers) {
      for (const [name, value] of Object.entries(defaults())) if (!out.headers.get(name)) out.headers.set(name, value);
    } else {
      out.headers = { ...defaults(), ...(out.headers || {}) };
    }
    return out;
  };
  const fetchLibrary = {
    fetchApi: (url, init) => fetch(url, withDefaults(init)),
    async fetchText(url, init, encoding) {
      try {
        const response = await fetch(url, withDefaults(init));
        if (!response.ok) return '';
        return new TextDecoder(encoding || 'utf-8').decode(await response.arrayBuffer());
      } catch {
        return '';
      }
    },
    async fetchFile(url, init) {
      try {
        const response = await fetch(url, withDefaults(init));
        if (!response.ok) return '';
        return Buffer.from(await response.arrayBuffer()).toString('base64');
      } catch {
        return '';
      }
    },
    async fetchProto() { throw new Error("This plugin needs protocol buffers, which Nobuyomi doesn't support yet."); },
    async fetchViaWebview() { return { ok: false, html: '' }; },
  };

  const browserStorage = { get: () => ({ ...(store.strings || {}) }) };
  const libraries = {
    '@libs/fetch': fetchLibrary,
    '@libs/novelStatus': { NovelStatus },
    '@libs/storage': { storage, localStorage: browserStorage, sessionStorage: browserStorage },
    '@libs/filterInputs': { FilterTypes },
    '@libs/isAbsoluteUrl': { isUrlAbsolute },
    '@libs/pluginError': pluginErrorLibrary,
    '@libs/aes': { gcm },
    '@libs/defaultCover': { defaultCover: '' },
    '@libs/utils': { isUrlAbsolute },
    cheerio,
    htmlparser2,
    dayjs,
  };
  const require = (name) => {
    const found = libraries[name] ?? libraries[String(name).replace(/^@\/lib\//, '@libs/')];
    if (found === undefined) throw new Error(`This plugin needs "${name}", which Nobuyomi doesn't have.`);
    return found;
  };

  const module = { exports: {} };
  const factory = new Function('module', 'exports', 'require', 'fetch', code);
  factory(module, module.exports, require, fetch);
  const plugin = module.exports.default || module.exports;
  if (!plugin || typeof plugin.popularNovels !== 'function') throw new Error("The plugin doesn't export a plugin object.");

  const site = String(plugin.site || record.baseUrl || '');
  const absolute = (url) => {
    if (!url) return null;
    if (String(url).startsWith('//')) return 'https:' + url;
    return convert.absoluteUrl(url, site);
  };
  const webUrl = (path, isNovel) => {
    if (typeof plugin.resolveUrl === 'function') {
      try { return plugin.resolveUrl(path, isNovel); } catch { /* the plain join below */ }
    }
    if (isUrlAbsolute(path)) return path;
    return site.replace(/\/+$/, '') + '/' + String(path).replace(/^\/+/, '');
  };
  const imageHeaders = () => ({ ...(plugin.imageRequestInit?.headers || {}) });

  // Plugins that ignore the page number repeat the same page: that ends the list.
  const lastPage = new Map();
  const listPage = (key, page, novels) => {
    const entries = (novels || []).filter((n) => n && n.path).map((n) => convert.entry({ url: n.path, title: n.name, thumbnailUrl: absolute(n.cover) }));
    const signature = entries.map((e) => e.url).join('\n');
    if (page > 1 && signature && lastPage.get(key) === signature) return convert.page([], false);
    lastPage.set(key, signature);
    return convert.page(entries, entries.length > 0);
  };

  // parseNovel gives details and chapters together; keep it briefly for the second call.
  const novels = new Map();
  const parseNovel = async (path) => {
    const cached = novels.get(path);
    if (cached && Date.now() - cached.at < 60000) return cached.value;
    const value = (await plugin.parseNovel(path)) || {};
    novels.set(path, { value, at: Date.now() });
    if (novels.size > 20) novels.delete(novels.keys().next().value);
    return value;
  };

  const settings = () => Object.entries(plugin.pluginSettings || {});

  return {
    kind: 'manga',
    novel: true,
    supportsLatest: true,
    headers: imageHeaders(),

    async popular(page) { return listPage('popular', page, await plugin.popularNovels(page, { showLatestNovels: false, filters: filterValues(plugin.filters) })); },
    async latest(page) { return listPage('latest', page, await plugin.popularNovels(page, { showLatestNovels: true, filters: filterValues(plugin.filters) })); },
    async search(query, page, chosen) {
      if (String(query || '').trim()) return listPage('search:' + query, page, await plugin.searchNovels(String(query).trim(), page));
      const values = filterValues(plugin.filters, chosen && chosen.length ? chosen : null);
      return listPage('filters:' + JSON.stringify(values), page, await plugin.popularNovels(page, { showLatestNovels: false, filters: values }));
    },
    filters() { return toAppFilters(plugin.filters); },

    async details(params) {
      const novel = await parseNovel(params.url);
      const genres = Array.isArray(novel.genres) ? novel.genres : String(novel.genres || '').split(/\s*[,;]\s*/);
      return convert.entry({
        url: params.url,
        title: novel.name || params.title,
        thumbnailUrl: absolute(novel.cover),
        author: novel.author,
        artist: novel.artist,
        description: novel.summary,
        genres,
        status: convert.statusFromText(novel.status),
        initialized: true,
      });
    },
    async items(params) {
      const novel = await parseNovel(params.url);
      let chapters = novel.chapters || [];
      const total = Number(novel.totalPages) || 0;
      if (typeof plugin.parsePage === 'function' && total > 1) {
        const pages = Array.from({ length: Math.min(total, 200) }, (_, i) => String(i + 1));
        const byPage = new Map();
        for (let start = 0; start < pages.length; start += 4) {
          const batch = pages.slice(start, start + 4);
          const results = await Promise.all(batch.map((p) => plugin.parsePage(params.url, p).catch(() => ({ chapters: [] }))));
          batch.forEach((p, i) => byPage.set(p, results[i]?.chapters || []));
        }
        const paged = pages.flatMap((p) => byPage.get(p));
        if (paged.length) chapters = paged;
      } else if (typeof plugin.parsePage === 'function' && !chapters.length) {
        chapters = (await plugin.parsePage(params.url, '1'))?.chapters || [];
      }
      const items = chapters.filter((c) => c && c.path).map((c) => convert.item({
        url: c.path,
        name: c.name,
        number: c.chapterNumber,
        dateUpload: convert.parseDate(c.releaseTime),
        scanlator: c.scanlator,
      }));
      return convert.newestFirst(items);
    },
    async text(params) { return String((await plugin.parseChapter(params.url)) ?? ''); },

    preferences() {
      return settings().map(([key, setting]) => {
        const saved = storage.get(key);
        const value = saved === undefined ? setting.value : saved;
        switch (setting.type) {
          case 'Switch': return preference({ key, type: 'switch', title: setting.label, checked: Boolean(value) });
          case 'Select': return preference({
            key, type: 'list', title: setting.label,
            entries: (setting.options || []).map((o) => o.label), entryValues: (setting.options || []).map((o) => o.value),
            value,
          });
          case 'CheckboxGroup': return preference({
            key, type: 'multiSelect', title: setting.label,
            entries: (setting.options || []).map((o) => o.label), entryValues: (setting.options || []).map((o) => o.value),
            values: Array.isArray(value) ? value : [],
          });
          default: return preference({ key, type: 'text', title: setting.label, value: value ?? '' });
        }
      });
    },
    setPreference(key, value) {
      const found = settings().find(([name]) => name === key);
      if (!found) throw new Error(`The plugin has no setting ${key}.`);
      const type = { Switch: 'switch', Select: 'list', CheckboxGroup: 'multiSelect' }[found[1].type] || 'text';
      storage.set(key, parsePreferenceValue(type, value));
      return this.preferences();
    },

    webUrl(params) { return webUrl(params.url, params.item !== 'true'); },
    imageRequest(params) { return { url: absolute(params.imageUrl || params.url), headers: imageHeaders() }; },
    coverRequest(url) { return { url: absolute(url), headers: imageHeaders() }; },
  };
}

/** Repository entries from an LNReader plugin index. */
export function fromIndex(list) {
  return list
    .filter((item) => item && item.id && item.url)
    .map((item) => ({
      flavor: 'lnreader',
      id: String(item.id),
      name: String(item.name || item.id),
      lang: convert.languageCode(item.lang),
      kind: 'MANGA',
      novel: true,
      nsfw: false,
      version: String(item.version ?? '0'),
      iconUrl: item.iconUrl || null,
      baseUrl: item.site || null,
      codeUrl: item.url,
      manifest: { id: item.id, name: item.name, site: item.site, lang: item.lang, version: item.version },
    }));
}

export function isIndex(data) {
  return Array.isArray(data) && data.length > 0 && data.every((item) => item && typeof item === 'object' && 'url' in item && 'site' in item && 'id' in item);
}
