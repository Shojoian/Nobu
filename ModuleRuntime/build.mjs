// Bundles the runtime into one script for JavaScriptCore:
//   node build.mjs   ->   ../Nobuyomi/ExtensionRuntime/ModuleRuntime.js.txt
// (a .txt so Xcode copies it into the app instead of treating it as source code)
//
// The script starts with the license of every library it includes, as their licenses ask.
import { build } from 'esbuild';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';

const here = dirname(fileURLToPath(import.meta.url));
const outfile = process.argv[2] || join(here, '..', 'Nobuyomi', 'ExtensionRuntime', 'ModuleRuntime.js.txt');

const result = await build({
  entryPoints: [join(here, 'src', 'index.js')],
  bundle: true,
  format: 'iife',
  platform: 'browser',
  target: 'safari16',
  minify: true,
  legalComments: 'none',
  charset: 'utf8',
  define: { 'process.env.NODE_ENV': '"production"' },
  outfile,
  write: false,
  metafile: true,
  logLevel: 'warning',
});

/** The folders of the packages whose files went into the bundle. */
function bundledPackages(metafile) {
  const folders = new Set();
  for (const input of Object.keys(metafile.inputs)) {
    const path = input.replace(/\\/g, '/');
    const at = path.lastIndexOf('node_modules/');
    if (at < 0) continue;
    const rest = path.slice(at + 'node_modules/'.length).split('/');
    const name = rest[0].startsWith('@') ? `${rest[0]}/${rest[1]}` : rest[0];
    folders.add(join(here, path.slice(0, at), 'node_modules', name));
  }
  return [...folders].sort();
}

// For a package that only names its license in package.json.
const STANDARD = {
  ISC: (owner) => `Copyright (c) ${owner}\n\nPermission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission notice appear in all copies.\n\nTHE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.`,
  MIT: (owner) => `Copyright (c) ${owner}\n\nPermission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.`,
};

function notice(folder) {
  const manifest = JSON.parse(readFileSync(join(folder, 'package.json'), 'utf8'));
  const file = readdirSync(folder).find((name) => /^(licen[cs]e|copying)(\.|$)/i.test(name));
  let text;
  if (file) {
    text = readFileSync(join(folder, file), 'utf8').trim();
  } else {
    const owner = typeof manifest.author === 'string' ? manifest.author.replace(/\s*<[^>]*>/, '') : manifest.author?.name;
    if (!STANDARD[manifest.license] || !owner) throw new Error(`${manifest.name} has no license file to include.`);
    text = STANDARD[manifest.license](owner);
  }
  return `${manifest.name} ${manifest.version} (${manifest.license})\n\n${text.replace(/\*\//g, '* /')}`;
}

const notices = bundledPackages(result.metafile).map(notice);
const banner = `/*\nNobuyomi's module runtime. It includes these libraries:\n\n${notices.join('\n\n----------------------------------------\n\n')}\n*/\n`;
const code = result.outputFiles.find((file) => file.path.endsWith('.txt') || file.path.endsWith('.js')).text;
writeFileSync(outfile, banner + code);
console.log(`Wrote ${outfile} (${notices.length} library licenses)`);
