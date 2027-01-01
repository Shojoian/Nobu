# Changelog

Each version is a release on the [Releases](https://github.com/Shojoian/Nobu/releases) page, with
these notes.

## Unreleased

### Fixes

- With the phone on its side, the player cut off the bottom of the picture, and with it subtitles that are
  part of the video. The whole picture shows now, and Fill Screen reaches the screen's edges (#27).

## 0.11.3

### Fixes

- Some downloaded episodes played without sound. When a stream keeps its audio in a track of its own and
  doesn't mark one as the default, the download now saves an audio track with the video, and playing a
  download picks an audio track that was saved.

### Downloads

- When the downloads Live Activity can't show, Settings > Downloads says why under Show on Lock
  Screen: Live Activities are off for Kura in iOS Settings, Kura was installed without its widget
  extension, or iOS refused it, with iOS's reason. The debug log keeps the reason too, where it
  used to show as private.

## 0.11.2

### Fixes

- Kura still closed by itself on phones, often when a video started, switched streams or went to
  Picture in Picture. The extension runtime's handlers stopped the app on any signal they received,
  the commonest being the one iOS sends when a network connection closes; 0.11.1's guard couldn't tell
  such signals apart on iOS. Kura now handles these signals itself: a closed connection is no longer a
  crash, and a real crash is reported where it happened.

## 0.11.1

### Fixes

- Kura closed by itself on phones at random moments, even while idle. The extension runtime's crash
  handler took signals that other parts of the app or the system sent for crashes, and stopped the app;
  it now passes on only real faults.
- The extension runtime now keeps to a
  smaller amount of memory, gives memory back when iOS runs short, and reserves far less address space
  when it starts, so iOS is much less likely to close the app for using too much.
- If the extension runtime ever does stop the app, it writes a report to Kura's folder in the Files
  app (Extension Runtime Error.log) that can be shared.
- Fixed crashes in the extension runtime when a script's text couldn't be read, in Handoff of a title
  page, with downloads of videos of unknown length, and when grouping the Library by tracker.

## 0.11.0

### Extensions

- CloudStream extensions: add a CloudStream repository in Extensions, as you add any other (its
  `repo.json` address, a `cloudstreamrepo://` link or its short code), and its movie, series and anime
  sources install, browse, search and play like any other anime source. Popular and Latest come from
  each source's home page, and the Section filter, with an empty search, opens its other home page
  sections. Series list every season's episodes, and dubbed episodes are marked. Videos come with the
  subtitles the source finds. A `.cs3` file installs from Files too.
- Kura doesn't do torrents: CloudStream extensions for torrents aren't listed, and torrent links are
  left out of the videos.
- Aidoku novel sources: a source whose chapters are text opens them in the novel reader, and is
  listed with the novel sources.
- Paperback extensions: add a Paperback repository in Extensions (its address, or its
  `versioning.json`), and its sources install, browse, search and read like any other manga source.
  Both kinds work: Paperback 0.8 sources, whose tags become search filters and whose switches,
  choices and text fields show in the source's settings, and Paperback 0.9 extensions, without their
  settings for now. Popular and Latest come from each source's home page sections.
- Mangayomi's Dart sources: a Mangayomi repository now lists its sources written in Dart too, next
  to the JavaScript ones, and they browse, search, read and play the same way. They run in a Dart
  interpreter that loads the first time one is used. A source that calls one of Mangayomi's own
  video host readers gets no videos from it, and still offers the servers it reads itself.
- Torrent-only Mangayomi sources aren't listed, and magnet and torrent links are left out of videos.

### Library

- Group By, in the Library's options, also groups by tag and by tracker. A title with several tags,
  or followed by several trackers, shows in each of their sections.
- Hold a tag on a title's page to search every extension for it, or to copy it. A tap still
  searches the title's own source.
- Tags on a Discover title's page can be tapped too: a tap searches every extension for the tag,
  and holding one also offers to copy it.

### Speed

- The Library saves once after a burst of changes, in the background, instead of after every change,
  so checking for new chapters no longer writes it once per title.
- Download counts on covers come much faster, covers redraw less often during a check, and large
  covers load at the size they're shown, which uses about a third of the memory.
- Long webtoons keep at most 384 MB of loaded pages, down from about 1.2 GB on a 6 GB phone.

### Reader

- Pages can preload on mobile data too: Reader Settings, under Preloading, has an On Mobile Data
  amount next to Preload Images (also in Settings > Network). It starts Off, as before. Neighbor
  chapters still wait for Wi-Fi, and Low Data Mode still stops all preloading.

### Player

- Player buttons that run mpv commands, like Aniyomi's custom buttons: in Settings > Reading and
  Watching > Shaders and mpv Settings > Player Buttons, give a button a title and the lines to run on
  a tap, on a long press and when a video opens. The starred button shows in the player, and the
  others are in its menu, while a video plays with mpv. Example buttons turn debanding and Anime4K on
  and off.
- An `input.conf` in Files > Kura > Player makes buttons too: bindings titled with `#!`, and ones that
  change the shaders, as Anime4K's does. `~~/shaders/` is the Player > Shaders folder.
- mpv on iPhone and iPad is built without Lua and JavaScript, so mpv scripts can't run. Lines from
  Aniyomi's buttons work when each is one plain call; a line that needs Lua is named instead of run.

### Tracking

- Progress made elsewhere comes back: when a saved title opens, each tracker that follows it is
  asked how far you are, and the chapters or episodes up to there are marked read. It follows Sync
  Trackers to Local Library, in Settings > Trackers, and asks each title at most every ten minutes.

### Statistics

- A daily goal: pick how many minutes a day you want to read and watch, and Statistics shows today's
  progress toward it, the streak of days that reached it, and how many of the last 30 did.

### Siri, Shortcuts and Handoff

- Shortcuts and Siri can continue the title you read or watched last, open a title from your Library,
  or open the Library, Updates, Browse, History or Search All Extensions. Say "Continue reading in
  Kura", or find Kura's actions in the Shortcuts app.
- Handoff: a Library title open on your iPhone shows on your iPad, and the other way round, when both
  use the same Apple Account. The title has to be in both Libraries, as it is when they sync.

### Downloads

- Download progress shows as a Live Activity on the Lock Screen and in the Dynamic Island while
  chapters and episodes download: the title, the chapter or episode, how many are left, and when the
  queue is paused or waiting for a network. Tap it to open Downloads. When the queue is done it says
  how many downloaded and failed, and goes away after a few minutes. Show on Lock Screen, in Settings
  > Downloads, turns it off.
- Kura now has a widget extension, which holds the Live Activity. With a free Apple account,
  AltStore and SideStore count it as one more of your 3 apps, and installs that run Kura inside
  another app may not show it.

## 0.10.1

### Everyday use

- Haptic feedback: a light tap when you save or remove a title, mark chapters or episodes as read
  or unread, start a download or select titles. Haptic Feedback, in Settings > Appearance, turns it
  off.
- Search keeps your last 12 searches under the empty field. Tap one to search again, hold one to
  remove it, or clear them all. Incognito Mode keeps none, and pasted links aren't kept.
- Tap a title's cover on its page to see it large. Pinch or double-tap to zoom.
- The Continue button on a title's page says where you stopped inside the chapter or episode, such
  as the page or the time.
- Library's category chips show how many titles each holds.
- Selecting titles in the Library shows a check mark on each cover, as in Photos.
- Hold a card in Library's Continue row to remove it from History.
- Each day in Updates has Mark All as Read.
- A long chapter or episode list has Go to Next Unread, next to Sort and Filter, which scrolls to the
  first one you haven't read or watched.
- Search folds the sources that found nothing into one line at the end. Tap it to see them and any
  errors.
- Copy Title, when you hold a title in the Library, copies its name.
- Downloads shows how much room each title's downloads take.
- The player taps lightly when you double-tap to skip or hold to speed up, and the Library taps
  when pulling down to check for new chapters finishes.

### Look

- More's rows each have their own icon: Downloads, Trackers, Backup & Restore and Get Help or
  Report a Bug got new ones, so none repeats another or a tab's.
- A chapter or episode waiting to download shows a pulsing download icon instead of a clock, and the
  heart and other buttons on a title's page bounce when they change.
- Extension icons have a thin edge, so white icons stand out from the row.
- The app icon pictures in Appearance come from copies kept in the app, so they show even where the
  system doesn't hand them out.

## 0.10.0

### Kura

- Nobuyomi is now Kura, with a new app icon: 蔵 (kura, a storehouse) in the same two rings, in all
  five icon styles. Your library, settings and downloads stay as they were.
- Kura's logo plays a short animation when the app opens and on the welcome and What's New screens.
  Home Screen icons can't move, so the animation plays inside the app. Logo Animation on Launch, in
  Appearance, turns it off, and it doesn't play when Reduce Motion is on.
- Holding Kura's icon on the Home Screen offers Updates, Browse, Search All Extensions and History.

### Extensions

- Aidoku sources: add an Aidoku source list in Extensions, as you add a repository, and its manga
  sources install, browse, search with their filters and read like any other source, with their own
  settings. They are WebAssembly, run on the device by WasmKit, and read pages with SwiftSoup. Sources
  that run JavaScript get JavaScriptCore and a hidden web view, and sources for sites that cut their
  pages into pieces put them back together before they show. A source with a home page and no
  popular or latest list fills Popular and Latest from its home page's sections of those names.
- Paste a link to a title on a source's site into Search, and Kura opens that title from the
  installed sources for that site.
- Install from a File, in Extensions, installs an extension's `.apk` file, or an Aidoku source's `.aix` file, from Files. No repository
  vouches for it, so Kura asks before the first install, as for a repository without a signing key.
  Its row says it came from a file.
- A repository can be turned off without removing it: swipe its row or hold it. While it is off, its
  extensions get no updates and other screens don't offer them.
- Update Extensions by Themselves, in Extensions, updates every extension with a newer version when
  Kura starts, with the same signature checks as updating by hand, and lists any it couldn't update.
- Incognito for one extension: hold an installed extension's row. Its chapters and episodes then stay
  out of History, as with Incognito Mode.

### Library

- Edit Info, in a saved title's menu, changes its title, author, artist, description, tags and
  status. Only what you change is kept; the rest still follows the source, and Use the Source's
  Details goes back.
- Library search understands `author:`, `artist:`, `src:` (with `src:local` for your own files),
  `tag:`, `status:`, `title:` and `notes:`, a `-` in front to leave out what matches, and "quotes"
  to keep words together, as in `tag:"slice of life" -tag:horror`.
- A category can be hidden: swipe it to the right in Categories. It leaves the Library's row of
  categories, and titles only in hidden categories leave the list of all titles.
- Save This Search, in a source's More menu after a search, keeps its words and filters as a chip
  under the source's search field. Tap the chip to run it again, or hold it to remove it.
- Feed, at the top of Browse, shows the newest titles of the sources you choose and the results of
  your saved searches, one row each. Add a source from its More menu, a saved search by holding its
  chip, or choose them all in Edit Feed.
- Library titles show in Spotlight: search on the Home Screen, and picking one opens it in Kura.
- Removing titles from the Library shows Undo for a few seconds, which puts them back with their
  categories, notes and progress.
- Merge one title from several sources: select them in the Library and tap Merge, or use Merge With
  Another Title in a title's menu. The Library shows one card with all their unread chapters, and
  the title's page lists the other sources with how many chapters each has that this one doesn't,
  to read from any of them. Unmerge, in the menu, takes them apart again.
- A title's page shows Similar Titles that AniList's users recommend with it. Tap one to look for it
  in your extensions. Similar Titles on Title Pages, in Settings > Reading and Watching, turns it off.
- Local Manga reads the details other readers write: a `details.json` or `ComicInfo.xml` in a series'
  folder (or a ComicInfo.xml in its first chapter) gives its title, author, description, tags and
  status, and a chapter's ComicInfo.xml gives its name, number and translator.
- Local Manga opens `.cbr`, `.rar`, `.cb7`, `.7z` and `.cbt` chapters too, with the archive reader
  that comes with iOS. The first page of one of these unpacks the whole chapter, so it can take a
  moment, and the rest then open at once.
- Jellyfin in Settings > Trackers, for anime on your own Jellyfin server: sign in with your user
  name and password, link a title to a series there, and watching marks its episodes played in
  order (specials left out).
- Komga, Kavita and Suwayomi in Settings > Trackers: sign in to your own server (Komga with its
  email and password, Kavita with the API key from its settings, Suwayomi with only its address, or
  a user name and password if it asks), link a title to a series there, and reading marks its books
  or chapters read on the server.

### Sync

- Sync Between Devices, in Settings, keeps the Library, categories, read marks, history and
  bookmarks the same on your devices, through one file in a folder you pick in Files (such as one in
  iCloud Drive) or on a WebDAV server. It syncs when Kura opens, or with Sync Now. A title changed on
  two devices between syncs keeps each device's change, and a title removed on one device leaves the
  others. Settings stay each device's own, and a WebDAV password is kept in the Keychain.

### Reading

- Volume Buttons Turn Pages, in Reader Settings: volume down goes forward and volume up goes back,
  and the volume stays where it was.
- Page Previews on Title Pages, in Settings > Reading and Watching, shows the first pages of a
  manga's first chapter on its page. It's off at first, since it loads those pages each time.
- Webtoon for Long Pages, in Settings > Reading and Watching: a series with no mode of its own,
  whose first pages are much taller than wide, switches to Webtoon while you're on its first pages.
  It isn't kept for the series, so a mode you pick still comes first.
- The manga reader's background can be black, gray, white, or follow Light and Dark Mode: Background,
  in Reader Settings.

### Watching

- Shaders and mpv Settings, in Settings > Reading and Watching, for the second video engine: copy
  .glsl shaders, such as Anime4K, into Files under Kura > Player > Shaders and turn them on in the
  order they should run, and write your own mpv.conf. Options Kura needs to show the video are left
  as they are.

## 0.9.2

### New

- A new install opens with a short welcome: what Nobuyomi does, and a button that takes you to
  Browse to add a repository.
- After an update, a What's New screen shows once with the changes since the version you last
  opened.
- The manga reader can turn pages with a slider instead of the arrows: Page Slider Instead of
  Arrows, in Reader Settings.
- The swipe feed gets the next 5 episodes ready while you watch, so a swipe starts at once.
  Swipe Feed Preloads, in Settings > Reading and Watching, sets how many, or turns it off.
- The swipe feed's progress bar moves through the episode when you drag it, and shows the time
  while you do.

- Adding a repository in Browse is clearer: the address field has its own box with a Paste
  button, and Add Repository is a filled button under it.

### Fixes

- The novel reader's chapter, settings and back buttons take taps again. Their glass took the
  touches; the manga reader's buttons got the same fix.

## 0.9.1

### Look

- The look from 0.8.4 is back, with its app icons (Classic, Dark, Midnight, Sakura and Mono) and
  the system's icons. The Sumi look from 0.9.0 is gone: many of its icons showed as empty squares,
  and the app icon previews were blank.

### Watching

- The swipe feed's buttons (episodes, comments, open in player, mini player, picture in picture,
  fill) now float over the feed instead of riding in each page, so a tap reaches them while the
  feed scrolls.

### Extensions

- A saved title whose extension isn't installed, as after restoring a backup on another device,
  now says which extension it needs and offers to install it from your repositories, instead of
  showing only an error.

### Settings

- When iOS won't change the app icon, Appearance says so in plain words instead of showing an
  error code. Installs through LiveContainer usually can't change their icon.

## 0.9.0

### Look

- Nobuyomi has a new look, Sumi: warm paper and soft ink in light mode, near-black in dark mode,
  and one seal red for the main button and for what is unread. Titles use Space Grotesk and the
  interface uses Inter.
- New icons throughout, drawn for Nobuyomi on one grid, in place of the system's symbols.
- A new app icon, a bookmark ribbon under a red seal, with Paper, Black, Midnight, Mono, Sakura and
  Pine versions in Appearance.
- Seal is the new default accent color. An accent you picked before stays as it was.
- Library's Continue shelf shows cards with a play button, the title page has a plain paper header
  with a kind and status tag, Browse opens Trending from a card and picks kinds with chips, and
  lists and settings sit on the paper.

## 0.8.4

### Watching

- Opening a video no longer crashes the app, as it did in 0.8.3. The player's controls now pick
  their size from the video's frame directly, instead of laying out three sizes to choose one.

## 0.8.3

### Watching

- Held upright, the player's controls fit inside the video above the episodes. In 0.8.2 the top and
  bottom rows were cut off there. The controls now shrink to the room the video has, and on a small
  screen the row of pill buttons gives way to a rotate button next to the time bar.
- Picture in picture works again with subtitles from a separate file: it opens by itself when you
  leave Nobuyomi and shows the video straight away. In 0.8.2 it drew the subtitles into the window,
  which kept it from opening by itself and left it black at first; that way is now a setting,
  Subtitles in Picture in Picture, off unless you turn it on.

## 0.8.2

### Watching

- Held upright, the player shows the video at the top with the series' episodes under it, so you can
  pick the next one while watching. Turn the phone sideways, or tap the rotate button, for the full
  screen. It can be turned off in Settings, under Episodes and Comments Under the Video.
- Comments for anime: under the video a switch goes between Episodes and Comments, the full-screen
  player has a Comments button, and the swipe feed has one too, which opens the comments over the
  video while it keeps playing. They come from the source's episode page and from AniList's episode
  threads; Stremio addons have no page of their own, so they show AniList's only.
- A title's page and each episode's menu also open its comments, as they do for manga.
- The player picks itself between the full player and the swipe feed: when a series' video turns
  out to be upright (9:16), the player hands it to the feed, and the series opens in the feed from
  then on; when a video in such a series turns out to be wide, it goes back to the full player. It
  can be turned off in Settings, under Vertical Videos in the Swipe Feed.
- Picture in picture starts by itself when you swipe up to leave Nobuyomi while a video plays: in
  the swipe feed, and now with the mpv engine too, as it already did with Apple's player.
- The swipe feed has a Picture in Picture button, and a Mini Player button that goes on with the
  episode in the small floating player.
- Subtitles show in the mini player, and in picture in picture when they come from a file of their
  own: Nobuyomi draws them into the picture in picture window, which otherwise shows only subtitles
  inside the stream.

### Fixes

- Starting or ending picture in picture no longer leaves the video out of place in the player.
- The swipe feed's side buttons (Episodes, Comments, Open in Player, Fill Screen) work again; before,
  only the close button answered a tap.
- When a site turns an extension's request down, the message says what happened and what may help,
  such as "The site didn't accept the extension's request (HTTP 400)", instead of the bare error, and
  Try Again is there as before.
- A site that's busy or briefly down (HTTP 429, 5xx or a timeout) is asked once more by itself
  before the error shows.
- A Stremio search no longer fails when one of the addon's catalogs turns the search down; the other
  catalogs' results show.

## 0.8.1

### Watching

- Holding the phone upright, swipe up in the player for the next episode and down for the one before,
  as in the swipe feed. Turned sideways, up and down swipes still change brightness and volume. It can be
  turned off in Settings, under Swipe Up or Down for Episodes.
- The swipe feed closes again: its close button works and sits below the status bar. Pulling the top
  bar down, or swiping right from the left edge, also closes the feed.

## 0.8.0

### Look

* Each source in Browse has a gear button for its settings (server, quality, language), and a
  source's page has it at the top beside the website button.
* The reader's and player's floating buttons are Liquid Glass on iOS 26 and frosted glass before
  it, and every one of them is at least 44 points. When you select chapters on a title's page, the
  bar of actions floats over the list.
* More opens Statistics and your extension repositories from its first rows.

### Your way

* Pick the app's accent color in Settings > Appearance: mint, blue, indigo, purple, pink, red,
  orange or teal.
* Each source can show its titles as a grid, a compact grid or a list, picked in the source's More
  menu. Settings > Appearance sets the layout sources start with.
* Reading presets set the default mode for manga, webtoons or western comics in one tap. Player
  presets set Play Next Episode, landscape, skip intro and the player's gestures together, and you
  can save your own.
* A double tap in the swipe feed can fill the screen or skip ahead.

### Watching

* Any anime title can open as a swipe feed (Feed on its page), made for short dramas and clips.
  Each episode fills the screen and plays when it comes into view, a swipe up goes to the next one,
  and the feed opens where you stopped. Tap to pause, double-tap to fill the screen, and the
  episode list and the full player are a tap away. With Play Next Episode on, the next one starts
  by itself, and episodes count as watched near their end.

### Sources

* Streaming addons work as sources. Add an addon's manifest address (https or the addon link) as a
  repository and install it: its catalogs show in Browse and search, titles get their details and
  episodes from the addons that have them, and every addon with streams is asked for links, one
  server each. Streams that are only torrents say that they need a torrent service, which Nobuyomi
  doesn't have yet. Each addon's settings hold its address, a switch for its streams, and a link to
  set it up on its site when it can be configured.

## 0.7.4

### Install

* A sideloader source, which offers each new version by itself.
  Its address is in the README.
* When a new version is out, Nobuyomi says so once, with a link to the release, and you
  update it from the source in the app you installed it with.
  Turn this off with Look for New Versions in Settings.

### Tracking

* Five more trackers in Settings > Trackers. Some sign in with your account, one with an access
  token you create there, and the rest with an app you register on the site (each one's sign-in
  says how). Two of them track only anime or only manga.
* Their sign-in form opens on its first field, moves to the next one on Return and signs in from the
  last, and offers the passwords saved on the device. Passwords with letters such as "é" now reach
  the tracker as typed, and a tracker whose renewed sign-in has no expiry no longer renews it on
  every request.

### Watching

* Search Subtitles, in the player's menu, finds subtitles online for the episode and adds
  the one you pick. The subtitle service needs a free API key, entered in Settings > Trackers > Client IDs.
* Picture, in the player's menu: brightness, contrast and saturation, kept for every episode until
  you reset them.
* Dragging the seek bar shows the time you'd land on, with the frame there for videos the built-in
  player plays.
  The frame has an edge and a shadow so it stands out over a bright picture.

### Extensions

* Extensions that cut scrambled pages apart and put them back together work on the iPhone, and so
  do those that serve chapters as PDF files: each page becomes a picture.
* Sites behind a proof-of-work bot check (the "making sure you're not a bot" page) are passed in the
  hidden browser like other bot checks.
* Extensions built with Android's newer WebView library work: script worlds and message bridges
  between the extension and its hidden browser, scripts run as each page starts, extra request
  headers for a site, and the browser version they check for. This fixes sources that failed with
  "requires JS_INJECTION_IN_FRAME_AND_WORLD". A newer library asking for something the app doesn't
  have gets an empty answer instead of stopping the source.
* Installed extensions show which repository they came from.
* A title page no longer fails to open with "must not be called concurrently", and loads once when
  its details and chapters are asked for together.
* Lists from Android extensions no longer fail with "the data couldn't be read because it isn't in
  the correct format" when a title has an emoji or another character outside the basic set, and a
  search with one reaches the extension as typed. One title the app can't read is left out instead
  of failing the whole list, and the Debug Logs say which field was wrong.
* Anime extensions for media servers open instead of failing with a null error: extensions now see
  a real phone model and Android version.
* An episode with no videos says why: the server listed none, the extension turned them all down, or
  finding the video address took too long.
* Extensions that decrypt pages with zero-byte padding open their chapters instead of failing with
  "Cannot find any provider".
* Extensions that put scrambled pages back together with drawing settings such as smoothing or
  dithering no longer stop with "Stub!".

### Library

* Series: put related titles together (a story's seasons, spin-offs, a novel and its manga) from a
  title's menu or the selection bar, then choose Group by Series in the Library's options.
* Moving titles to other extensions remembers the sources you look in and their order. Moving a
  single title lists matches from those sources first.

### Look

* New tabs: Library, Updates, Browse, History and More. Updates has its own tab with its count, and
  Settings is now called More. On iPhone, Global opens from the globe in Browse;
  on iPad it keeps its tab.
* On iPad with iOS 18 or later, the tabs can turn into a sidebar. Title pages and Global's pages fit
  their window in Split View and Slide Over.
* The buttons at the top of each tab are Liquid Glass on iOS 26 and frosted glass before it, and are
  easier to hit (44 points). Their symbols and the search field follow your text size.
* Settings > Appearance: hide the Global or History tab, show a title's cover blurred behind its
  whole page, and pick another app icon (Dark, Midnight, Sakura or Mono).

### Fixes

* When its database can't be opened, as on a device that is almost out of space, Nobuyomi no longer
  closes at launch. It says what happened and offers Try Again, or Start Over with a new database,
  which moves the old file to Files and keeps your saved titles, history and backups.

## 0.7.3

### Look

* A new look for every tab. Each top is one line: the tab's title, and its buttons together in one
  pill. Under it, a search field with the filters button inside it, then chips.
* Library: a menu chip picks anime, manga or novels, beside the category chips. A Continue shelf
  shows what you were in the middle of, the list shows how many titles it holds, and unread counts
  sit in each cover's top-right corner.
* Library's Sort and Filter sheet has three pages: Filter, Sort and Display. Each filter is a box you
  tap through "only", "hide" and "either"; chapter and episode filters work the same way.
* Browse opens a source straight on its latest titles, or searches it from Browse's own field.
* Global shows the week's top trending title large, over its banner.
* Extensions has two pages, Installed and Repositories. Installed lists updates first, each with an
  Update button, and any extension can be uninstalled from there.
* Title pages: Save, Tracking, Comments and Website are labeled tiles under the cover, and Share is
  in the top bar.
* The reader's top bar shows the chapter over the series with its buttons in one pill, and its
  bottom bar is a card with the chapter and page buttons, the reading mode and the settings.
* The player's buttons at the top right are grouped in one pill.
* Settings has colored icons beside each section.

### Extensions

* Extensions of any extension-library version install. One that needs something the app doesn't
  have yet fails at that point with a message saying what was missing.
* Extensions connect to sites with iOS's own networking, which sites behind bot checks accept more
  often. It falls back to the old way if a connection fails, and can be turned off in Settings >
  Network.
* Only real bot checks are treated as checks; other refusals reach the extension as they are.
  A check the hidden browser can't pass opens over the screen that asked, the reader and player
  included, and the page loads once it passes.

## 0.7.1

### Extensions

* JavaScript and TypeScript extensions in four formats, for manga, anime and novels. Add a
  repository's or a module's address like any other. Modules and providers that only search open on
  search.
* Repositories that publish no signing key can be added. Installing from one asks first; updates
  signed the same way then install without asking.
* More extensions work: anime extensions for the newest extension library, and extensions that
  decrypt pages, read the device's languages, read very deep pages, or save images as WebP.
* Pages no longer load again when you come back to them. A source's lists, a title's chapters and
  episodes, and Global's search of your extensions load once per launch; pull down to refresh.

### Watching

* A mini player: the arrow at the top left minimizes an episode to a window that keeps playing while
  you browse. Drag it to any corner, pause or close it, or tap it to go back to the full player with
  its speed, tracks and episode list as they were. Close is now the cross at the top right.

### Fixes

* Rich presence no longer fills the log when its bridge can't be reached. It tries again
  less often, and Settings says why it couldn't connect.

## 0.7.0

### Watching

* Picture in picture with the second engine too, so DASH, MKV and its other streams keep playing over other apps.
* Opening intros and endings are found from a shared list of skip times when the extension gives no times; it can be
  turned off under Reading and Watching.
* Open in Another Player sends the episode to another video player app, or copies the stream's address.

### Extensions

* More extensions work: those that adjust page colors as they start, and those that sort by language.
* An extension's error now says what caused it.

## 0.6.1

* Comments are shown as a native list, with replies, likes and pictures, instead of the site's page.
* When a chapter has no comments of its own, the series' comments are shown.
* The app keeps its own log, for reporting problems.
* Removed the last internal name left from the app Nobuyomi started from.

## 0.6.0

### Watching

* A second player engine for what the system player can't play: DASH, MKV,
  WebM, separate audio and styled subtitles. The player switches by itself.
* A stream that fails gives way to the next one, and the server and quality you pick are remembered.
* Subtitles with your own look and delay.
* The next episode by itself, an episode list, a sleep timer, lock screen controls and screenshots.
* Swipes for brightness, volume and seeking, double taps, holding to speed up, pinching to fill.
* Keyboard commands in the player and the reader: arrows, space and escape.

### Reading

* Rotating or splitting wide pages, five tap layouts, side padding and auto-scroll.
* Skipping chapters already read and other uploads of a chapter, and a notice where chapters are missing.

### Comments

* The comments on a manga's or a chapter's own page, from the title page, a chapter's menu and the
  reader. Most comment systems work.
* A tracking site's discussions about the manga, with spoilers hidden.

### Library and extensions

* Filter by genre, and divide the library by source, status or language.
* Move many titles to other extensions at once.
* **Upcoming**, when the next chapters are likely, and **Statistics**.
* Update rules for which titles to check, and a list of those that couldn't be.
* Pins, notes, and a warning about doubles.
* Anime with seasons, and novel extensions in the text reader.
* An in-app browser that shares cookies with extensions, so signing in to a site signs the extension in.
* DNS over HTTPS and a custom user agent for extensions.
* `.epub` and `.pdf` in Local Manga, and `.mkv` and `.webm` in Local Anime.
* Several downloads at once, and videos go on downloading while the app is closed.
* A check for new versions of the app.

## 0.5.0

* Categories, and library filters: unread, downloaded, started, bookmarked, completed or tracked; six
  orders; grids or a list.
* Select several titles to mark, download, move between categories or remove.
* **Updates**: new chapters and episodes, checked by hand, when the app opens or while it is closed,
  with notifications.
* Incognito Mode, and your own covers from Photos or a page in the reader.
* Moving a title to another extension, with its read marks, bookmarks, categories and trackers.
* Each source's own search filters, pinned sources, and extension updates one by one or all at once.
* Extensions that need a web view, and bot checks passed in a hidden web view (a visible one when
  a tap is needed).
* Local Manga and Local Anime from the app's folder in Files.
* Reader: crop borders, two pages in landscape, color filters, dimming and a warm tint; save or share a
  page; bookmarks; filters by translation group.
* Downloads: a queue you can pause and reorder, automatic downloads of new chapters, downloading ahead
  while reading, deleting after reading, and only on the networks you allow.
* Backups with everything, a copy every day, and restoring backups made by other apps (`.tachibk`).
* Tracking with three tracking services.
* App lock with Face ID, Touch ID or the passcode.

## 0.4.0

* Settings has Reading and Watching: the default reading mode, webtoon mode for manhwa and manhua,
  forcing landscape for episodes, and skip intro.
* Skip intro uses the opening and ending times extensions give, and otherwise jumps a chosen length.
* Extension JavaScript runs on Rhino, with default parameters and optional chaining.
* Cancelling a download no longer stops the rest of the queue.

## 0.3.0

* All of the app's own code: no parts or names of the app it started from.
* A new video player with its controls inside the safe area: seeking, double taps, one menu for quality,
  audio, subtitles and speed, fit or fill, lock, rotate, skip 85 seconds and next episode. Picture in
  picture and AirPlay stay.
* Subtitles work: they download with the video's headers, and ASS/SSA work as well as WebVTT and SRT.
* **Global** (was Discover): a title's page lists which of your extensions have it.
* Each extension's own settings: servers, quality, language and logins.
* Languages on or off, all at once or one by one, for extensions and the Global lookup.
* Chapters and episodes sort by number, upload date or source order, and filter by group (often sub/dub)
  and filler.
* Library with the heart, History, and downloads for reading and watching offline.
* Read and watched marks, and continuing from the first unread.
* One search across every extension.

## 0.2.0

* Browse is the installed extensions, read in the app's reader and watched in its player.
* Picture in picture, AirPlay, playback speed, and a rotate button for landscape.
* Bot checks passed in a web view.
* The accent color is the logo's blue.

## 0.1.x

* Kotlin manga and anime extensions run on the device, on a Java runtime inside the app.
* Repositories, installing and removing extensions, browsing and searching sources.
* The 伸 icon.
