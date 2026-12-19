import XCTest
@testable import Nobuyomi

@MainActor
final class CustomizationPreferencesTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "CustomizationPreferencesTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private let source = ExtensionSource(
        id: "test.source", name: "Test", lang: "en", kind: .anime, packageName: "test", supportsLatest: true, baseUrl: nil
    )

    func testAccentAndLayoutsAreKept() {
        let first = CustomizationPreferences(defaults: defaults)
        XCTAssertEqual(first.accent, .mint)
        XCTAssertEqual(first.layout(for: source), .comfortable)
        first.accent = .purple
        first.setLayout(.list, for: source)
        first.defaultSourceLayout = .compact

        let again = CustomizationPreferences(defaults: defaults)
        XCTAssertEqual(again.accent, .purple)
        XCTAssertEqual(again.layout(for: source), .list)
        XCTAssertEqual(again.customizedSourceCount, 1)
        again.resetLayouts()
        XCTAssertEqual(again.layout(for: source), .compact)
    }

    func testAPlayerPresetSetsTheSettingsItSaved() {
        let player = PlaybackPreferences(defaults: defaults)
        let customization = CustomizationPreferences(defaults: defaults)
        let clips = PlayerPreset.builtIn[2]
        customization.apply(clips, to: player)
        XCTAssertTrue(customization.matches(clips, player))
        XCTAssertEqual(player.doubleTapLength, clips.doubleTapLength)
        XCTAssertEqual(player.swipesBrightnessAndVolume, clips.swipesBrightnessAndVolume)

        player.holdRate = 3
        XCTAssertFalse(customization.matches(clips, player))
        customization.savePreset(named: "  Mine  ", from: player)
        customization.savePreset(named: "Mine", from: player)
        XCTAssertEqual(customization.savedPresets.map(\.name), ["Mine"])
        XCTAssertEqual(CustomizationPreferences(defaults: defaults).savedPresets.first?.holdRate, 3)
        customization.deletePresets(at: IndexSet(integer: 0))
        XCTAssertTrue(customization.savedPresets.isEmpty)
    }

    func testReaderPresetsSetTheReadingMode() {
        let player = PlaybackPreferences(defaults: defaults)
        let customization = CustomizationPreferences(defaults: defaults)
        customization.apply(.comics, to: player)
        XCTAssertEqual(player.readingMode, .leftToRight)
        XCTAssertFalse(player.opensLongStripsAsWebtoon)
        customization.apply(.webtoon, to: player)
        XCTAssertEqual(player.readingMode, .webtoon)
    }

    func testViewsUseThePickedAccent() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let app = try String(contentsOf: root.appendingPathComponent("Nobuyomi/NobuyomiApp.swift"), encoding: .utf8)
        XCTAssertTrue(app.contains(".tint(Color.nobuAccent)"))
        let views = root.appendingPathComponent("Nobuyomi/Views")
        let files = FileManager.default.enumerator(at: views, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" } ?? []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("accentColor"), file.lastPathComponent)
        }
    }
}
