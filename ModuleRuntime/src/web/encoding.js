// TextEncoder, TextDecoder, atob, btoa and a small Buffer for JavaScriptCore.
// UTF-8 and Latin-1 are decoded here; other encodings ask the app (see native.js).

import { native } from '../native.js';

const BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const BASE64_LOOKUP = (() => {
  const table = new Int16Array(256).fill(-1);
  for (let i = 0; i < BASE64.length; i++) table[BASE64.charCodeAt(i)] = i;
  table['-'.charCodeAt(0)] = 62;
  table['_'.charCodeAt(0)] = 63;
  return table;
})();

export function bytesToBase64(bytes) {
  let out = '';
  let i = 0;
  for (; i + 2 < bytes.length; i += 3) {
    const n = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
    out += BASE64[n >> 18] + BASE64[(n >> 12) & 63] + BASE64[(n >> 6) & 63] + BASE64[n & 63];
  }
  if (i < bytes.length) {
    const n = (bytes[i] << 16) | ((i + 1 < bytes.length ? bytes[i + 1] : 0) << 8);
    out += BASE64[n >> 18] + BASE64[(n >> 12) & 63];
    out += i + 1 < bytes.length ? BASE64[(n >> 6) & 63] + '=' : '==';
  }
  return out;
}

export function base64ToBytes(text) {
  const clean = String(text).replace(/[\s=]/g, '');
  const out = new Uint8Array(Math.floor((clean.length * 3) / 4));
  let buffer = 0;
  let bits = 0;
  let length = 0;
  for (let i = 0; i < clean.length; i++) {
    const value = BASE64_LOOKUP[clean.charCodeAt(i)];
    if (value < 0) throw new DOMExceptionLike('The string to be decoded is not correctly encoded.', 'InvalidCharacterError');
    buffer = (buffer << 6) | value;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out[length++] = (buffer >> bits) & 0xff;
    }
  }
  return out.subarray(0, length);
}

export class DOMExceptionLike extends Error {
  constructor(message, name = 'Error') {
    super(message);
    this.name = name;
  }
}

export function utf8Encode(text) {
  text = String(text);
  const out = [];
  for (let i = 0; i < text.length; i++) {
    let code = text.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const next = text.charCodeAt(i + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        code = 0x10000 + ((code - 0xd800) << 10) + (next - 0xdc00);
        i++;
      } else {
        code = 0xfffd;
      }
    } else if (code >= 0xd800 && code <= 0xdfff) {
      code = 0xfffd;
    }
    if (code < 0x80) out.push(code);
    else if (code < 0x800) out.push(0xc0 | (code >> 6), 0x80 | (code & 63));
    else if (code < 0x10000) out.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63));
    else out.push(0xf0 | (code >> 18), 0x80 | ((code >> 12) & 63), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63));
  }
  return new Uint8Array(out);
}

export function utf8Decode(bytes, fatal = false) {
  let out = '';
  let chunk = [];
  const flush = () => {
    out += String.fromCharCode.apply(null, chunk);
    chunk = [];
  };
  const bad = () => {
    if (fatal) throw new TypeError('The encoded data was not valid.');
    chunk.push(0xfffd);
  };
  for (let i = 0; i < bytes.length; ) {
    const byte = bytes[i];
    let code;
    let need = 0;
    if (byte < 0x80) { code = byte; }
    else if (byte >= 0xc2 && byte < 0xe0) { code = byte & 0x1f; need = 1; }
    else if (byte >= 0xe0 && byte < 0xf0) { code = byte & 0x0f; need = 2; }
    else if (byte >= 0xf0 && byte < 0xf5) { code = byte & 0x07; need = 3; }
    else { bad(); i++; continue; }
    if (i + need >= bytes.length + (need ? 0 : 1)) { bad(); break; }
    let ok = true;
    for (let k = 1; k <= need; k++) {
      const next = bytes[i + k];
      if (next === undefined || (next & 0xc0) !== 0x80) { ok = false; need = k - 1; break; }
      code = (code << 6) | (next & 0x3f);
    }
    if (!ok || (need === 2 && code < 0x800) || (need === 3 && (code < 0x10000 || code > 0x10ffff)) || (code >= 0xd800 && code <= 0xdfff)) {
      bad();
      i += Math.max(1, need + 1);
      continue;
    }
    i += need + 1;
    if (code > 0xffff) {
      code -= 0x10000;
      chunk.push(0xd800 + (code >> 10), 0xdc00 + (code & 0x3ff));
    } else {
      chunk.push(code);
    }
    if (chunk.length > 8192) flush();
  }
  flush();
  return out;
}

function latin1Decode(bytes) {
  let out = '';
  for (let i = 0; i < bytes.length; i += 8192) out += String.fromCharCode.apply(null, bytes.subarray(i, i + 8192));
  return out;
}

export function toBytes(input) {
  if (input === undefined || input === null) return new Uint8Array(0);
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (ArrayBuffer.isView(input)) return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  if (Array.isArray(input)) return Uint8Array.from(input);
  if (typeof input === 'object' && input.words && typeof input.sigBytes === 'number') {
    // A crypto-js WordArray.
    const out = new Uint8Array(input.sigBytes);
    for (let i = 0; i < input.sigBytes; i++) out[i] = (input.words[i >>> 2] >>> (24 - (i % 4) * 8)) & 0xff;
    return out;
  }
  return utf8Encode(String(input));
}

const UTF8_LABELS = ['utf-8', 'utf8', 'unicode-1-1-utf-8'];
const LATIN1_LABELS = ['latin1', 'iso-8859-1', 'iso8859-1', 'l1', 'ascii', 'us-ascii', 'binary'];

export class TextEncoder {
  get encoding() { return 'utf-8'; }
  encode(text = '') { return utf8Encode(text); }
  encodeInto(text, target) {
    const bytes = utf8Encode(text);
    const written = Math.min(bytes.length, target.length);
    target.set(bytes.subarray(0, written));
    return { read: String(text).length, written };
  }
}

export class TextDecoder {
  constructor(label = 'utf-8', options = {}) {
    this._label = String(label).trim().toLowerCase();
    this._fatal = Boolean(options.fatal);
    this._ignoreBOM = Boolean(options.ignoreBOM);
  }
  get encoding() { return UTF8_LABELS.includes(this._label) ? 'utf-8' : this._label; }
  get fatal() { return this._fatal; }
  get ignoreBOM() { return this._ignoreBOM; }
  decode(input) {
    let bytes = toBytes(input);
    if (UTF8_LABELS.includes(this._label)) {
      if (!this._ignoreBOM && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) bytes = bytes.subarray(3);
      return utf8Decode(bytes, this._fatal);
    }
    if (LATIN1_LABELS.includes(this._label)) return latin1Decode(bytes);
    const decoded = native.decode(bytesToBase64(bytes), this._label);
    if (decoded === null || decoded === undefined) {
      if (this._fatal) throw new TypeError(`The encoding ${this._label} isn't supported.`);
      return utf8Decode(bytes);
    }
    return decoded;
  }
}

export function btoa(text) {
  text = String(text);
  const bytes = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code > 0xff) throw new DOMExceptionLike('The string to be encoded contains characters outside of the Latin1 range.', 'InvalidCharacterError');
    bytes[i] = code;
  }
  return bytesToBase64(bytes);
}

export function atob(text) {
  return latin1Decode(base64ToBytes(String(text).replace(/[\t\n\f\r ]/g, '')));
}

function hexToBytes(text) {
  const clean = String(text).replace(/[^0-9a-fA-F]/g, '');
  const out = new Uint8Array(clean.length >> 1);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(clean.substr(i * 2, 2), 16);
  return out;
}

function encodeString(text, encoding = 'utf8') {
  switch (String(encoding).toLowerCase()) {
    case 'base64':
    case 'base64url':
      return base64ToBytes(text);
    case 'hex':
      return hexToBytes(text);
    case 'latin1':
    case 'binary':
    case 'ascii': {
      const out = new Uint8Array(text.length);
      for (let i = 0; i < text.length; i++) out[i] = text.charCodeAt(i) & 0xff;
      return out;
    }
    case 'utf16le':
    case 'ucs2': {
      const out = new Uint8Array(text.length * 2);
      for (let i = 0; i < text.length; i++) {
        const code = text.charCodeAt(i);
        out[i * 2] = code & 0xff;
        out[i * 2 + 1] = code >> 8;
      }
      return out;
    }
    default:
      return utf8Encode(text);
  }
}

/** Node's Buffer, the parts extensions use. */
export class Buffer extends Uint8Array {
  static from(value, encodingOrOffset, length) {
    if (typeof value === 'string') return Buffer._wrap(encodeString(value, encodingOrOffset));
    if (value instanceof ArrayBuffer) {
      return Buffer._wrap(new Uint8Array(value, encodingOrOffset || 0, length === undefined ? undefined : length));
    }
    return Buffer._wrap(Uint8Array.from(toBytes(value)));
  }
  static _wrap(bytes) {
    const out = new Buffer(bytes.length);
    out.set(bytes);
    return out;
  }
  static alloc(size, fill = 0) {
    const out = new Buffer(size);
    if (typeof fill === 'number') out.fill(fill);
    else if (typeof fill === 'string' && fill.length) {
      const pattern = utf8Encode(fill);
      for (let i = 0; i < size; i++) out[i] = pattern[i % pattern.length];
    }
    return out;
  }
  static allocUnsafe(size) { return new Buffer(size); }
  static isBuffer(value) { return value instanceof Buffer; }
  static byteLength(value, encoding) { return typeof value === 'string' ? encodeString(value, encoding).length : toBytes(value).length; }
  static concat(list, total) {
    const size = total === undefined ? list.reduce((sum, item) => sum + item.length, 0) : total;
    const out = new Buffer(size);
    let offset = 0;
    for (const item of list) {
      out.set(item.subarray(0, Math.max(0, size - offset)), offset);
      offset += item.length;
      if (offset >= size) break;
    }
    return out;
  }
  toString(encoding = 'utf8', start = 0, end = this.length) {
    const bytes = this.subarray(start, end);
    switch (String(encoding).toLowerCase()) {
      case 'base64': return bytesToBase64(bytes);
      case 'base64url': return bytesToBase64(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
      case 'hex': return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
      case 'latin1':
      case 'binary':
      case 'ascii': return latin1Decode(bytes);
      case 'utf16le':
      case 'ucs2': {
        let out = '';
        for (let i = 0; i + 1 < bytes.length; i += 2) out += String.fromCharCode(bytes[i] | (bytes[i + 1] << 8));
        return out;
      }
      default: return utf8Decode(bytes);
    }
  }
  toJSON() { return { type: 'Buffer', data: Array.from(this) }; }
  equals(other) {
    if (other.length !== this.length) return false;
    for (let i = 0; i < this.length; i++) if (this[i] !== other[i]) return false;
    return true;
  }
  slice(start, end) { return Buffer._wrap(this.subarray(start, end)); }
  write(text, offset = 0, length, encoding = 'utf8') {
    const bytes = encodeString(text, encoding);
    const count = Math.min(bytes.length, length === undefined ? this.length - offset : length);
    this.set(bytes.subarray(0, count), offset);
    return count;
  }
  readUInt8(offset = 0) { return this[offset]; }
  readUInt16BE(offset = 0) { return (this[offset] << 8) | this[offset + 1]; }
  readUInt32BE(offset = 0) { return ((this[offset] << 24) >>> 0) + ((this[offset + 1] << 16) | (this[offset + 2] << 8) | this[offset + 3]); }
  readInt32BE(offset = 0) { return (this[offset] << 24) | (this[offset + 1] << 16) | (this[offset + 2] << 8) | this[offset + 3]; }
}
