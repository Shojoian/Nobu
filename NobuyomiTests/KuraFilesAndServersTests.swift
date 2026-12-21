import Foundation
import Testing
import UIKit
@testable import Nobuyomi

@Suite("Komga, Kavita and Suwayomi trackers")
struct ServerTrackerTests {
    @Test func aServerAddressIsTidiedUp() {
        #expect(ServerTracker.normalizedServer(" komga.example.org/ ") == "https://komga.example.org")
        #expect(ServerTracker.normalizedServer("http://192.168.1.4:25600//") == "http://192.168.1.4:25600")
        #expect(ServerTracker.normalizedServer("  ") == nil)
    }

    @Test func aSeriesStatusFollowsItsReadBooks() {
        #expect(ServerTracker.status(read: 0, total: 5) == "PLANNING")
        #expect(ServerTracker.status(read: 0, total: 5, inProgress: 1) == "CURRENT")
        #expect(ServerTracker.status(read: 2, total: 5) == "CURRENT")
        #expect(ServerTracker.status(read: 5, total: 5) == "COMPLETED")
    }

    @Test func komgaSignsInWithBasicAuthentication() {
        #expect(KomgaTracker.basic(user: "a@b.c", password: "pw") == Data("a@b.c:pw".utf8).base64EncodedString())
    }

    @Test func kavitaChapterNumbersComeFromEitherField() {
        #expect(KavitaTracker.chapterNumber(["minNumber": NSNumber(value: 12.0)]) == 12)
        #expect(KavitaTracker.chapterNumber(["number": "7"]) == 7)
        #expect(KavitaTracker.chapterNumber(["number": "-100000"]) == nil)
        #expect(KavitaTracker.chapterNumber(nil) == nil)
    }

    @Test func suwayomiProgressIsTheHighestReadChapter() {
        let chapters = SuwayomiTracker.chapters(from: [
            ["id": 11, "chapterNumber": NSNumber(value: 1.0), "isRead": true],
            ["id": 12, "chapterNumber": NSNumber(value: 2.5), "isRead": true],
            ["id": 13, "chapterNumber": NSNumber(value: 3.0), "isRead": false],
            ["id": 14, "chapterNumber": NSNumber(value: -1.0), "isRead": false],
            ["id": 15, "chapterNumber": NSNumber(value: 4.0)]
        ])
        #expect(chapters.map(\.id) == [11, 12, 13, 15])
        #expect(SuwayomiTracker.progress(chapters) == 2)
        #expect(SuwayomiTracker.toMark(chapters, upTo: 3) == [13])
        #expect(SuwayomiTracker.toMark(chapters, upTo: nil) == [13, 15])
        #expect(SuwayomiTracker.progress([]) == 0)
    }

    @Test func jellyfinEpisodesCountInOrderWithoutSpecials() {
        let episodes = JellyfinTracker.episodes(from: [
            ["Id": "s2e1", "ParentIndexNumber": 2, "IndexNumber": 1],
            ["Id": "s1e2", "ParentIndexNumber": 1, "IndexNumber": 2, "UserData": ["Played": true]],
            ["Id": "special", "ParentIndexNumber": 0, "IndexNumber": 1, "UserData": ["Played": true]],
            ["Id": "s1e1", "ParentIndexNumber": 1, "IndexNumber": 1, "UserData": ["Played": true]],
            ["Id": "s1e3", "ParentIndexNumber": 1, "IndexNumber": 3]
        ])
        #expect(episodes.map(\.id) == ["s1e1", "s1e2", "s1e3", "s2e1"])
        #expect(JellyfinTracker.progress(episodes) == 2)
        #expect(JellyfinTracker.toMark(episodes, upTo: 3) == ["s1e3"])
        #expect(JellyfinTracker.toMark(episodes, upTo: nil) == ["s1e3", "s2e1"])
        #expect(JellyfinTracker.progress([]) == 0)
    }

    @Test func jellyfinNamesKuraAndItsSession() {
        let header = JellyfinTracker.authorization(device: "d1", token: "t1")
        #expect(header.hasPrefix("MediaBrowser Client=\"Kura\""))
        #expect(header.contains("DeviceId=\"d1\""))
        #expect(header.hasSuffix("Token=\"t1\""))
        #expect(!JellyfinTracker.authorization(device: "d1", token: nil).contains("Token"))
    }

    @MainActor @Test func suwayomiNeedsOnlyTheServerAddress() {
        let fields = SuwayomiTracker(store: FakeTrackerCredentialStore(), session: .shared).signInFields
        #expect(fields.filter { !$0.isOptional }.map(\.key) == ["server"])
    }
}

@Suite("Comic archives read by the system", .serialized)
struct SystemArchiveTests {
    /// A gzipped tar (.cbt) with 02.png, 01.png and ComicInfo.xml.
    private static let tar = """
    H4sICBe3J2sC/3QuY2J0AO3Vy0rDQBiG4Vl7FbmBznkyEcagSKiCJEUCrqOOEmgaSaeQy7dasaDUrhqr+Z5NfnJgNvl5KaPsfFb1V7569B05CL6x\
    68q50tv57b7gUkgS9WQAq2WouvXxZJxkEjWhbvyZsKfWxjpJLI1NoozVJwT+PS7py+L5wGesxVrv3n9hiTBKCKuUVu/7b7QgER9y/7u2DT+9t+/5\
    HzW7mGaT8q6Y3BT5NLvFQowMRf/Rf/R/vP0Xx9B//q3/Cv0frv9FnmET0H/0H/1H/8flsm3qh+vFU0v7Zv5b/bf6S/+l5Ab9H4L7/AFSV9Zh7tPS\
    L4Njm9nlq+bed6ly7GNybPsBtgcAAAAAAAAA4Pi9Ag3mc4QAKAAA
    """

    /// A 7z archive (.cb7) with 01.png and 02.png.
    private static let sevenZip = """
    N3q8ryccAARykgk0hAAAAAAAAAAUAAAAAAAAAJ8GTCsBABZQQUdFLU9ORVBBR0UtVFdPLUxPTkdFUgDgAHQAYV0AAIEzB64Pz7XvEA/Ual595dfd\
    m+avUngQmcP0+WBipCT9nEmLFNYSUW+Z9A5KDrmiIf+5YDP50xtmlyOSdIZMc/XjOF5EuUc19DrYvy6iM5hYwYqUxsA+IMijTNwTAAAAAAAXBhsB\
    CWkABwsBAAEhIQEYDHUAAA==
    """

    private func file(_ base64: String, named name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("archive-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try #require(Data(base64Encoded: base64)).write(to: url)
        return url
    }

    @Test func comicArchivesOfTheNewKindsAreRead() throws {
        #expect(SystemArchive.types.isSuperset(of: ["cbr", "rar", "cb7", "7z", "cbt"]))
        try #require(SystemArchive.isAvailable, "libarchive didn't load")
        let tar = try file(Self.tar, named: "Chapter 3.cbt")
        #expect(Set(try SystemArchive.names(in: tar)) == ["01.png", "02.png", "ComicInfo.xml"])
        #expect(try SystemArchive.data(of: "02.png", in: tar) == Data("PAGE-TWO-LONGER".utf8))
        #expect(try SystemArchive.data(of: "01.png", in: tar) == Data("PAGE-ONE".utf8))
        #expect(LocalMetadata.comicInfo(of: tar)?["Number"] == "3")

        let sevenZip = try file(Self.sevenZip, named: "Chapter 4.cb7")
        #expect(Set(try SystemArchive.names(in: sevenZip)) == ["01.png", "02.png"])
        #expect(try SystemArchive.data(of: "02.png", in: sevenZip) == Data("PAGE-TWO-LONGER".utf8))
    }

    @Test func aMissingPageIsAnErrorNotACrash() throws {
        try #require(SystemArchive.isAvailable, "libarchive didn't load")
        let tar = try file(Self.tar, named: "Chapter 5.cbt")
        #expect((try? SystemArchive.data(of: "99.png", in: tar)) == nil)
        let broken = try file(Data("not an archive".utf8).base64EncodedString(), named: "Broken.cbr")
        #expect((try? SystemArchive.names(in: broken)) == nil)
    }
}

@Suite("Quick actions on the Home Screen icon")
@MainActor
struct QuickActionsTests {
    @Test func eachActionOpensItsTab() {
        #expect(QuickActions.tab(for: QuickActions.typePrefix + "updates") == .updates)
        #expect(QuickActions.tab(for: QuickActions.typePrefix + "browse") == .browse)
        #expect(QuickActions.tab(for: QuickActions.typePrefix + "global") == .discover)
        #expect(QuickActions.tab(for: QuickActions.typePrefix + "history") == .search)
        #expect(QuickActions.tab(for: "something.else") == nil)
    }

    @Test func aPickWaitsForTheTabs() {
        let item = UIApplicationShortcutItem(type: QuickActions.typePrefix + "browse", localizedTitle: "Browse")
        #expect(QuickActions.shared.handle(item))
        #expect(QuickActions.shared.pending == .browse)
        QuickActions.shared.pending = nil
    }
}

@Suite("Long-strip detection")
struct LongStripDetectionTests {
    @Test func tallPagesAreALongStrip() {
        #expect(MangaReaderViewModel.isLongStrip([4, 5.2, 3.1]))
        #expect(MangaReaderViewModel.isLongStrip([4, 1.4, 3.1]))
    }

    @Test func ordinaryPagesAreNot() {
        #expect(!MangaReaderViewModel.isLongStrip([1.4, 1.5, 0.7]))
        #expect(!MangaReaderViewModel.isLongStrip([4, 1.4, 1.5, 3]))
        #expect(!MangaReaderViewModel.isLongStrip([6, 6]))
    }
}

@Suite("Page previews")
struct PagePreviewTests {
    private func chapter(_ url: String, _ number: Float) -> ExtensionItem {
        ExtensionItem(url: url, name: url, number: number, dateUpload: 0, scanlator: nil, summary: nil, previewUrl: nil, filler: false, memo: nil)
    }

    @MainActor @Test func previewsComeFromTheFirstChapter() {
        #expect(PagePreviews.chapter(in: [chapter("c3", 3), chapter("c1", 1), chapter("c2", 2)])?.url == "c1")
        #expect(PagePreviews.chapter(in: [chapter("new", -1), chapter("old", -1)])?.url == "old")
        #expect(PagePreviews.chapter(in: []) == nil)
    }
}

@Suite("Volume buttons in the reader")
struct VolumeButtonTests {
    @Test func downTurnsForwardAndUpTurnsBack() {
        #expect(VolumeButtonWatcher.isForward(from: 0.5, to: 0.4375))
        #expect(!VolumeButtonWatcher.isForward(from: 0.5, to: 0.5625))
    }

    @Test func theVolumeStaysOffTheEnds() {
        #expect(VolumeButtonWatcher.usable(0) == 0.0625)
        #expect(VolumeButtonWatcher.usable(1) == 0.9375)
        #expect(VolumeButtonWatcher.usable(0.5) == 0.5)
    }
}

@Suite("Links pasted into Search")
struct SourceLinkTests {
    @Test func onlyAWebAddressIsALink() {
        #expect(SourceLinks.link(" https://example.org/manga/one-piece ") != nil)
        #expect(SourceLinks.link("one piece") == nil)
        #expect(SourceLinks.link("ftp://example.org/x") == nil)
        #expect(SourceLinks.link("https://example.org/a b") == nil)
    }

    @Test func aLinkMatchesItsSiteAndItsParts() throws {
        let link = try #require(URL(string: "https://m.example.org/manga/1?lang=en#top"))
        #expect(SourceLinks.matches(link, base: "https://www.example.org"))
        #expect(SourceLinks.matches(link, base: "https://example.org/"))
        #expect(!SourceLinks.matches(link, base: "https://example.com"))
        #expect(!SourceLinks.matches(link, base: nil))
        #expect(SourceLinks.path(link) == "/manga/1?lang=en")
        #expect(SourceLinks.path(try #require(URL(string: "https://example.org/"))) == nil)
    }
}
