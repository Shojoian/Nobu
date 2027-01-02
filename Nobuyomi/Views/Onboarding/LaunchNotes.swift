import Foundation

/// The screen that opens over the app when it starts: a welcome on a fresh install, or what's new
/// once after an update.
nonisolated enum LaunchScreen: String, Identifiable, Sendable {
    case welcome
    case whatsNew

    var id: String { rawValue }
}

/// One change in a release, as the What's New screen lists it.
nonisolated struct ReleaseNote: Identifiable, Sendable {
    let symbol: String
    let title: String
    let detail: String

    var id: String { title }
}

/// A release with the changes the What's New screen shows for it.
nonisolated struct ReleaseNotes: Identifiable, Sendable {
    let version: String
    let notes: [ReleaseNote]

    var id: String { version }
}

/// Decides which launch screen opens, and remembers the version the person last saw.
nonisolated enum LaunchNotes {
    static let lastSeenVersionKey = "nobu_last_seen_version"

    /// The last version without these screens. An install that already has titles or repositories
    /// but no version on record was updated from it or from an earlier version.
    static let firstUntrackedVersion = "0.9.1"

    /// The screen to open, or `nil` for none.
    /// - Parameters:
    ///   - lastSeen: The version the person last opened, if one is on record.
    ///   - current: The running version.
    ///   - hasData: Whether the install already has titles or repositories, as after an update
    ///     from a version that didn't record what was seen.
    static func screen(lastSeen: String?, current: String, hasData: Bool) -> LaunchScreen? {
        guard let since = lastSeen ?? (hasData ? firstUntrackedVersion : nil) else { return .welcome }
        return releases(after: since, upTo: current).isEmpty ? nil : .whatsNew
    }

    /// The releases later than `version`, up to and including `current`, newest first.
    static func releases(after version: String, upTo current: String) -> [ReleaseNotes] {
        all.filter {
            AppUpdateCheck.isNewer($0.version, than: version) && !AppUpdateCheck.isNewer($0.version, than: current)
        }
    }

    /// Every release with notes, newest first.
    static var all: [ReleaseNotes] {
        [
            ReleaseNotes(version: "0.11.4", notes: [
                ReleaseNote(
                    symbol: "iphone.landscape",
                    title: String(localized: "The whole picture in landscape", comment: "What's New: 0.11.4 change title"),
                    detail: String(localized: "The player no longer cuts off the bottom of the video, or subtitles that are part of it, with the phone on its side.", comment: "What's New: 0.11.4 change")
                )
            ]),
            ReleaseNotes(version: "0.11.3", notes: [
                ReleaseNote(
                    symbol: "speaker.wave.2",
                    title: String(localized: "Sound in downloads", comment: "What's New: 0.11.3 change title"),
                    detail: String(localized: "Downloaded episodes keep their sound. Download an episode again if it played silently before.", comment: "What's New: 0.11.3 change")
                ),
                ReleaseNote(
                    symbol: "lock.iphone",
                    title: String(localized: "Downloads on the Lock Screen", comment: "What's New: 0.11.3 change title"),
                    detail: String(localized: "Settings > Downloads says why the Lock Screen download progress can't show.", comment: "What's New: 0.11.3 change")
                )
            ]),
            ReleaseNotes(version: "0.11.2", notes: [
                ReleaseNote(
                    symbol: "checkmark.shield",
                    title: String(localized: "No more closing on videos", comment: "What's New: 0.11.2 change title"),
                    detail: String(localized: "Kura no longer closes when a video starts, changes stream or goes to Picture in Picture.", comment: "What's New: 0.11.2 change")
                )
            ]),
            ReleaseNotes(version: "0.11.1", notes: [
                ReleaseNote(
                    symbol: "checkmark.shield",
                    title: String(localized: "Fewer crashes", comment: "What's New: 0.11.1 change title"),
                    detail: String(localized: "Kura no longer closes by itself at random moments, and its extension runtime uses less memory.", comment: "What's New: 0.11.1 change")
                )
            ]),
            ReleaseNotes(version: "0.11.0", notes: [
                ReleaseNote(
                    symbol: "puzzlepiece.extension",
                    title: String(localized: "More kinds of sources", comment: "What's New: 0.11.0 change title"),
                    detail: String(localized: "Add CloudStream, Paperback or Mangayomi repositories in Extensions, and their sources browse, search and open like any other.", comment: "What's New: 0.11.0 change")
                ),
                ReleaseNote(
                    symbol: "slider.horizontal.3",
                    title: String(localized: "Player buttons", comment: "What's New: 0.11.0 change title"),
                    detail: String(localized: "Buttons that run mpv commands, set up in Settings or with an input.conf in Files > Kura > Player.", comment: "What's New: 0.11.0 change")
                ),
                ReleaseNote(
                    symbol: "arrow.down.circle",
                    title: String(localized: "Downloads on the Lock Screen", comment: "What's New: 0.11.0 change title"),
                    detail: String(localized: "Download progress shows as a Live Activity on the Lock Screen and in the Dynamic Island.", comment: "What's New: 0.11.0 change")
                ),
                ReleaseNote(
                    symbol: "checkmark.circle",
                    title: String(localized: "Smaller things", comment: "What's New: 0.11.0 change title"),
                    detail: String(localized: "Group the Library by tag or tracker, a daily reading and watching goal, Shortcuts and Handoff, and faster, lighter long webtoons.", comment: "What's New: 0.11.0 change")
                )
            ]),
            ReleaseNotes(version: "0.10.1", notes: [
                ReleaseNote(
                    symbol: "hand.tap",
                    title: String(localized: "Feel your taps", comment: "What's New: 0.10.1 change title"),
                    detail: String(localized: "A light tap when you save a title, mark chapters or episodes, start a download or select titles. Turn it off in Settings > Appearance.", comment: "What's New: 0.10.1 change")
                ),
                ReleaseNote(
                    symbol: "clock.arrow.circlepath",
                    title: String(localized: "Recent searches", comment: "What's New: 0.10.1 change title"),
                    detail: String(localized: "Search keeps your last searches, ready to run again with a tap.", comment: "What's New: 0.10.1 change")
                ),
                ReleaseNote(
                    symbol: "photo",
                    title: String(localized: "Covers up close", comment: "What's New: 0.10.1 change title"),
                    detail: String(localized: "Tap a title's cover to see it large, and pinch to zoom.", comment: "What's New: 0.10.1 change")
                ),
                ReleaseNote(
                    symbol: "checkmark.circle",
                    title: String(localized: "Smaller things", comment: "What's New: 0.10.1 change title"),
                    detail: String(localized: "Go to Next Unread in long lists, category counts, check marks when selecting, Mark All as Read for a day of Updates, tidier Search results, and clearer icons in More.", comment: "What's New: 0.10.1 change")
                )
            ]),
            ReleaseNotes(version: "0.10.0", notes: [
                ReleaseNote(
                    symbol: "sparkles",
                    title: String(localized: "Nobuyomi is now Kura", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "A new name and icon, and a logo that plays when the app opens. Your library and settings stay as they were.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "shippingbox",
                    title: String(localized: "Aidoku sources", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Add an Aidoku source list in Extensions, and its manga sources work like any other.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "server.rack",
                    title: String(localized: "Your own servers", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Track reading on Komga, Kavita or Suwayomi, and watching on Jellyfin, in Settings > Trackers.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "link",
                    title: String(localized: "Open a link from Search", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Paste a link to a title on a source's site into Search to open it. The volume buttons can turn pages too.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "scroll",
                    title: String(localized: "Webtoon for long pages", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "A series whose first pages are much taller than wide switches to Webtoon by itself.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "doc.zipper",
                    title: String(localized: "CBR and CB7 files", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Local Manga opens .cbr, .rar, .cb7 and .7z chapters too.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "doc.badge.plus",
                    title: String(localized: "Install from a file", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Install an extension's .apk file, or an Aidoku .aix file, from Files, in Extensions.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "arrow.triangle.2.circlepath",
                    title: String(localized: "Extensions that update by themselves", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Turn it on in Extensions, and new versions install when Kura starts.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "pause.circle",
                    title: String(localized: "Repositories you can turn off", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Swipe a repository to turn it off without removing it, and incognito for one extension by holding its row.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "pencil",
                    title: String(localized: "Edit a title's info", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Change a saved title's name, author, description, tags or status from its menu.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "magnifyingglass",
                    title: String(localized: "Sharper library search", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Search with author:, src:, tag: or status:, and put - in front of a word to leave it out.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "arrow.triangle.2.circlepath.icloud",
                    title: String(localized: "Sync between devices", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Keep your Library and progress the same on each device, through iCloud Drive or WebDAV. Turn it on in Settings.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "rectangle.stack.badge.plus",
                    title: String(localized: "Merge titles across sources", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Select the same title from several sources and tap Merge: one Library card, every source a tap away.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "newspaper",
                    title: String(localized: "Feed", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "The newest titles from the sources and saved searches you choose, at the top of Browse.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "sparkle.magnifyingglass",
                    title: String(localized: "Similar titles", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "A title's page suggests others like it, and finds them in your extensions.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "bookmark",
                    title: String(localized: "Saved searches and hidden categories", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Save a source's search with its filters, and hide a category from the Library.", comment: "What's New: 0.10.0 change")
                ),
                ReleaseNote(
                    symbol: "wand.and.stars",
                    title: String(localized: "Shaders and mpv settings", comment: "What's New: 0.10.0 change title"),
                    detail: String(localized: "Add shaders such as Anime4K and your own mpv.conf in Reading and Watching.", comment: "What's New: 0.10.0 change")
                )
            ]),
            ReleaseNotes(version: "0.9.2", notes: [
                ReleaseNote(
                    symbol: "sparkles",
                    title: String(localized: "Welcome and What's New", comment: "What's New: 0.9.2 change title"),
                    detail: String(localized: "A new install opens with a short welcome, and after an update this screen shows what changed.", comment: "What's New: 0.9.2 change")
                ),
                ReleaseNote(
                    symbol: "slider.horizontal.below.rectangle",
                    title: String(localized: "Page slider", comment: "What's New: 0.9.2 change title"),
                    detail: String(localized: "The manga reader can turn pages with a slider instead of the arrows. Turn it on in Reader Settings.", comment: "What's New: 0.9.2 change")
                ),
                ReleaseNote(
                    symbol: "play.square.stack",
                    title: String(localized: "Smoother swipe feed", comment: "What's New: 0.9.2 change title"),
                    detail: String(localized: "The feed gets the next 5 episodes ready while you watch, and its progress bar moves through the episode when you drag it. Change how many in Reading and Watching.", comment: "What's New: 0.9.2 change")
                ),
                ReleaseNote(
                    symbol: "link.badge.plus",
                    title: String(localized: "Easier to add a repository", comment: "What's New: 0.9.2 change title"),
                    detail: String(localized: "In Browse, the address field stands out from the Add button, and a Paste button fills it in.", comment: "What's New: 0.9.2 change")
                ),
                ReleaseNote(
                    symbol: "text.book.closed",
                    title: String(localized: "Novel reader buttons", comment: "What's New: 0.9.2 change title"),
                    detail: String(localized: "The novel reader's chapter and settings buttons take taps again.", comment: "What's New: 0.9.2 change")
                )
            ]),
            ReleaseNotes(version: "0.9.1", notes: [
                ReleaseNote(
                    symbol: "paintbrush",
                    title: String(localized: "The classic look is back", comment: "What's New: 0.9.1 change title"),
                    detail: String(localized: "Kura looks the way it did in 0.8.4 again, with its app icons.", comment: "What's New: 0.9.1 change")
                ),
                ReleaseNote(
                    symbol: "hand.tap",
                    title: String(localized: "Feed buttons that take taps", comment: "What's New: 0.9.1 change title"),
                    detail: String(localized: "The swipe feed's buttons float over the feed, so a tap reaches them.", comment: "What's New: 0.9.1 change")
                ),
                ReleaseNote(
                    symbol: "puzzlepiece.extension",
                    title: String(localized: "Missing extensions", comment: "What's New: 0.9.1 change title"),
                    detail: String(localized: "A saved title whose extension isn't installed says which one it needs and offers to install it.", comment: "What's New: 0.9.1 change")
                ),
                ReleaseNote(
                    symbol: "app.badge",
                    title: String(localized: "Clearer app icon message", comment: "What's New: 0.9.1 change title"),
                    detail: String(localized: "When iOS won't change the app icon, Appearance says so in plain words.", comment: "What's New: 0.9.1 change")
                )
            ])
        ]
    }

    static func lastSeenVersion(in defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: lastSeenVersionKey)
    }

    /// Records that the person has seen `version`, so its screen doesn't open again.
    static func markSeen(_ version: String, in defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: lastSeenVersionKey)
    }
}
