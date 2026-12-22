import Foundation
import Nuke
import Testing
@testable import Nobuyomi

@Suite("Library speed and reader memory")
@MainActor
struct LibrarySpeedTests {
    private static let megabyte = 1024 * 1024

    private func entry(_ url: String, cover: String? = nil) -> ExtensionEntry {
        ExtensionEntry(
            url: url, title: url, thumbnailUrl: cover, author: nil, artist: nil, description: nil, genres: [],
            status: 1, initialized: true, memo: nil
        )
    }

    private func item(_ url: String, number: Float) -> ExtensionItem {
        ExtensionItem(
            url: url, name: url, number: number, dateUpload: 0, scanlator: nil, summary: nil, previewUrl: nil,
            filler: false, memo: nil
        )
    }

    private func download(title: String, chapter: Int) -> DownloadedItem {
        DownloadedItem(
            source: LocalLibrary.manga, entry: entry(title), item: item("\(title)/\(chapter)", number: Float(chapter)),
            files: [], subtitles: [], bytes: 1, date: Date(), timestamps: nil
        )
    }

    // MARK: - Image memory

    @Test func theImageMemoryBudgetIsATenthOfTheDeviceBetweenLimits() {
        let gigabyte: UInt64 = 1024 * 1024 * 1024
        #expect(PluginImagePipelineController.memoryBudget(physicalMemory: gigabyte) == 128 * Self.megabyte)
        #expect(PluginImagePipelineController.memoryBudget(physicalMemory: 3 * gigabyte) == Int(3 * gigabyte / 10))
        #expect(PluginImagePipelineController.memoryBudget(physicalMemory: 6 * gigabyte) == 384 * Self.megabyte)
        #expect(PluginImagePipelineController.memoryBudget(physicalMemory: 16 * gigabyte) == 384 * Self.megabyte)
    }

    @Test func theSourceCacheIsBoundedButTakesAWholeLongPage() {
        let cache = PluginImagePipelineController.makeSourceMemoryCache()
        #expect(cache.costLimit <= 384 * Self.megabyte)
        #expect(cache.costLimit >= 128 * Self.megabyte)
        #expect(cache.entryCostLimit == 1.0)
    }

    // MARK: - Downloads by title

    @Test func downloadsAreGroupedByTheirTitle() {
        var completed: [String: DownloadedItem] = [:]
        for title in ["/a", "/b"] {
            for chapter in 1...3 {
                let download = download(title: title, chapter: chapter)
                completed[download.id] = download
            }
        }
        let index = ExtensionDownloads.titleKeyIndex(completed)
        let keyA = ExtensionLibrary.key(LocalLibrary.manga, "/a")
        #expect(index.count == 2)
        #expect(Set(index[keyA] ?? []) == Set(completed.values.filter { $0.entry.url == "/a" }.map(\.id)))
        #expect(index[ExtensionLibrary.key(LocalLibrary.manga, "/c")] == nil)
    }

    /// Covers asked each title's download count by going through every download. Prints both ways' times for
    /// 400 titles with 15 downloads each, in the test log.
    @Test func countingThroughTheIndexMatchesGoingThroughEveryDownload() {
        var completed: [String: DownloadedItem] = [:]
        let titles = (0..<400).map { "/title-\($0)" }
        for title in titles {
            for chapter in 1...15 {
                let download = download(title: title, chapter: chapter)
                completed[download.id] = download
            }
        }
        let clock = ContinuousClock()
        var linear: [Int] = []
        let linearTime = clock.measure {
            linear = titles.map { url in
                completed.values.filter { $0.source.id == LocalLibrary.manga.id && $0.entry.url == url }.count
            }
        }
        var indexed: [Int] = []
        let indexedTime = clock.measure {
            let index = ExtensionDownloads.titleKeyIndex(completed)
            indexed = titles.map { index[ExtensionLibrary.key(LocalLibrary.manga, $0)]?.count ?? 0 }
        }
        print("Download counts for 400 titles, 6000 downloads: every download \(linearTime), index \(indexedTime)")
        #expect(indexed == linear)
        #expect(indexed.allSatisfy { $0 == 15 })
    }

    // MARK: - Library

    @Test func chosenCoversAreFoundByLibraryKey() {
        var plain = SavedTitle(source: LocalLibrary.manga, entry: entry("/plain"), dateAdded: Date())
        plain.customCover = nil
        var chosen = SavedTitle(source: LocalLibrary.manga, entry: entry("/chosen"), dateAdded: Date())
        chosen.customCover = "cover.jpg"
        let covers = ExtensionLibrary.customCovers(in: [plain, chosen])
        #expect(covers == [chosen.id: "cover.jpg"])
    }

    @Test func aRunOfSavesIsOneWriteOfTheLastValue() throws {
        let name = "kura-test-\(UUID().uuidString).json"
        let file = ExtensionDataFile.directory.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = DebouncedDataFile<[Int]>(name, delay: .seconds(60))
        writer.save([1])
        writer.save([1, 2])
        writer.save([1, 2, 3])
        #expect(writer.hasPendingWrite)
        ExtensionDataFile.waitForWrites()
        #expect(!FileManager.default.fileExists(atPath: file.path), "Nothing is written before the delay or a flush.")
        writer.flush()
        ExtensionDataFile.waitForWrites()
        #expect(!writer.hasPendingWrite)
        #expect(ExtensionDataFile.load([Int].self, from: name) == [1, 2, 3])
    }

    @Test func aSaveIsWrittenByItselfAfterTheDelay() async throws {
        let name = "kura-test-\(UUID().uuidString).json"
        let file = ExtensionDataFile.directory.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = DebouncedDataFile<[String]>(name, delay: .milliseconds(50))
        writer.save(["a"])
        for _ in 0..<100 where writer.hasPendingWrite {
            try await Task.sleep(for: .milliseconds(20))
        }
        ExtensionDataFile.waitForWrites()
        #expect(ExtensionDataFile.load([String].self, from: name) == ["a"])
    }
}
