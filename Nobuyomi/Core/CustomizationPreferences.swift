import Foundation
import Observation
import SwiftUI

/// The app's accent color, picked in Settings > Appearance.
nonisolated enum AppAccent: String, CaseIterable, Sendable, Identifiable {
    /// Sumi's seal red, the default.
    case seal
    case mint
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case teal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .seal: String(localized: "Seal")
        case .mint: String(localized: "Mint")
        case .blue: String(localized: "Blue")
        case .indigo: String(localized: "Indigo")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .teal: String(localized: "Teal")
        }
    }

    var color: Color {
        switch self {
        case .seal: Color("SumiSeal")
        case .mint: Color("AccentColor")
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .teal: .teal
        }
    }

    /// Text and icons on an accent fill. The seal and the mint have their own; white reads on the others.
    var foreground: Color {
        switch self {
        case .seal: Color("SumiOnSeal")
        case .mint: Color("AccentForeground")
        default: .white
        }
    }
}

/// How a source's titles show while browsing it.
nonisolated enum SourceLayout: String, CaseIterable, Sendable, Identifiable {
    /// Covers with their titles over them, about three to a row on a phone.
    case comfortable
    /// Smaller covers, more to a row.
    case compact
    /// One title to a row, with a small cover and its description.
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .comfortable: String(localized: "Grid")
        case .compact: String(localized: "Compact Grid")
        case .list: String(localized: "List")
        }
    }

    var systemImage: String {
        switch self {
        case .comfortable: "square.grid.2x2"
        case .compact: "square.grid.3x3"
        case .list: "list.bullet"
        }
    }
}

/// What a double tap does in the swipe feed.
nonisolated enum FeedDoubleTap: String, CaseIterable, Sendable, Identifiable {
    case fillScreen
    case skipAhead

    var id: String { rawValue }
}

/// A set of player settings that can be put on at once.
nonisolated struct PlayerPreset: Codable, Sendable, Hashable, Identifiable {
    var id: String { name }
    var name: String
    var playsNext: Bool
    var forcesLandscape: Bool
    var showsSkipIntro: Bool
    var skipsIntroAutomatically: Bool
    var swipesBrightnessAndVolume: Bool
    var swipesToSeek: Bool
    var holdRate: Double
    var doubleTapLength: Int

    /// The presets every copy of the app has.
    static let builtIn: [PlayerPreset] = [
        PlayerPreset(
            name: String(localized: "Standard"), playsNext: true, forcesLandscape: false, showsSkipIntro: true,
            skipsIntroAutomatically: false, swipesBrightnessAndVolume: true, swipesToSeek: true, holdRate: 2, doubleTapLength: 10
        ),
        PlayerPreset(
            name: String(localized: "Binge"), playsNext: true, forcesLandscape: true, showsSkipIntro: true,
            skipsIntroAutomatically: true, swipesBrightnessAndVolume: true, swipesToSeek: true, holdRate: 2, doubleTapLength: 10
        ),
        PlayerPreset(
            name: String(localized: "Short Clips"), playsNext: true, forcesLandscape: false, showsSkipIntro: false,
            skipsIntroAutomatically: false, swipesBrightnessAndVolume: false, swipesToSeek: true, holdRate: 1.5, doubleTapLength: 5
        ),
        PlayerPreset(
            name: String(localized: "Fewer Gestures"), playsNext: false, forcesLandscape: false, showsSkipIntro: true,
            skipsIntroAutomatically: false, swipesBrightnessAndVolume: false, swipesToSeek: false, holdRate: 1, doubleTapLength: 10
        )
    ]
}

/// A reading setup for a kind of comic, put on in Settings.
nonisolated enum ReaderPreset: String, CaseIterable, Sendable, Identifiable {
    case manga
    case webtoon
    case comics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manga: String(localized: "Manga")
        case .webtoon: String(localized: "Webtoons")
        case .comics: String(localized: "Western Comics")
        }
    }

    var detail: String {
        switch self {
        case .manga: String(localized: "Right to left, with manhwa and manhua as long strips.")
        case .webtoon: String(localized: "Every series as one long strip.")
        case .comics: String(localized: "Left to right pages.")
        }
    }

    var readingMode: DefaultReadingMode {
        switch self {
        case .manga: .rightToLeft
        case .webtoon: .webtoon
        case .comics: .leftToRight
        }
    }

    var opensLongStripsAsWebtoon: Bool { self != .comics }
}

/// Settings that change how the app looks and feels: the accent color, each source's layout, the
/// feed's gestures and saved player presets.
@Observable
final class CustomizationPreferences {
    static let shared = CustomizationPreferences()

    var accent: AppAccent {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }
    /// What double-tapping the swipe feed does.
    var feedDoubleTap: FeedDoubleTap {
        didSet { defaults.set(feedDoubleTap.rawValue, forKey: Keys.feedDoubleTap) }
    }
    /// The layout a source opens in when none was picked for it.
    var defaultSourceLayout: SourceLayout {
        didSet { defaults.set(defaultSourceLayout.rawValue, forKey: Keys.defaultLayout) }
    }
    /// Presets saved from the player settings, newest last.
    private(set) var savedPresets: [PlayerPreset] {
        didSet {
            if let data = try? JSONEncoder().encode(savedPresets) { defaults.set(data, forKey: Keys.presets) }
        }
    }
    private var sourceLayouts: [String: String] {
        didSet { defaults.set(sourceLayouts, forKey: Keys.layouts) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let accent = "nobu_accent_color"
        static let feedDoubleTap = "nobu_feed_double_tap"
        static let defaultLayout = "nobu_default_source_layout"
        static let layouts = "nobu_source_layouts"
        static let presets = "nobu_player_presets"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        accent = defaults.string(forKey: Keys.accent).flatMap(AppAccent.init(rawValue:)) ?? .seal
        feedDoubleTap = defaults.string(forKey: Keys.feedDoubleTap).flatMap(FeedDoubleTap.init(rawValue:)) ?? .fillScreen
        defaultSourceLayout = defaults.string(forKey: Keys.defaultLayout).flatMap(SourceLayout.init(rawValue:)) ?? .comfortable
        sourceLayouts = defaults.dictionary(forKey: Keys.layouts) as? [String: String] ?? [:]
        savedPresets = defaults.data(forKey: Keys.presets).flatMap { try? JSONDecoder().decode([PlayerPreset].self, from: $0) } ?? []
    }

    // MARK: Layouts

    func layout(for source: ExtensionSource) -> SourceLayout {
        sourceLayouts[source.id].flatMap(SourceLayout.init(rawValue:)) ?? defaultSourceLayout
    }

    func setLayout(_ layout: SourceLayout, for source: ExtensionSource) {
        sourceLayouts[source.id] = layout.rawValue
    }

    /// Sources go back to the default layout.
    func resetLayouts() {
        sourceLayouts = [:]
    }

    var customizedSourceCount: Int { sourceLayouts.count }

    // MARK: Presets

    /// The player settings as they are now, under `name`.
    func currentPreset(named name: String, from player: PlaybackPreferences) -> PlayerPreset {
        PlayerPreset(
            name: name,
            playsNext: player.playsNext,
            forcesLandscape: player.forcesLandscape,
            showsSkipIntro: player.showsSkipIntro,
            skipsIntroAutomatically: player.skipsIntroAutomatically,
            swipesBrightnessAndVolume: player.swipesBrightnessAndVolume,
            swipesToSeek: player.swipesToSeek,
            holdRate: player.holdRate,
            doubleTapLength: player.doubleTapLength
        )
    }

    /// Saves the player settings as a preset, replacing one with the same name.
    func savePreset(named name: String, from player: PlaybackPreferences) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = currentPreset(named: trimmed, from: player)
        if let index = savedPresets.firstIndex(where: { $0.name == trimmed }) {
            savedPresets[index] = preset
        } else {
            savedPresets.append(preset)
        }
    }

    func deletePresets(at offsets: IndexSet) {
        savedPresets.remove(atOffsets: offsets)
    }

    func apply(_ preset: PlayerPreset, to player: PlaybackPreferences) {
        player.playsNext = preset.playsNext
        player.forcesLandscape = preset.forcesLandscape
        player.showsSkipIntro = preset.showsSkipIntro
        player.skipsIntroAutomatically = preset.skipsIntroAutomatically
        player.swipesBrightnessAndVolume = preset.swipesBrightnessAndVolume
        player.swipesToSeek = preset.swipesToSeek
        player.holdRate = preset.holdRate
        player.doubleTapLength = preset.doubleTapLength
    }

    /// Whether the player settings are exactly the preset's.
    func matches(_ preset: PlayerPreset, _ player: PlaybackPreferences) -> Bool {
        currentPreset(named: preset.name, from: player) == preset
    }

    func apply(_ preset: ReaderPreset, to player: PlaybackPreferences) {
        player.readingMode = preset.readingMode
        player.opensLongStripsAsWebtoon = preset.opensLongStripsAsWebtoon
    }
}

extension Color {
    /// The accent color picked in Settings > Appearance.
    static var nobuAccent: Color { CustomizationPreferences.shared.accent.color }
    /// Text and icons drawn on an accent fill: white on most accents, and on the deep light-mode
    /// mint, black on the pastel dark-mode mint.
    static var nobuOnAccent: Color { CustomizationPreferences.shared.accent.foreground }
}
