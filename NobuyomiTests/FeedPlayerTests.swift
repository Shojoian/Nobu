import XCTest
@testable import Nobuyomi

final class FeedPlayerTests: XCTestCase {
    func testFeedPagesVerticallyAndResumes() throws {
        let feed = try source("Nobuyomi/Views/Extensions/FeedPlayerView.swift")
        XCTAssertTrue(feed.contains(".scrollTargetBehavior(.paging)"))
        XCTAssertTrue(feed.contains(".scrollPosition(id: $current)"))
        // Opens where watching stopped, saves the position and marks episodes watched.
        XCTAssertTrue(feed.contains("lastReadChapter(for:"))
        XCTAssertTrue(feed.contains("savePosition(media:"))
        XCTAssertTrue(feed.contains("ExtensionReadState.setRead(true"))
        // Goes on to the next episode when the player setting says so.
        XCTAssertTrue(feed.contains("preferences.playsNext"))
    }

    func testAnyAnimeTitleCanOpenTheFeed() throws {
        let entry = try source("Nobuyomi/Views/Extensions/ExtensionEntryView.swift")
        XCTAssertTrue(entry.contains("FeedPlayerView("))
        XCTAssertTrue(entry.contains("if isAnime, !items.isEmpty {"))
        XCTAssertTrue(entry.contains("feedHandoff"))
    }

    func testFeedGetsTheNextEpisodesReady() {
        let episodes = (1...8).map { ExtensionItem.feedTestItem("ep\($0)") }
        let next = FeedPlayback.episodesToPreload(after: "ep2", count: 5, in: episodes).map(\.url)
        XCTAssertEqual(next, ["ep3", "ep4", "ep5", "ep6", "ep7"])
        XCTAssertEqual(FeedPlayback.episodesToPreload(after: "ep7", count: 5, in: episodes).map(\.url), ["ep8"])
        XCTAssertTrue(FeedPlayback.episodesToPreload(after: "ep2", count: 0, in: episodes).isEmpty)
        XCTAssertTrue(FeedPlayback.episodesToPreload(after: "missing", count: 5, in: episodes).isEmpty)
    }

    @MainActor
    func testFeedPreloadsFiveEpisodesByDefault() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "FeedPlayerTests.preload"))
        defaults.removePersistentDomain(forName: "FeedPlayerTests.preload")
        XCTAssertEqual(PlaybackPreferences(defaults: defaults).feedPreloadCount, 5)
        PlaybackPreferences(defaults: defaults).feedPreloadCount = 3
        XCTAssertEqual(PlaybackPreferences(defaults: defaults).feedPreloadCount, 3)
        defaults.removePersistentDomain(forName: "FeedPlayerTests.preload")
    }

    func testFeedProgressBarSeeks() throws {
        let feed = try source("Nobuyomi/Views/Extensions/FeedPlayerView.swift")
        XCTAssertTrue(feed.contains("FeedScrubber(playback: playback)"))
        XCTAssertTrue(feed.contains("playback.seek(toFraction:"))
        XCTAssertEqual(FeedScrubberTime.format(75), "1:15")
        XCTAssertEqual(FeedScrubberTime.format(3_725), "1:02:05")
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}

private extension ExtensionItem {
    static func feedTestItem(_ url: String) -> ExtensionItem {
        ExtensionItem(
            url: url, name: url, number: 0, dateUpload: 0, scanlator: nil, summary: nil,
            previewUrl: nil, filler: false, memo: nil
        )
    }
}
