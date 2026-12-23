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

| Kind | A repository is | Media |
| --- | --- | --- |
| Mangayomi sources | an index listing sources (`sourceCodeUrl`), in JavaScript or in Dart | Manga, anime, novels |
| Novel plugins | an index of compiled plugins (`id`, `site`, `url`) | Novels |
| Modules | one module's JSON (`sourceName`, `scriptUrl`), or a list of them | Anime, novels |
| Providers | one extension's JSON (`type`, `payload` or `payloadURI`), or a list of them | Manga, anime |
| Paperback extensions | a Paperback repository's folder, or its `versioning.json` (0.8 or 0.9) | Manga |

`src/manager.js` reads a repository, tells which kind it is (`isIndex` in each file under
`src/flavors/`), downloads and test-loads a module when it's installed, and passes the app's calls to
it. Every module answers the **same methods with the same results as the extension host**
(`popular`, `search`, `filters`, `details`, `chapters`, `episodes`, `pages`, `text`, `videos`,
`hoster`, `preferences`, ...; see the host's method table), so the rest of the app treats both alike.
Package and source ids start with `js:<kind>:`, which is how `ExtensionRuntime.swift` sends a call here.

Each kind gets the globals its modules expect, written for this project from each app's published
extension API:

- **Mangayomi sources**: `MProvider`, `Client`, `SharedPreferences`, `Document`/`Element` and the
  helper functions. Sources written in Dart run in [d4rt](https://pub.dev/packages/d4rt), a Dart
  interpreter, with Mangayomi's Dart bridge (`MProvider`, `MManga`, `Client`, `parseHtml`, the
  filters and settings classes and the helper functions), built to JavaScript with dart2js from
  [`dart/`](dart/README.md) into `Nobuyomi/ExtensionRuntime/MangayomiDart.js.txt`. That script loads
  into the same context the first time a Dart source is used (`__nobu.resource`), and
  `flavors/mangayomi-dart.js` gives each Dart source the same methods as a JavaScript one, so both
  share one adapter. Their search filters come back with default states filled in. A source that calls
  one of its original app's built-in video host readers gets no videos from it, and still offers the servers
  it reads itself.
- **Novel plugins**: `require` of the `@libs/*` modules (fetch, storage, filter inputs, novel status,
  AES, errors), cheerio, htmlparser2 and dayjs. Plugin settings become the source's settings.
- **Modules**: `fetchv2` and the older `fetch`, and the scraping helpers.
- **Paperback extensions**: for 0.8 sources, `App` (the `create...` functions, a request manager that
  runs the source's interceptor, a state manager, the settings elements) and cheerio; for 0.9
  extensions, `Application` (requests, interceptors, state, selectors). Popular and Latest come from
  home or discover sections, a 0.8 source's tags become filters, and its settings switches, choices
  and text fields become the source's settings. 0.9 settings forms and search forms aren't read yet.
  A chapter's address keeps the title's id with the chapter's, as `getChapterDetails` needs both.
- **Providers**: TypeScript is compiled when the provider is installed (sucrase). `fetch`, `LoadDoc`,
  `$store`, user preferences, CryptoJS and the other `$` helpers. An episode's first streaming server
  loads with it, and the others when they are picked.

Modules and providers have no popular or latest lists, only search, so their sources open on search
(`searchOnly`).

A request that meets a bot check ends the call with the page's address, so the app can pass the
check in a hidden web view and try again, as it does for the host.

Kura doesn't do torrents: Mangayomi sources for torrent sites aren't listed, and magnet and torrent
links are left out of videos.

Not supported: Mangayomi's built-in video host readers (a source that calls one gets no videos from
it), anything that needs a web view to run a page's script
(`evaluateJavascriptViaWebview`, ChromeDP), EPUB parsing in JavaScript sources, and protobuf requests in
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
| `resource(name)` | One of the app's scripts the runtime loads when it needs it (`MangayomiDart`) |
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

The tests load the app's `MangayomiDart.js.txt` for Dart sources (`NOBU_RESOURCES` points elsewhere).
Rebuilding it needs the Dart SDK: see [`dart/README.md`](dart/README.md).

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
