// The app's extension data (Nobuyomi/ExtensionRuntime/ExtensionModels.swift), built from what
// modules return. Every field the app decodes as required is always filled.

/** Mihon's title statuses. */
export const Status = {
  unknown: 0,
  ongoing: 1,
  completed: 2,
  licensed: 3,
  publishingFinished: 4,
  cancelled: 5,
  onHiatus: 6,
};

/** A status from its name in any of the formats modules use. */
export function statusFromText(text) {
  const value = String(text ?? '').trim().toLowerCase().replace(/[\s_-]+/g, '');
  if (!value) return Status.unknown;
  if (/(publishingfinished|finishedpublishing)/.test(value)) return Status.publishingFinished;
  if (/(ongoing|releasing|publishing|airing|continu|enco?urs|enemisi[oó]n|curso|enandamento|devam|berlanjut|đangtiến|連載|连载|進行)/.test(value)) return Status.ongoing;
  if (/(complete|finished|ended|termin|finaliz|conclu|tamamland|selesai|hoànthành|完結|完结)/.test(value)) return Status.completed;
  if (/(hiatus|pause|onhold|hold)/.test(value)) return Status.onHiatus;
  if (/(cancel|dropped|abandon|discontinu)/.test(value)) return Status.cancelled;
  if (/licen/.test(value)) return Status.licensed;
  return Status.unknown;
}

const text = (value) => (value === undefined || value === null ? null : String(value));
const nonEmpty = (value) => {
  const out = text(value);
  return out && out.trim() ? out : null;
};

export function entry(fields) {
  return {
    url: String(fields.url ?? ''),
    title: String(fields.title ?? '').trim(),
    thumbnailUrl: nonEmpty(fields.thumbnailUrl),
    author: nonEmpty(fields.author),
    artist: nonEmpty(fields.artist),
    description: nonEmpty(fields.description),
    genres: (fields.genres || []).map((genre) => String(genre).trim()).filter(Boolean),
    status: Number.isInteger(fields.status) ? fields.status : Status.unknown,
    initialized: Boolean(fields.initialized),
    memo: nonEmpty(fields.memo),
  };
}

export function page(entries, hasNextPage) {
  return { entries, hasNextPage: Boolean(hasNextPage) && entries.length > 0 };
}

/** The number in a chapter or episode name ("Chapter 12.5", "Ep. 3"), or -1. */
export function numberFromName(name) {
  const value = String(name ?? '');
  const labelled = /(?:chapter|chap|ch|episode|ep|vol(?:ume)?|capitulo|capítulo|cap|épisode|episodio|bölüm|chương|tập|глава|серия|話|话|集)\.?\s*[:#-]?\s*(\d+(?:[.,]\d+)?)/i.exec(value);
  if (labelled) return parseFloat(labelled[1].replace(',', '.'));
  const any = /(\d+(?:\.\d+)?)/.exec(value);
  return any ? parseFloat(any[1]) : -1;
}

export function item(fields) {
  let number = Number(fields.number);
  // Some modules give every chapter 0; the name then has the real number.
  if (!Number.isFinite(number) || number <= 0) {
    const named = numberFromName(fields.name);
    if (!Number.isFinite(number) || number < 0 || named > 0) number = named;
  }
  const scanlator = Array.isArray(fields.scanlator) ? fields.scanlator.filter(Boolean).join(', ') : fields.scanlator;
  return {
    url: String(fields.url ?? ''),
    name: String(fields.name ?? '').trim() || (number >= 0 ? `${number}` : ''),
    number: Number.isFinite(number) ? number : -1,
    dateUpload: Number.isFinite(fields.dateUpload) && fields.dateUpload > 0 ? Math.floor(fields.dateUpload) : 0,
    scanlator: nonEmpty(scanlator),
    summary: nonEmpty(fields.summary),
    previewUrl: nonEmpty(fields.previewUrl),
    filler: Boolean(fields.filler),
    memo: nonEmpty(fields.memo),
  };
}

/** Items newest first, as Mihon lists them, when a module gives them oldest first. */
export function newestFirst(items) {
  if (items.length < 2) return items;
  const first = items[0].number;
  const last = items[items.length - 1].number;
  if (first >= 0 && last >= 0 && first < last) return items.slice().reverse();
  return items;
}

export function imagePage(index, imageUrl, headers) {
  const clean = {};
  for (const [name, value] of Object.entries(headers || {})) {
    if (value !== undefined && value !== null) clean[name] = String(value);
  }
  // The page's address carries its headers: the app passes only the address back to load it.
  return {
    index,
    url: JSON.stringify({ u: String(imageUrl), h: clean }),
    imageUrl: String(imageUrl),
    headers: clean,
  };
}

/** An image request from a page's address (see imagePage). */
export function imageRequest(pageUrl, imageUrl) {
  try {
    const parsed = JSON.parse(pageUrl);
    if (parsed && typeof parsed.u === 'string') return { url: parsed.u, headers: parsed.h || {} };
  } catch {
    // An address from elsewhere.
  }
  return { url: imageUrl || pageUrl, headers: {} };
}

export function track(url, lang) {
  return { url: String(url), lang: String(lang || 'Unknown') };
}

export function video(fields) {
  const quality = String(fields.quality || 'Video').trim();
  const resolution = /(\d{3,4})p/i.exec(quality);
  const headers = {};
  for (const [name, value] of Object.entries(fields.headers || {})) {
    if (value !== undefined && value !== null) headers[name] = String(value);
  }
  return {
    url: String(fields.url),
    quality,
    resolution: resolution ? parseInt(resolution[1], 10) : null,
    headers,
    subtitles: (fields.subtitles || []).filter((t) => t && t.url),
    audio: (fields.audio || []).filter((t) => t && t.url),
    preferred: Boolean(fields.preferred),
    timestamps: null,
  };
}

export function hoster(name, url, videos, error) {
  const out = { name: String(name), url: String(url || ''), videos };
  if (error) out.error = String(error);
  return out;
}

/** A date in milliseconds from what modules give: milliseconds, seconds, ISO text or "3 days ago". */
export function parseDate(value) {
  if (value === undefined || value === null || value === '') return 0;
  if (typeof value === 'number') return value < 1e11 ? value * 1000 : value;
  const raw = String(value).trim();
  if (/^\d+$/.test(raw)) {
    const number = parseInt(raw, 10);
    return number < 1e11 ? number * 1000 : number;
  }
  const relative = relativeDate(raw);
  if (relative) return relative;
  const parsed = Date.parse(raw);
  return Number.isFinite(parsed) ? parsed : 0;
}

const UNITS = [
  [/(second|sec|segundo|seconde|detik|giây|секунд|秒)/i, 1000],
  [/(minute|min|minuto|menit|phút|минут|分)/i, 60000],
  [/(hour|hr|hora|heure|jam|giờ|час|時間|小时)/i, 3600000],
  [/(day|día|dia|jour|hari|ngày|день|дня|дней|日|天)/i, 86400000],
  [/(week|wk|semana|semaine|minggu|tuần|недел|週|周)/i, 604800000],
  [/(month|mes|mois|bulan|tháng|месяц|ヶ月|个月)/i, 2592000000],
  [/(year|yr|año|ano|an\b|tahun|năm|год|лет|年)/i, 31536000000],
];

function relativeDate(raw) {
  const lower = raw.toLowerCase();
  const now = Date.now();
  if (/^(today|just now|now|hoy|aujourd'hui|hari ini|сегодня|今日)/.test(lower)) return now;
  if (/^(yesterday|ayer|hier|kemarin|вчера|昨日)/.test(lower)) return now - 86400000;
  const match = /(\d+|an?|one)\s*([^\d\s][^\d]*?)\s*(ago|atrás|hace|il y a|lalu|trước|назад|前)?$/i.exec(lower) ||
    /(?:hace|il y a)\s*(\d+|un|una)\s*(\S+)/i.exec(lower);
  if (!match) return 0;
  if (!/(ago|atrás|hace|il y a|lalu|trước|назад|前)/i.test(lower)) return 0;
  const amount = /^\d+$/.test(match[1]) ? parseInt(match[1], 10) : 1;
  for (const [pattern, ms] of UNITS) {
    if (pattern.test(match[2])) return now - amount * ms;
  }
  return 0;
}

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/** A date in a Java-style pattern ("MMM dd, yyyy"), as Mangayomi's parseDates takes. */
export function parseWithPattern(value, pattern) {
  const raw = String(value).trim();
  const relative = relativeDate(raw);
  if (relative) return relative;
  if (!pattern) return parseDate(raw);
  const tokens = [];
  let regex = '';
  const parts = pattern.match(/(y+|M+|d+|H+|h+|m+|s+|S+|a+|E+|Z+|z+|X+|'[^']*'|[^yMdHhmsSaEZzX']+)/g) || [];
  for (const part of parts) {
    if (/^y+$/.test(part)) { tokens.push('y'); regex += part.length === 2 ? '(\\d{2})' : '(\\d{4})'; }
    else if (/^M{3,}$/.test(part)) { tokens.push('MMM'); regex += '([^\\s\\d.,/-]+)\\.?'; }
    else if (/^M+$/.test(part)) { tokens.push('M'); regex += '(\\d{1,2})'; }
    else if (/^d+$/.test(part)) { tokens.push('d'); regex += '(\\d{1,2})(?:st|nd|rd|th)?'; }
    else if (/^[Hh]+$/.test(part)) { tokens.push('H'); regex += '(\\d{1,2})'; }
    else if (/^m+$/.test(part)) { tokens.push('m'); regex += '(\\d{1,2})'; }
    else if (/^s+$/.test(part)) { tokens.push('s'); regex += '(\\d{1,2})'; }
    else if (/^S+$/.test(part)) { tokens.push('S'); regex += '(\\d+)'; }
    else if (/^a+$/.test(part)) { tokens.push('a'); regex += '([AaPp][Mm])'; }
    else if (/^E+$/.test(part)) { tokens.push('E'); regex += '([^\\s\\d,]+)'; }
    else if (/^[ZzX]+$/.test(part)) { tokens.push('Z'); regex += '(\\S+)'; }
    else if (part.startsWith("'")) { regex += part.slice(1, -1).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }
    else { regex += part.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s*'); }
  }
  const match = new RegExp('^' + regex, 'i').exec(raw);
  if (!match) return parseDate(raw);
  let year = new Date().getFullYear();
  let month = 0;
  let day = 1;
  let hour = 0;
  let minute = 0;
  let second = 0;
  let pm = null;
  tokens.forEach((token, i) => {
    const part = match[i + 1];
    if (token === 'y') year = part.length === 2 ? 2000 + parseInt(part, 10) : parseInt(part, 10);
    else if (token === 'M') month = parseInt(part, 10) - 1;
    else if (token === 'MMM') {
      const index = MONTHS.indexOf(part.slice(0, 3).toLowerCase());
      if (index >= 0) month = index;
    } else if (token === 'd') day = parseInt(part, 10);
    else if (token === 'H') hour = parseInt(part, 10);
    else if (token === 'm') minute = parseInt(part, 10);
    else if (token === 's') second = parseInt(part, 10);
    else if (token === 'a') pm = /p/i.test(part);
  });
  if (pm === true && hour < 12) hour += 12;
  if (pm === false && hour === 12) hour = 0;
  const time = Date.UTC(year, month, day, hour, minute, second);
  return Number.isFinite(time) ? time : 0;
}

/** A version text ("1.2.3") as a number that grows with each release. */
export function versionCode(version) {
  const parts = String(version ?? '0').split(/[^\d]+/).filter(Boolean).slice(0, 4).map((part) => parseInt(part, 10));
  while (parts.length < 4) parts.push(0);
  return parts.reduce((sum, part) => sum * 1000 + Math.min(part, 999), 0);
}

/** An ISO 639-1 code from a language as module indexes name it. */
const LANGUAGE_NAMES = {
  english: 'en', 'español': 'es', spanish: 'es', 'português': 'pt', portuguese: 'pt', 'português (brasil)': 'pt-BR',
  'français': 'fr', french: 'fr', deutsch: 'de', german: 'de', italiano: 'it', italian: 'it', 'русский': 'ru', russian: 'ru',
  'українська': 'uk', ukrainian: 'uk', polski: 'pl', polish: 'pl', 'türkçe': 'tr', turkish: 'tr', 'العربية': 'ar', arabic: 'ar',
  '中文': 'zh', '中文 (简体)': 'zh', '中文 (繁體)': 'zh-Hant', chinese: 'zh', '日本語': 'ja', japanese: 'ja', '한국어': 'ko', korean: 'ko',
  'bahasa indonesia': 'id', indonesian: 'id', 'tiếng việt': 'vi', vietnamese: 'vi', 'ไทย': 'th', thai: 'th', 'हिन्दी': 'hi', hindi: 'hi',
  'filipino': 'fil', 'tagalog': 'tl', 'čeština': 'cs', czech: 'cs', magyar: 'hu', 'nederlands': 'nl', svenska: 'sv', 'ελληνικά': 'el',
  'فارسی': 'fa', persian: 'fa', 'עברית': 'he', 'română': 'ro', 'български': 'bg', 'srpski': 'sr', 'српски': 'sr', 'bahasa melayu': 'ms',
  '조선말': 'ko', 'বাংলা': 'bn', bengali: 'bn', 'ລາວ': 'lo', 'မြန်မာ': 'my', 'italiano (italia)': 'it',
  multi: 'all', multiple: 'all', all: 'all',
};

export function languageCode(value) {
  const raw = String(value ?? '').replace(/[‎‏]/g, '').trim();
  if (!raw) return 'all';
  if (/^[a-z]{2,3}([-_][A-Za-z]{2,4})?$/.test(raw)) return raw.replace('_', '-');
  const lower = raw.toLowerCase();
  if (LANGUAGE_NAMES[lower]) return LANGUAGE_NAMES[lower];
  const head = lower.split(/[\s(,]/)[0];
  return LANGUAGE_NAMES[head] || 'all';
}

export function absoluteUrl(url, base) {
  if (!url) return url;
  try {
    return new URL(url, base || undefined).href;
  } catch {
    return url;
  }
}
