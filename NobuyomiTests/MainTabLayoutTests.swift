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

    func testSourceSettingsHaveAVisibleGearButton() throws {
        let list = try source("Nobuyomi/Views/Extensions/ExtensionsView.swift")
        let page = try source("Nobuyomi/Views/Extensions/ExtensionSourceView.swift")
        let row = try XCTUnwrap(list.range(of: "private func sourceRow"))

        XCTAssertTrue(list[row.upperBound...].contains("settingsSource = source"))
        XCTAssertTrue(list[row.upperBound...].contains("Image(systemName: \"gearshape\")"))
        let toolbar = try XCTUnwrap(page.range(of: "ToolbarItemGroup(placement: .topBarTrailing)"))
        let menu = try XCTUnwrap(page.range(of: "Menu {", range: toolbar.upperBound..<page.endIndex))
        XCTAssertTrue(page[toolbar.upperBound..<menu.lowerBound].contains("showingSettings = true"))
    }

    func testReaderAndPlayerControlsAreGlassAndFortyFourPoints() throws {
        for path in [
            "Nobuyomi/Views/Reader/ReaderView.swift",
            "Nobuyomi/Views/Reader/NovelReaderView.swift",
            "Nobuyomi/Views/Reader/ReaderRouteView.swift",
            "Nobuyomi/Views/Reader/VideoPlayerView.swift",
            "Nobuyomi/Views/Reader/PlayerExtras.swift"
        ] {
            let file = try source(path)
            XCTAssertTrue(file.contains(".nobuGlass(in:"), path)
            XCTAssertFalse(file.contains(".background(.ultraThinMaterial"), path)
            XCTAssertFalse(file.contains(".frame(width: 36, height: 36)"), path)
            XCTAssertFalse(file.contains(".frame(width: 40, height: 40)"), path)
        }
    }

    func testMoreOpensStatisticsAndRepositories() throws {
        let more = try source("Nobuyomi/Views/Settings/SettingsView.swift")

        XCTAssertTrue(more.contains("NavigationLink(destination: StatisticsView())"))
        XCTAssertTrue(more.contains("ExtensionReposView()"))
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}
