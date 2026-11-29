import Foundation
import Observation
import SourceKit

/// How manga opens when neither the series nor the reader's own menu says otherwise.
nonisolated enum DefaultReadingMode: String, CaseIterable, Sendable {
    case rightToLeft
    case leftToRight
    case vertical
    case webtoon

    var viewer: Manga.Viewer {
        switch self {
        case .rightToLeft: .Rtl
        case .leftToRight: .Ltr
        case .vertical: .Vertical
        case .webtoon: .Webtoon
        }
    }
}

/// Reading and watching preferences, set in Settings.
@Observable
final class PlaybackPreferences {
    static let shared = PlaybackPreferences()

    static let skipLengths = [60, 75, 80, 85, 90, 100, 120]

    var readingMode: DefaultReadingMode {
        didSet { defaults.set(readingMode.rawValue, forKey: Keys.readingMode) }
    }
    /// Manhwa, manhua and webtoons open as a long strip, whatever the default mode.
    var opensLongStripsAsWebtoon: Bool {
        didSet { defaults.set(opensLongStripsAsWebtoon, forKey: Keys.longStrips) }
    }
    /// Episodes play in landscape, and stay there however the phone is held.
    var forcesLandscape: Bool {
        didSet { defaults.set(forcesLandscape, forKey: Keys.landscape) }
    }
    var showsSkipIntro: Bool {
        didSet { defaults.set(showsSkipIntro, forKey: Keys.skipIntro) }
    }
    /// Skips openings by itself, when the extension says where they are.
    var skipsIntroAutomatically: Bool {
        didSet { defaults.set(skipsIntroAutomatically, forKey: Keys.autoSkip) }
    }
    /// Seconds Skip Intro jumps when the extension doesn't say where the opening ends.
    var skipLength: Int {
        didSet { defaults.set(skipLength, forKey: Keys.skipLength) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let readingMode = "nobu_default_reading_mode"
        static let longStrips = "nobu_long_strips_as_webtoon"
        static let landscape = "nobu_player_forces_landscape"
        static let skipIntro = "nobu_player_shows_skip_intro"
        static let autoSkip = "nobu_player_skips_intro_automatically"
        static let skipLength = "nobu_player_skip_length"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        readingMode = defaults.string(forKey: Keys.readingMode).flatMap(DefaultReadingMode.init(rawValue:)) ?? .rightToLeft
        opensLongStripsAsWebtoon = defaults.object(forKey: Keys.longStrips) as? Bool ?? true
        forcesLandscape = defaults.object(forKey: Keys.landscape) as? Bool ?? false
        showsSkipIntro = defaults.object(forKey: Keys.skipIntro) as? Bool ?? true
        skipsIntroAutomatically = defaults.object(forKey: Keys.autoSkip) as? Bool ?? false
        skipLength = defaults.object(forKey: Keys.skipLength) as? Int ?? 85
    }

    /// The mode a series with these genres opens in when it doesn't name one.
    func viewer(forGenres genres: [String]) -> Manga.Viewer {
        guard opensLongStripsAsWebtoon else { return readingMode.viewer }
        let longStrips: Set<String> = ["manhwa", "manhua", "webtoon", "webtoons", "long strip"]
        let isLongStrip = genres.contains { genre in
            longStrips.contains(genre.trimmingCharacters(in: .whitespaces).lowercased())
        }
        return isLongStrip ? .Webtoon : readingMode.viewer
    }
}
