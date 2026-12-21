# Nobuyomi extension host

Runs extensions written for the common Kotlin manga and anime extension APIs
without Android and without a server. It is the engine inside the Nobuyomi iOS app, on an embedded
interpreter-only JVM, and it also runs on a desktop JVM for testing.

Nobuyomi includes **no extensions and no repositories**. Everything here works on what the person
using it adds. The project isn't affiliated with the authors of those apps, extensions or
repositories, or with the sites extensions read.

**Installing an extension runs its code on your device or machine.** Only install from repositories
you trust.

JavaScript and TypeScript extensions don't come here: the app runs them in JavaScriptCore with the
[module runtime](../ModuleRuntime/README.md), which answers the same methods.

## How an extension runs

```
repo index ──► APK ──► check signer ──► dex2jar ──► JAR ──► class loader ──► Source ──► JSON
```

1. **Repo index**: `index.json` (the newer format) or `index.min.json` (the classic one). See
   `RepoIndex.kt`.
2. **Signer check**: the APK's signature is verified (v1, v2 and v3, with apksig) and its
   certificate must match the repo's published key. For a repo without a key, the first install needs
   `trust=true` (the app asks the person first); the signer is then remembered for that package
   (`trusted-signers.txt`), so updates signed the same way install, and others are refused.
3. **JAR**: if the repo publishes a prebuilt JAR, it is used, after checking that it names the same
   package, version and source classes as the verified APK. Otherwise dex2jar rewrites the Android
   (Dalvik) bytecode to Java bytecode, a few Android-only calls are patched, and the APK's `assets/`
   are copied in. See `ApkConverter.kt`.

   Prebuilt JARs matter: some APKs are minified, and dex2jar's output for them can fail the JVM's
   bytecode verifier (`VerifyError`). `install ... dex2jar=true` forces conversion.
4. **Load**: each extension gets its own class loader. Extensions find the Android classes they
   expect (`SharedPreferences`, `Uri`, `WebView`, ...) in the AndroidCompat layer (see Sources below). Manga
   extension-lib 1.3 to 1.6 and anime 12 to 17 are implemented and tested. Other versions install
   too; one that calls something the host lacks fails at that call with an error that says what.
5. **Call**: everything goes through `HostApi.call(method, paramsJson) -> resultJson`, the one
   function the iOS app reaches through JNI. The JSON shapes are in `api/Dto.kt`.

## Methods

| Method | What it does |
| --- | --- |
| `repo`, `install`, `uninstall`, `installed` | A repository's extensions, and the installed ones |
| `sources` | Installed sources, with the headers their covers need |
| `popular`, `latest`, `search` | Listings; `search` takes a source's filters with the chosen values |
| `filters` | A source's search filters: headers, choices, text, checkboxes, three-state, sort and groups |
| `details`, `chapters`, `episodes`, `seasons` | One title, and its list |
| `pages`, `image`, `cover` | A chapter's pages, and images downloaded **through the extension** |
| `text` | A novel chapter's text, as HTML |
| `videos`, `hoster` | An episode's videos by hoster, with subtitles, audio and intro times; a hoster that is only asked when picked |
| `webUrl` | The page of a title, chapter or episode on its site |
| `preferences`, `setPreference` | An extension's own settings |
| `userAgent`, `setUserAgent` | The web view's user agent, for bot checks |
| `cookies`, `setCookies`, `clearCookies` | Cookies shared with the app's web views |
| `setDns` | DNS over HTTPS for everything the host loads |
| `certificates` | The certificate authorities Java trusts, as a PEM file |
| `webViewEvent` | What a page in an extension's web view did |
| `selfTest` | Checks JavaScript, HTML, HTTPS and the WebView support library's glue without any extension |

`pages` returns opaque page keys. Apps must not fetch `imageUrl` directly: many sources build the real
request in the extension (some pick a server and report back; others unscramble images in an
interceptor). Covers are loaded with the source's headers first, and with `cover` when a site refuses.

`videos` asks hosters side by side, and one that fails doesn't take the others down: it comes back with
its error and no videos. `seasons` is for anime whose `details` say `hasSeasons` (extension-lib 16).
Novel extensions are manga extensions with `fetchPageText` (see `NovelSources.kt`).

Extensions may answer `details` with only what changed. The app keeps what they leave out, such as the
cover.

## CloudStream extensions

CloudStream repositories are added like any other: a `repo.json` with plugin lists, a plugin list,
a `cloudstreamrepo://` link or a short code. Their plugins are listed as anime extensions
(`cloudstream.<internal name>`), and each provider a plugin registers is an anime source
(`cloudstream/CloudStreamSource.kt`):

- **Popular and latest** are two of the provider's home page sections, picked by name; with an empty
  search, the Section filter opens any of them. A provider without a home page can only search.
- **Episodes**: a movie or live stream is one episode, a series lists every season's episodes, and
  dubbed ones are marked.
- **Videos** are the links the provider finds, with their subtitles. Torrent and magnet links, and
  links protected with DRM, are left out. Plugins for torrents aren't listed at all.

A plugin runs on CloudStream's own library, built from the submodule in `vendor/cloudstream` for the
JVM (`cloudstream/build.gradle.kts`), with these parts from the host: the `app` client on the host's
network stack, `Dispatchers.Main` on a thread of its own, NewPipe's downloader for YouTube, and
WebViewResolver on the host's web view. The parts of CloudStream's Android app that plugins call
most are stand-ins in the host: the `Plugin` class they extend, `CloudStreamApp` (and its old name
`AcraApplication`) with `DataStore` for their settings, `CommonActivity`'s toasts, and empty AndroidX
fragment classes, which plugins name for settings screens that Kura doesn't show.

The repository's JVM build of a plugin (its `jarUrl`) is used when there is one; otherwise the
`.cs3` file's dex is converted with dex2jar, as for APKs (`install ... dex2jar=true` forces that).
Both are checked against the plugin list's hashes. CloudStream repositories don't sign plugins, so,
as for a repository without a key, the first install from a repository needs `trust=true`.

Plugins that use parts of CloudStream's Android app other than `Plugin` (its settings screens,
downloads, account syncing) fail at that call with a message that says so.

## Where the code comes from

| Part | Source | License |
| --- | --- | --- |
| Android emulation (`AndroidCompat`) | Suwayomi-Server, git submodule, unmodified | MPL-2.0 |
| Manga extension API, network stack | Suwayomi-Server `eu.kanade.tachiyomi`, synced at build time, unmodified | Apache-2.0 |
| Anime extension API (`animesource`) | Aniyomi, copied from Nekoyomi's `source-api` with 3 small edits | Apache-2.0 |
| CloudStream's extension library (`com.lagradost`) | recloudstream/cloudstream `library`, git submodule, compiled unmodified for the JVM | GPL-3.0 |
| Host (`nobuyomi.host`) and stand-ins | This project | MPL-2.0 |

`host/build.gradle.kts` lists exactly which Suwayomi files are compiled. The few Suwayomi server
helpers those files import are replaced by small stand-ins under `host/src/main/kotlin/suwayomi/`
and `*Nobuyomi*.kt` files.

The anime API edits, made when copying from Nekoyomi: removed Compose's `@Stable`, pointed
`awaitSingle` at `eu.kanade.tachiyomi.util`, and swapped `logcat` for kotlin-logging in `HttpServer`.

## On iOS

The app starts the VM and calls the host through `Nobuyomi/ExtensionRuntime/NobuJVM.c`. What Android
offers extensions comes from iOS, through natives registered by `NobuHostServices.c`:

- **JavaScript** (`app.cash.quickjs`): JavaScriptCore. On a desktop JVM, Mozilla Rhino, which lacks
  classes, spread and async functions. See `app/cash/quickjs/QuickJs.kt`.
- **WebView** (`android.webkit.WebView`): WKWebView, in `HostWebViews.swift`, behind the provider in
  `web/HostWebView.kt`. Loading, `evaluateJavascript`, JavaScript interfaces, the client's page and
  request callbacks, cookies and the user agent work. A response returned from
  `shouldInterceptRequest` is not used, since WKWebView can't hand a page's requests to the app.
- **Bot checks**: a challenged request fails with the page's URL; the app passes the check in a hidden
  web view (`CloudflareSolver.swift`), gives the cookies back with `setCookies`, and tries again.
- **Crypto and images**: cipher names with `PKCS7Padding`, as Android's provider takes them, are served
  by `crypto/Pkcs7Provider.kt`. The iOS runtime has no WebP encoder, so an image an extension saves as
  WebP is written as PNG (`image/WebpAsPngWriter.kt`); readers take either.
- **Stacks**: extensions that parse deeply need room, so the app calls the host on threads with 64 MB
  stacks, and the JVM's own threads get 4 MB.

Classes in `host.jar` replace library classes of the same name, so it is first on the class path.

## Build and run on a desktop

Needs a JDK 21 or newer (the build targets Java 21 bytecode).

```sh
git submodule update --init
./gradlew :host:installDist       # a command-line program
./gradlew :host:iosRuntimeJars    # the JARs the app bundles
```

Then run `host/build/install/nobuyomi-host/bin/nobuyomi-host` (or `nobuyomi-host.bat` on Windows):

```sh
nobuyomi-host selfTest
nobuyomi-host repo url=<repo index URL>
nobuyomi-host install repo=<same url> package=<package name> [trust=true]
nobuyomi-host sources
nobuyomi-host popular source=<id>
nobuyomi-host search source=<id> query=<text>
nobuyomi-host filters source=<id>
nobuyomi-host details source=<id> url=<url from popular/search>
nobuyomi-host episodes source=<id> url=<url>
nobuyomi-host videos source=<id> url=<episode url>
```

Run it with no arguments for the full list. Installed extensions and the emulated app's files go in
`./host-data`, which git ignores. Only the JSON result is written to stdout; logs go to stderr.

To test many extensions at once, `sweep` takes each extension of the repositories you give it through
the app's path (install, browse, details, the list, then a page image or the videos) and writes one
line per extension with where it stopped and why:

```sh
nobuyomi-host sweep repos=<url,url> [langs=en,all] [limit=N] [threads=8] [timeout=180] [out=sweep.jsonl]
```

In Git Bash on Windows, set `MSYS_NO_PATHCONV=1` first, or arguments such as `url=/manga/...` are
rewritten into Windows paths.

CI runs `selfTest` on the iOS Simulator with the same runtime and JARs the app ships. It downloads no
extensions.

## Not done

- **Torrent** extensions.
- **DASH video**: iOS's AVPlayer plays HLS and MP4 only.
- **Torrent flag**: the newer `index.json` doesn't carry it, so torrent-only extensions aren't flagged
  before they are installed.
