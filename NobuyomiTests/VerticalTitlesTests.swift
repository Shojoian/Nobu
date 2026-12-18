import CoreGraphics
import XCTest
@testable import Nobuyomi

final class VerticalTitlesTests: XCTestCase {
    func testUprightVideosAreVertical() {
        XCTAssertTrue(VerticalTitles.isVertical(CGSize(width: 1080, height: 1920)))
        XCTAssertTrue(VerticalTitles.isVertical(CGSize(width: 720, height: 1280)))
    }

    func testWideAndSquareVideosAreNot() {
        XCTAssertFalse(VerticalTitles.isVertical(CGSize(width: 1920, height: 1080)))
        XCTAssertFalse(VerticalTitles.isVertical(CGSize(width: 1080, height: 1080)))
        XCTAssertFalse(VerticalTitles.isVertical(CGSize(width: 1000, height: 1100)))
        XCTAssertFalse(VerticalTitles.isVertical(.zero))
    }

    func testWideVideosAreWide() {
        XCTAssertTrue(VerticalTitles.isWide(CGSize(width: 1920, height: 1080)))
        XCTAssertFalse(VerticalTitles.isWide(CGSize(width: 1080, height: 1920)))
        XCTAssertFalse(VerticalTitles.isWide(CGSize(width: 1080, height: 1080)))
        XCTAssertFalse(VerticalTitles.isWide(.zero))
    }
}
