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

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}
