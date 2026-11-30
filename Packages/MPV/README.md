# MPV

The app's second video engine, for what AVPlayer can't play: DASH, Matroska, WebM, separate audio
tracks and styled subtitles.

`Package.swift` links the prebuilt libraries of [MPVKit](https://github.com/mpvkit/MPVKit) 1.0.0, the
LGPL build (mpv 0.41 and FFmpeg 8). Nothing of them is kept here. mpv and FFmpeg are under the LGPL
(2.1 or later); MPVKit's page lists the licenses of the others. Anyone can relink the app with other
builds of them: the app's whole source is in this repository.

To update, copy the addresses and checksums of a newer release's `Package.swift`.
