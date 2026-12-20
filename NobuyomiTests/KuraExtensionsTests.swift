import CoreSpotlight
import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Nobuyomi

@Suite("Kura logo")
@MainActor
struct KuraLogoTests {
    @Test func theLogoMovesUnlessAskedNotToOrReduceMotionIsOn() {
        #expect(KuraLogo.plays(animated: true, reduceMotion: false))
        #expect(!KuraLogo.plays(animated: false, reduceMotion: false))
        #expect(!KuraLogo.plays(animated: true, reduceMotion: true))
    }

    @Test func theLaunchLogoFollowsItsSettingAndReduceMotion() {
        #expect(LaunchLogoOverlay.shows(enabled: true, reduceMotion: false))
        #expect(!LaunchLogoOverlay.shows(enabled: false, reduceMotion: false))
        #expect(!LaunchLogoOverlay.shows(enabled: true, reduceMotion: true))
    }

    @Test func theLaunchLogoIsBrief() {
        #expect(LaunchLogoOverlay.duration <= .seconds(2))
    }
}

@Suite("Extensions from files, repository switches and incognito")
@MainActor
struct KuraExtensionsTests {
    @Test func installFromAFileTakesAPKFiles() throws {
        let apk = try #require(UTType(filenameExtension: "apk"))
        #expect(ExtensionFileTypes.allowed.contains { apk.conforms(to: $0) })
    }

    @Test func aPickedFileIsCopiedWhereTheRuntimeCanReadIt() throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("kura-test-\(UUID().uuidString).apk")
        try Data("apk".utf8).write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }

        let copy = try ExtensionStore.readableCopy(of: source)
        defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
        #expect(copy != source)
        #expect(copy.lastPathComponent == source.lastPathComponent)
        #expect(try Data(contentsOf: copy) == Data("apk".utf8))
    }

    @Test func anExtensionRecordSaysWhetherItCameFromAFile() throws {
        let fromRepo = #"{"packageName":"a.b","name":"A","kind":"MANGA","versionName":"1.4.1","versionCode":1,"libVersion":1.4,"repoBaseUrl":"https://example.com","nsfw":false}"#
        let fromFile = #"{"packageName":"a.c","name":"C","kind":"ANIME","versionName":"14.1","versionCode":2,"libVersion":14,"repoBaseUrl":null,"nsfw":false,"fromFile":true}"#
        let decoder = JSONDecoder()
        #expect(try decoder.decode(InstalledExtension.self, from: Data(fromRepo.utf8)).fromFile == nil)
        #expect(try decoder.decode(InstalledExtension.self, from: Data(fromFile.utf8)).fromFile == true)
    }

    @Test func aRepositoryCanBeTurnedOffAndOnAgain() {
        let store = ExtensionStore.shared
        let url = "https://example.invalid/kura-test-\(UUID().uuidString)/index.min.json"
        #expect(store.isRepoEnabled(url))
        store.setRepo(url, enabled: false)
        #expect(!store.isRepoEnabled(url))
        #expect(UserDefaults.standard.stringArray(forKey: "kura.disabledRepoURLs")?.contains(url) == true)
        store.setRepo(url, enabled: true)
        #expect(store.isRepoEnabled(url))
        #expect(UserDefaults.standard.stringArray(forKey: "kura.disabledRepoURLs")?.contains(url) != true)
    }

    @Test func automaticUpdatesAreOffUntilTurnedOn() {
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: ExtensionStore.autoUpdateKey)
        defer { defaults.set(before, forKey: ExtensionStore.autoUpdateKey) }
        defaults.removeObject(forKey: ExtensionStore.autoUpdateKey)
        #expect(!ExtensionStore.shared.updatesAutomatically)
        ExtensionStore.shared.updatesAutomatically = true
        #expect(ExtensionStore.shared.updatesAutomatically)
    }

    @Test func incognitoCoversOneExtensionOrEverything() throws {
        let suite = "KuraExtensionsTests.incognito"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let incognito = ExtensionIncognito(defaults: defaults)
        #expect(!incognito.hides("a.b", everywhere: false))
        #expect(incognito.hides("a.b", everywhere: true))
        incognito.set("a.b", incognito: true)
        #expect(incognito.hides("a.b", everywhere: false))
        #expect(!incognito.hides("a.c", everywhere: false))
        // It is remembered.
        #expect(ExtensionIncognito(defaults: defaults).contains("a.b"))
        incognito.set("a.b", incognito: false)
        #expect(!ExtensionIncognito(defaults: defaults).contains("a.b"))
    }
}

@Suite("Edit info and library search")
@MainActor
struct KuraLibraryTests {
    private let source = ExtensionSource(
        id: "test.source", name: "Paper Shelf", lang: "en", kind: .manga, packageName: "test", supportsLatest: true, baseUrl: nil
    )

    private func entry(
        title: String = "Moon Garden", author: String? = "Aki", genres: [String] = ["Drama", "Slice of Life"], status: Int = 1
    ) -> ExtensionEntry {
        ExtensionEntry(
            url: "/moon", title: title, thumbnailUrl: nil, author: author, artist: nil, description: "Old text",
            genres: genres, status: status, initialized: true, memo: nil
        )
    }

    @Test func onlyChangedFieldsBecomeEdits() {
        let start = entry()
        var edited = entry(title: "Moon Garden (Remaster)")
        edited = ExtensionEntry(
            url: edited.url, title: edited.title, thumbnailUrl: nil, author: "Aki", artist: nil, description: "",
            genres: edited.genres, status: 2, initialized: true, memo: nil
        )
        let edits = EntryEdits().saving(edited, over: start)
        #expect(edits.title == "Moon Garden (Remaster)")
        #expect(edits.author == nil)
        #expect(edits.description == "")
        #expect(edits.status == 2)
        #expect(edits.genres == nil)
    }

    @Test func editsStayOnTopOfTheSourcesChanges() {
        let edits = EntryEdits(title: "My Title", description: "", status: 6)
        let fromSource = entry(author: "Aki Mori")
        let shown = fromSource.applying(edits)
        #expect(shown.title == "My Title")
        #expect(shown.author == "Aki Mori")
        #expect(shown.description == nil)
        #expect(shown.status == 6)
        #expect(entry().applying(nil) == entry())
        #expect(EntryEdits().isEmpty)
    }

    @Test func tagsSplitAtCommasWithoutRepeats() {
        #expect(EntryEdits.genres(from: " Drama, comedy ,, Drama ") == ["Drama", "comedy"])
    }

    @Test func librarySearchUnderstandsPrefixesQuotesAndExclusions() {
        var title = SavedTitle(source: source, entry: entry(), dateAdded: Date())
        title.notes = "reread in spring"
        #expect(LibrarySearch("moon").matches(title))
        #expect(LibrarySearch("author:aki").matches(title))
        #expect(!LibrarySearch("author:moon").matches(title))
        #expect(LibrarySearch("src:paper tag:drama").matches(title))
        #expect(LibrarySearch("tag:\"slice of life\"").matches(title))
        #expect(!LibrarySearch("-tag:drama").matches(title))
        #expect(LibrarySearch("-tag:horror").matches(title))
        #expect(LibrarySearch("status:ongoing").matches(title))
        #expect(LibrarySearch("notes:spring").matches(title))
        #expect(!LibrarySearch("moon horror").matches(title))
        #expect(LibrarySearch("").isEmpty)
        #expect(LibrarySearch.tokens("tag:\"slice of life\" -x") == ["tag:\"slice of life\"", "-x"])
    }
}

@Suite("Saved searches and hidden categories")
@MainActor
struct KuraSearchAndCategoryTests {
    private let source = ExtensionSource(
        id: "test.source", name: "Paper Shelf", lang: "en", kind: .manga, packageName: "test", supportsLatest: true, baseUrl: nil
    )

    @Test func searchesAreSavedPerSourceAndReplacedByName() throws {
        let suite = "KuraSearchAndCategoryTests.saved"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let saved = SavedSearches(defaults: defaults)
        let filter = ExtensionFilter(type: "checkbox", name: "Completed", values: [], checked: true, children: [])
        #expect(saved.save(name: "  ", query: "moon", filters: [], for: source) == nil)
        #expect(saved.save(name: "Moon", query: "", filters: [], for: source) == nil)
        saved.save(name: "Moon", query: "moon", filters: [], for: source)
        saved.save(name: "moon", query: "moon garden", filters: [filter], for: source)
        let again = SavedSearches(defaults: defaults).searches(for: source)
        #expect(again.count == 1)
        #expect(again.first?.query == "moon garden")
        #expect(again.first?.filters == [filter])
        saved.remove(try #require(again.first), for: source)
        #expect(SavedSearches(defaults: defaults).searches(for: source).isEmpty)
    }

    @Test func aTitleOnlyInHiddenCategoriesIsHidden() {
        let entry = ExtensionEntry(
            url: "/a", title: "A", thumbnailUrl: nil, author: nil, artist: nil, description: nil,
            genres: [], status: 0, initialized: true, memo: nil
        )
        var title = SavedTitle(source: source, entry: entry, dateAdded: Date())
        #expect(!ExtensionLibrary.isHidden(title, hiddenIDs: ["h"]))
        title.categories = ["h"]
        #expect(ExtensionLibrary.isHidden(title, hiddenIDs: ["h"]))
        title.categories = ["h", "shown"]
        #expect(!ExtensionLibrary.isHidden(title, hiddenIDs: ["h"]))
        #expect(!ExtensionLibrary.isHidden(title, hiddenIDs: []))
    }
}

@Suite("mpv settings and shaders")
@MainActor
struct KuraPlayerEngineTests {
    @Test func configLinesBecomeOptionsAndTheAppsOwnAreKept() {
        let text = """
        # my settings
        deband=yes
        --sub-scale = 1.2
        vo=gpu
        [profile]
        sub-font="Noto Sans"   # a note
        no-border
        """
        let options = MPVUserConfig.options(fromConfig: text)
        #expect(options.map(\.0) == ["deband", "sub-scale", "sub-font", "no-border"])
        #expect(options.map(\.1) == ["yes", "1.2", "Noto Sans", "yes"])
    }

    @Test func onlyChosenShadersStillInTheFolderAreUsedInOrder() throws {
        let folder = URL(fileURLWithPath: "/shaders")
        let option = try #require(MPVUserConfig.shaderOption(
            selected: ["b.glsl", "gone.glsl", "a.glsl"], available: ["a.glsl", "b.glsl"], folder: folder
        ))
        #expect(option.0 == "glsl-shaders")
        #expect(option.1 == "/shaders/b.glsl:/shaders/a.glsl")
        #expect(MPVUserConfig.shaderOption(selected: [], available: ["a.glsl"], folder: folder) == nil)
    }
}

@Suite("Details for your own files")
@MainActor
struct KuraLocalMetadataTests {
    @Test func comicInfoIsRead() throws {
        let xml = """
        <?xml version="1.0"?>
        <ComicInfo xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
          <Title>The Gate</Title>
          <Series>Moon Garden</Series>
          <Number>12.5</Number>
          <Writer>Aki</Writer>
          <Summary>A quiet story.</Summary>
          <Genre>Drama, Slice of Life</Genre>
          <Translator>Team Lantern</Translator>
          <PublishingStatusTachiyomi>Completed</PublishingStatusTachiyomi>
        </ComicInfo>
        """
        let info = try #require(LocalMetadata.parseComicInfo(Data(xml.utf8)))
        #expect(info["Title"] == "The Gate")
        #expect(info["Number"] == "12.5")
        #expect(info.genres == ["Drama", "Slice of Life"])
        #expect(info.status == 2)
        #expect(info["Penciller"] == nil)
        #expect(LocalMetadata.parseComicInfo(Data("<Other><Title>x</Title></Other>".utf8)) == nil)
    }

    @Test func aSeriesFolderUsesDetailsJSONFirst() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kura-local-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let json = #"{"title":"Moon Garden","author":"Aki","description":"Quiet","genre":["Drama"],"status":"1"}"#
        try Data(json.utf8).write(to: folder.appendingPathComponent("details.json"))
        let plain = ExtensionEntry(
            url: "Moon", title: "Moon", thumbnailUrl: nil, author: nil, artist: nil, description: nil,
            genres: [], status: 0, initialized: true, memo: nil
        )
        let entry = LocalMetadata.series(plain, folder: folder, firstChapter: nil)
        #expect(entry.title == "Moon Garden")
        #expect(entry.author == "Aki")
        #expect(entry.genres == ["Drama"])
        #expect(entry.status == 1)
        #expect(entry.url == "Moon")
    }
}

@Suite("Feed")
@MainActor
struct KuraFeedTests {
    @Test func feedRowsAreAddedOnceKeptInOrderAndLimited() throws {
        let suite = "KuraFeedTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let feed = SourceFeed(defaults: defaults)
        #expect(feed.add(sourceID: "a"))
        #expect(!feed.add(sourceID: "a"))
        #expect(feed.add(sourceID: "a", savedSearchID: "s1"))
        #expect(feed.add(sourceID: "b"))
        feed.move(fromOffsets: [2], toOffset: 0)
        #expect(feed.items.map(\.sourceID) == ["b", "a", "a"])
        #expect(SourceFeed(defaults: defaults).items.map(\.savedSearchID) == [nil, nil, "s1"])

        feed.remove(sourceID: "a", savedSearchID: "s1")
        #expect(!feed.contains(sourceID: "a", savedSearchID: "s1"))
        #expect(feed.contains(sourceID: "a"))

        for index in 0..<SourceFeed.limit { feed.add(sourceID: "x\(index)") }
        #expect(feed.items.count == SourceFeed.limit)
        #expect(feed.isFull)
        #expect(!feed.add(sourceID: "one-more"))
    }
}

@Suite("Spotlight")
@MainActor
struct KuraSpotlightTests {
    @Test func aLibraryTitleBecomesASpotlightItemAndOpensOnce() {
        let source = ExtensionSource(
            id: "test.source", name: "Paper Shelf", lang: "en", kind: .manga, packageName: "test", supportsLatest: true, baseUrl: nil
        )
        let entry = ExtensionEntry(
            url: "/moon", title: "Moon Garden", thumbnailUrl: nil, author: "Aki", artist: nil, description: nil,
            genres: ["Drama"], status: 1, initialized: true, memo: nil
        )
        let title = SavedTitle(source: source, entry: entry, dateAdded: Date())
        let item = LibrarySpotlight.item(title)
        #expect(item.uniqueIdentifier == title.id)
        #expect(item.domainIdentifier == LibrarySpotlight.domain)
        #expect(item.attributeSet.title == "Moon Garden")
        #expect(item.attributeSet.contentDescription == "Aki · Paper Shelf")

        let spotlight = LibrarySpotlight()
        spotlight.pendingTitleID = title.id
        #expect(spotlight.takePending(from: [title]) == title)
        #expect(spotlight.takePending(from: [title]) == nil)
    }
}

@Suite("Similar titles")
@MainActor
struct KuraSimilarTitlesTests {
    @Test func aResultMatchesByAnyOfItsNames() {
        let media = DiscoverMedia(
            id: 1, title: "Tsuki no Niwa", titleEnglish: "Moon Garden!", titleRomaji: "Tsuki no Niwa", titleNative: "月の庭",
            synonyms: ["The Moon's Garden"], coverImage: nil, bannerImage: nil, format: nil, status: nil, description: nil,
            cleanDescription: nil, genres: nil, averageScore: nil, episodes: nil, chapters: nil, season: nil, seasonYear: nil,
            type: "MANGA", recommendations: nil
        )
        #expect(SimilarTitles.isSameTitle(media, "moon garden"))
        #expect(SimilarTitles.isSameTitle(media, "月の庭"))
        #expect(SimilarTitles.isSameTitle(media, "The Moon’s Garden"))
        #expect(!SimilarTitles.isSameTitle(media, "Moon"))
        #expect(!SimilarTitles.isSameTitle(media, "  "))
    }
}

@Suite("Reader background")
@MainActor
struct KuraReaderBackgroundTests {
    @Test func theBackgroundIsKeptAndFollowsAppearanceWhenAsked() throws {
        let suite = "KuraReaderBackgroundTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = ReaderPreferences(defaults: defaults)
        #expect(preferences.background == .black)
        preferences.background = .system
        #expect(ReaderPreferences(defaults: defaults).background == .system)
        #expect(ReaderBackground.system.uiColor(dark: true) == .black)
        #expect(ReaderBackground.system.uiColor(dark: false) == .white)
        #expect(ReaderBackground.white.uiColor(dark: true) == .white)
    }
}

@Suite("Undo removing from the Library")
@MainActor
struct KuraUndoTests {
    @Test func aRemovedTitleComesBackWithItsDetails() {
        let library = ExtensionLibrary.shared
        let source = ExtensionSource(
            id: "kura.undo.test", name: "Undo Test", lang: "en", kind: .manga, packageName: "kura.undo", supportsLatest: false, baseUrl: nil
        )
        let entry = ExtensionEntry(
            url: "/undo-\(UUID().uuidString)", title: "Undo Me", thumbnailUrl: "https://example.invalid/c.png", author: nil,
            artist: nil, description: nil, genres: [], status: 0, initialized: true, memo: nil
        )
        library.add(source, entry)
        library.setNotes("keep this", source, entryURL: entry.url)
        defer { library.remove(source, entryURL: entry.url, offersUndo: false) }

        library.remove(source, entryURL: entry.url)
        #expect(library.title(source, entry.url) == nil)
        #expect(library.recentlyRemoved?.titles.map(\.entry.url) == [entry.url])
        library.undoRemoval()
        #expect(library.title(source, entry.url)?.notes == "keep this")
        #expect(library.recentlyRemoved == nil)

        library.remove(source, entryURL: entry.url, offersUndo: false)
        #expect(library.recentlyRemoved == nil)
    }
}

@Suite("Merged titles")
@MainActor
struct KuraMergeTests {
    private func title(_ id: String, source name: String, unread: Int, mergedInto: String? = nil) -> SavedTitle {
        let source = ExtensionSource(
            id: name, name: name, lang: "en", kind: .manga, packageName: name, supportsLatest: true, baseUrl: nil
        )
        let entry = ExtensionEntry(
            url: id, title: "Moon Garden", thumbnailUrl: nil, author: nil, artist: nil, description: nil,
            genres: [], status: 0, initialized: true, memo: nil
        )
        var saved = SavedTitle(source: source, entry: entry, dateAdded: Date())
        saved.unreadCount = unread
        saved.mergedInto = mergedInto
        return saved
    }

    @Test func mergedTitlesShowAsTheirMainTitlesCardWithUnreadCountedIn() {
        let main = title("/a", source: "A", unread: 2)
        let other = title("/b", source: "B", unread: 3, mergedInto: main.id)
        let alone = title("/c", source: "C", unread: 1)
        let orphan = title("/d", source: "D", unread: 4, mergedInto: "gone|/x")
        let cards = ExtensionLibrary.cards([main, other, alone, orphan])
        #expect(cards.map(\.id) == [main.id, alone.id, orphan.id])
        #expect(cards.first?.unreadCount == 5)
    }

    @Test func aMergeGroupListsTheMainTitleFirst() {
        let main = title("/a", source: "A", unread: 0)
        let second = title("/b", source: "B", unread: 0, mergedInto: main.id)
        let third = title("/c", source: "C", unread: 0, mergedInto: main.id)
        let all = [main, second, third]
        #expect(ExtensionLibrary.group(of: third, in: all).map(\.id) == [main.id, second.id])
        #expect(ExtensionLibrary.group(of: main, in: all).map(\.id) == [second.id, third.id])
        #expect(ExtensionLibrary.group(of: title("/z", source: "Z", unread: 0), in: all).isEmpty)
    }

    @Test func chaptersAnotherSourceAddsAreCountedByNumber() {
        func item(_ number: Float, _ name: String = "") -> ExtensionItem {
            ExtensionItem(url: "\(number)\(name)", name: name.isEmpty ? "Chapter \(number)" : name, number: number,
                          dateUpload: 0, scanlator: nil, summary: nil, previewUrl: nil, filler: false, memo: nil)
        }
        let ours = [item(1), item(2), item(-1, "Extra")]
        let theirs = [item(1), item(2), item(3), item(4), item(-1, "extra"), item(-1, "Side Story")]
        #expect(MergedSources.extraCount(theirs, beyond: ours) == 3)
    }
}

@Suite("Sync between devices")
@MainActor
struct KuraSyncTests {
    private func title(_ url: String, added: Date, notes: String? = nil) -> SavedTitle {
        let source = ExtensionSource(
            id: "sync.source", name: "Sync", lang: "en", kind: .manga, packageName: "sync", supportsLatest: true, baseUrl: nil
        )
        let entry = ExtensionEntry(
            url: url, title: url, thumbnailUrl: nil, author: nil, artist: nil, description: nil,
            genres: [], status: 0, initialized: true, memo: nil
        )
        var saved = SavedTitle(source: source, entry: entry, dateAdded: added)
        saved.notes = notes
        return saved
    }

    private func file(_ titles: [SavedTitle], removed: [String: Date] = [:]) -> SyncFile {
        var backup = ExtensionBackup()
        backup.titles = titles
        return SyncFile(date: Date(), device: "Other", backup: backup, removed: removed)
    }

    @Test func newTitlesComeInAndUnchangedOnesTakeTheOtherDevicesCopy() {
        let day = Date(timeIntervalSince1970: 1_000_000)
        let unchanged = title("/a", added: day)
        let changedHere = title("/b", added: day, notes: "mine")
        let base = LibrarySync.fingerprints([unchanged, title("/b", added: day)])
        let remote = file([title("/a", added: day, notes: "theirs"), title("/b", added: day, notes: "theirs"), title("/c", added: day)])
        let plan = LibrarySync.plan(
            remote: remote, local: [unchanged.id: unchanged, changedHere.id: changedHere], base: base, removedHere: [:]
        )
        #expect(plan.takes == [unchanged.id, title("/c", added: day).id])
        #expect(plan.removals.isEmpty)
    }

    @Test func removalsTravelUnlessTheTitleChangedOrCameBack() {
        let day = Date(timeIntervalSince1970: 1_000_000)
        let later = day.addingTimeInterval(3600)
        let kept = title("/a", added: day)
        let edited = title("/b", added: day, notes: "mine")
        let base = LibrarySync.fingerprints([kept, title("/b", added: day)])
        let remote = file([], removed: [kept.id: later, edited.id: later])
        let plan = LibrarySync.plan(remote: remote, local: [kept.id: kept, edited.id: edited], base: base, removedHere: [:])
        #expect(plan.removals == [kept.id])

        // Removed here after the other device added it: it stays out.
        let readded = title("/r", added: day)
        let out = LibrarySync.plan(remote: file([readded]), local: [:], base: [:], removedHere: [readded.id: later])
        #expect(out.takes.isEmpty)
        let back = LibrarySync.plan(remote: file([title("/r", added: later.addingTimeInterval(60))]), local: [:], base: [:],
                                    removedHere: [readded.id: later])
        #expect(back.takes == [readded.id])
    }

    @Test func fingerprintsIgnoreRefreshesAndTheFileRoundTrips() throws {
        var saved = title("/a", added: Date(timeIntervalSince1970: 0))
        let before = LibrarySync.fingerprint(saved)
        saved.unreadCount = 9
        saved.lastChecked = Date()
        #expect(LibrarySync.fingerprint(saved) == before)
        saved.categories = ["x"]
        #expect(LibrarySync.fingerprint(saved) != before)

        let now = Date()
        let pruned = LibrarySync.pruned(["old": now.addingTimeInterval(-LibrarySync.removalMemory - 1), "new": now], now: now)
        #expect(Array(pruned.keys) == ["new"])

        let decoded = try LibrarySync.decode(try LibrarySync.encode(file([saved], removed: ["x": now])))
        #expect(decoded.backup.titles.map(\.id) == [saved.id])
        #expect(decoded.device == "Other")
    }
}
