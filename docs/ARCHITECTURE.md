# Architecture

How Nobuyomi's parts fit together. Folders are under `Nobuyomi/` unless noted.

```mermaid
flowchart TB
    views["Views/Extensions<br/>Library, Browse, History, title pages"] --> store["ExtensionStore"]
    views --> data["ExtensionLibrary/<br/>library, history, updates, downloads, backup"]
    store --> runtime["ExtensionRuntime"]
    runtime -- JNI --> host["ExtensionHost/<br/>Kotlin on the embedded JVM"]
    host --> ext["Extensions the person installed"]
    host -- natives --> services["JavaScriptCore, WKWebView"]
    runtime -- "js: ids" --> modules["ModuleRuntime/<br/>JavaScript in JavaScriptCore"]
    modules --> ext
    views --> reader["Views/Reader<br/>manga and text readers, video player"]
    reader --> adapters["ExtensionMediaAdapters"]
    reader --> engines["Services/VideoPlayer<br/>AVPlayer, mpv"]
    adapters --> store
    adapters --> data
```

## Extensions

| File | Job |
| --- | --- |
| `ExtensionRuntime/ExtensionRuntime.swift` | Starts the VM, calls the host on threads with large stacks, and sends web view events on one of their own; calls for `js:` ids go to the module runtime |
| `ExtensionRuntime/ModuleRuntime.swift` | JavaScript and TypeScript extensions: one JSContext on a thread of its own, running `ModuleRuntime.js.txt` (built from `ModuleRuntime/`), with HTTP, files and timers from the app |
| `ExtensionRuntime/NobuJVM.c` | Creates the VM and calls `NativeBridge` through JNI |
| `ExtensionRuntime/NobuHostServices.c` | JavaScriptCore and the web view handler, as JNI natives |
| `ExtensionRuntime/HostWebViews.swift` | Android's WebView for extensions, on WKWebView |
| `ExtensionRuntime/CloudflareSolver.swift` | Passes bot checks in a hidden web view |
| `ExtensionRuntime/ExtensionMediaAdapters.swift` | Turns source entries, chapters and videos into what the reader and player take |
| `Views/Extensions/ExtensionStore.swift` | Repositories, installed extensions and source calls |
| `Views/Extensions/SourceBrowser.swift` | The in-app browser, whose cookies extensions share |
| `Views/Extensions/CommentsView.swift` | Comments: a page's own, found by `CommentFinder`, and a tracking site's |

`ExtensionHost/README.md` describes the host, and `ModuleRuntime/README.md` the module runtime; both
answer the same methods with the same results. A build without the Java runtime (any but the `iOS`
workflow's) says that Kotlin extensions aren't available.

## Data

What a person builds up is in JSON files under `Application Support/ExtensionData`:

| File | Holds |
| --- | --- |
| `library.json`, `categories.json` | Saved titles and their categories |
| `history.json`, `updates.json`, `bookmarks.json` | History, new chapters, and bookmarks |
| `items/` | Each title's last chapter or episode list, for opening it at once and offline |
| `covers/` | Covers of saved titles, and chosen ones |
| `downloads.json`, `download-queue.json` | What is downloaded, and what is waiting |
| `reading-time.json` | Time read and watched, by day |

Downloads themselves are in `Documents/Downloads`. Read marks, reading places and tracker links are in
the app's database (`ReadProgressManager`, `TrackerManager`), under plugin IDs that start with
`nobuext.`. `ExtensionBackup.swift` puts all of it, without the downloads, in one file, and
`MihonBackup.swift` reads `.tachibk` backups into the same form.

New fields in these files are optional, so files from earlier versions still load.

## Reader and player

`Services/VideoPlayer/HybridVideoPlaybackCoordinator.swift` picks the engine for each video
(`VideoEngine.first`) and the other one when it fails. `AVPlayerVideoPlaybackCoordinator` is AVPlayer;
`MPVVideoPlaybackCoordinator`, over `MPVCore`, is mpv, whose libraries `Packages/MPV` links. The controls
(`PlayerChromeModel`) work with either through `PlaybackControlling`. `VideoPlayerViewModel` moves to the
next stream when one fails. Minimizing the player hands its screen model and controls to `MiniPlayer`
(`Views/Reader/MiniPlayer.swift`), whose window over the app keeps the episode playing and opens the full
player on them again.

`Views/Reader` shows pages through an image session (`Services/MangaReader/ReaderPageImageSession.swift`).
Pages of extension sources have `nobuext://` addresses, which the image pipeline loads through the
extension, from a download, or from an archive. `Core/ReaderPreferences.swift` holds the reader's
display options and the border cropping.

## Older parts

The app began as a copy of another open-source app (MPL-2.0). Its own plugin system was removed; parts
built on it (`PluginManager`, `RepoManager`, the database's Library, its downloads and subscriptions)
still compile, are covered by tests, and aren't reachable for new content. `OFFLINE_DOWNLOADS.md` and
`NETWORK_TRANSPORT_ENFORCEMENT.md` describe those.

## Builds

The `iOS` workflow builds the Java runtime (cached), the host's JARs and the unsigned IPA, and runs the
host's `selfTest` on the Simulator. Pushes to `main` publish a release named after `MARKETING_VERSION` in
`Configuration/Version.xcconfig`; pushes to `next` build without publishing. `CI` runs the unit tests.
