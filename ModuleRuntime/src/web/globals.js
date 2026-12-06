// Puts the browser and Node globals extensions expect on JavaScriptCore's bare global object.
// Each is only added when missing, so the Node tests keep Node's own where it has them.

import { log, startTimer, stopTimer } from '../native.js';
import { URL, URLSearchParams } from './url.js';
import { atob, btoa, Buffer, DOMExceptionLike, TextDecoder, TextEncoder } from './encoding.js';
import { AbortController, AbortSignal, Blob, File, FormData, Headers, Request, Response } from './fetch.js';

function describe(value, depth = 0) {
  if (typeof value === 'string') return value;
  if (value instanceof Error) return `${value.name}: ${value.message}`;
  if (value === undefined) return 'undefined';
  if (typeof value === 'function') return `[Function ${value.name || 'anonymous'}]`;
  if (typeof value !== 'object' || value === null) return String(value);
  if (depth > 0) return Array.isArray(value) ? `[Array(${value.length})]` : '[Object]';
  try {
    const text = JSON.stringify(value);
    return text === undefined ? String(value) : text.length > 2000 ? text.slice(0, 2000) + '…' : text;
  } catch {
    return String(value);
  }
}

function format(args) {
  return args.map((arg) => describe(arg)).join(' ');
}

export const console = {
  log: (...args) => log('debug', format(args)),
  debug: (...args) => log('debug', format(args)),
  info: (...args) => log('info', format(args)),
  warn: (...args) => log('warning', format(args)),
  error: (...args) => log('error', format(args)),
  trace: (...args) => log('debug', format(args)),
  table: (...args) => log('debug', format(args)),
  dir: (...args) => log('debug', format(args)),
  group: () => {},
  groupEnd: () => {},
  time: () => {},
  timeEnd: () => {},
  assert: (condition, ...args) => { if (!condition) log('error', 'Assertion failed: ' + format(args)); },
};

const intervals = new Map();
let nextInterval = 1;

function setTimeout(callback, ms, ...args) {
  if (typeof callback !== 'function') return 0;
  return startTimer(() => callback(...args), ms);
}

function clearTimeout(id) { stopTimer(id); }

function setInterval(callback, ms, ...args) {
  const id = -(nextInterval++);
  const run = () => {
    if (!intervals.has(id)) return;
    intervals.set(id, startTimer(run, ms));
    callback(...args);
  };
  intervals.set(id, startTimer(run, ms));
  return id;
}

function clearInterval(id) {
  const timer = intervals.get(id);
  if (timer !== undefined) stopTimer(timer);
  intervals.delete(id);
  stopTimer(id);
}

function queueMicrotask(callback) { Promise.resolve().then(callback); }

function structuredClone(value) {
  if (value === undefined) return undefined;
  return JSON.parse(JSON.stringify(value));
}

const crypto = {
  getRandomValues(array) {
    for (let i = 0; i < array.length; i++) array[i] = Math.floor(Math.random() * 2 ** (array.BYTES_PER_ELEMENT * 8));
    return array;
  },
  randomUUID() {
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
    return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
  },
};

class EventTarget {
  constructor() { this._listeners = {}; }
  addEventListener(type, listener) { (this._listeners[type] ||= []).push(listener); }
  removeEventListener(type, listener) { this._listeners[type] = (this._listeners[type] || []).filter((l) => l !== listener); }
  dispatchEvent(event) {
    for (const listener of this._listeners[event.type] || []) listener.call(this, event);
    return true;
  }
}

class Event {
  constructor(type, init = {}) {
    this.type = type;
    this.bubbles = Boolean(init.bubbles);
    this.cancelable = Boolean(init.cancelable);
    this.defaultPrevented = false;
  }
  preventDefault() { this.defaultPrevented = true; }
  stopPropagation() {}
}

const startedAt = Date.now();

export function installGlobals(userAgent) {
  const g = globalThis;
  const define = (name, value) => {
    if (g[name] === undefined) {
      Object.defineProperty(g, name, { value, writable: true, configurable: true, enumerable: false });
    }
  };
  define('globalThis', g);
  define('window', g);
  define('self', g);
  define('global', g);
  define('console', console);
  define('setTimeout', setTimeout);
  define('clearTimeout', clearTimeout);
  define('setInterval', setInterval);
  define('clearInterval', clearInterval);
  define('setImmediate', (callback, ...args) => setTimeout(callback, 0, ...args));
  define('clearImmediate', clearTimeout);
  define('queueMicrotask', queueMicrotask);
  define('structuredClone', structuredClone);
  define('URL', URL);
  define('URLSearchParams', URLSearchParams);
  define('TextEncoder', TextEncoder);
  define('TextDecoder', TextDecoder);
  define('atob', atob);
  define('btoa', btoa);
  define('Buffer', Buffer);
  define('Headers', Headers);
  define('Request', Request);
  define('Response', Response);
  define('FormData', FormData);
  define('Blob', Blob);
  define('File', File);
  define('AbortController', AbortController);
  define('AbortSignal', AbortSignal);
  define('DOMException', DOMExceptionLike);
  define('EventTarget', EventTarget);
  define('Event', Event);
  define('crypto', crypto);
  define('performance', { now: () => Date.now() - startedAt, timeOrigin: startedAt });
  define('navigator', { userAgent: userAgent || 'Mozilla/5.0', language: 'en-US', languages: ['en-US', 'en'], platform: 'iPhone', onLine: true });
  define('process', { env: {}, platform: 'ios', version: 'v20.0.0', versions: {}, nextTick: (callback, ...args) => queueMicrotask(() => callback(...args)) });
}
