import XCTest
@testable import Nobuyomi

@MainActor
final class EpisodeSwipeTests: XCTestCase {
    func testALongSwipeUpPlaysTheNextEpisode() {
        XCTAssertEqual(EpisodeSwipe.direction(moved: 0.3, speed: 0.2), .next)
    }

    func testALongSwipeDownPlaysTheOneBefore() {
        XCTAssertEqual(EpisodeSwipe.direction(moved: -0.3, speed: -0.2), .previous)
    }

    func testAQuickFlickCounts() {
        XCTAssertEqual(EpisodeSwipe.direction(moved: 0.12, speed: 2), .next)
        XCTAssertEqual(EpisodeSwipe.direction(moved: -0.12, speed: -2), .previous)
    }

    func testASmallOrSlowSwipeDoesNothing() {
        XCTAssertNil(EpisodeSwipe.direction(moved: 0.05, speed: 3))
        XCTAssertNil(EpisodeSwipe.direction(moved: 0.15, speed: 0.4))
    }

    func testAFlickThatTurnsBackDoesNothing() {
        XCTAssertNil(EpisodeSwipe.direction(moved: 0.15, speed: -2))
    }

    func testTheQueueFindsTheEpisodeBefore() {
        let queue = PlayerQueue(order: ["one", "two", "three"]) { _ in nil }
        XCTAssertEqual(queue.previous(before: "two"), "one")
        XCTAssertNil(queue.previous(before: "one"))
        XCTAssertNil(queue.previous(before: "missing"))
        XCTAssertEqual(queue.next(after: "two"), "three")
    }

    func testEpisodeSwipesAreOnUnlessTurnedOff() {
        let suite = "EpisodeSwipeTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(PlaybackPreferences(defaults: defaults).swipesBetweenEpisodes)
        PlaybackPreferences(defaults: defaults).swipesBetweenEpisodes = false
        XCTAssertFalse(PlaybackPreferences(defaults: defaults).swipesBetweenEpisodes)
    }
}
