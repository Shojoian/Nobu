// fetch, Headers, Request, Response, FormData, Blob and AbortController on top of the app's HTTP
// client. Every module gets its own fetch (makeFetch) so the runtime can tell which one hit a
// Cloudflare check.

import { native, nativeCall } from '../native.js';
import { URL, URLSearchParams } from './url.js';
import { base64ToBytes, bytesToBase64, DOMExceptionLike, toBytes, utf8Decode, utf8Encode } from './encoding.js';

// ---- Headers ----

export class Headers {
  constructor(init) {
    this._list = [];
    if (!init) return;
    if (init instanceof Headers) {
      this._list = init._list.map(([name, value]) => [name, value]);
    } else if (typeof init[Symbol.iterator] === 'function') {
      for (const pair of init) this.append(pair[0], pair[1]);
    } else {
      for (const name of Object.keys(init)) {
        if (init[name] !== undefined && init[name] !== null) this.append(name, init[name]);
      }
    }
  }
  append(name, value) { this._list.push([String(name).toLowerCase(), String(value)]); }
  delete(name) {
    const key = String(name).toLowerCase();
    this._list = this._list.filter(([n]) => n !== key);
  }
  get(name) {
    const key = String(name).toLowerCase();
    const values = this._list.filter(([n]) => n === key).map(([, v]) => v);
    return values.length ? values.join(', ') : null;
  }
  getSetCookie() { return this._list.filter(([n]) => n === 'set-cookie').map(([, v]) => v); }
  has(name) { return this._list.some(([n]) => n === String(name).toLowerCase()); }
  set(name, value) {
    this.delete(name);
    this.append(name, value);
  }
  forEach(callback, thisArg) {
    for (const [name, value] of this.entries()) callback.call(thisArg, value, name, this);
  }
  *entries() {
    const names = [...new Set(this._list.map(([n]) => n))].sort();
    for (const name of names) yield [name, this.get(name)];
  }
  *keys() { for (const [name] of this.entries()) yield name; }
  *values() { for (const [, value] of this.entries()) yield value; }
  [Symbol.iterator]() { return this.entries(); }
  /** The headers as a plain object, for the app. */
  toObject() {
    const out = {};
    for (const [name, value] of this.entries()) out[name] = value;
    return out;
  }
}

// ---- Blob and FormData ----

export class Blob {
  constructor(parts = [], options = {}) {
    const chunks = parts.map((part) => (part instanceof Blob ? part._bytes : typeof part === 'string' ? utf8Encode(part) : toBytes(part)));
    const size = chunks.reduce((sum, chunk) => sum + chunk.length, 0);
    this._bytes = new Uint8Array(size);
    let offset = 0;
    for (const chunk of chunks) {
      this._bytes.set(chunk, offset);
      offset += chunk.length;
    }
    this.type = options.type ? String(options.type).toLowerCase() : '';
  }
  get size() { return this._bytes.length; }
  text() { return Promise.resolve(utf8Decode(this._bytes)); }
  arrayBuffer() { return Promise.resolve(this._bytes.slice().buffer); }
  bytes() { return Promise.resolve(this._bytes.slice()); }
  slice(start, end, type) { return new Blob([this._bytes.slice(start, end)], { type }); }
}

export class File extends Blob {
  constructor(parts, name, options = {}) {
    super(parts, options);
    this.name = String(name);
    this.lastModified = options.lastModified || Date.now();
  }
}

export class FormData {
  constructor() { this._list = []; }
  append(name, value, filename) { this._list.push([String(name), FormData._value(value, filename)]); }
  static _value(value, filename) {
    if (value instanceof Blob) return { blob: value, filename: filename || (value instanceof File ? value.name : 'blob') };
    return String(value);
  }
  delete(name) { this._list = this._list.filter(([n]) => n !== String(name)); }
  get(name) {
    const found = this._list.find(([n]) => n === String(name));
    return found ? (typeof found[1] === 'string' ? found[1] : found[1].blob) : null;
  }
  getAll(name) { return this._list.filter(([n]) => n === String(name)).map(([, v]) => (typeof v === 'string' ? v : v.blob)); }
  has(name) { return this._list.some(([n]) => n === String(name)); }
  set(name, value, filename) {
    this.delete(name);
    this.append(name, value, filename);
  }
  forEach(callback, thisArg) { for (const [name, value] of this.entries()) callback.call(thisArg, value, name, this); }
  *entries() { for (const [name, value] of this._list) yield [name, typeof value === 'string' ? value : value.blob]; }
  *keys() { for (const [name] of this._list) yield name; }
  *values() { for (const [, value] of this.entries()) yield value; }
  [Symbol.iterator]() { return this.entries(); }

  /** The body as multipart/form-data. */
  _encode() {
    const boundary = '----NobuyomiFormBoundary' + Math.random().toString(16).slice(2) + Date.now().toString(16);
    const parts = [];
    const escape = (text) => text.replace(/"/g, '%22').replace(/\r?\n/g, '%0A');
    for (const [name, value] of this._list) {
      if (typeof value === 'string') {
        parts.push(utf8Encode(`--${boundary}\r\nContent-Disposition: form-data; name="${escape(name)}"\r\n\r\n${value}\r\n`));
      } else {
        const type = value.blob.type || 'application/octet-stream';
        parts.push(utf8Encode(`--${boundary}\r\nContent-Disposition: form-data; name="${escape(name)}"; filename="${escape(value.filename)}"\r\nContent-Type: ${type}\r\n\r\n`));
        parts.push(value.blob._bytes);
        parts.push(utf8Encode('\r\n'));
      }
    }
    parts.push(utf8Encode(`--${boundary}--\r\n`));
    return { bytes: new Blob(parts)._bytes, type: `multipart/form-data; boundary=${boundary}` };
  }
}

// ---- AbortController ----

export class AbortSignal {
  constructor() {
    this.aborted = false;
    this.reason = undefined;
    this.onabort = null;
    this._listeners = [];
  }
  static abort(reason) {
    const controller = new AbortController();
    controller.abort(reason);
    return controller.signal;
  }
  static timeout(ms) {
    const controller = new AbortController();
    setTimeout(() => controller.abort(new DOMExceptionLike('The operation timed out.', 'TimeoutError')), ms);
    return controller.signal;
  }
  static any(signals) {
    const controller = new AbortController();
    for (const signal of signals) {
      if (signal.aborted) { controller.abort(signal.reason); break; }
      signal.addEventListener('abort', () => controller.abort(signal.reason));
    }
    return controller.signal;
  }
  addEventListener(type, listener) { if (type === 'abort') this._listeners.push(listener); }
  removeEventListener(type, listener) { this._listeners = this._listeners.filter((l) => l !== listener); }
  throwIfAborted() { if (this.aborted) throw this.reason; }
  _abort(reason) {
    if (this.aborted) return;
    this.aborted = true;
    this.reason = reason === undefined ? new DOMExceptionLike('This operation was aborted', 'AbortError') : reason;
    const event = { type: 'abort', target: this };
    if (typeof this.onabort === 'function') this.onabort(event);
    for (const listener of this._listeners) {
      try { typeof listener === 'function' ? listener(event) : listener.handleEvent(event); } catch { /* ignored */ }
    }
  }
}

export class AbortController {
  constructor() { this.signal = new AbortSignal(); }
  abort(reason) { this.signal._abort(reason); }
}

// ---- Bodies ----

/** A request body as the app takes it: text, or bytes as base64, plus a default content type. */
function encodeBody(body) {
  if (body === undefined || body === null) return {};
  if (typeof body === 'string') return { body, type: 'text/plain;charset=UTF-8' };
  if (body instanceof URLSearchParams) return { body: body.toString(), type: 'application/x-www-form-urlencoded;charset=UTF-8' };
  if (body instanceof FormData) {
    const { bytes, type } = body._encode();
    return { bodyBase64: bytesToBase64(bytes), type };
  }
  if (body instanceof Blob) return { bodyBase64: bytesToBase64(body._bytes), type: body.type || undefined };
  if (body instanceof ArrayBuffer || ArrayBuffer.isView(body)) return { bodyBase64: bytesToBase64(toBytes(body)) };
  return { body: String(body), type: 'text/plain;charset=UTF-8' };
}

class Body {
  _initBody(body) {
    this._text = null;
    this._bytes = null;
    this._nativeId = null;
    if (body === undefined || body === null) {
      this._text = '';
    } else if (typeof body === 'string') {
      this._text = body;
    } else if (body instanceof URLSearchParams) {
      this._text = body.toString();
    } else if (body instanceof Blob) {
      this._bytes = body._bytes;
    } else if (body instanceof FormData) {
      this._bytes = body._encode().bytes;
    } else {
      this._bytes = toBytes(body);
    }
    this.bodyUsed = false;
  }
  _readText() {
    if (this._text === null) this._text = utf8Decode(this._readBytes());
    return this._text;
  }
  _readBytes() {
    if (this._bytes === null && this._nativeId !== null) {
      const base64 = native.body(this._nativeId);
      if (base64 !== null && base64 !== undefined) this._bytes = base64ToBytes(base64);
    }
    if (this._bytes === null) this._bytes = utf8Encode(this._text || '');
    return this._bytes;
  }
  text() { this.bodyUsed = true; return Promise.resolve(this._readText()); }
  json() {
    this.bodyUsed = true;
    try { return Promise.resolve(JSON.parse(this._readText())); } catch (error) { return Promise.reject(error); }
  }
  arrayBuffer() { this.bodyUsed = true; return Promise.resolve(this._readBytes().slice().buffer); }
  bytes() { this.bodyUsed = true; return Promise.resolve(this._readBytes().slice()); }
  blob() {
    this.bodyUsed = true;
    return Promise.resolve(new Blob([this._readBytes()], { type: (this.headers && this.headers.get('content-type')) || '' }));
  }
  formData() {
    const form = new FormData();
    for (const [name, value] of new URLSearchParams(this._readText())) form.append(name, value);
    return Promise.resolve(form);
  }
}

export class Request extends Body {
  constructor(input, init = {}) {
    super();
    if (input instanceof Request) {
      this.url = input.url;
      this.method = input.method;
      this.headers = new Headers(input.headers);
      this._initBody(input._text !== null ? input._text : input._bytes);
      this.signal = input.signal;
      this.redirect = input.redirect;
    } else {
      this.url = String(input instanceof URL ? input.href : input);
      this.method = 'GET';
      this.headers = new Headers();
      this._initBody(null);
      this.signal = null;
      this.redirect = 'follow';
    }
    if (init.method) this.method = String(init.method).toUpperCase();
    if (init.headers) this.headers = new Headers(init.headers);
    if (init.body !== undefined) {
      this._initBody(init.body);
      this._rawBody = init.body;
    } else if (input instanceof Request) {
      this._rawBody = input._rawBody;
    }
    if (init.signal) this.signal = init.signal;
    if (init.redirect) this.redirect = init.redirect;
    this.credentials = init.credentials || 'same-origin';
    this.mode = init.mode || 'cors';
  }
  clone() { return new Request(this); }
}

export class Response extends Body {
  constructor(body = null, init = {}) {
    super();
    this._initBody(body);
    this.status = init.status === undefined ? 200 : init.status;
    this.statusText = init.statusText || '';
    this.headers = init.headers instanceof Headers ? init.headers : new Headers(init.headers);
    this.url = init.url || '';
    this.redirected = Boolean(init.redirected);
    this.type = 'basic';
  }
  get ok() { return this.status >= 200 && this.status < 300; }
  clone() {
    const copy = new Response(null, { status: this.status, statusText: this.statusText, headers: new Headers(this.headers), url: this.url, redirected: this.redirected });
    copy._text = this._text;
    copy._bytes = this._bytes;
    copy._nativeId = this._nativeId;
    return copy;
  }
  static json(data, init = {}) {
    const headers = new Headers(init.headers);
    if (!headers.has('content-type')) headers.set('content-type', 'application/json');
    return new Response(JSON.stringify(data), { ...init, headers });
  }
  static error() { return new Response(null, { status: 0 }); }
  static redirect(url, status = 302) { return new Response(null, { status, headers: { location: String(url) } }); }
}

/** A response from the app's HTTP client. */
export function responseFromNative(result) {
  const headers = new Headers();
  for (const [name, value] of result.headers || []) headers.append(name, value);
  const response = new Response(null, {
    status: result.status,
    statusText: result.statusText || '',
    headers,
    url: result.url,
    redirected: Boolean(result.redirected),
  });
  response._text = typeof result.text === 'string' ? result.text : null;
  response._bytes = null;
  response._nativeId = result.id;
  return response;
}

// ---- The HTTP client ----

/**
 * Sends a request through the app. `options`: url, method, headers (object), body (text) or
 * bodyBase64, followRedirects, timeout (seconds), encoding (how to decode the text).
 * Rejects with a TypeError when the request doesn't reach the server, as fetch does.
 */
export async function httpRequest(options, scope) {
  const json = await nativeCall((id) => native.request(id, JSON.stringify(options)));
  const result = JSON.parse(json);
  if (result.error) throw new TypeError(`Network request failed: ${result.error}`);
  if (result.cloudflare && scope) scope.challenge = result.url || options.url;
  return result;
}

/** A fetch for one module; `scope` collects what the runtime needs to know about its requests. */
export function makeFetch(scope, defaults = {}) {
  return async function fetch(input, init = {}) {
    const request = new Request(input, init || {});
    const signal = request.signal;
    if (signal && signal.aborted) throw signal.reason;
    const headers = new Headers(defaults.headers);
    for (const [name, value] of request.headers) headers.set(name, value);
    const encoded = encodeBody(request._rawBody);
    if (encoded.type && !headers.has('content-type')) headers.set('content-type', encoded.type);
    const options = {
      url: new URL(request.url).href,
      method: request.method,
      headers: headers.toObject(),
      followRedirects: request.redirect !== 'manual',
      timeout: init.timeout || defaults.timeout || 60,
    };
    if (encoded.body !== undefined) options.body = encoded.body;
    if (encoded.bodyBase64 !== undefined) options.bodyBase64 = encoded.bodyBase64;
    const pending = httpRequest(options, scope);
    const result = signal
      ? await new Promise((resolve, reject) => {
        signal.addEventListener('abort', () => reject(signal.reason));
        pending.then(resolve, reject);
      })
      : await pending;
    if (request.redirect === 'error' && result.redirected) throw new TypeError('Network request failed: redirected');
    return responseFromNative(result);
  };
}
