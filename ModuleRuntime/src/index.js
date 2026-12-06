// The runtime's entry point. ModuleRuntime.swift loads the bundle into a JavaScriptCore context
// that has `__nobu` (see native.js) and calls NobuModules.call(id, method, paramsJSON); the answer
// comes back through __nobu.done(id, json) as {result} or {error, type, url, trace}.

import './prelude.js';
import { native, settle, fire, log } from './native.js';
import { Manager } from './manager.js';

// Kotlin's substring helpers, which Mangayomi sources call on strings.
const stringHelpers = {
  substringAfter(pattern) {
    const at = this.indexOf(pattern);
    return at < 0 ? String(this) : this.substring(at + pattern.length);
  },
  substringAfterLast(pattern) {
    const at = this.lastIndexOf(pattern);
    return at < 0 ? String(this) : this.substring(at + pattern.length);
  },
  substringBefore(pattern) {
    const at = this.indexOf(pattern);
    return at < 0 ? String(this) : this.substring(0, at);
  },
  substringBeforeLast(pattern) {
    const at = this.lastIndexOf(pattern);
    return at < 0 ? String(this) : this.substring(0, at);
  },
  substringBetween(left, right) {
    const start = this.indexOf(left);
    if (start < 0) return '';
    const end = this.indexOf(right, start + left.length);
    return end < 0 ? '' : this.substring(start + left.length, end);
  },
};
for (const [name, fn] of Object.entries(stringHelpers)) {
  if (!String.prototype[name]) Object.defineProperty(String.prototype, name, { value: fn, writable: true, configurable: true });
}

let manager = null;

function answer(id, value) {
  try {
    native.done(id, JSON.stringify(value));
  } catch (error) {
    native.done(id, JSON.stringify({ error: `The answer couldn't be sent: ${error && error.message}`, type: 'ModuleException' }));
  }
}

async function call(id, method, paramsJSON) {
  try {
    if (!manager) manager = new Manager();
    const params = paramsJSON ? JSON.parse(paramsJSON) : {};
    const result = await manager.call(method, params);
    answer(id, { result: result === undefined ? null : result });
  } catch (error) {
    const message = (error && (error.message || String(error))) || 'The module failed.';
    log('error', `${method}: ${message}`);
    answer(id, {
      error: message,
      type: (error && error.type) || (error && error.name) || 'ModuleException',
      url: (error && error.url) || null,
      trace: error && error.stack ? String(error.stack).slice(0, 4000) : null,
    });
  }
}

globalThis.NobuModules = { call, settle, fire };
