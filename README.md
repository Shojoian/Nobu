<div align="center">
  <img src="Nobuyomi/Assets.xcassets/AppIcon.appiconset/app.png" alt="Kura app icon" width="144" />

  <h1>Kura</h1>

  <p><strong>Anime, manga and novels in one native iOS app, with the extensions you add.</strong></p>
  <p>For iPhone and iPad on iOS 17 or later. Free and open source.</p>
</div>

---

## What it is

Kura is a native SwiftUI app for reading manga and novels and watching anime. It is a reader and
player only: it comes with **no extensions, no repositories and no content**. You add the repositories
you choose, with Kotlin extensions for manga and anime, CloudStream extensions for movies, series and
anime, JavaScript and TypeScript extensions in four formats or WebAssembly sources made for Aidoku, or
put your own files on the device.

Extensions run **on the device**, so no server is needed. Kura carries a small Java runtime
(OpenJDK's iOS port, interpreter only) and an extension host that loads each Kotlin extension; see
[ExtensionHost/README.md](ExtensionHost/README.md). JavaScript and TypeScript extensions run in
JavaScriptCore; see [ModuleRuntime/README.md](ModuleRuntime/README.md). Aidoku sources run in
[WasmKit](https://github.com/swiftwasm/WasmKit), a WebAssembly interpreter, and read pages with
[SwiftSoup](https://github.com/scinfu/SwiftSoup).

Kura isn't affiliated with any other app, any extension or repository, or any site an extension
reads, and it hosts no content.

## Features

### Library

* Save manga and anime with the heart, in categories you name.
* Filter by unread, downloaded, started, bookmarked, completed, tracked or genre; six orders; grids or a
  list; divided by source, status or language.
* Select several titles to mark, download, move between categories, move to other extensions or remove.
* New chapters and episodes in **Updates**, checked by hand, when the app opens or while it is closed,
  with notifications, rules for which titles to check, and a list of those that couldn't be.
* **Upcoming**, when the next chapters are likely, and **Statistics**.
* History with resume, and an Incognito Mode that leaves none.
* Your own covers, from Photos or a page in the reader, pins, notes, and a warning about doubles.
* Merge one title from several sources into one Library card, with each source a tap away.
* Edit a title's name, author, description, tags and status; hidden categories; and search with
  `author:`, `src:`, `tag:`, `status:` and `-` to leave words out.

### Extensions

* Any repository you add, with each extension's signature checked against the repository's key. A
  repository without a key asks before each install.
* JavaScript and TypeScript extensions too, added the same way, in four formats for manga, anime and
  novels, with their own settings.
* Aidoku source lists too: their manga sources install, browse, search with their filters and read
  like any other, with their own settings, JavaScript included.
* CloudStream repositories too: each provider is an anime source with its home page sections, search,
  episodes and videos with subtitles. Torrent plugins and links are left out.
* Popular, latest and search, with each source's own search filters, and searches you save as chips.
* A Feed of the newest titles from the sources and saved searches you choose.
* One search across every extension, and **Global**, which shows which of your extensions have a title.
* Each extension's own settings, language filters, pinned sources, and updates one by one or all at once.
* Install an extension from an `.apk` file, an Aidoku source from an `.aix` file, or a CloudStream
  extension from a `.cs3` file, in Files, turn a repository off without removing it, let
  extensions update by themselves, and keep one extension out of History with its own incognito.
* Moving titles to other extensions, one or many, with read marks, bookmarks, categories and trackers.
* Anime with seasons, and novel extensions in the text reader.
* Bot checks passed in a hidden web view, with a visible one when a tap is needed.
* An in-app browser that shares cookies with extensions, so signing in to a site signs the extension in.
* DNS over HTTPS and a custom user agent for extensions.
* Local Manga and Local Anime: folders, `.cbz`, `.zip`, `.cbr`, `.rar`, `.cb7`, `.7z`, `.cbt`, `.epub`,
  `.pdf` and videos you put in the app's folder in Files.

### Comments

* The comments on a manga's or a chapter's own page, read out of it and shown in the app with replies,
  likes and pictures, from the title page, a chapter's menu and the reader. Most comment systems work.
* A tracking site's discussions about the manga, with the chapter's first and spoilers hidden.

### Reading

* Right to left, left to right, vertical and webtoon, remembered for each title.
* Crop borders, two pages in landscape, rotating or splitting wide pages, five tap layouts, side padding,
  auto-scroll, color filters, dimming and a warm tint.
* Skipping chapters already read and other uploads of a chapter, and a notice where chapters are missing.
* Save or share a page, or use it as the title's cover.
* Read marks and bookmarks, by chapter or many at once, and filters by translation group.

### Watching

* Two engines: the system player, with picture in picture and AirPlay, and a second engine for what it
  can't play (DASH, MKV, WebM, separate audio, styled subtitles). The player switches by itself.
* A stream that fails gives way to the next one, and the server and quality you pick are remembered.
* Subtitles (VTT, SRT, ASS) with your own look and delay, audio tracks, qualities and speed.
* The next episode by itself, an episode list, a sleep timer, lock screen controls and screenshots.
* A mini player: minimize an episode to a window you can drag to any corner, and keep browsing while it
  plays. Tap it to go back to the full player.
* Swipes for brightness, volume and seeking, double taps, holding to speed up, pinching to fill.
* Skip intro, exact when the extension gives times and otherwise from a shared list of skip times, and forced landscape.
* Open in another video player app, or copy the stream's address.
* Shaders such as Anime4K, and your own mpv.conf, for the second engine.

### Downloads

* Chapters and episodes for offline use, several at once, with a queue you can pause and reorder.
* Videos go on downloading while the app is closed.
* Automatic downloads of new chapters, downloading ahead while reading, and deleting after reading.
* Only on the networks you allow.

### Your data

* One backup file with everything, a copy every day, and restoring backups made by other apps (`.tachibk`).
* Sync between your devices through a folder in Files, such as iCloud Drive, or a WebDAV server.
* Progress tracking with the tracking services in Settings > Trackers, and with your own Komga, Kavita,
  Suwayomi or Jellyfin server.
* App lock with Face ID, Touch ID or the passcode.

## Install

Kura is distributed as an unsigned IPA for sideloading. Download the latest from the
[Releases](https://github.com/Shojoian/Nobu/releases) page; every release is built from this repository. [CHANGELOG.md](CHANGELOG.md) lists what each
version added.

### Sideloader source

Add this source once and the sideloader offers each new version by itself:

```
https://github.com/Shojoian/Nobu/releases/latest/download/apps.json
```

In a sideloader that takes sources, add a new source and paste the address. Every release updates the source with its IPA, so the address stays the same.

Kura also tells you once when a new version is out, with a link to its release here. Update it from
the source in whichever app you installed it with. **Settings >
Look for New Versions** turns this off.

App stores don't allow apps that download and run code, which is what extensions do.

## Getting started

1. **Browse > Extensions**: type the address of a repository you trust (an extension index, or a
   module's JSON file) and add it.
2. Open the repository and install extensions. Installing one runs its code on your device.
3. Open a source in Browse, and tap the heart on a title to keep it in the Library.

To use your own files, put them in Files under *On My iPhone > Kura*:

```
Local Manga/<Series>/<Chapter folder, .cbz, .zip, .cbr, .rar, .cb7, .7z, .cbt, .epub or .pdf>
Local Anime/<Series>/<Episode>.mp4 (or .mkv, .webm, ...)
```

### Trackers

Trackers only let registered apps sign in, and Kura has no registration of its own. **Settings >
Trackers** lists where to register one (free), the redirect address to give, and a field for its client
ID. Reopen the app after filling it in. Rich presence status works the same way. Komga, Kavita, Suwayomi and Jellyfin need no registration: they
sign in to your own server with its address and your account there.

## What doesn't work

* Torrents. Torrent extensions install, and their direct (debrid) streams play.
* Downloading DASH streams, which only stream.
* AirPlay in the second engine.
* Extensions that replace a web page's responses with their own.
* In JavaScript sources, the video hosts they leave to their original app's built-in readers (the
  servers they read themselves play), and sources written in Dart.
* Modules that run a page's script in a web view.

## Build from source

Requires Xcode 26.2 or later and a Mac.

```sh
git clone --recurse-submodules https://github.com/Shojoian/Nobu.git
open Nobu/Nobuyomi.xcodeproj
```

A build from Xcode has everything but Kotlin extensions. The Java runtime and the extension host are
built by the `iOS` workflow in `.github/workflows`; see it for the steps to reproduce them locally. The
module runtime's script is built from `ModuleRuntime/` with Node and committed, so Xcode needs nothing
more for JavaScript and TypeScript extensions.
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) describes how the parts fit together, and
[CONTRIBUTING.md](CONTRIBUTING.md) how to set up.

## License

Kura is licensed under the [Mozilla Public License 2.0](LICENSE). It includes code under
MPL-2.0, Apache-2.0, MIT, BSD and ISC from other open-source projects, whose license notices are kept
with that code, and CloudStream's extension library, under GPL-3.0, which the extension host builds from
its source (the extension host's sources are listed in [ExtensionHost/README.md](ExtensionHost/README.md),
and the module runtime's libraries in [ModuleRuntime/README.md](ModuleRuntime/README.md)).
Builds also link mpv and FFmpeg, under the LGPL; [Packages/MPV](Packages/MPV/README.md) says from where,
and how to relink with other builds of them.

## Content notice

> [!WARNING]
> Kura is a client and does not include, host or link to any content, extension or repository. You
> are responsible for what you add and for complying with applicable laws, licenses and service terms.

Series data from [MangaBaka](https://mangabaka.org) is licensed
[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
