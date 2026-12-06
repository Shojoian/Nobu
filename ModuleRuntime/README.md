# Nobuyomi module runtime

Runs extensions written in **JavaScript and TypeScript**, next to the Kotlin extensions the
[extension host](../ExtensionHost/README.md) runs. It is one script (`src/`, bundled into
`Nobuyomi/ExtensionRuntime/ModuleRuntime.js.txt`) that the app loads into JavaScriptCore. It runs in Node
for testing.

Nobuyomi includes **no extensions and no repositories**, and the project isn't affiliated with the apps
below, their extensions or repositories, or the sites extensions read. **Installing a module runs its
code on your device.** Repositories of modules carry no signing key, so the app asks before it installs
one.

## What it runs

| Kind | Written for | A repository is | Media |
| --- | --- | --- | --- |
| JavaScript sources | Mangayomi | an index listing sources (`sourceCodeUrl`); only its JavaScript sources are used | Manga, anime, novels |
| Novel plugins | LNReader | an index of compiled plugins (`id`, `site`, `url`) | Novels |
| Modules | Sora (Sulfur) | one module's JSON (`sourceName`, `scriptUrl`), or a list of them | Anime, novels |
| Providers | Seanime | one extension's JSON (`type`, `payload` or `payloadURI`), or a list of them | Manga, anime |

`src/manager.js` reads a repository, tells which kind it is (`isIndex` in each file under
`src/flavors/`), downloads and test-loads a module when it's installed, and passes the app's calls to
it. Every module answers the **same methods with the same results as the extension host**
(`popular`, `search`, `filters`, `details`, `chapters`, `episodes`, `pages`, `text`, `videos`,
`hoster`, `preferences`, ...; see the host's method table), so the rest of the app treats both alike.
Package and source ids start with `js:<kind>:`, which is how `ExtensionRuntime.swift` sends a call here.

Each kind gets the globals its modules expect, written for this project from each app's published
extension API:

- **JavaScript sources**: `MProvider`, `Client`, `SharedPreferences`, `Document`/`Element` and the
  helper functions. Their search filters come back with default states filled in. A source that calls
  one of Mangayomi's built-in video host readers gets no videos from it, and still offers the servers
  it reads itself.
- **Novel plugins**: `require` of the `@libs/*` modules (fetch, storage, filter inputs, novel status,
  AES, errors), cheerio, htmlparser2 and dayjs. Plugin settings become the source's settings.
- **Modules**: `fetchv2` and the older `fetch`, and the scraping helpers.
- **Providers**: TypeScript is compiled when the provider is installed (sucrase). `fetch`, `LoadDoc`,
  `$store`, user preferences, CryptoJS and the other `$` helpers. An episode's first streaming server
  loads with it, and the others when they are picked.

Modules and providers have no popular or latest lists, only search, so their sources open on search
(`searchOnly`).

A request that meets a Cloudflare check ends the call with the page's address, so the app can pass the
check in a hidden web view and try again, as it does for the host.

Not supported: Mangayomi's Dart sources, anything that needs a web view to run a page's script
(`evaluateJavascriptViaWebview`, ChromeDP), EPUB parsing in Mangayomi sources, and protobuf requests in
novel plugins.

## On iOS

`Nobuyomi/ExtensionRuntime/ModuleRuntime.swift` creates one `JSContext` on a thread of its own with a
large stack, loads the script, and gives it `__nobu`, the app's side:

| Function | Does |
| --- | --- |
| `request(id, json)` | An HTTP request through `URLSession`, with the app's cookies; answered through `settle(id, json)` |
| `body(id)` | A recent answer's raw body, as base64 |
| `timer(id, ms)` | Calls `fire(id)` later |
| `read`, `write`, `remove`, `list` | Files in `Application Support/Modules`: `installed.json`, `code/`, `data/` |
| `decode(base64, label)` | Text in other encodings |
| `log(level, text)` | The app's log |
| `done(id, json)` | The answer to the app's call: `{result}` or `{error, type, url}` |

The app calls `NobuModules.call(id, method, paramsJSON)`. Images a module needs headers for are
downloaded by the app from the request the module describes (`imageRequest`, `coverRequest`).

## Build and test

Needs Node 20 or newer.

```sh
npm ci
npm run build    # writes ../Nobuyomi/ExtensionRuntime/ModuleRuntime.js.txt
npm test         # runs made-up modules of each kind against made-up sites
NOBU_BUNDLE=../Nobuyomi/ExtensionRuntime/ModuleRuntime.js.txt npm test   # the same on the built script
```

The built script is committed, so building the app needs no Node. Rebuild it after changing `src/`.
The tests download nothing: `test/fixtures/site.mjs` answers every request, and its sites and modules
are made up.

## Libraries

The built script includes these, and starts with each one's license text (`build.mjs` collects them from
the packages it bundled):

| Library | Used for | License |
| --- | --- | --- |
| cheerio, parse5, htmlparser2, dom-serializer | Reading HTML | MIT |
| css-select, css-what, cheerio-select, nth-check, domhandler, domutils, domelementtype, entities | Selectors and the document tree | BSD-2-Clause |
| boolbase | Selectors | ISC |
| crypto-js | Hashes and ciphers modules use | MIT |
| @noble/ciphers | AES-GCM for novel plugins | MIT |
| dayjs | Dates | MIT |
| sucrase, lines-and-columns, @jridgewell/* | Compiling TypeScript | MIT |
| ts-interface-checker | Compiling TypeScript | Apache-2.0 |

The runtime's own code is under Nobuyomi's license (MPL-2.0).
