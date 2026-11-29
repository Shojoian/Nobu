# Nobuyomi extension host

Runs **Mihon/Tachiyomi manga extensions** and **Aniyomi anime extensions** without Android and
without a server. This is the engine that will run inside the Nobuyomi iOS app, on an embedded
interpreter-only JVM, and that the Swift UI talks to.

Right now it runs on a desktop JVM, so the whole extension pipeline can be tested on Windows,
macOS or Linux before any iOS work starts.

## How an extension runs

```
repo index ──► APK ──► check signer ──► dex2jar ──► JAR ──► class loader ──► Source ──► JSON
```

1. **Repo index**: `index.json` (Mihon's newer format, used by keiyoushi) or `index.min.json`
   (classic, used by Aniyomi repos). See `RepoIndex.kt`.
2. **Signer check**: the APK's signature is verified (v1/v2/v3, Google's apksig) and its
   certificate must match the repo's published key. Repos without a key need `trust=true`.
3. **JAR**: if the repo publishes a prebuilt JAR (keiyoushi does), it is used, after checking it
   names the same package, version and source classes as the verified APK. Otherwise dex2jar
   rewrites the Android (Dalvik) bytecode to Java bytecode, a few Android-only calls are patched,
   and the APK's `assets/` are copied in. See `ApkConverter.kt`.

   Prebuilt JARs matter: keiyoushi's APKs are minified, and dex2jar's output for MangaDex fails
   the JVM's bytecode verifier (`VerifyError`). `install ... dex2jar=true` forces conversion.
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
nobuyomi-host repo url=https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json
nobuyomi-host install repo=<same url> package=<package name> [trust=true]
nobuyomi-host sources
nobuyomi-host popular source=<id>
nobuyomi-host search source=<id> query=frieren
nobuyomi-host details source=<id> url=<url from popular/search>
nobuyomi-host episodes source=<id> url=<url>
nobuyomi-host videos source=<id> url=<episode url>
```

For manga, `pages` returns opaque page keys and `image` downloads one page **through the
extension** into `host-data/cache/images`. Apps must not fetch `imageUrl` directly: many sources
build the real request in the extension (MangaDex picks a server and reports back; others
unscramble images in an interceptor).

Run it with no arguments for the full list. Installed extensions and the emulated app's files go
in `./host-data`. Only the JSON result is written to stdout; logs go to stderr.

In Git Bash on Windows, set `MSYS_NO_PATHCONV=1` first, or arguments such as `url=/manga/...`
are rewritten into Windows paths.

## Tested

On Windows with JDK 25, against the live sites:

| Extension | Repo | Install | Browse, search | Details | Chapters / episodes | Content |
| --- | --- | --- | --- | --- | --- | --- |
| MangaDex 1.6.5 (lib 1.6) | keiyoushi | prebuilt JAR, signer verified | ✅ | ✅ | ✅ | ✅ page image (JPEG) |
| AnimeOnsen 16.12 (lib 16) | yuzono | dex2jar, signer verified | ✅ | ✅ | ✅ 28 episodes | ✅ video + 9 subtitle tracks |

AnimeOnsen's video is **MPEG-DASH** (`application/dash+xml`). iOS's AVPlayer plays only HLS and
MP4, so the iOS player needs mpv (as Aniyomi uses) or another DASH-capable player for sources
like this.

**Installing an extension runs its code on your machine**, the same way installing it in
Nekoyomi does. Only install from repos you trust.

## Not done yet

- **Cloudflare**: challenged sites fail with a clear error. On iOS a WKWebView will solve the
  challenge and pass cookies back.
- **JavaScript** (QuickJS/Duktape extensions): AndroidCompat uses GraalJS here. On iOS this
  should move to JavaScriptCore.
- **WebView-based extensions**: AndroidCompat uses KCEF (Chromium) on desktop. On iOS: WKWebView.
- **Torrent** anime extensions (need Aniyomi's TorrServer).
- **Source preferences** UI (`ConfigurableSource`) and search filters.
- **Torrent flag**: Aniyomi repos' newer `index.json` doesn't carry it, so torrent-only anime
  extensions aren't flagged before install.
- **Episode numbers** are taken as the extension reports them (no fallback parsing yet, unlike
  chapters).
- **iOS**: building an interpreter-only JVM for iOS, and the Swift/JNI bridge. Needs a Mac or a
  macOS CI runner.
