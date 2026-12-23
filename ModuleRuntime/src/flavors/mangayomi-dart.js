// Mangayomi's Dart sources (`sourceCodeLanguage` 0 in a Mangayomi index). They run in d4rt, a Dart
// interpreter, inside MangayomiDart.js.txt: Kura's own Dart package (ModuleRuntime/dart), built to
// JavaScript with dart2js. That script is large, so it loads into this context the first time a
// Dart source is used, through __nobu.resource.
//
// dartExtension() gives mangayomi.js an object with the same methods as a JavaScript source's
// DefaultExtension, so both kinds share one adapter.

import { native, log } from '../native.js';
import { httpRequest } from '../web/fetch.js';
import * as helpers from '../helpers.js';

/** What each loaded Dart source's helpers need, by the key it was opened with. */
const contexts = new Map();
let nextKey = 1;

const answer = (value) => JSON.stringify({ v: value === undefined ? null : value });
const failure = (error) => JSON.stringify({ e: (error && (error.message || String(error))) || 'The helper failed.' });

/** Helpers the Dart side calls and gets an answer from at once. */
const SYNC = {
  unpackJs: (_, code) => helpers.unpackJs(code),
  unpackJsAndCombine: (_, code) => helpers.unpackJsAndCombine(code),
  deobfuscateJsPassword: (_, text) => text,
  cryptoHandler: (_, text, iv, key, encrypt) => helpers.cryptoHandler(text, iv, key, encrypt),
  encryptAESCryptoJS: (_, text, passphrase) => helpers.encryptAESCryptoJS(text, passphrase),
  decryptAESCryptoJS: (_, text, passphrase) => helpers.decryptAESCryptoJS(text, passphrase),
  decryptAESGCM: (_, text, key, iv, tag) => helpers.decryptAESGCM(text, key, iv, tag),
  getPreferenceValue: (context, key) => context.preference(key),
  getPrefStringValue: (context, key, fallback) => {
    const strings = context.store.strings;
    return Object.prototype.hasOwnProperty.call(strings, key) ? strings[key] : fallback ?? null;
  },
  setPrefStringValue: (context, key, value) => {
    context.store.strings[key] = value;
    context.store.save();
    return true;
  },
  evalJs: (_, code) => runScript(code),
};

/** Helpers the Dart side waits for. */
const ASYNC = {
  async request(context, options) {
    const result = await httpRequest({ ...options, timeout: 60 }, context.scope);
    const headers = {};
    for (const [name, value] of result.headers || []) {
      headers[name] = headers[name] ? `${headers[name]}, ${value}` : value;
    }
    let bodyBase64 = result.id !== undefined ? native.body(result.id) : null;
    if (bodyBase64 === null || bodyBase64 === undefined) {
      bodyBase64 = helpers.CryptoJS.enc.Base64.stringify(helpers.CryptoJS.enc.Utf8.parse(String(result.text ?? '')));
    }
    return { status: result.status, statusText: result.statusText || '', headers, bodyBase64, url: result.url || options.url };
  },
  async evalJs(_, code) {
    return runScript(code);
  },
};

/** What a source's `evalJs` runs: a script whose last expression is the answer, as text. */
function runScript(code) {
  // eslint-disable-next-line no-new-func
  const value = (0, eval)(String(code ?? ''));
  return value === undefined || value === null ? '' : typeof value === 'string' ? value : JSON.stringify(value);
}

const host = {
  sync(key, name, argsJSON) {
    try {
      const helper = SYNC[name];
      if (!helper) throw new Error(`Dart sources have no helper ${name}.`);
      return answer(helper(contexts.get(String(key)) || {}, ...JSON.parse(argsJSON)));
    } catch (error) {
      return failure(error);
    }
  },
  async async(key, name, argsJSON) {
    try {
      const helper = ASYNC[name];
      if (!helper) throw new Error(`Dart sources have no helper ${name}.`);
      return answer(await helper(contexts.get(String(key)) || {}, ...JSON.parse(argsJSON)));
    } catch (error) {
      return failure(error);
    }
  },
  log(level, text) { log(level === 'warning' ? 'warn' : level, `Dart source: ${text}`); },
};

/** Loads the Dart runtime into this context the first time it's needed. */
function runtime() {
  if (globalThis.__mangayomiDart) return globalThis.__mangayomiDart;
  globalThis.__mangayomiDartHost = host;
  const code = typeof native.resource === 'function' ? native.resource('MangayomiDart') : null;
  if (!code) throw new Error("This build of Kura can't run Mangayomi's Dart sources.");
  // dart2js reads the page's address for Uri.base and schedules work on `self`.
  if (typeof globalThis.self === 'undefined') globalThis.self = globalThis;
  if (typeof globalThis.location === 'undefined') globalThis.location = { href: 'https://kura.invalid/' };
  // Dart's own async steps run as promise jobs, without a round trip to the app's timers.
  if (typeof globalThis.scheduleImmediate !== 'function') globalThis.scheduleImmediate = (callback) => { Promise.resolve().then(callback); };
  (0, eval)(code);
  if (!globalThis.__mangayomiDart) throw new Error("Kura's runtime for Dart sources didn't start.");
  return globalThis.__mangayomiDart;
}

function unwrap(json) {
  const result = JSON.parse(json);
  if (result.e !== undefined) throw new Error(result.e);
  return result.v;
}

/**
 * A Dart source, as an object with the methods of a JavaScript source's DefaultExtension.
 * `preference(key)` answers SharedPreferences.get for the source (its saved value or its default).
 */
export function dartExtension({ code, source, store, scope, preference }) {
  const dart = runtime();
  const key = String(nextKey++);
  contexts.set(key, { store, scope, preference });
  const number = unwrap(dart.open(String(code), JSON.stringify(source), key));
  const sync = (method, ...args) => unwrap(dart.callSync(number, method, JSON.stringify(args)));
  const later = async (method, ...args) => unwrap(await dart.call(number, method, JSON.stringify(args)));
  return {
    get supportsLatest() { return sync('supportsLatest'); },
    getHeaders() { return sync('headers'); },
    getFilterList() { return sync('getFilterList'); },
    getSourcePreferences() { return sync('getSourcePreferences'); },
    getPopular: (page) => later('getPopular', page),
    getLatestUpdates: (page) => later('getLatestUpdates', page),
    search: (query, page, filters) => later('search', query, page, filters),
    getDetail: (url) => later('getDetail', url),
    getPageList: (url) => later('getPageList', url),
    getVideoList: (url) => later('getVideoList', url),
    getHtmlContent: (name, url) => later('getHtmlContent', name, url),
    cleanHtmlContent: (html) => later('cleanHtmlContent', html),
    close() {
      dart.close(number);
      contexts.delete(key);
    },
  };
}
