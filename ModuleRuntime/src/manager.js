// Installed modules: reading a repository, installing and removing modules, and passing the
// app's calls (the same methods and results as the extension host's) to each module's adapter.
//
// Files, relative to the runtime's folder:
//   installed.json      the installed modules, by package name
//   code/<file>.js      each module's script
//   data/<file>.json    each module's settings and storage

import * as convert from './convert.js';
import { httpRequest } from './web/fetch.js';
import { URL } from './web/url.js';
import { readJSON, writeJSON } from './store.js';
import { native } from './native.js';
import * as mangayomi from './flavors/mangayomi.js';
import * as lnreader from './flavors/lnreader.js';
import * as sora from './flavors/sora.js';
import * as seanime from './flavors/seanime.js';
import * as paperback from './flavors/paperback.js';

export const FLAVORS = { mangayomi, lnreader, sora, seanime, paperback };
const LABELS = { mangayomi: 'Mangayomi sources', lnreader: 'Novel plugins', sora: 'Modules', seanime: 'Providers', paperback: 'Paperback extensions' };
const PREFIX = 'js:';

export class ModuleError extends Error {
  constructor(message, type, url) {
    super(message);
    this.type = type || 'ModuleException';
    if (url) this.url = url;
  }
}

const packageName = (flavor, id) => `${PREFIX}${flavor}:${id}`;
const fileName = (name) => name.replace(/[^A-Za-z0-9._-]+/g, '_');

export class Manager {
  constructor() {
    this.userAgent = 'Mozilla/5.0';
    this.installed = readJSON('installed.json', {});
    this.loaded = new Map();
    this.repos = new Map();
  }

  save() { writeJSON('installed.json', this.installed); }

  async download(url) {
    const result = await httpRequest({ url, method: 'GET', headers: { 'User-Agent': this.userAgent }, followRedirects: true, timeout: 60 });
    if (result.status < 200 || result.status >= 300) throw new ModuleError(`Couldn't download ${url} (HTTP ${result.status}).`, 'IOException', url);
    return String(result.text ?? '');
  }

  // ---- Repositories ----

  /** The modules a repository address lists, or a ModuleError when it isn't a module repository. */
  async repo(url) {
    let data = null;
    let from = url;
    let failure = null;
    try {
      ({ data, from } = await this.repoData(url));
    } catch (error) {
      failure = error;
    }
    let flavor = Object.keys(FLAVORS).find((name) => FLAVORS[name].isIndex(data));
    // A Paperback repository is often given by its folder; its list is versioning.json there.
    if (!flavor && !/\.json(?:[?#]|$)/i.test(url)) {
      try {
        ({ data, from } = await this.repoData(`${paperback.repositoryBase(url)}/versioning.json`));
        flavor = paperback.isIndex(data) ? 'paperback' : null;
      } catch { /* not one either */ }
    }
    if (!flavor && failure) throw failure;
    if (!flavor) throw new ModuleError("This address isn't a module repository.", 'NotModuleRepository', url);
    const entries = FLAVORS[flavor].fromIndex(data, from).map((entry) => ({ ...entry, repoUrl: url }));
    this.repos.set(url, entries);
    let host = url;
    try { host = new URL(url).host; } catch { /* the address as it is */ }
    const name = entries.length === 1 && !Array.isArray(data) ? entries[0].name : `${LABELS[flavor]} · ${host}`;
    return {
      baseUrl: url,
      name,
      signingKey: null,
      extensions: entries.map((entry) => this.repoExtension(entry)),
    };
  }

  /** A repository address's JSON, or null when it isn't JSON. */
  async repoData(url) {
    const text = await this.download(url);
    try {
      return { data: JSON.parse(text.replace(/^\uFEFF/, '')), from: url };
    } catch {
      return { data: null, from: url };
    }
  }

  repoExtension(entry) {
    const name = packageName(entry.flavor, entry.id);
    return {
      name: entry.name,
      packageName: name,
      kind: entry.kind,
      versionName: entry.version,
      versionCode: convert.versionCode(entry.version),
      libVersion: 0,
      nsfw: entry.nsfw,
      torrent: false,
      apkUrl: entry.codeUrl || entry.manifestUrl || entry.repoUrl,
      jarUrl: null,
      iconUrl: entry.iconUrl,
      sources: [{ id: name, name: entry.name, lang: entry.lang, baseUrl: entry.baseUrl }],
    };
  }

  // ---- Installing ----

  async install(repoUrl, name) {
    if (!this.repos.has(repoUrl)) await this.repo(repoUrl);
    const entry = (this.repos.get(repoUrl) || []).find((e) => packageName(e.flavor, e.id) === name);
    if (!entry) throw new ModuleError(`The repository no longer lists ${name}.`, 'ExtensionInstallException');
    const code = entry.code ?? (await this.download(entry.codeUrl));
    const file = fileName(name);
    const record = {
      packageName: name,
      flavor: entry.flavor,
      id: entry.id,
      name: entry.name,
      lang: entry.lang,
      kind: entry.kind,
      novel: entry.novel,
      nsfw: entry.nsfw,
      version: entry.version,
      iconUrl: entry.iconUrl,
      baseUrl: entry.baseUrl,
      manifest: entry.manifest,
      repoUrl,
      codeFile: `code/${file}.js`,
      storeFile: `data/${file}.json`,
    };
    // Load it once, so a module that can't run here fails now rather than when it's opened.
    const adapter = this.instantiate(record, code);
    record.supportsLatest = adapter.supportsLatest !== false;
    record.searchOnly = Boolean(adapter.searchOnly);
    record.headers = adapter.headers || {};
    native.write(record.codeFile, code);
    this.installed[name] = record;
    this.save();
    this.loaded.set(name, adapter);
    return this.installedExtension(record);
  }

  uninstall(name) {
    const record = this.installed[name];
    if (!record) return false;
    delete this.installed[name];
    this.loaded.delete(name);
    this.save();
    native.remove(record.codeFile);
    native.remove(record.storeFile);
    return true;
  }

  installedExtension(record) {
    return {
      packageName: record.packageName,
      name: record.name,
      kind: record.kind,
      versionName: record.version,
      versionCode: convert.versionCode(record.version),
      libVersion: 0,
      repoBaseUrl: record.repoUrl,
      nsfw: record.nsfw,
    };
  }

  list() { return Object.values(this.installed).map((record) => this.installedExtension(record)); }

  sources() {
    return Object.values(this.installed).map((record) => ({
      id: record.packageName,
      name: record.name,
      lang: record.lang,
      kind: record.kind,
      packageName: record.packageName,
      supportsLatest: record.supportsLatest !== false,
      baseUrl: record.baseUrl,
      headers: record.headers || {},
      novel: Boolean(record.novel),
      searchOnly: Boolean(record.searchOnly),
    }));
  }

  // ---- Calls ----

  instantiate(record, code) {
    const scope = { challenge: null };
    const adapter = FLAVORS[record.flavor].load({ record, code, storePath: record.storeFile, scope, userAgent: this.userAgent });
    adapter.scope = scope;
    return adapter;
  }

  adapter(name) {
    const cached = this.loaded.get(name);
    if (cached) return cached;
    const record = this.installed[name];
    if (!record) throw new ModuleError(`${name} isn't installed.`, 'SourceNotFoundException');
    const code = native.read(record.codeFile);
    if (code === null || code === undefined) throw new ModuleError(`${record.name} is missing its script. Install it again.`, 'SourceNotFoundException');
    const adapter = this.instantiate(record, code);
    this.loaded.set(name, adapter);
    return adapter;
  }

  /** Answers one of the app's calls (the extension host's method names and parameters). */
  async call(method, params) {
    switch (method) {
      case 'setUserAgent':
        this.userAgent = params.userAgent || this.userAgent;
        this.loaded.clear();
        return this.userAgent;
      case 'repo': return this.repo(params.url);
      case 'install': return this.install(params.repo, params.package);
      case 'uninstall': return this.uninstall(params.package);
      case 'installed': return this.list();
      case 'sources': return this.sources();
      default: break;
    }
    const name = params.source;
    const adapter = this.adapter(name);
    adapter.scope.challenge = null;
    try {
      const result = await this.dispatch(adapter, method, params);
      // A module that hides its errors returns nothing when a check stopped it.
      if (adapter.scope.challenge && isEmpty(method, result)) {
        throw new ModuleError('The site asks for a browser check first.', 'CloudflareChallengeException', adapter.scope.challenge);
      }
      return result;
    } catch (error) {
      if (error instanceof ModuleError) throw error;
      if (adapter.scope.challenge) {
        throw new ModuleError('The site asks for a browser check first.', 'CloudflareChallengeException', adapter.scope.challenge);
      }
      throw error;
    }
  }

  async dispatch(adapter, method, params) {
    const page = Math.max(1, parseInt(params.page, 10) || 1);
    switch (method) {
      case 'popular': return adapter.popular(page);
      case 'latest': return adapter.latest(page);
      case 'search': return adapter.search(params.query || '', page, params.filters ? JSON.parse(params.filters) : []);
      case 'filters': return adapter.filters();
      case 'details': return adapter.details(params);
      case 'chapters':
      case 'episodes': return adapter.items(params);
      case 'seasons': return [];
      case 'pages':
        if (!adapter.pages) throw new ModuleError("This source doesn't have image pages.", 'UnsupportedOperationException');
        return adapter.pages(params);
      case 'text':
        if (!adapter.text) throw new ModuleError("This source doesn't have text chapters.", 'UnsupportedOperationException');
        return adapter.text(params);
      case 'videos':
        if (!adapter.videos) throw new ModuleError("This source doesn't have videos.", 'UnsupportedOperationException');
        return adapter.videos(params);
      case 'hoster':
        if (!adapter.hoster) throw new ModuleError("This source doesn't load servers separately.", 'UnsupportedOperationException');
        return adapter.hoster(params.hoster);
      case 'webUrl': return adapter.webUrl(params);
      case 'preferences': return adapter.preferences();
      case 'setPreference': {
        const result = adapter.setPreference(params.key, params.value);
        // Some modules read their settings once, when they load.
        this.loaded.delete(params.source);
        return result;
      }
      case 'imageRequest': return adapter.imageRequest(params);
      case 'coverRequest': return adapter.coverRequest(params.url);
      default: throw new ModuleError(`Modules don't support ${method}.`, 'UnsupportedOperationException');
    }
  }
}

function isEmpty(method, result) {
  if (result === null || result === undefined || result === '') return true;
  if (Array.isArray(result)) return result.length === 0 && method !== 'filters' && method !== 'preferences' && method !== 'seasons';
  if (Array.isArray(result.entries)) return result.entries.length === 0;
  return false;
}
