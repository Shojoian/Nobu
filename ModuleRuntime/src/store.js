// Files in the runtime's folder, and each module's saved settings and storage.

import { native } from './native.js';

export function readJSON(path, fallback) {
  try {
    const text = native.read(path);
    return text === null || text === undefined ? fallback : JSON.parse(text);
  } catch {
    return fallback;
  }
}

export function writeJSON(path, value) {
  native.write(path, JSON.stringify(value));
}

/** A module's settings (`prefs`, by key) and free storage (`strings`, `storage`). */
export class ModuleStore {
  constructor(path) {
    this.path = path;
    const saved = readJSON(path, {});
    this.prefs = saved.prefs || {};
    this.strings = saved.strings || {};
    this.storage = saved.storage || {};
  }

  save() {
    writeJSON(this.path, { prefs: this.prefs, strings: this.strings, storage: this.storage });
  }

  setPref(key, value) {
    this.prefs[key] = value;
    this.save();
  }
}

/** The values the app sends for a setting: text, "true"/"false", or a JSON array. */
export function parsePreferenceValue(type, value) {
  if (type === 'switch' || type === 'checkbox') return value === 'true';
  if (type === 'multiSelect') {
    try {
      const list = JSON.parse(value);
      return Array.isArray(list) ? list.map(String) : [];
    } catch {
      return [];
    }
  }
  return String(value ?? '');
}

export function preference(fields) {
  return {
    key: String(fields.key),
    type: fields.type,
    title: String(fields.title ?? fields.key),
    summary: fields.summary ? String(fields.summary) : null,
    enabled: fields.enabled !== false,
    entries: (fields.entries || []).map(String),
    entryValues: (fields.entryValues || fields.entries || []).map(String),
    value: fields.value === undefined || fields.value === null ? null : String(fields.value),
    checked: fields.checked === undefined ? null : Boolean(fields.checked),
    values: (fields.values || []).map(String),
  };
}
