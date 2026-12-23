// Builds the runtime for Mangayomi's Dart sources into one script for JavaScriptCore:
//   node build.mjs   ->   ../../Nobuyomi/ExtensionRuntime/MangayomiDart.js.txt
// Needs the Dart SDK (`dart` on the PATH, or DART=/path/to/dart). The script starts with the license
// of every package dart2js put into it, as their licenses ask.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { cpSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import * as d4rtPatch from './patches/d4rt.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const outfile = process.argv[2] || join(here, '..', '..', 'Nobuyomi', 'ExtensionRuntime', 'MangayomiDart.js.txt');
const dart = process.env.DART || 'dart';

execFileSync(dart, ['pub', 'get', '--enforce-lockfile'], { cwd: here, stdio: 'inherit' });
const work = mkdtempSync(join(tmpdir(), 'mangayomi-dart-'));
try {
  const config = JSON.parse(readFileSync(join(here, '.dart_tool', 'package_config.json'), 'utf8'));
  const base = new URL('file://' + join(here, '.dart_tool') + '/');
  for (const p of config.packages) p.rootUri = new URL(p.rootUri, base).href;

  // d4rt, with Kura's changes (patches/d4rt.mjs), from a copy of the pub cache's package.
  const d4rt = config.packages.find((p) => p.name === 'd4rt');
  const from = new URL(d4rt.rootUri).pathname;
  if (!from.replace(/\/$/, '').endsWith(`d4rt-${d4rtPatch.version}`)) throw new Error(`patches/d4rt.mjs is for d4rt ${d4rtPatch.version}; pubspec.lock has ${from}.`);
  const copy = join(work, 'd4rt');
  cpSync(from, copy, { recursive: true });
  for (const edit of d4rtPatch.edits) {
    const file = join(copy, edit.file);
    const text = readFileSync(file, 'utf8');
    if (text.split(edit.find).length !== 2) throw new Error(`A d4rt change no longer fits ${edit.file}.`);
    writeFileSync(file, text.replace(edit.find, () => edit.replace));
  }
  d4rt.rootUri = new URL('file://' + copy + '/').href;
  const packages = join(work, 'package_config.json');
  writeFileSync(packages, JSON.stringify(config));

  const built = join(work, 'out.js');
  execFileSync(dart, ['compile', 'js', '-O2', '--no-source-maps', `--packages=${packages}`, '-o', built, join('web', 'main.dart')], { cwd: here, stdio: 'inherit' });

  // The packages behind the files dart2js read (its .deps file), and their license files.
  const roots = config.packages.map((p) => ({ name: p.name, root: new URL(p.rootUri).pathname }));
  const used = new Set();
  for (const line of readFileSync(`${built}.deps`, 'utf8').split('\n')) {
    const path = decodeURIComponent(line.replace(/^file:\/\//, ''));
    for (const { name, root } of roots) if (path.startsWith(root.endsWith('/') ? root : root + '/')) used.add(name);
  }
  const notices = [];
  for (const { name, root } of roots.filter((r) => used.has(r.name)).sort((a, b) => a.name.localeCompare(b.name))) {
    if (name === 'nobu_mangayomi_dart') continue;
    const file = readdirSync(root).find((f) => /^(licen[cs]e|copying)(\.|$)/i.test(f));
    if (!file) throw new Error(`${name} has no license file to include.`);
    notices.push(`${name}\n\n${readFileSync(join(root, file), 'utf8').trim().replace(/\*\//g, '* /')}`);
  }
  const banner = [
    '/*',
    "Kura's runtime for Mangayomi's Dart sources, built with dart2js from ModuleRuntime/dart. Parts of",
    "ModuleRuntime/dart/lib are adapted from Mangayomi (Apache License 2.0, see ModuleRuntime/dart/NOTICE).",
    'It includes these packages and the Dart SDK libraries (BSD-3-Clause, https://github.com/dart-lang/sdk):',
    '',
    notices.join('\n\n----------------------------------------\n\n'),
    '*/',
    '',
  ].join('\n');
  writeFileSync(outfile, banner + readFileSync(built, 'utf8'));
  console.log(`Wrote ${outfile} (${notices.length} package licenses)`);
} finally {
  rmSync(work, { recursive: true, force: true });
}
