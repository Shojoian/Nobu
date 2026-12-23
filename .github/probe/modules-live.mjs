// Runs Mangayomi (Dart sources only) and Paperback extensions through Kura's module runtime with
// the network, as the app would: install, popular, search, details, chapters, pages or videos.
// Adult sources are skipped. Writes a Markdown report to stdout.
//   node modules-live.mjs <ModuleRuntime folder> <settings file>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const [runtimeDir, settingsFile] = process.argv.slice(2);
const { createRuntime } = await import(path.resolve(runtimeDir, 'test', 'harness.mjs'));
const settings = fs.readFileSync(settingsFile, 'utf8').split('\n').filter((l) => l && !l.startsWith('#'));
const repos = settings.filter((l) => l.startsWith('repo=')).map((l) => l.slice(5).trim());
const perFile = Number((settings.find((l) => l.startsWith('perfile=')) || 'perfile=3').slice(8));

const UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
// While `capture` is a list, every answer is noted in it (for the diagnosis pass below).
let capture = null;
const fetchImpl = async (url, init = {}) => {
  const response = await fetch(url, { ...init, signal: AbortSignal.timeout(40000) });
  if (capture) {
    const text = await response.clone().text().catch(() => '');
    const title = (/<title[^>]*>([^<]*)/i.exec(text) || [])[1] || '';
    capture.push(`${init.method || 'GET'} ${String(url).slice(0, 120)} -> ${response.status} ${response.headers.get('content-type') || ''} ${text.length}b${title ? ` "${title.trim().slice(0, 60)}"` : ''} ${title ? '' : JSON.stringify(text.slice(0, 80))}`);
  }
  return response;
};
const rt = await createRuntime({ dataDir: fs.mkdtempSync(path.join(os.tmpdir(), 'modules-live-')), fetchImpl, logs: [] });
await rt.call('setUserAgent', { userAgent: UA });

const short = (text) => String(text ?? '').replace(/\s+/g, ' ').slice(0, 140);
async function step(name, run) {
  const started = Date.now();
  try {
    const value = await run();
    return { name, ok: true, value, ms: Date.now() - started };
  } catch (error) {
    return { name, ok: false, error: short(error.message || error), ms: Date.now() - started };
  }
}

async function trySource(repoUrl, ext) {
  const id = ext.packageName;
  const out = [];
  const install = await step('install', () => rt.call('install', { repo: repoUrl, package: id }));
  out.push(install);
  if (!install.ok) return out;
  const source = (await rt.call('sources')).find((s) => s.id === id);
  let list = null;
  if (!source.searchOnly) {
    const popular = await step('popular', () => rt.call('popular', { source: id, page: '1' }));
    out.push({ ...popular, note: popular.ok ? `${popular.value.entries.length} titles` : '' });
    if (popular.ok && popular.value.entries.length) list = popular.value.entries;
  }
  const query = list ? list[0].title.split(/\s+/).slice(0, 2).join(' ') : 'love';
  const search = await step('search', () => rt.call('search', { source: id, query, page: '1' }));
  out.push({ ...search, note: search.ok ? `${search.value.entries.length} for "${query}"` : '' });
  if (!list && search.ok && search.value.entries.length) list = search.value.entries;
  if (!list) return out;
  const entry = list[0];
  out.push(await step('details', () => rt.call('details', { source: id, url: entry.url, title: entry.title })));
  const kind = source.kind === 'ANIME' ? 'episodes' : 'chapters';
  const items = await step(kind, () => rt.call(kind, { source: id, url: entry.url, title: entry.title }));
  out.push({ ...items, note: items.ok ? `${items.value.length}` : '' });
  if (!items.ok || !items.value.length) return out;
  const item = items.value[items.value.length - 1];
  if (source.kind === 'ANIME') {
    const videos = await step('videos', () => rt.call('videos', { source: id, url: item.url, name: item.name }));
    out.push({ ...videos, note: videos.ok ? `${videos.value.reduce((n, h) => n + h.videos.length, 0)} videos` : '' });
  } else if (source.novel) {
    const text = await step('text', () => rt.call('text', { source: id, url: item.url, name: item.name }));
    out.push({ ...text, note: text.ok ? `${text.value.length} characters` : '' });
  } else {
    const pages = await step('pages', () => rt.call('pages', { source: id, url: item.url, name: item.name }));
    out.push({ ...pages, note: pages.ok ? `${pages.value.length} pages` : '' });
    if (pages.ok && pages.value.length) {
      const page = pages.value[0];
      const image = await step('image', async () => {
        const request = await rt.call('imageRequest', { source: id, url: page.url, imageUrl: page.imageUrl });
        const response = await fetchImpl(request.url, { headers: request.headers });
        const type = response.headers.get('content-type') || '';
        if (!response.ok || !/image|octet/.test(type)) throw new Error(`HTTP ${response.status} ${type}`);
        return type;
      });
      out.push({ ...image, note: image.ok ? image.value : '' });
    }
  }
  return out;
}

const lines = ['| Source | Repository | Result | Steps |', '| --- | --- | --- | --- |'];
let total = 0;
let full = 0;
const chosen = [];
for (const repoUrl of repos) {
  const repo = await step('repo', () => rt.call('repo', { url: repoUrl }));
  if (!repo.ok) { lines.push(`| (repository) | ${repoUrl} | failed | ${repo.error} |`); continue; }
  const counts = new Map();
  for (const ext of repo.value.extensions) {
    if (ext.nsfw) continue;
    const key = ext.apkUrl;
    counts.set(key, (counts.get(key) || 0) + 1);
    // Mangayomi's JavaScript sources ran before this change; only its Dart ones are new.
    if (ext.packageName.startsWith('js:mangayomi:') && !/\.dart$/.test(ext.apkUrl || '')) continue;
    if (counts.get(key) > perFile) continue;
    chosen.push({ repoUrl, ext });
  }
}
const queue = [...chosen];
const results = [];
await Promise.all(Array.from({ length: 6 }, async () => {
  while (queue.length) {
    const job = queue.shift();
    results.push({ ...job, steps: await trySource(job.repoUrl, job.ext) });
  }
}));
results.sort((a, b) => a.ext.name.localeCompare(b.ext.name));

// Diagnosis: run again, one at a time, each step that found nothing or failed inside the source,
// and keep what the sites answered.
const diagnoses = [];
for (const { ext, steps } of results) {
  const empty = steps.find((s) => s.ok && /^0 /.test(s.note || ''));
  const broken = steps.find((s) => !s.ok && /Runtime Error|RangeError|FormatException|Cast failed/.test(s.error || ''));
  const target = broken || empty;
  if (!target || !['popular', 'search', 'pages', 'videos', 'chapters', 'episodes'].includes(target.name)) continue;
  capture = [];
  const id = ext.packageName;
  const params = { source: id, page: '1', query: 'love' };
  if (['pages', 'videos'].includes(target.name)) continue; // Needs the chapter; the requests of the first pass are enough.
  const again = await rt.raw(target.name, params, 60000);
  diagnoses.push(`### ${ext.name}: ${target.name}\n\n${again.error ? `Error: ${short(again.error)}` : `Answer: ${short(JSON.stringify(again.result))}`}\n\n\`\`\`\n${capture.join('\n')}\n\`\`\``);
  capture = null;
}
for (const { repoUrl, ext, steps } of results) {
  total++;
  const last = steps[steps.length - 1];
  const reached = steps.filter((s) => s.ok).map((s) => s.name);
  const done = steps.every((s) => s.ok) && ['pages', 'text', 'videos', 'image'].includes(last.name);
  if (done) full++;
  const where = new URL(repoUrl).host + new URL(repoUrl).pathname.replace(/\/[^/]*\.json$/, '');
  const detail = steps.map((s) => `${s.name}${s.ok ? ' ok' + (s.note ? ` (${s.note})` : '') : ` FAILED: ${s.error}`}`).join('; ');
  lines.push(`| ${ext.name} (${ext.apkUrl && ext.apkUrl.endsWith('.dart') ? 'Dart' : ext.packageName.split(':')[1]}) | ${where} | ${done ? 'all steps' : `up to ${reached[reached.length - 1] || 'nothing'}`} | ${detail.replace(/\|/g, '/')} |`);
}
console.log(`${full} of ${total} sources went all the way (install to pages, text or videos).\n`);
console.log(lines.join('\n'));
if (diagnoses.length) console.log(`\n## What the sites answered\n\n${diagnoses.join('\n\n')}`);
