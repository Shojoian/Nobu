import XCTest
@testable import Nobuyomi

/// The tab layout: Updates has a tab of its own, iPad gets the sidebar, and wide screens are sized by
/// their window, not the device's screen, so they fit Split View.
@MainActor
final class MainTabLayoutTests: XCTestCase {
    func testUpdatesAndHistoryEachHaveTheirOwnTab() throws {
        let tabs = try source("Nobuyomi/Views/MainTabView.swift")

        XCTAssertTrue(AppRootTab.allCases.contains(.updates))
        XCTAssertTrue(tabs.contains("value: AppRootTab.updates"))
        XCTAssertTrue(tabs.contains(".tag(AppRootTab.updates)"))
        XCTAssertTrue(tabs.contains("fixedPage: .updates"))
        XCTAssertTrue(tabs.contains("fixedPage: .history"))
        XCTAssertTrue(tabs.contains(".tabViewStyle(.sidebarAdaptable)"))
    }

    func testRouterStillSelectsEveryTab() {
        let router = AppRouter()
        for tab in AppRootTab.allCases {
            router.selectedTab = tab
            XCTAssertEqual(router.selectedTab, tab)
        }
        router.showDiscover()
        XCTAssertEqual(router.selectedTab, .discover)
    }

    func testWideScreensAreSizedByTheirWindow() throws {
        for path in [
            "Nobuyomi/Views/Shared/SharedHeroHeader.swift",
            "Nobuyomi/Views/Discover/DiscoverDetailView.swift"
        ] {
            let file = try source(path)
            XCTAssertFalse(file.contains("UIScreen.main.bounds.width"), path)
            XCTAssertTrue(file.contains(".containerRelativeFrame(.horizontal)"), path)
        }
    }

    func testHeaderButtonsAreAtLeastFortyFourPoints() throws {
        let style = try source("Nobuyomi/Views/Shared/NobuStyle.swift")

        XCTAssertTrue(style.contains("minWidth: 44, minHeight: 44"))
        XCTAssertFalse(style.contains(".frame(width: 40, height: 40)"))
        XCTAssertTrue(style.contains("func nobuGlass"))
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}
