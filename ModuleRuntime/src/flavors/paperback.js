// Paperback's extensions, from a Paperback repository (its `versioning.json`).
//
// Paperback 0.8 sources are one script (`<id>/source.js`) that sets `Sources`: a class per source,
// made with cheerio, that calls the `App.create...` functions and a request manager. Paperback 0.9
// extensions (`<id>/index.js`) set `source`: an object per extension that calls `Application`.
// Both are written against Paperback's published extension API (@paperback/types); the globals
// here are written for Kura from it.
//
// What the app asks for, and what answers it:
//   popular / latest   the home page sections (0.8) or discover sections (0.9): popular is the
//                      first section, latest one named for updates, if there is one
//   search             getSearchResults, with the source's tags as filters (0.8)
//   details, chapters  getMangaDetails and getChapters
//   pages              getChapterDetails; image headers come from the source's interceptor
//   preferences        the switches, choices and text fields of the source's settings (0.8)

import * as cheerio from 'cheerio';
import * as convert from '../convert.js';
import { httpRequest } from '../web/fetch.js';
import { base64ToBytes, bytesToBase64, TextDecoder, utf8Decode, utf8Encode } from '../web/encoding.js';
import { console } from '../web/globals.js';
import { native } from '../native.js';
import { ModuleStore, parsePreferenceValue, preference } from '../store.js';

// ---- Repositories ----

/** A Paperback repository's base address, from its versioning.json address or the base itself. */
export function repositoryBase(url) {
  return String(url).replace(/[?#].*$/, '').replace(/\/(versioning\.json|index\.html)$/i, '').replace(/\/+$/, '');
}

export function isIndex(data) {
  return Boolean(data && !Array.isArray(data) && Array.isArray(data.sources) && data.sources.length
    && data.sources.every((s) => s && typeof s === 'object' && 'id' in s && 'version' in s)
    && (data.buildTime !== undefined || data.builtWith !== undefined));
}

/** Whether a repository holds 0.9 extensions: built with types 1.0 or later, or listing capabilities. */
function isNewFormat(data) {
  const types = String((data.builtWith && data.builtWith.types) || '');
  if (types) return !/^0\./.test(types);
  return data.sources.some((s) => Array.isArray(s.capabilities) || Array.isArray(s.developers));
}

export function fromIndex(data, url) {
  const base = repositoryBase(url);
  const v9 = isNewFormat(data);
  return data.sources.map((source) => {
    const id = String(source.id);
    const rating = String(source.contentRating ?? '').toUpperCase();
    const folder = `${base}/${encodeURIComponent(id)}`;
    return {
      flavor: 'paperback',
      id,
      name: String(source.name || id),
      // Paperback sources rarely name their language; most without one cover several.
      lang: source.language ? convert.languageCode(source.language) : 'all',
      kind: 'MANGA',
      novel: false,
      nsfw: rating === 'ADULT',
      version: String(source.version ?? '0'),
      iconUrl: source.icon ? `${folder}/${v9 ? 'static' : 'includes'}/${source.icon}` : null,
      baseUrl: source.websiteBaseURL || null,
      codeUrl: `${folder}/${v9 ? 'index.js' : 'source.js'}`,
      manifest: { ...source, paperback: v9 ? 9 : 8 },
    };
  });
}

// ---- Shared ----

/** The four Paperback statuses as text (any case, any language Paperback sources use). */
function status(value) {
  return convert.statusFromText(String(value ?? ''));
}

function chapterTime(value) {
  if (!value) return 0;
  const time = value instanceof Date ? value.getTime() : new Date(value).getTime();
  return Number.isFinite(time) ? time : 0;
}

/** A chapter's address in Kura: the title's and the chapter's ids, which getChapterDetails needs. */
const chapterUrl = (mangaId, chapterId) => JSON.stringify([String(mangaId), String(chapterId)]);
function chapterIds(url) {
  try {
    const ids = JSON.parse(url);
    if (Array.isArray(ids) && ids.length === 2) return ids.map(String);
  } catch { /* not ours */ }
  throw new Error("This chapter's address isn't one Kura gave it.");
}

/** A request body as the app sends it: text, bytes, or an object as JSON or as a form. */
function encodeBody(body, headers) {
  if (body === undefined || body === null) return {};
  if (typeof body === 'string') return { body };
  if (body instanceof ArrayBuffer || ArrayBuffer.isView(body)) return { bodyBase64: bytesToBase64(toBytes(body)) };
  const type = Object.keys(headers).find((name) => name.toLowerCase() === 'content-type');
  if (type && /json/i.test(headers[type])) return { body: JSON.stringify(body) };
  if (!type) headers['Content-Type'] = 'application/x-www-form-urlencoded';
  return {
    body: Object.entries(body)
      .map(([name, value]) => `${encodeURIComponent(name)}=${encodeURIComponent(value === null || value === undefined ? '' : String(value))}`)
      .join('&'),
  };
}

/** Sends a request and answers its status, headers, address, text and bytes. */
async function send(request, scope, userAgent) {
  const headers = { ...(request.headers || {}) };
  if (!Object.keys(headers).some((name) => name.toLowerCase() === 'user-agent')) headers['User-Agent'] = userAgent;
  const cookies = request.cookies;
  const cookieList = Array.isArray(cookies)
    ? cookies.map((c) => `${c.name}=${c.value}`)
    : cookies && typeof cookies === 'object' ? Object.entries(cookies).map(([name, value]) => `${name}=${value}`) : [];
  if (cookieList.length) headers.Cookie = [headers.Cookie, ...cookieList].filter(Boolean).join('; ');
  const url = String(request.url) + (request.param ? String(request.param) : '');
  const options = { url, method: String(request.method || 'GET').toUpperCase(), headers, followRedirects: true, timeout: 60, ...encodeBody(request.data ?? request.body, headers) };
  const result = await httpRequest(options, scope);
  const responseHeaders = {};
  for (const [name, value] of result.headers || []) {
    responseHeaders[name] = responseHeaders[name] ? `${responseHeaders[name]}, ${value}` : value;
  }
  const raw = result.id !== undefined ? native.body(result.id) : null;
  const bytes = raw ? base64ToBytes(raw) : utf8Encode(String(result.text ?? ''));
  return { status: result.status, headers: responseHeaders, url: result.url || url, text: String(result.text ?? ''), bytes };
}

function toBytes(value) {
  if (value instanceof Uint8Array) return value;
  if (value instanceof ArrayBuffer) return new Uint8Array(value);
  if (ArrayBuffer.isView(value)) return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  if (Array.isArray(value)) return Uint8Array.from(value);
  if (value && typeof value.length === 'number') return Uint8Array.from(Array.from({ length: value.length }, (_, i) => value[i]));
  return utf8Encode(String(value ?? ''));
}

function bindings(store) {
  const state = (namespace) => ({
    async store(key, value) {
      store.storage[`${namespace}${key}`] = value === undefined ? null : value;
      store.save();
    },
    async retrieve(key) {
      const value = store.storage[`${namespace}${key}`];
      return value === null ? undefined : value;
    },
  });
  return state;
}

// ---- Paperback 0.8 ----

function makeApp08({ store, scope, userAgent }) {
  const state = bindings(store);
  const same = (info) => ({ ...info });
  const App = {
    createRequest: (info) => ({ url: info.url, method: info.method || 'GET', headers: { ...(info.headers || {}) }, data: info.data, param: info.param, cookies: info.cookies || [] }),
    createCookie: same,
    createRequestManager(info = {}) {
      const interceptor = info.interceptor;
      const timeout = info.requestTimeout;
      return {
        interceptor,
        requestsPerSecond: info.requestsPerSecond ?? 5,
        requestTimeout: timeout ?? 20000,
        cookieStore: { getAllCookies: () => [], addCookie: () => {}, removeCookie: () => {} },
        async getDefaultUserAgent() { return userAgent; },
        async schedule(request, retries = 1) {
          let sent = interceptor && interceptor.interceptRequest ? await interceptor.interceptRequest(request) : request;
          sent = sent || request;
          let lastError;
          for (let attempt = 0; attempt <= Math.max(0, Number(retries) || 0); attempt++) {
            try {
              const answer = await send(sent, scope, userAgent);
              let response = {
                data: answer.text,
                rawData: App.createRawData({ byteArray: answer.bytes }),
                status: answer.status,
                headers: answer.headers,
                request: sent,
              };
              if (interceptor && interceptor.interceptResponse) response = (await interceptor.interceptResponse(response)) || response;
              return response;
            } catch (error) {
              lastError = error;
            }
          }
          throw lastError;
        },
      };
    },
    createSourceStateManager: () => ({ ...state('state:'), keychain: state('keychain:') }),
    createSecureStateManager: () => state('keychain:'),
    createSourceManga: (info) => ({ id: info.id, mangaInfo: info.mangaInfo }),
    createMangaInfo: (info) => ({ tags: [], titles: [], ...info }),
    createChapter: (info) => ({ volume: 0, name: '', group: '', langCode: '', sortingIndex: 0, ...info }),
    createChapterDetails: same,
    createPagedResults: (info = {}) => ({ results: info.results || [], metadata: info.metadata }),
    createHomeSection: (info) => ({ items: [], ...info }),
    createPartialSourceManga: same,
    createTag: same,
    createTagSection: (info) => ({ tags: [], ...info }),
    createSearchField: same,
    createSearchRequest: (info) => ({ includedTags: [], excludedTags: [], parameters: {}, ...info }),
    createRawData: (info) => {
      const bytes = toBytes(info && info.byteArray);
      const raw = Array.from(bytes);
      Object.defineProperty(raw, 'toString', { value: () => utf8Decode(bytes), enumerable: false });
      return raw;
    },
    createByteArray: (raw) => toBytes(raw),
    createBadge: same,
    createIconText: same,
    createMangaUpdates: same,
    createMangaProgress: same,
    createTrackedMangaChapterReadAction: same,
    createSourceInterceptor: same,
    createPBImage: same,
    createPBCanvas: () => { throw new Error("Paperback's image canvas isn't supported in Kura."); },
  };
  // Settings: every DUI element is a plain object with its kind, so the settings can be read.
  for (const kind of ['Section', 'Form', 'Button', 'Header', 'InputField', 'SecureInputField', 'Label', 'Link', 'MultilineLabel', 'NavigationButton', 'OAuthButton', 'Select', 'Stepper', 'Switch']) {
    App[`createDUI${kind}`] = (info) => ({ ...info, __dui: kind });
  }
  App.createDUIBinding = (info) => ({ ...info, __dui: 'Binding' });
  App.createInputField = App.createDUIInputField;
  return App;
}

function load08({ record, code, store, scope, userAgent }) {
  const App = makeApp08({ store, scope, userAgent });
  // Bundles set `Sources` on `this`, or on module.exports (browserify's and esbuild's wrappers).
  const holder = {};
  const module = { exports: {} };
  const factory = new Function('App', 'console', 'cheerio', 'module', 'exports', 'window', 'global', 'self',
    `${code}\n;return typeof _Sources !== 'undefined' ? _Sources : undefined;`);
  const declared = factory.call(holder, App, console, cheerio, module, module.exports, undefined, undefined, holder);
  const exported = module.exports && (module.exports.Sources || (Object.keys(module.exports).length ? module.exports : null));
  const Sources = declared || holder.Sources || exported;
  if (!Sources) throw new Error('The extension has no Sources.');
  let Source = Sources[record.id];
  if (typeof Source !== 'function') {
    Source = Object.values(Sources).find((value) => typeof value === 'function' && value.prototype && typeof value.prototype.getMangaDetails === 'function');
  }
  if (!Source) throw new Error(`The extension has no source called ${record.id}.`);
  const source = new Source(cheerio);
  const info = Sources[`${record.id}Info`] || {};
  return { source, info };
}

function adapter08({ record, source, info, store }) {
  const requestManager = source.requestManager;
  const interceptor = requestManager && requestManager.interceptor;
  const homeSections = async () => {
    if (typeof source.getHomePageSections !== 'function') return [];
    const sections = new Map();
    await source.getHomePageSections((section) => {
      if (section && section.id !== undefined) sections.set(String(section.id), section);
    });
    return [...sections.values()];
  };
  const latestSection = (sections) => sections.find((s) => /latest|update|recent|new/i.test(`${s.id} ${s.title}`));

  // Each section's paging data, by page, so page N continues where page N-1 stopped.
  const paging = new Map();
  const sectionPage = async (choose, page) => {
    const sections = await homeSections();
    const section = choose(sections);
    if (!section) return convert.page([], false);
    if (page <= 1 || typeof source.getViewMoreItems !== 'function') {
      const items = section.items || [];
      paging.set(`${section.id}:2`, null);
      return listPage({ results: items }, section.containsMoreItems && typeof source.getViewMoreItems === 'function');
    }
    let metadata = paging.get(`${section.id}:${page}`);
    if (metadata === undefined) {
      // Walk from the start: the source's paging data isn't kept between launches.
      metadata = null;
      for (let p = 2; p < page; p++) {
        const result = await source.getViewMoreItems(String(section.id), metadata);
        metadata = result && result.metadata;
        if (!metadata) return convert.page([], false);
      }
    }
    const result = await source.getViewMoreItems(String(section.id), metadata);
    paging.set(`${section.id}:${page + 1}`, result && result.metadata);
    return listPage(result, Boolean(result && result.metadata));
  };

  const searchPaging = new Map();
  const listPage = (result, hasNext) => {
    const entries = ((result && result.results) || [])
      .filter((item) => item && (item.mangaId ?? item.id) !== undefined)
      .map((item) => convert.entry({ url: String(item.mangaId ?? item.id), title: item.title, thumbnailUrl: item.image || null }));
    return convert.page(entries, hasNext);
  };

  let tagSections = null;
  const tags = async () => {
    if (tagSections === null) {
      try {
        tagSections = (typeof source.getSearchTags === 'function' ? await source.getSearchTags() : typeof source.getTags === 'function' ? await source.getTags() : []) || [];
      } catch {
        tagSections = [];
      }
    }
    return tagSections;
  };
  let exclusion = null;
  const supportsExclusion = async () => {
    if (exclusion === null) {
      try { exclusion = typeof source.supportsTagExclusion === 'function' ? Boolean(await source.supportsTagExclusion()) : false; } catch { exclusion = false; }
    }
    return exclusion;
  };

  const imageHeaders = async (url) => {
    if (!interceptor || typeof interceptor.interceptRequest !== 'function') return {};
    try {
      const request = await interceptor.interceptRequest({ url, method: 'GET', headers: {}, cookies: [] });
      return { ...((request && request.headers) || {}) };
    } catch {
      return {};
    }
  };

  // Settings: the switches, choices and text fields of the source's menu, by their binding.
  let settingRows = null;
  const settings = async () => {
    if (settingRows !== null) return settingRows;
    settingRows = [];
    if (typeof source.getSourceMenu !== 'function') return settingRows;
    const visit = async (node, depth) => {
      if (!node || depth > 4) return;
      if (Array.isArray(node)) { for (const child of node) await visit(child, depth); return; }
      if (typeof node !== 'object') return;
      if (node.__dui === 'Section') {
        await visit(typeof node.rows === 'function' ? await node.rows() : node.rows, depth);
      } else if (node.__dui === 'NavigationButton') {
        await visit(node.form, depth + 1);
      } else if (node.__dui === 'Form') {
        await visit(typeof node.sections === 'function' ? await node.sections() : node.sections, depth);
      } else if (['Switch', 'Select', 'InputField', 'Stepper'].includes(node.__dui) && node.value && node.value.__dui === 'Binding') {
        settingRows.push(node);
      }
    };
    try { await visit(await source.getSourceMenu(), 0); } catch (error) { console.warn(`${record.name}: its settings couldn't be read: ${error && error.message}`); }
    return settingRows;
  };
  const rowKey = (row, index) => String(row.id || `${row.__dui}-${index}`);

  return {
    kind: 'MANGA',
    novel: false,
    supportsLatest: true,
    searchOnly: typeof source.getHomePageSections !== 'function',
    headers: {},

    popular(page) { return sectionPage((sections) => sections.find((s) => s.containsMoreItems && (s.items || []).length) || sections[0], page); },
    latest(page) { return sectionPage((sections) => latestSection(sections), page); },
    async search(query, page, chosen) {
      const included = [];
      const excluded = [];
      const sections = await tags();
      (chosen || []).forEach((group, i) => {
        const section = sections[i];
        if (!section || !group) return;
        (group.children || []).forEach((child, j) => {
          const tag = (section.tags || [])[j];
          if (!tag) return;
          if (child.type === 'tristate' ? child.index === 1 : child.checked) included.push(tag);
          if (child.type === 'tristate' && child.index === 2) excluded.push(tag);
        });
      });
      const request = { title: query, includedTags: included, excludedTags: excluded, includeOperator: 'AND', excludeOperator: 'OR', parameters: {} };
      const key = JSON.stringify([query, included.map((t) => t.id), excluded.map((t) => t.id)]);
      let metadata = page <= 1 ? undefined : searchPaging.get(`${key}:${page}`);
      if (page > 1 && metadata === undefined) {
        metadata = undefined;
        for (let p = 1; p < page; p++) {
          const result = await source.getSearchResults(request, metadata);
          metadata = result && result.metadata;
          if (!metadata) return convert.page([], false);
        }
      }
      const result = await source.getSearchResults(request, metadata);
      searchPaging.set(`${key}:${page + 1}`, result && result.metadata);
      if (searchPaging.size > 200) searchPaging.delete(searchPaging.keys().next().value);
      return listPage(result, Boolean(result && result.metadata));
    },
    async filters() {
      const exclude = await supportsExclusion();
      return (await tags()).map((section) => ({
        type: 'group',
        name: String(section.label ?? section.id ?? ''),
        values: [],
        children: (section.tags || []).map((tag) => exclude
          ? { type: 'tristate', name: String(tag.label ?? tag.id), values: [], index: 0, children: [] }
          : { type: 'checkbox', name: String(tag.label ?? tag.id), values: [], checked: false, children: [] }),
      }));
    },

    async details(params) {
      const manga = await source.getMangaDetails(String(params.url));
      const infoBlock = (manga && (manga.mangaInfo || manga)) || {};
      const genres = [];
      for (const section of infoBlock.tags || []) for (const tag of section.tags || []) genres.push(tag.label ?? tag.id);
      return convert.entry({
        url: params.url,
        title: (infoBlock.titles || [])[0] || params.title,
        thumbnailUrl: infoBlock.image || null,
        author: infoBlock.author,
        artist: infoBlock.artist,
        description: infoBlock.desc,
        genres,
        status: status(infoBlock.status),
        initialized: true,
      });
    },
    async items(params) {
      const mangaId = String(params.url);
      const chapters = (await source.getChapters(mangaId)) || [];
      const list = chapters.filter((c) => c && c.id !== undefined).map((c) => ({
        chapter: c,
        item: convert.item({
          url: chapterUrl(mangaId, c.id),
          name: [c.volume ? `Vol. ${c.volume}` : '', c.chapNum !== undefined && c.chapNum !== null && c.chapNum >= 0 ? `Ch. ${c.chapNum}` : '', c.name || ''].filter(Boolean).join(' ').trim(),
          number: c.chapNum,
          dateUpload: chapterTime(c.time),
          scanlator: c.group,
        }),
      }));
      // Paperback orders chapters by sortingIndex when sources give one (higher is newer).
      if (list.some((x) => Number.isFinite(x.chapter.sortingIndex) && x.chapter.sortingIndex !== 0)) {
        list.sort((a, b) => (b.chapter.sortingIndex ?? 0) - (a.chapter.sortingIndex ?? 0));
        return list.map((x) => x.item);
      }
      return convert.newestFirst(list.map((x) => x.item));
    },
    async pages(params) {
      const [mangaId, chapterId] = chapterIds(params.url);
      const details = await source.getChapterDetails(mangaId, chapterId);
      const pages = [];
      for (const url of (details && details.pages) || []) {
        if (!url) continue;
        pages.push(convert.imagePage(pages.length, String(url), await imageHeaders(String(url))));
      }
      return pages;
    },

    async preferences() {
      const rows = await settings();
      const out = [];
      for (const [i, row] of rows.entries()) {
        const value = await row.value.get();
        const key = rowKey(row, i);
        if (row.__dui === 'Switch') {
          out.push(preference({ key, type: 'switch', title: row.label, checked: Boolean(value) }));
        } else if (row.__dui === 'Select') {
          const options = (typeof row.options === 'function' ? await row.options() : row.options) || [];
          const labels = [];
          for (const option of options) labels.push(typeof row.labelResolver === 'function' ? String(await row.labelResolver(option)) : String(option));
          const selected = Array.isArray(value) ? value.map(String) : [];
          if (row.allowsMultiselect) {
            out.push(preference({ key, type: 'multiSelect', title: row.label, entries: labels, entryValues: options.map(String), values: selected }));
          } else {
            out.push(preference({ key, type: 'list', title: row.label, entries: labels, entryValues: options.map(String), value: selected[0] ?? null }));
          }
        } else {
          out.push(preference({ key, type: 'text', title: row.label, value: value === undefined || value === null ? '' : String(value) }));
        }
      }
      return out;
    },
    async setPreference(key, value) {
      const rows = await settings();
      const index = rows.findIndex((row, i) => rowKey(row, i) === key);
      if (index < 0) throw new Error(`The source has no setting ${key}.`);
      const row = rows[index];
      if (row.__dui === 'Switch') await row.value.set(parsePreferenceValue('switch', value));
      else if (row.__dui === 'Select') {
        const parsed = row.allowsMultiselect ? parsePreferenceValue('multiSelect', value) : [String(value)];
        await row.value.set(parsed);
      } else if (row.__dui === 'Stepper') await row.value.set(Number(value) || 0);
      else await row.value.set(String(value ?? ''));
      settingRows = null;
      return this.preferences();
    },

    webUrl(params) {
      const ids = (() => { try { return chapterIds(params.url); } catch { return [String(params.url)]; } })();
      if (typeof source.getMangaShareUrl === 'function') {
        try { return source.getMangaShareUrl(ids[0]); } catch { /* fall through */ }
      }
      return info.websiteBaseURL || record.baseUrl || '';
    },
    async imageRequest(params) {
      const url = params.imageUrl || params.url;
      return { url, headers: await imageHeaders(url) };
    },
    async coverRequest(url) { return { url, headers: await imageHeaders(url) }; },
  };
}

// ---- Paperback 0.9 ----

function makeApplication({ store, scope, userAgent }) {
  const selectors = new Map();
  const interceptors = new Map();
  const sections = new Map();
  const resolve = (id) => {
    if (typeof id === 'function') return id;
    const found = selectors.get(String(id));
    if (!found) throw new Error(`The extension has no function ${id}.`);
    return found;
  };
  const decoder = (label) => (buffer) => {
    try { return new TextDecoder(label).decode(toBytes(buffer)); } catch { return utf8Decode(toBytes(buffer)); }
  };
  const Application = {
    isResourceLimited: false,
    filterAdultTitles: false,
    filterMatureTitles: false,
    decodeHTMLEntities: (text) => cheerio.load(`<p>${String(text ?? '')}</p>`)('p').text(),
    sleep: (seconds) => new Promise((done) => setTimeout(done, Math.max(0, Number(seconds) || 0) * 1000)),
    registerDiscoverSection: (section, selector) => sections.set(String(section.id), { section, selector }),
    unregisterDiscoverSection: (id) => sections.delete(String(id)),
    registeredDiscoverSections: () => [...sections.values()].map((s) => s.section),
    invalidateDiscoverSections: () => {},
    registerInterceptor: (id, request, response) => interceptors.set(String(id), { request: resolve(request), response: resolve(response) }),
    unregisterInterceptor: (id) => interceptors.delete(String(id)),
    setRedirectHandler: () => {},
    getDefaultUserAgent: async () => userAgent,
    async scheduleRequest(request) {
      let sent = { ...request, headers: { ...(request.headers || {}) } };
      for (const { request: intercept } of interceptors.values()) sent = (await intercept(sent)) || sent;
      const answer = await send({ url: sent.url, method: sent.method, headers: sent.headers, data: sent.body, cookies: sent.cookies }, scope, userAgent);
      const response = { url: answer.url, headers: answer.headers, status: answer.status, mimeType: answer.headers['content-type'], cookies: [] };
      let data = answer.bytes.buffer.slice(answer.bytes.byteOffset, answer.bytes.byteOffset + answer.bytes.byteLength);
      for (const { response: intercept } of interceptors.values()) data = (await intercept(sent, response, data)) || data;
      return [response, data];
    },
    arrayBufferToUTF8String: (buffer) => utf8Decode(toBytes(buffer)),
    arrayBufferToASCIIString: decoder('ascii'),
    arrayBufferToUTF16String: decoder('utf-16le'),
    base64Encode: (value) => (typeof value === 'string' ? bytesToBase64(utf8Encode(value)) : utf8Encode(bytesToBase64(toBytes(value))).buffer),
    base64Decode: (value) => (typeof value === 'string' ? utf8Decode(base64ToBytes(value)) : base64ToBytes(utf8Decode(toBytes(value))).buffer),
    crypto_md5Hash: () => { throw new Error("Paperback's md5 helper isn't supported in Kura."); },
    getState: (key) => store.storage[`state:${key}`] ?? undefined,
    setState: (value, key) => { store.storage[`state:${key}`] = value === undefined ? null : value; store.save(); },
    getSecureState: (key) => store.storage[`keychain:${key}`] ?? undefined,
    setSecureState: (value, key) => { store.storage[`keychain:${key}`] = value === undefined ? null : value; store.save(); },
    resetAllState: () => { store.storage = {}; store.save(); },
    executeInWebView: async () => { throw new Error("Paperback's web view helper isn't supported in Kura."); },
    formDidChange: () => {},
    SelectorRegistry: {
      registerSelector: (id, obj, key) => selectors.set(String(id), (...args) => obj[key](...args)),
      unregisterSelector: (id) => selectors.delete(String(id)),
      selector: resolve,
    },
    Selector: (obj, key) => (...args) => obj[key](...args),
  };
  return { Application, interceptors, sections };
}

function load09({ record, code, store, scope, userAgent }) {
  const { Application, interceptors, sections } = makeApplication({ store, scope, userAgent });
  const previous = globalThis.Application;
  globalThis.Application = Application;
  try {
    const factory = new Function('Application', 'console', `${code}\n;return typeof source !== 'undefined' ? source : null;`);
    const exported = factory(Application, console);
    const extension = exported && (exported[record.id] || Object.values(exported).find((v) => v && typeof v.getMangaDetails === 'function'));
    if (!extension) throw new Error(`The extension has no ${record.id}.`);
    return { extension, Application, interceptors, sections };
  } finally {
    if (previous === undefined) delete globalThis.Application;
    else globalThis.Application = previous;
  }
}

function adapter09({ record, extension, Application, interceptors, sections }) {
  let started = null;
  // Paperback calls `Application` while an extension runs: put this one's in place for each call.
  const run = async (body) => {
    globalThis.Application = Application;
    if (!started) started = Promise.resolve(typeof extension.initialise === 'function' ? extension.initialise() : undefined);
    await started;
    globalThis.Application = Application;
    return body();
  };
  const discover = async () => {
    const list = typeof extension.getDiscoverSections === 'function' ? (await extension.getDiscoverSections()) || [] : [];
    return list.concat([...sections.values()].map((s) => s.section).filter((s) => !list.some((l) => l.id === s.id)));
  };
  const paging = new Map();
  const items = (result) => ((result && result.items) || []).filter((item) => item && item.mangaId !== undefined);
  const listPage = (result) => convert.page(items(result).map((item) => convert.entry({ url: String(item.mangaId), title: item.title, thumbnailUrl: item.imageUrl || null })), Boolean(result && result.metadata));
  const sectionItems = async (section, metadata) => {
    const registered = sections.get(String(section.id));
    if (registered && registered.selector) return Application.SelectorRegistry.selector(registered.selector)(section, metadata);
    return extension.getDiscoverSectionItems(section, metadata);
  };
  const sectionPage = (choose) => async (page) => run(async () => {
    const section = choose((await discover()).filter((s) => s && s.type !== 'genres'));
    if (!section) return convert.page([], false);
    let metadata = page <= 1 ? undefined : paging.get(`${section.id}:${page}`);
    if (page > 1 && metadata === undefined) {
      for (let p = 1; p < page; p++) {
        const result = await sectionItems(section, metadata);
        metadata = result && result.metadata;
        if (!metadata) return convert.page([], false);
      }
    }
    const result = await sectionItems(section, metadata);
    paging.set(`${section.id}:${page + 1}`, result && result.metadata);
    return listPage(result);
  });
  const searchPaging = new Map();
  const mangaCache = new Map();
  const sourceManga = async (mangaId) => {
    const cached = mangaCache.get(mangaId);
    if (cached && Date.now() - cached.at < 60000) return cached.value;
    const value = await extension.getMangaDetails(mangaId);
    mangaCache.set(mangaId, { value, at: Date.now() });
    if (mangaCache.size > 20) mangaCache.delete(mangaCache.keys().next().value);
    return value;
  };
  const imageHeaders = async (url) => {
    let request = { url, method: 'GET', headers: {} };
    for (const { request: intercept } of interceptors.values()) {
      try { request = (await intercept(request)) || request; } catch { /* keep it */ }
    }
    return { ...(request.headers || {}) };
  };
  const chapterCache = new Map();

  return {
    kind: 'MANGA',
    novel: false,
    supportsLatest: true,
    searchOnly: typeof extension.getDiscoverSections !== 'function',
    headers: {},

    popular: sectionPage((list) => list.find((s) => /popular|trending|featured/i.test(`${s.id} ${s.title}`)) || list[0]),
    latest: sectionPage((list) => list.find((s) => /latest|update|recent|new/i.test(`${s.id} ${s.title}`))),
    search: (query, page) => run(async () => {
      if (typeof extension.getSearchResults !== 'function') return convert.page([], false);
      let metadata = page <= 1 ? undefined : searchPaging.get(`${query}:${page}`);
      if (page > 1 && metadata === undefined) {
        for (let p = 1; p < page; p++) {
          const result = await extension.getSearchResults({ title: query }, metadata, undefined);
          metadata = result && result.metadata;
          if (!metadata) return convert.page([], false);
        }
      }
      const result = await extension.getSearchResults({ title: query }, metadata, undefined);
      searchPaging.set(`${query}:${page + 1}`, result && result.metadata);
      return listPage(result);
    }),
    filters: async () => [],

    details: (params) => run(async () => {
      const manga = await sourceManga(String(params.url));
      const info = (manga && manga.mangaInfo) || {};
      const genres = [];
      for (const group of info.tagGroups || []) for (const tag of group.tags || []) genres.push(tag.title ?? tag.label ?? tag.id);
      return convert.entry({
        url: params.url,
        title: info.primaryTitle || params.title,
        thumbnailUrl: info.thumbnailUrl || null,
        author: info.author,
        artist: info.artist,
        description: info.synopsis,
        genres,
        status: status(info.status),
        initialized: true,
      });
    }),
    items: (params) => run(async () => {
      const mangaId = String(params.url);
      const manga = await sourceManga(mangaId);
      const chapters = (await extension.getChapters(manga)) || [];
      const list = chapters.filter((c) => c && c.chapterId !== undefined).map((c) => {
        chapterCache.set(chapterUrl(mangaId, c.chapterId), c);
        return {
          chapter: c,
          item: convert.item({
            url: chapterUrl(mangaId, c.chapterId),
            name: [c.volume ? `Vol. ${c.volume}` : '', c.chapNum !== undefined && c.chapNum >= 0 ? `Ch. ${c.chapNum}` : '', c.title || ''].filter(Boolean).join(' ').trim(),
            number: c.chapNum,
            dateUpload: chapterTime(c.publishDate || c.creationDate),
            scanlator: c.version,
          }),
        };
      });
      if (list.some((x) => Number.isFinite(x.chapter.sortingIndex) && x.chapter.sortingIndex !== 0)) {
        list.sort((a, b) => (b.chapter.sortingIndex ?? 0) - (a.chapter.sortingIndex ?? 0));
        return list.map((x) => x.item);
      }
      return convert.newestFirst(list.map((x) => x.item));
    }),
    pages: (params) => run(async () => {
      const [mangaId, chapterId] = chapterIds(params.url);
      let chapter = chapterCache.get(params.url);
      if (!chapter) chapter = { chapterId, sourceManga: await sourceManga(mangaId), langCode: '', chapNum: -1 };
      const details = await extension.getChapterDetails(chapter);
      if (details && details.type && details.type !== 'images') throw new Error("This chapter isn't made of images.");
      const pages = [];
      for (const url of (details && details.pages) || []) {
        if (url) pages.push(convert.imagePage(pages.length, String(url), await imageHeaders(String(url))));
      }
      return pages;
    }),
    text: (params) => run(async () => {
      const [mangaId, chapterId] = chapterIds(params.url);
      const chapter = chapterCache.get(params.url) || { chapterId, sourceManga: await sourceManga(mangaId), langCode: '', chapNum: -1 };
      const details = await extension.getChapterDetails(chapter);
      if (!details || details.type !== 'html') throw new Error("This chapter isn't text.");
      return String(details.html ?? '');
    }),

    preferences: async () => [],
    setPreference() { throw new Error("This extension's settings can't be changed in Kura yet."); },
    webUrl: (params) => run(async () => {
      let mangaId = String(params.url);
      try { [mangaId] = chapterIds(params.url); } catch { /* a title */ }
      try {
        const manga = await sourceManga(mangaId);
        if (manga && manga.mangaInfo && manga.mangaInfo.shareUrl) return manga.mangaInfo.shareUrl;
      } catch { /* fall through */ }
      return record.baseUrl || '';
    }),
    async imageRequest(params) {
      const url = params.imageUrl || params.url;
      return { url, headers: await imageHeaders(url) };
    },
    async coverRequest(url) { return { url, headers: await imageHeaders(url) }; },
  };
}

// ---- The module ----

export function load({ record, code, storePath, scope, userAgent }) {
  const store = new ModuleStore(storePath);
  const agent = userAgent || 'Mozilla/5.0';
  if ((record.manifest && record.manifest.paperback) === 9) {
    return adapter09({ record, ...load09({ record, code, store, scope, userAgent: agent }) });
  }
  return adapter08({ record, store, ...load08({ record, code, store, scope, userAgent: agent }) });
}
