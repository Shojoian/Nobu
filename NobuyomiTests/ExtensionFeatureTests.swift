import Foundation
import Testing
import UIKit
@testable import Nobuyomi

@MainActor
struct ExtensionFeatureTests {
    private func item(_ number: Float, group: String? = nil, date: Int64 = 0, url: String? = nil) -> ExtensionItem {
        ExtensionItem(
            url: url ?? "/\(number)-\(group ?? "")", name: "Chapter \(number)", number: number, dateUpload: date,
            scanlator: group, summary: nil, previewUrl: nil, filler: false, memo: nil
        )
    }

    private func entry(_ title: String, status: Int = 1) -> ExtensionEntry {
        ExtensionEntry(
            url: "/" + title, title: title, thumbnailUrl: nil, author: nil, artist: nil, description: nil, genres: [],
            status: status, initialized: true, memo: nil
        )
    }

    // MARK: - Chapters

    @Test func gapsAreCounted() {
        #expect(ChapterGaps.missing(in: [1, 2, 2.5, 5, 6]) == 2)
        #expect(ChapterGaps.missing(in: [1, 2, 3]) == 0)
        #expect(ChapterGaps.missing(in: [-1, -1]) == 0)
        // Numbered by year: nothing to say.
        #expect(ChapterGaps.missing(in: [1, 2, 2024]) == 0)
        #expect(ChapterGaps.between(3, 6) == 2)
        #expect(ChapterGaps.between(3, 3.5) == 0)
        #expect(ChapterGaps.between(nil, 6) == 0)
    }

    @Test func forecastFollowsTheUsualGap() throws {
        let day: Int64 = 86_400_000
        let now = Date(timeIntervalSince1970: TimeInterval(1_000 * 86_400 + 100))
        let weekly = [970, 977, 984, 991, 998].map { item(Float($0), date: Int64($0) * day) }
        let next = try #require(ReleaseForecast.next(weekly, now: now))
        #expect(Int(next.timeIntervalSince1970 / 86_400) == 1_005)
        // Stopped long ago, or too few to tell.
        #expect(ReleaseForecast.next(weekly, now: Date(timeIntervalSince1970: TimeInterval(1_400 * 86_400))) == nil)
        #expect(ReleaseForecast.next(Array(weekly.prefix(2)), now: now) == nil)
    }

    @Test func readerListKeepsTheOpenedGroupsUploads() {
        let preferences = ReaderPreferences.shared
        let before = (preferences.skipsRead, preferences.skipsDuplicates)
        defer { (preferences.skipsRead, preferences.skipsDuplicates) = before }
        let list = [item(1, group: "A"), item(1, group: "B"), item(2, group: "A"), item(2, group: "B"), item(3, group: "A")]

        preferences.skipsRead = false
        preferences.skipsDuplicates = true
        let opened = list[1]
        let kept = ReaderChapterList.chapters(list, opening: opened, filter: ItemFilter(), isRead: { _ in false })
        #expect(kept.map(\.url) == ["/1.0-B", "/2.0-B", "/3.0-A"])

        preferences.skipsDuplicates = false
        preferences.skipsRead = true
        let unread = ReaderChapterList.chapters(list, opening: opened, filter: ItemFilter(), isRead: { $0.number < 3 })
        #expect(unread.map(\.url) == ["/1.0-B", "/3.0-A"])
    }

    // MARK: - Library

    @Test func updateRulesPickCategories() throws {
        let name = "LibraryUpdateRules-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let rules = LibraryUpdateRules(defaults: defaults)
        var title = SavedTitle(source: LocalLibrary.manga, entry: entry("A"), dateAdded: Date())
        #expect(rules.admits(title))

        rules.set(.only, "weekly")
        #expect(!rules.admits(title))
        title.categories = ["weekly"]
        #expect(rules.admits(title))
        title.categories = ["weekly", "dropped"]
        rules.set(.never, "dropped")
        #expect(!rules.admits(title))
        #expect(LibraryUpdateRules(defaults: defaults).choice("dropped") == .never)

        rules.set(.normal, "dropped")
        rules.skipsUnread = true
        title.unreadCount = 3
        #expect(!rules.admits(title))
    }

    @Test func savedTitlesFromOlderVersionsStillLoad() throws {
        let old = """
        {"source":{"id":"1","name":"S","lang":"en","kind":"MANGA","packageName":"p","supportsLatest":true},
         "entry":{"url":"/a","title":"A","genres":[],"status":1,"initialized":true},"dateAdded":0}
        """
        let title = try JSONDecoder().decode(SavedTitle.self, from: Data(old.utf8))
        #expect(title.notes == nil)
        #expect(title.pinned == nil)
        #expect(!title.source.isNovel)
        #expect(title.entry.hasSeasons == nil)
    }

    // MARK: - Text

    @Test func htmlBecomesParagraphs() {
        let html = "<head><title>x</title></head><p>One&nbsp;&amp; two</p><script>bad()</script><p>Three<br/>four &#8212; &#x2019;</p>"
        #expect(HTMLText.plain(html) == "One\u{00A0}& two\n\nThree\nfour — ’")
    }

    @Test func aniListMarkupIsReadable() {
        let text = AniListDiscussions.plain("# Title\nSee img220(https://x.invalid/a.png) <b>bold</b> &quot;q&quot; ~!hidden!~ end")
        #expect(!text.contains("img220"))
        #expect(!text.contains("<b>"))
        let parts = AniListDiscussions.parts(text)
        #expect(parts.map(\.isSpoiler) == [false, true, false])
        #expect(parts[1].text == "hidden")
    }

    @Test func versionsCompareByNumber() {
        #expect(AppUpdateCheck.isNewer("0.10.0", than: "0.9.1"))
        #expect(AppUpdateCheck.isNewer("1.0", than: "0.99.99"))
        #expect(!AppUpdateCheck.isNewer("0.6.0", than: "0.6.0"))
        #expect(!AppUpdateCheck.isNewer("0.5.9", than: "0.6"))
    }

    // MARK: - Reader

    @Test func tapLayouts() {
        let right = CGPoint(x: 0.9, y: 0.5)
        let left = CGPoint(x: 0.1, y: 0.5)
        let middle = CGPoint(x: 0.5, y: 0.5)
        #expect(ReaderTapLayout.sides.action(at: right, isRightToLeft: false) == .forward)
        #expect(ReaderTapLayout.sides.action(at: right, isRightToLeft: true) == .back)
        #expect(ReaderTapLayout.edges.action(at: left, isRightToLeft: true) == .forward)
        #expect(ReaderTapLayout.lShape.action(at: CGPoint(x: 0.5, y: 0.9), isRightToLeft: false) == .forward)
        #expect(ReaderTapLayout.kindle.action(at: CGPoint(x: 0.9, y: 0.1), isRightToLeft: false) == .menu)
        for layout in ReaderTapLayout.allCases where layout != .kindle {
            #expect(layout.action(at: middle, isRightToLeft: false) == .menu)
        }
    }

    @Test func widePagesSplitInReadingOrder() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 20, y: 0, width: 20, height: 20))
        }
        let stacked = ReaderImageProcessing.stacked(wide, rightFirst: true)
        #expect(stacked.size == CGSize(width: 20, height: 40))
        let top = try #require(color(of: stacked, x: 10, y: 5))
        #expect(top.blue > 200 && top.red < 60)
        let tall = ReaderImageProcessing.stacked(stacked, rightFirst: true)
        #expect(tall.size == stacked.size)
    }

    private func color(of image: UIImage, x: Int, y: Int) -> (red: Int, blue: Int)? {
        guard let source = image.cgImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(source, in: CGRect(x: -x, y: y - source.height + 1, width: source.width, height: source.height))
        return (Int(pixel[0]), Int(pixel[2]))
    }
}
