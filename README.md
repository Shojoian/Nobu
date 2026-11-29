<div align="center">
  <img src="Nobuyomi/Assets.xcassets/AppIcon.appiconset/app.png" alt="Nobuyomi app icon" width="144" />

  <h1>Nobuyomi</h1>

  <p><strong>Anime and manga in one native iOS app, with the extensions you add.</strong></p>
  <p>For iPhone and iPad. Free and open source.</p>
</div>

---

## What it is

Nobuyomi is a native SwiftUI app for reading manga and watching anime. It is a reader and player
only: it comes with **no extensions, no repositories and no content**. People add the repositories
they choose, in the formats Mihon (manga) and Aniyomi (anime) use.

Nobuyomi isn't affiliated with Mihon, Aniyomi, any extension or repository, or any site an extension
reads, and hosts no content.

The extensions run **on the device**. Nobuyomi carries a small Java runtime (OpenJDK's iOS port,
interpreter only) and an extension host that loads each extension, so no server is needed. See
[ExtensionHost/README.md](ExtensionHost/README.md) for how that works.

## Features

* Manga reader with right-to-left, left-to-right, vertical and webtoon modes.
* Video player with subtitles, picture in picture, AirPlay, speed, skip intro and forced landscape.
* Extension repositories you add, with each extension's own settings and language filters.
* Global: browse anime and manga, and see which of your extensions have a title.
* A library, history, and downloads for reading and watching offline.
* Progress tracking with AniList, MyAnimeList and MangaBaka.

## Install

Nobuyomi is distributed as an unsigned IPA for sideloading (AltStore, SideStore, Feather or
TrollStore). Builds are produced by GitHub Actions; download the latest from this repository's
Actions or Releases page.

Apple's App Store doesn't allow apps that download and run code, which is what extensions do.

## Build from source

Requires Xcode 26.2 or later and a Mac.

```sh
git clone --recurse-submodules https://github.com/Shojoian/Nobu.git
open Nobu/Nobuyomi.xcodeproj
```

The Java runtime and the extension host are built by the `iOS` workflow in `.github/workflows`;
see the workflow for the steps to reproduce them locally.

### Tracker and Discord sign-in

AniList, MyAnimeList, MangaBaka and Discord need app IDs you register yourself (free). Put them in
`Nobuyomi/Core/AppCredentials.swift`; that file lists where to register each one.

## License

Nobuyomi is licensed under the [Mozilla Public License 2.0](LICENSE). It includes code under
MPL-2.0 and Apache-2.0 from other open-source projects, whose license notices are kept with that
code (the extension host's sources are listed in [ExtensionHost/README.md](ExtensionHost/README.md)).

## Content notice

> [!WARNING]
> Nobuyomi is a client and does not include or host any content. You are responsible for the
> repositories and extensions you install and for complying with applicable laws, licenses and
> service terms.

Series data from [MangaBaka](https://mangabaka.org) is licensed
[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
