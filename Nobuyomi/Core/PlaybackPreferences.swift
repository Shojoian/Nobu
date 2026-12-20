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
    /// A series with no mode of its own opens as a long strip when its first pages are much taller than wide.
    var detectsLongStrips: Bool {
        didSet { defaults.set(detectsLongStrips, forKey: Keys.detectsLongStrips) }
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
    /// Asks AniSkip for opening and ending times when the extension gives none.
    var usesAniSkip: Bool {
        didSet { defaults.set(usesAniSkip, forKey: Keys.aniSkip) }
    }
    /// Seconds Skip Intro jumps when the extension doesn't say where the opening ends.
    var skipLength: Int {
        didSet { defaults.set(skipLength, forKey: Keys.skipLength) }
    }

    /// Which engine plays videos.
    var engine: VideoEngine {
        didSet { defaults.set(engine.rawValue, forKey: Keys.engine) }
    }
    /// Subtitles with their own fonts and places play in mpv, which draws them as made.
    var stylesSubtitles: Bool {
        didSet { defaults.set(stylesSubtitles, forKey: Keys.stylesSubtitles) }
    }
    /// The next episode starts when one ends.
    var playsNext: Bool {
        didSet { defaults.set(playsNext, forKey: Keys.playsNext) }
    }
    /// The server and quality picked last in an extension come first in its next episodes.
    var remembersQuality: Bool {
        didSet { defaults.set(remembersQuality, forKey: Keys.remembersQuality) }
    }
    /// Swiping up and down changes the brightness (left) and the volume (right).
    var swipesBrightnessAndVolume: Bool {
        didSet { defaults.set(swipesBrightnessAndVolume, forKey: Keys.swipes) }
    }
    /// Held upright, swiping up plays the next episode and down the one before; brightness and volume
    /// swipes are then for when the phone is turned sideways.
    var swipesBetweenEpisodes: Bool {
        didSet { defaults.set(swipesBetweenEpisodes, forKey: Keys.swipesEpisodes) }
    }
    /// Held upright, the video sits at the top with its episodes and comments under it; turned
    /// sideways, it fills the screen.
    var showsPanelUnderVideo: Bool {
        didSet { defaults.set(showsPanelUnderVideo, forKey: Keys.panelUnderVideo) }
    }
    /// A series whose video turns out to be vertical (9:16) moves to the swipe feed, and opens there next time.
    var opensVerticalInFeed: Bool {
        didSet { defaults.set(opensVerticalInFeed, forKey: Keys.verticalInFeed) }
    }
    /// How many episodes after the one on screen the swipe feed gets ready, so a swipe starts at once.
    var feedPreloadCount: Int {
        didSet { defaults.set(feedPreloadCount, forKey: Keys.feedPreload) }
    }
    static let feedPreloadChoices = [0, 1, 3, 5, 10]
    /// With Apple's player, picture in picture draws the subtitles from a separate file over the video.
    /// Off by default: it draws each frame itself, which is slower to start and can't open by itself.
    var subtitlesInPictureInPicture: Bool {
        didSet { defaults.set(subtitlesInPictureInPicture, forKey: Keys.subtitlesInPictureInPicture) }
    }
    /// Swiping sideways moves through the video.
    var swipesToSeek: Bool {
        didSet { defaults.set(swipesToSeek, forKey: Keys.swipesToSeek) }
    }
    /// Holding a finger on the video plays it this fast; 1 turns it off.
    var holdRate: Double {
        didSet { defaults.set(holdRate, forKey: Keys.holdRate) }
    }
    /// Seconds a double tap jumps.
    var doubleTapLength: Int {
        didSet { defaults.set(doubleTapLength, forKey: Keys.doubleTap) }
    }
    var subtitleStyle: SubtitleStyle {
        didSet {
            defaults.set(subtitleStyle.scale, forKey: Keys.subtitleScale)
            defaults.set(subtitleStyle.raise, forKey: Keys.subtitleRaise)
            defaults.set(subtitleStyle.isBold, forKey: Keys.subtitleBold)
            defaults.set(subtitleStyle.hasBackground, forKey: Keys.subtitleBackground)
            defaults.set(subtitleStyle.color, forKey: Keys.subtitleColor)
        }
    }

    static let holdRates: [Double] = [1, 1.5, 2, 2.5, 3]
    static let doubleTapLengths = [5, 10, 15, 30]

    private let defaults: UserDefaults

    private enum Keys {
        static let engine = "nobu_player_engine"
        static let stylesSubtitles = "nobu_player_styles_subtitles"
        static let playsNext = "nobu_player_plays_next"
        static let remembersQuality = "nobu_player_remembers_quality"
        static let swipes = "nobu_player_swipes_brightness_volume"
        static let swipesToSeek = "nobu_player_swipes_to_seek"
        static let swipesEpisodes = "nobu_player_swipes_between_episodes"
        static let panelUnderVideo = "nobu_player_panel_under_video"
        static let verticalInFeed = "nobu_player_vertical_in_feed"
        static let feedPreload = "nobu_feed_preload_count"
        static let subtitlesInPictureInPicture = "nobu_player_subtitles_in_pip"
        static let holdRate = "nobu_player_hold_rate"
        static let doubleTap = "nobu_player_double_tap_length"
        static let subtitleScale = "nobu_subtitle_scale"
        static let subtitleRaise = "nobu_subtitle_raise"
        static let subtitleBold = "nobu_subtitle_bold"
        static let subtitleBackground = "nobu_subtitle_background"
        static let subtitleColor = "nobu_subtitle_color"
        static let readingMode = "nobu_default_reading_mode"
        static let longStrips = "nobu_long_strips_as_webtoon"
        static let detectsLongStrips = "kura.detectLongStrips"
        static let landscape = "nobu_player_forces_landscape"
        static let skipIntro = "nobu_player_shows_skip_intro"
        static let autoSkip = "nobu_player_skips_intro_automatically"
        static let skipLength = "nobu_player_skip_length"
        static let aniSkip = "nobu_player_uses_aniskip"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        readingMode = defaults.string(forKey: Keys.readingMode).flatMap(DefaultReadingMode.init(rawValue:)) ?? .rightToLeft
        opensLongStripsAsWebtoon = defaults.object(forKey: Keys.longStrips) as? Bool ?? true
        detectsLongStrips = defaults.object(forKey: Keys.detectsLongStrips) as? Bool ?? true
        forcesLandscape = defaults.object(forKey: Keys.landscape) as? Bool ?? false
        showsSkipIntro = defaults.object(forKey: Keys.skipIntro) as? Bool ?? true
        skipsIntroAutomatically = defaults.object(forKey: Keys.autoSkip) as? Bool ?? false
        skipLength = defaults.object(forKey: Keys.skipLength) as? Int ?? 85
        usesAniSkip = defaults.object(forKey: Keys.aniSkip) as? Bool ?? true
        engine = defaults.string(forKey: Keys.engine).flatMap(VideoEngine.init(rawValue:)) ?? .automatic
        stylesSubtitles = defaults.object(forKey: Keys.stylesSubtitles) as? Bool ?? false
        playsNext = defaults.object(forKey: Keys.playsNext) as? Bool ?? true
        remembersQuality = defaults.object(forKey: Keys.remembersQuality) as? Bool ?? true
        swipesBrightnessAndVolume = defaults.object(forKey: Keys.swipes) as? Bool ?? true
        swipesToSeek = defaults.object(forKey: Keys.swipesToSeek) as? Bool ?? true
        swipesBetweenEpisodes = defaults.object(forKey: Keys.swipesEpisodes) as? Bool ?? true
        showsPanelUnderVideo = defaults.object(forKey: Keys.panelUnderVideo) as? Bool ?? true
        opensVerticalInFeed = defaults.object(forKey: Keys.verticalInFeed) as? Bool ?? true
        feedPreloadCount = defaults.object(forKey: Keys.feedPreload) as? Int ?? 5
        subtitlesInPictureInPicture = defaults.bool(forKey: Keys.subtitlesInPictureInPicture)
        holdRate = defaults.object(forKey: Keys.holdRate) as? Double ?? 2
        doubleTapLength = defaults.object(forKey: Keys.doubleTap) as? Int ?? 10
        var style = SubtitleStyle()
        style.scale = defaults.object(forKey: Keys.subtitleScale) as? Double ?? style.scale
        style.raise = defaults.object(forKey: Keys.subtitleRaise) as? Double ?? style.raise
        style.isBold = defaults.object(forKey: Keys.subtitleBold) as? Bool ?? style.isBold
        style.hasBackground = defaults.object(forKey: Keys.subtitleBackground) as? Bool ?? style.hasBackground
        style.color = defaults.string(forKey: Keys.subtitleColor) ?? style.color
        subtitleStyle = style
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
