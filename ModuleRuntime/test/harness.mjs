// Runs the bundled runtime in a bare JavaScript context, as JavaScriptCore does on iOS, with a
// `__nobu` like ModuleRuntime.swift's. `fetchImpl` answers the runtime's HTTP requests: tests pass
// a fake one; a local run can pass Node's fetch.

import vm from 'node:vm';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const here = path.dirname(fileURLToPath(import.meta.url));

let bundled = null;
export async function bundle() {
  if (bundled) return bundled;
  // NOBU_BUNDLE tests a built bundle (such as the app's) instead of the sources.
  if (process.env.NOBU_BUNDLE) return (bundled = fs.readFileSync(process.env.NOBU_BUNDLE, 'utf8'));
  const result = await build({
    entryPoints: [path.join(here, '..', 'src', 'index.js')],
    bundle: true,
    format: 'iife',
    platform: 'browser',
    target: 'safari16',
    write: false,
    logLevel: 'error',
  });
  bundled = result.outputFiles[0].text;
  return bundled;
}

/** A challenge page as the app recognises it. */
export function isChallenge(status, headers, text) {
  const server = (headers.find(([name]) => name.toLowerCase() === 'server') || [])[1] || '';
  return (status === 403 || status === 503) && /cloudflare/i.test(server) && /(just a moment|cf-chl|challenge-platform)/i.test(text);
}

export async function createRuntime({ dataDir, fetchImpl, logs = [] }) {
  fs.mkdirSync(dataDir, { recursive: true });
  const bodies = new Map();
  const pending = new Map();
  let nextCall = 1;
  const file = (relative) => {
    const full = path.resolve(dataDir, relative);
    if (!full.startsWith(path.resolve(dataDir))) throw new Error(`Path outside the runtime folder: ${relative}`);
    return full;
  };
  const context = vm.createContext({});
  const native = {
    request(id, json) {
      const options = JSON.parse(json);
      (async () => {
        try {
          const init = { method: options.method || 'GET', headers: options.headers || {}, redirect: options.followRedirects === false ? 'manual' : 'follow' };
          if (options.body !== undefined) init.body = options.body;
          if (options.bodyBase64 !== undefined) init.body = Buffer.from(options.bodyBase64, 'base64');
          const response = await fetchImpl(options.url, init);
          const bytes = Buffer.from(await response.arrayBuffer());
          const headers = [];
          response.headers.forEach((value, name) => headers.push([name, value]));
          const type = response.headers.get('content-type') || '';
          const charset = options.encoding || (/charset=([^;]+)/i.exec(type) || [])[1] || 'utf-8';
          let text;
          try { text = new TextDecoder(charset.trim()).decode(bytes); } catch { text = new TextDecoder('utf-8').decode(bytes); }
          bodies.set(id, bytes);
          if (bodies.size > 16) bodies.delete(bodies.keys().next().value);
          const result = { id, status: response.status, statusText: response.statusText, url: response.url || options.url, headers, text, redirected: Boolean(response.redirected) };
          result.cloudflare = isChallenge(result.status, headers, text);
          context.NobuModules.settle(id, JSON.stringify(result));
        } catch (error) {
          context.NobuModules.settle(id, JSON.stringify({ error: String(error && (error.cause?.message || error.message) || error) }));
        }
      })();
    },
    body(id) {
      const bytes = bodies.get(id);
      return bytes ? bytes.toString('base64') : null;
    },
    timer(id, ms) { setTimeout(() => context.NobuModules.fire(id), ms); },
    log(level, text) { logs.push(`[${level}] ${text}`); },
    read(relative) {
      try { return fs.readFileSync(file(relative), 'utf8'); } catch { return null; }
    },
    write(relative, text) {
      fs.mkdirSync(path.dirname(file(relative)), { recursive: true });
      fs.writeFileSync(file(relative), text);
    },
    remove(relative) { fs.rmSync(file(relative), { force: true }); },
    list(relative) {
      try { return JSON.stringify(fs.readdirSync(file(relative))); } catch { return '[]'; }
    },
    /** The app's bundled scripts the runtime loads when it needs them (MangayomiDart.js.txt). */
    resource(name) {
      if (!/^[A-Za-z]+$/.test(String(name))) return null;
      const dir = process.env.NOBU_RESOURCES || path.join(here, '..', '..', 'Nobuyomi', 'ExtensionRuntime');
      try { return fs.readFileSync(path.join(dir, `${name}.js.txt`), 'utf8'); } catch { return null; }
    },
    decode(base64, label) {
      try { return new TextDecoder(label).decode(Buffer.from(base64, 'base64')); } catch { return null; }
    },
    done(id, json) {
      const resolve = pending.get(id);
      if (resolve) {
        pending.delete(id);
        resolve(JSON.parse(json));
      }
    },
  };
  context.__nobu = native;
  vm.runInContext(await bundle(), context, { filename: 'ModuleRuntime.js' });
  return {
    context,
    logs,
    /** The answer as {result} or {error, type, url, trace}. */
    raw(method, params = {}, timeout = 120000) {
      return new Promise((resolve) => {
        const id = nextCall++;
        const timer = setTimeout(() => { pending.delete(id); resolve({ error: `Timed out after ${timeout} ms`, type: 'Timeout' }); }, timeout);
        pending.set(id, (value) => { clearTimeout(timer); resolve(value); });
        context.NobuModules.call(id, method, JSON.stringify(params));
      });
    },
    async call(method, params = {}) {
      const answer = await this.raw(method, params);
      if (answer.error) {
        const error = new Error(answer.error);
        Object.assign(error, answer);
        throw error;
      }
      return answer.result;
    },
  };
}
