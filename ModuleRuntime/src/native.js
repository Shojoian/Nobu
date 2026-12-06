// The app's side of the runtime. On iOS, ModuleRuntime.swift puts `__nobu` on the global object
// before this script runs; the Node tests (test/harness.mjs) put an equivalent one there.
//
//   request(id, json)      starts an HTTP request; the answer comes back through settle(id, json)
//   body(id)               the last answers' raw bodies, as base64 (null once forgotten)
//   timer(id, ms)          calls fire(id) after `ms` milliseconds
//   log(level, text)       writes to the app's log
//   read(path) / write(path, text) / remove(path) / list(dir)
//                          files in the runtime's own folder; paths are relative
//   decode(base64, label)  text in an encoding other than UTF-8 or Latin-1 (null if unknown)
//   done(id, json)         the answer to a call the app made (see index.js)

export const native = globalThis.__nobu;

const pending = new Map();
let nextId = 1;

/** Starts something native and resolves with the JSON text it settles with. */
export function nativeCall(start) {
  return new Promise((resolve) => {
    const id = nextId++;
    pending.set(id, resolve);
    start(id);
  });
}

export function settle(id, json) {
  const resolve = pending.get(id);
  if (!resolve) return;
  pending.delete(id);
  resolve(json);
}

const timers = new Map();
let nextTimer = 1;

export function startTimer(callback, ms) {
  const id = nextTimer++;
  timers.set(id, callback);
  native.timer(id, Math.max(0, Number(ms) || 0));
  return id;
}

export function stopTimer(id) {
  timers.delete(id);
}

export function fire(id) {
  const callback = timers.get(id);
  if (!callback) return;
  timers.delete(id);
  callback();
}

export function log(level, text) {
  try {
    native.log(level, String(text));
  } catch {
    // Logging must never break a call.
  }
}
