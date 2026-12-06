// URL and URLSearchParams for JavaScriptCore, which has neither. Follows the WHATWG URL rules
// closely enough for what extensions do: absolute and relative addresses, dot segments,
// percent-encoding, default ports and live search parameters.

const SPECIAL_PORTS = { 'http:': '80', 'https:': '443', 'ws:': '80', 'wss:': '443', 'ftp:': '21', 'file:': '' };

const C0 = (code) => code < 0x21 || code > 0x7e;
const FRAGMENT_SET = ' "<>`';
const QUERY_SET = ' "#<>';
const SPECIAL_QUERY_SET = ' "#<>\'';
const PATH_SET = ' "#<>?`{}';
const USERINFO_SET = ' "#<>?`{}/:;=@[\\]^|';

function utf8(codePoint) {
  if (codePoint < 0x80) return [codePoint];
  if (codePoint < 0x800) return [0xc0 | (codePoint >> 6), 0x80 | (codePoint & 63)];
  if (codePoint < 0x10000) return [0xe0 | (codePoint >> 12), 0x80 | ((codePoint >> 6) & 63), 0x80 | (codePoint & 63)];
  return [0xf0 | (codePoint >> 18), 0x80 | ((codePoint >> 12) & 63), 0x80 | ((codePoint >> 6) & 63), 0x80 | (codePoint & 63)];
}

function encodeSet(text, set) {
  let out = '';
  for (const char of text) {
    const code = char.codePointAt(0);
    if (C0(code) || set.includes(char)) {
      for (const byte of utf8(code)) out += '%' + byte.toString(16).toUpperCase().padStart(2, '0');
    } else {
      out += char;
    }
  }
  return out;
}

function decodePercent(text) {
  try {
    return decodeURIComponent(text);
  } catch {
    return text.replace(/(%[0-9a-fA-F]{2})+/g, (run) => {
      try { return decodeURIComponent(run); } catch { return run; }
    });
  }
}

function normalizePath(path, special) {
  const segments = path.split('/');
  const out = [];
  for (let i = 0; i < segments.length; i++) {
    const segment = segments[i];
    const lower = segment.toLowerCase();
    const isLast = i === segments.length - 1;
    if (lower === '..' || lower === '.%2e' || lower === '%2e.' || lower === '%2e%2e') {
      if (out.length > 1) out.pop();
      if (isLast) out.push('');
    } else if (lower === '.' || lower === '%2e') {
      if (isLast) out.push('');
    } else {
      out.push(segment);
    }
  }
  let result = out.join('/');
  if (!result.startsWith('/')) result = '/' + result;
  if (!special && result === '/' && !path.startsWith('/')) return '';
  return result;
}

function splitTail(text) {
  let hash = null;
  let query = null;
  const hashAt = text.indexOf('#');
  if (hashAt >= 0) {
    hash = text.slice(hashAt + 1);
    text = text.slice(0, hashAt);
  }
  const queryAt = text.indexOf('?');
  if (queryAt >= 0) {
    query = text.slice(queryAt + 1);
    text = text.slice(0, queryAt);
  }
  return { path: text, query, hash };
}

function parseHost(text, special) {
  if (text.startsWith('[')) {
    if (!text.endsWith(']')) throw new TypeError('Invalid URL');
    return text.toLowerCase();
  }
  const host = special ? decodePercent(text).toLowerCase() : text;
  if (special && /[\u0000\t\n\r #/:<>?@[\\\]^|%]/.test(host)) throw new TypeError('Invalid URL');
  return host;
}

function parseAuthority(record, text) {
  const end = text.search(/[/?#]/);
  const authority = end < 0 ? text : text.slice(0, end);
  const rest = end < 0 ? '' : text.slice(end);
  let hostPort = authority;
  const at = authority.lastIndexOf('@');
  if (at >= 0) {
    const userinfo = authority.slice(0, at);
    hostPort = authority.slice(at + 1);
    const colon = userinfo.indexOf(':');
    record.username = encodeSet(colon >= 0 ? userinfo.slice(0, colon) : userinfo, USERINFO_SET);
    record.password = colon >= 0 ? encodeSet(userinfo.slice(colon + 1), USERINFO_SET) : '';
  }
  let host = hostPort;
  let port = '';
  const portMatch = /:(\d*)$/.exec(hostPort);
  if (portMatch && !hostPort.endsWith(']')) {
    host = hostPort.slice(0, portMatch.index);
    port = portMatch[1];
  }
  if (port !== '') {
    const number = Number(port);
    if (number > 65535) throw new TypeError('Invalid URL');
    port = String(number);
    if (SPECIAL_PORTS[record.protocol] === port) port = '';
  }
  record.hostname = parseHost(host, record.special);
  if (record.special && record.protocol !== 'file:' && !record.hostname) throw new TypeError('Invalid URL');
  record.port = port;
  record.hasAuthority = true;
  setTail(record, rest);
}

function setTail(record, text) {
  const { path, query, hash } = splitTail(text);
  record.pathname = record.special || record.hasAuthority
    ? normalizePath(encodeSet(path, PATH_SET), record.special)
    : encodeSet(path, PATH_SET);
  if (record.special && record.pathname === '') record.pathname = '/';
  record.query = query === null ? null : encodeSet(query, record.special ? SPECIAL_QUERY_SET : QUERY_SET);
  record.hash = hash === null ? null : encodeSet(hash, FRAGMENT_SET);
}

function emptyRecord(protocol) {
  return {
    protocol,
    special: Object.prototype.hasOwnProperty.call(SPECIAL_PORTS, protocol),
    username: '',
    password: '',
    hostname: '',
    port: '',
    pathname: '',
    query: null,
    hash: null,
    hasAuthority: false,
    opaque: false,
  };
}

function resolve(input, base) {
  const record = { ...base, query: null, hash: null };
  if (base.special) input = input.replace(/\\/g, '/');
  if (base.opaque) {
    if (!input.startsWith('#')) throw new TypeError('Invalid URL');
    record.hash = encodeSet(input.slice(1), FRAGMENT_SET);
    record.query = base.query;
    return record;
  }
  if (input.startsWith('//')) {
    const fresh = emptyRecord(base.protocol);
    parseAuthority(fresh, input.slice(2));
    return fresh;
  }
  if (input === '') {
    record.query = base.query;
    return record;
  }
  if (input.startsWith('?')) {
    const { query, hash } = splitTail(input);
    record.query = encodeSet(query, record.special ? SPECIAL_QUERY_SET : QUERY_SET);
    record.hash = hash === null ? null : encodeSet(hash, FRAGMENT_SET);
    return record;
  }
  if (input.startsWith('#')) {
    record.query = base.query;
    record.hash = encodeSet(input.slice(1), FRAGMENT_SET);
    return record;
  }
  if (input.startsWith('/')) {
    setTail(record, input);
    return record;
  }
  const directory = base.pathname.slice(0, base.pathname.lastIndexOf('/') + 1) || '/';
  setTail(record, directory + input);
  return record;
}

function parse(input, base) {
  input = String(input).replace(/^[\u0000- ]+|[\u0000- ]+$/g, '').replace(/[\t\n\r]/g, '');
  const scheme = /^([a-zA-Z][a-zA-Z0-9+.-]*):/.exec(input);
  if (scheme) {
    const protocol = scheme[1].toLowerCase() + ':';
    let rest = input.slice(scheme[0].length);
    const record = emptyRecord(protocol);
    if (record.special) {
      rest = rest.replace(/\\/g, '/');
      if (base && base.protocol === protocol && !rest.startsWith('/')) return resolve(rest, base);
      if (protocol === 'file:') {
        record.hasAuthority = true;
        if (rest.startsWith('//')) {
          parseAuthority(record, rest.slice(2));
        } else {
          setTail(record, rest);
        }
        return record;
      }
      parseAuthority(record, rest.replace(/^\/*/, ''));
      return record;
    }
    if (rest.startsWith('//')) {
      parseAuthority(record, rest.slice(2));
      return record;
    }
    const { path, query, hash } = splitTail(rest);
    record.opaque = !path.startsWith('/');
    record.pathname = record.opaque ? encodeSet(path, '') : normalizePath(encodeSet(path, PATH_SET), false);
    record.query = query === null ? null : encodeSet(query, QUERY_SET);
    record.hash = hash === null ? null : encodeSet(hash, FRAGMENT_SET);
    return record;
  }
  if (!base) throw new TypeError(`Invalid URL: ${input}`);
  return resolve(input, base);
}

function serialize(record, excludeHash = false) {
  let out = record.protocol;
  if (record.hasAuthority) {
    out += '//';
    if (record.username || record.password) {
      out += record.username;
      if (record.password) out += ':' + record.password;
      out += '@';
    }
    out += record.hostname;
    if (record.port) out += ':' + record.port;
  }
  out += record.pathname;
  if (record.query !== null) out += '?' + record.query;
  if (!excludeHash && record.hash !== null) out += '#' + record.hash;
  return out;
}

// ---- URLSearchParams ----

function formEncode(text) {
  return encodeURIComponent(text)
    .replace(/%20/g, '+')
    .replace(/[!'()~]/g, (char) => '%' + char.charCodeAt(0).toString(16).toUpperCase());
}

function formDecode(text) {
  return decodePercent(text.replace(/\+/g, ' '));
}

function parseQuery(text) {
  const list = [];
  if (!text) return list;
  for (const part of text.split('&')) {
    if (!part) continue;
    const eq = part.indexOf('=');
    const name = eq >= 0 ? part.slice(0, eq) : part;
    const value = eq >= 0 ? part.slice(eq + 1) : '';
    list.push([formDecode(name), formDecode(value)]);
  }
  return list;
}

export class URLSearchParams {
  constructor(init) {
    this._list = [];
    this._url = null;
    if (init === undefined || init === null) return;
    if (init instanceof URLSearchParams) {
      this._list = init._list.map(([name, value]) => [name, value]);
    } else if (typeof init === 'object' && typeof init[Symbol.iterator] === 'function') {
      for (const pair of init) {
        const [name, value] = Array.from(pair);
        this._list.push([String(name), String(value)]);
      }
    } else if (typeof init === 'object') {
      for (const name of Object.keys(init)) this._list.push([name, String(init[name])]);
    } else {
      const text = String(init);
      this._list = parseQuery(text.startsWith('?') ? text.slice(1) : text);
    }
  }

  _update() {
    if (!this._url) return;
    const text = this.toString();
    this._url._record.query = text === '' ? null : text;
  }

  get size() { return this._list.length; }
  append(name, value) { this._list.push([String(name), String(value)]); this._update(); }
  delete(name, value) {
    name = String(name);
    this._list = this._list.filter(([n, v]) => n !== name || (value !== undefined && v !== String(value)));
    this._update();
  }
  get(name) {
    const found = this._list.find(([n]) => n === String(name));
    return found ? found[1] : null;
  }
  getAll(name) { return this._list.filter(([n]) => n === String(name)).map(([, v]) => v); }
  has(name, value) {
    return this._list.some(([n, v]) => n === String(name) && (value === undefined || v === String(value)));
  }
  set(name, value) {
    name = String(name);
    const index = this._list.findIndex(([n]) => n === name);
    if (index < 0) {
      this._list.push([name, String(value)]);
    } else {
      this._list[index][1] = String(value);
      this._list = this._list.filter(([n], i) => n !== name || i === index);
    }
    this._update();
  }
  sort() {
    this._list.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
    this._update();
  }
  forEach(callback, thisArg) {
    for (const [name, value] of this._list) callback.call(thisArg, value, name, this);
  }
  keys() { return this._list.map(([name]) => name)[Symbol.iterator](); }
  values() { return this._list.map(([, value]) => value)[Symbol.iterator](); }
  entries() { return this._list.map(([name, value]) => [name, value])[Symbol.iterator](); }
  [Symbol.iterator]() { return this.entries(); }
  toString() { return this._list.map(([name, value]) => formEncode(name) + '=' + formEncode(value)).join('&'); }
}

// ---- URL ----

export class URL {
  constructor(url, base) {
    let baseRecord;
    if (base !== undefined && base !== null) {
      baseRecord = base instanceof URL ? base._record : parse(String(base));
    }
    this._record = parse(url instanceof URL ? url.href : String(url), baseRecord);
    this._params = new URLSearchParams(this._record.query || '');
    this._params._url = this;
  }

  static canParse(url, base) {
    try { new URL(url, base); return true; } catch { return false; }
  }

  static parse(url, base) {
    try { return new URL(url, base); } catch { return null; }
  }

  _reparse(href) {
    this._record = parse(href);
    this._params._list = parseQuery(this._record.query || '');
  }

  get href() { return serialize(this._record); }
  set href(value) { this._reparse(String(value)); }

  get origin() {
    const r = this._record;
    if (!r.special || r.protocol === 'file:') return 'null';
    return r.protocol + '//' + r.hostname + (r.port ? ':' + r.port : '');
  }

  get protocol() { return this._record.protocol; }
  set protocol(value) {
    const protocol = String(value).replace(/:.*$/, '').toLowerCase() + ':';
    if (!/^[a-z][a-z0-9+.-]*:$/.test(protocol)) return;
    const wasSpecial = this._record.special;
    const special = Object.prototype.hasOwnProperty.call(SPECIAL_PORTS, protocol);
    if (wasSpecial !== special) return;
    this._record.protocol = protocol;
    if (SPECIAL_PORTS[protocol] === this._record.port) this._record.port = '';
  }

  get username() { return this._record.username; }
  set username(value) { if (this._record.hasAuthority) this._record.username = encodeSet(String(value), USERINFO_SET); }

  get password() { return this._record.password; }
  set password(value) { if (this._record.hasAuthority) this._record.password = encodeSet(String(value), USERINFO_SET); }

  get host() { return this._record.hostname + (this._record.port ? ':' + this._record.port : ''); }
  set host(value) {
    if (this._record.opaque) return;
    const match = /^([^:/?#]*)(?::(\d*))?/.exec(String(value));
    if (!match || !match[1]) return;
    this._record.hostname = parseHost(match[1], this._record.special);
    if (match[2] !== undefined) this.port = match[2];
  }

  get hostname() { return this._record.hostname; }
  set hostname(value) {
    if (this._record.opaque) return;
    const host = String(value).split(/[:/?#]/)[0];
    if (host) this._record.hostname = parseHost(host, this._record.special);
  }

  get port() { return this._record.port; }
  set port(value) {
    const digits = /^\d*/.exec(String(value))[0];
    if (digits === '') { this._record.port = ''; return; }
    const number = Number(digits);
    if (number > 65535) return;
    this._record.port = SPECIAL_PORTS[this._record.protocol] === String(number) ? '' : String(number);
  }

  get pathname() { return this._record.pathname; }
  set pathname(value) {
    if (this._record.opaque) return;
    let path = String(value);
    if (this._record.special) path = path.replace(/\\/g, '/');
    if (!path.startsWith('/')) path = '/' + path;
    this._record.pathname = normalizePath(encodeSet(path, PATH_SET), this._record.special);
  }

  get search() { return this._record.query ? '?' + this._record.query : ''; }
  set search(value) {
    let text = String(value);
    if (text.startsWith('?')) text = text.slice(1);
    this._record.query = text === '' ? null : encodeSet(text, this._record.special ? SPECIAL_QUERY_SET : QUERY_SET);
    this._params._list = parseQuery(text);
  }

  get searchParams() { return this._params; }

  get hash() { return this._record.hash ? '#' + this._record.hash : ''; }
  set hash(value) {
    let text = String(value);
    if (text.startsWith('#')) text = text.slice(1);
    this._record.hash = text === '' ? null : encodeSet(text, FRAGMENT_SET);
  }

  toString() { return this.href; }
  toJSON() { return this.href; }
}
