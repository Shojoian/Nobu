import XCTest
@testable import Nobuyomi

final class ReaderControlsTests: XCTestCase {
    @MainActor
    func testPageSliderIsAnOptionThatIsOffByDefault() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ReaderControlsTests.slider"))
        defaults.removePersistentDomain(forName: "ReaderControlsTests.slider")
        XCTAssertFalse(ReaderPreferences(defaults: defaults).usesPageSlider)
        ReaderPreferences(defaults: defaults).usesPageSlider = true
        XCTAssertTrue(ReaderPreferences(defaults: defaults).usesPageSlider)
        defaults.removePersistentDomain(forName: "ReaderControlsTests.slider")
    }

    func testMangaFooterOffersTheSlider() throws {
        let reader = try source("Nobuyomi/Views/Reader/ReaderView.swift")
        XCTAssertTrue(reader.contains("ReaderPageSlider("))
        XCTAssertTrue(reader.contains("viewModel.goToPage($0)"))
    }

    /// Interactive glass around the novel reader's bar took the taps meant for its buttons.
    func testNovelReaderButtonsTakeTaps() throws {
        let novel = try source("Nobuyomi/Views/Reader/NovelReaderView.swift")
        XCTAssertTrue(novel.contains(".nobuGlass(in: Capsule(), interactive: false)"))
        XCTAssertFalse(novel.contains(".nobuGlass(in: Capsule())\n"))
        let reader = try source("Nobuyomi/Views/Reader/ReaderView.swift")
        XCTAssertTrue(reader.contains(".nobuGlass(in: Circle(), interactive: false)"))
    }

    /// The add repository field and its button used to look alike.
    func testAddRepositoryFieldStandsOutFromItsButton() throws {
        let browse = try source("Nobuyomi/Views/Extensions/ExtensionReposView.swift")
        XCTAssertTrue(browse.contains("Paste the repository's address"))
        XCTAssertTrue(browse.contains("PasteButton(payloadType: String.self)"))
        XCTAssertTrue(browse.contains("Label(\"Add Repository\", systemImage: \"plus\")"))
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}
