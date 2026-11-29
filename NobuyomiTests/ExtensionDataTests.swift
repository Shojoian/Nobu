import Foundation
import SourceKit
import Testing
import UIKit
@testable import Nobuyomi

@MainActor
struct ExtensionDataTests {
    private func entry(
        title: String = "Title", cover: String? = "https://example.com/a.jpg", author: String? = "Author",
        genres: [String] = ["Drama"], status: Int = 1, memo: String? = nil
    ) -> ExtensionEntry {
        ExtensionEntry(
            url: "/a", title: title, thumbnailUrl: cover, author: author, artist: nil, description: "About",
            genres: genres, status: status, initialized: false, memo: memo
        )
    }

    private func item(_ url: String, number: Float = 1, scanlator: String? = nil, filler: Bool = false) -> ExtensionItem {
        ExtensionItem(
            url: url, name: url, number: number, dateUpload: 0, scanlator: scanlator, summary: nil, previewUrl: nil,
            filler: filler, memo: nil
        )
    }

    @Test("Details that leave out the cover don't erase it")
    func detailsKeepTheCover() {
        let details = ExtensionEntry(
            url: "/a", title: "", thumbnailUrl: nil, author: "", artist: "Artist", description: nil, genres: [], status: 0,
            initialized: true, memo: "{}"
        )
        let filled = entry().filled(with: details)
        #expect(filled.thumbnailUrl == "https://example.com/a.jpg")
        #expect(filled.title == "Title")
        #expect(filled.author == "Author")
        #expect(filled.artist == "Artist")
        #expect(filled.description == "About")
        #expect(filled.genres == ["Drama"])
        #expect(filled.status == 1)
        #expect(filled.initialized)
        #expect(filled.memo == "{}")
    }

    @Test("Details replace what they have")
    func detailsReplace() {
        let filled = entry().filled(with: entry(title: "New", cover: "https://example.com/b.jpg", genres: ["Action"], status: 2))
        #expect(filled.title == "New")
        #expect(filled.thumbnailUrl == "https://example.com/b.jpg")
        #expect(filled.genres == ["Action"])
        #expect(filled.status == 2)
    }

    @Test("A filter saved by an earlier version still loads")
    func oldFilterLoads() throws {
        let old = Data(#"{"hiddenGroups":["Group A"],"hidesFiller":true}"#.utf8)
        let filter = try JSONDecoder().decode(ItemFilter.self, from: old)
        #expect(filter.hiddenGroups == ["Group A"])
        #expect(filter.hidesFiller)
        #expect(filter.unread == nil)
        #expect(!filter.admitsGroup(item("1", scanlator: "Group A")))
        #expect(!filter.admitsGroup(item("1", filler: true)))
        #expect(filter.admitsGroup(item("1", scanlator: "Group B")))
    }

    @Test("Filters show only matching chapters, or only the others")
    func filtersMatch() {
        var filter = ItemFilter()
        #expect(filter.admits(item("1"), isRead: true, isDownloaded: false, isBookmarked: false))
        filter.unread = .only
        #expect(!filter.admits(item("1"), isRead: true, isDownloaded: false, isBookmarked: false))
        #expect(filter.admits(item("1"), isRead: false, isDownloaded: false, isBookmarked: false))
        filter.unread = .exclude
        filter.downloaded = .only
        #expect(filter.admits(item("1"), isRead: true, isDownloaded: true, isBookmarked: false))
        #expect(!filter.admits(item("1"), isRead: true, isDownloaded: false, isBookmarked: false))
        #expect(filter.isActive)
    }

    @Test("A Library saved by an earlier version still loads")
    func oldLibraryLoads() throws {
        let old = Data("""
        [{"source":{"id":"1","name":"Source","lang":"en","kind":"MANGA","packageName":"p","supportsLatest":true},
          "entry":{"url":"/a","title":"Title","genres":[],"status":0,"initialized":true},
          "dateAdded":0,"unreadCount":3}]
        """.utf8)
        let titles = try JSONDecoder().decode([SavedTitle].self, from: old)
        #expect(titles.count == 1)
        #expect(titles[0].source.headers == nil)
        #expect(titles[0].categories == nil)
        #expect(titles[0].unreadCount == 3)
    }

    // MARK: - Backups

    @Test("Backup preferences keep their types")
    func preferenceValues() throws {
        let values: [String: ExtensionBackup.PreferenceValue] = [
            "a": .bool(true), "b": .number(12), "c": .text("x"), "d": .list(["1", "2"])
        ]
        let decoded = try JSONDecoder().decode(
            [String: ExtensionBackup.PreferenceValue].self, from: JSONEncoder().encode(values)
        )
        if case .bool(true)? = decoded["a"] {} else { Issue.record("not a switch") }
        if case .number(12)? = decoded["b"] {} else { Issue.record("not a number") }
        if case .text("x")? = decoded["c"] {} else { Issue.record("not text") }
        if case .list(["1", "2"])? = decoded["d"] {} else { Issue.record("not a list") }
    }

    @Test("A backup reads back as it was written")
    func backupRoundTrip() throws {
        let source = ExtensionSource(
            id: "1", name: "Source", lang: "en", kind: .anime, packageName: "p", supportsLatest: false, baseUrl: nil, headers: nil
        )
        var backup = ExtensionBackup()
        backup.titles = [SavedTitle(source: source, entry: entry(), dateAdded: Date(timeIntervalSince1970: 1_000))]
        backup.bookmarks = ["1|/a": ["/a/1"]]
        backup.progress = [ExportedReadProgress(pluginId: "nobuext.1", mediaId: "/a", kind: .anime, keys: ["/a/1"], numbers: [1])]
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(ExtensionBackup.self, from: ExtensionBackups.data(backup))
        #expect(decoded.titles == backup.titles)
        #expect(decoded.bookmarks == backup.bookmarks)
        #expect(decoded.progress.first?.keys == ["/a/1"])
        #expect(decoded.version == ExtensionBackup.currentVersion)
    }

    /// Protobuf, written by hand.
    private struct Proto {
        var data = Data()

        private mutating func varint(_ value: UInt64) {
            var rest = value
            repeat {
                let byte = UInt8(rest & 0x7f)
                rest >>= 7
                data.append(rest == 0 ? byte : byte | 0x80)
            } while rest != 0
        }

        func number(_ field: Int, _ value: Int64) -> Proto {
            var copy = self
            copy.varint(UInt64(field << 3))
            copy.varint(UInt64(bitPattern: value))
            return copy
        }

        func bytes(_ field: Int, _ value: Data) -> Proto {
            var copy = self
            copy.varint(UInt64(field << 3 | 2))
            copy.varint(UInt64(value.count))
            copy.data.append(value)
            return copy
        }

        func text(_ field: Int, _ value: String) -> Proto { bytes(field, Data(value.utf8)) }

        func float(_ field: Int, _ value: Float) -> Proto {
            var copy = self
            copy.varint(UInt64(field << 3 | 5))
            for shift in stride(from: 0, to: 32, by: 8) { copy.data.append(UInt8(truncatingIfNeeded: value.bitPattern >> UInt32(shift))) }
            return copy
        }
    }

    /// Gzip with one stored block.
    private func gzip(_ data: Data) -> Data {
        var result = Data([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 3])
        let length = UInt16(data.count)
        result.append(1)
        result.append(UInt8(length & 0xff))
        result.append(UInt8(length >> 8))
        result.append(UInt8(~length & 0xff))
        result.append(UInt8(~length >> 8))
        result.append(data)
        result.append(Data(count: 8))
        return result
    }

    @Test("A Mihon backup becomes titles, categories, marks, history and tracker links")
    func mihonBackup() throws {
        let read = Proto().text(1, "/c/1").text(2, "Chapter 1").number(4, 1).number(5, 1).float(9, 1)
        let started = Proto().text(1, "/c/2").text(2, "Chapter 2").number(6, 7).float(9, 2)
        let manga = Proto()
            .number(1, -5_000_000_000)
            .text(2, "/m")
            .text(3, "Some Manga")
            .text(9, "https://example.com/cover.jpg")
            .number(13, 1_700_000_000_000)
            .bytes(16, read.data)
            .bytes(16, started.data)
            .number(17, 3)
            .bytes(18, Proto().number(1, 2).number(100, 777).data)
            .bytes(104, Proto().text(1, "/c/1").number(2, 1_700_000_100_000).data)
        let backup = Proto()
            .bytes(1, manga.data)
            .bytes(2, Proto().text(1, "Favorites").number(2, 3).data)
            .bytes(101, Proto().text(1, "My Source").number(2, -5_000_000_000).data)

        let result = try #require(try MihonBackup.read(gzip(backup.data)))
        let title = try #require(result.backup.titles.first)
        #expect(title.entry.title == "Some Manga")
        #expect(title.entry.thumbnailUrl == "https://example.com/cover.jpg")
        #expect(title.source.id == "-5000000000")
        #expect(title.source.name == "My Source")
        #expect(title.unreadCount == 1)
        #expect(result.backup.categories.map(\.name) == ["Favorites"])
        #expect(title.categories == result.backup.categories.map(\.id))
        let progress = try #require(result.backup.progress.first)
        #expect(progress.keys == ["/c/1"])
        #expect(progress.lastKey == "/c/2")
        #expect(progress.position == 7)
        #expect(result.backup.bookmarks[title.id] == ["/c/1"])
        #expect(result.backup.history.first?.item.name == "Chapter 1")
        #expect(result.backup.trackerLinks.first?.provider == "anilist")
        #expect(result.backup.trackerLinks.first?.remoteId == "777")
    }

    @Test("Files that aren't Mihon backups are left alone")
    func notAMihonBackup() throws {
        #expect(try MihonBackup.read(Data("{}".utf8)) == nil)
        #expect(try MihonBackup.read(gzip(Data("hello".utf8))) == nil)
    }

    // MARK: - Reader

    @Test("Cropping removes white borders and keeps the page")
    func cropping() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
            UIColor.darkGray.setFill()
            context.fill(CGRect(x: 40, y: 60, width: 320, height: 480))
        }
        let cropped = ReaderImageProcessing.cropped(image)
        #expect(abs(cropped.size.width - 320) < 12)
        #expect(abs(cropped.size.height - 480) < 12)

        let plain = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600), format: format).image { context in
            UIColor.darkGray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
        }
        #expect(ReaderImageProcessing.cropped(plain).size == plain.size)
    }
}
