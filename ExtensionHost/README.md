# Nobuyomi extension host

Runs extensions written for the **Tachiyomi/Mihon** (manga) and **Aniyomi** (anime) extension APIs
without Android and without a server. It is the engine inside the Nobuyomi iOS app, on an embedded
interpreter-only JVM, and it also runs on a desktop JVM for testing.

Nobuyomi includes **no extensions and no repositories**. Everything here works on what the person
using it adds. The project isn't affiliated with the authors of those apps, extensions or
repositories, or with the sites extensions read.

## How an extension runs

```
repo index ──► APK ──► check signer ──► dex2jar ──► JAR ──► class loader ──► Source ──► JSON
```

1. **Repo index**: `index.json` (Mihon's newer format) or `index.min.json`
   (classic, used by Aniyomi repos). See `RepoIndex.kt`.
2. **Signer check**: the APK's signature is verified (v1/v2/v3, Google's apksig) and its
   certificate must match the repo's published key. Repos without a key need `trust=true`.
3. **JAR**: if the repo publishes a prebuilt JAR, it is used, after checking it
   names the same package, version and source classes as the verified APK. Otherwise dex2jar
   rewrites the Android (Dalvik) bytecode to Java bytecode, a few Android-only calls are patched,
   and the APK's `assets/` are copied in. See `ApkConverter.kt`.

   Prebuilt JARs matter: some APKs are minified, and dex2jar's output for them can fail the JVM's
   bytecode verifier (`VerifyError`). `install ... dex2jar=true` forces conversion.
4. **Load**: each extension gets its own class loader. Extensions find the Android classes they
   expect (`SharedPreferences`, `Uri`, `WebView`, ...) in Suwayomi's AndroidCompat layer.
5. **Call**: everything goes through `HostApi.call(method, paramsJson) -> resultJson`, one
   function the iOS app will reach through JNI. The JSON shapes are in `api/Dto.kt`.

## Where the code comes from

| Part | Source | License |
| --- | --- | --- |
| Android emulation (`AndroidCompat`) | Suwayomi-Server, git submodule, unmodified | MPL-2.0 |
| Manga extension API, network stack | Suwayomi-Server `eu.kanade.tachiyomi`, synced at build time, unmodified | Apache-2.0 |
| Anime extension API (`animesource`) | Aniyomi, copied from Nekoyomi's `source-api` with 3 small edits | Apache-2.0 |
| Host (`nobuyomi.host`) and stand-ins | This project | |

`host/build.gradle.kts` lists exactly which Suwayomi files are compiled. The few Suwayomi server
helpers those files import are replaced by small stand-ins under `host/src/main/kotlin/suwayomi/`
and `*Nobuyomi*.kt` files.

The anime API edits, made when copying from Nekoyomi: removed Compose's `@Stable`, pointed
`awaitSingle` at `eu.kanade.tachiyomi.util`, and swapped `logcat` for kotlin-logging in `HttpServer`.

## Build and run

Needs a JDK 21 or newer (the build targets Java 21 bytecode).

```sh
git submodule update --init
./gradlew :host:installDist
```

Then run `host/build/install/nobuyomi-host/bin/nobuyomi-host` (or `nobuyomi-host.bat` on Windows):

```sh
nobuyomi-host repo url=<repo index URL>
nobuyomi-host install repo=<same url> package=<package name> [trust=true]
nobuyomi-host sources
nobuyomi-host popular source=<id>
nobuyomi-host search source=<id> query=<text>
nobuyomi-host details source=<id> url=<url from popular/search>
nobuyomi-host episodes source=<id> url=<url>
nobuyomi-host videos source=<id> url=<episode url>
```

For manga, `pages` returns opaque page keys and `image` downloads one page **through the
extension** into `host-data/cache/images`. Apps must not fetch `imageUrl` directly: many sources
build the real request in the extension (some pick a server and report back; others unscramble
images in an interceptor).

Run it with no arguments for the full list. Installed extensions and the emulated app's files go
in `./host-data`. Only the JSON result is written to stdout; logs go to stderr.

In Git Bash on Windows, set `MSYS_NO_PATHCONV=1` first, or arguments such as `url=/manga/...`
are rewritten into Windows paths.

**Installing an extension runs its code on your machine**, the same way installing it in
Nekoyomi does. Only install from repos you trust.

## On iOS

- **Cloudflare**: a challenged site fails with the page's URL; the app opens it in a WKWebView and
  passes the clearance cookies back.
- **JavaScript** (`app.cash.quickjs`): JavaScriptCore, through the natives in
  `Nobuyomi/ExtensionRuntime/NobuJSC.c`. On a desktop JVM, Rhino.
- **WebView** (`android.webkit.WebView`): WKWebView, through `HostWebViewProvider.kt`.

## Not done

- **Torrent** extensions.
- **DASH video**: iOS's AVPlayer plays HLS and MP4 only.
