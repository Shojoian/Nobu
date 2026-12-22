import SwiftUI

/// Settings > Reading and Watching: how manga opens, and how the player behaves.
struct ReadingAndWatchingSettingsView: View {
    @State private var preferences = PlaybackPreferences.shared
    @State private var customization = CustomizationPreferences.shared

    var body: some View {
        Form {
            PresetSections()

            Section {
                Picker("Default Mode", selection: $preferences.readingMode) {
                    ForEach(DefaultReadingMode.allCases, id: \.self) { mode in
                        Text(Self.title(of: mode)).tag(mode)
                    }
                }
                Toggle("Webtoon for Manhwa and Manhua", isOn: $preferences.opensLongStripsAsWebtoon)
                Toggle("Webtoon for Long Pages", isOn: $preferences.detectsLongStrips)
            } header: {
                Text("Reading")
            } footer: {
                Text("A mode picked inside the reader is kept for that series and comes first. With Webtoon for Long Pages, a series whose first pages are much taller than wide switches to Webtoon while you're on its first pages.")
            }

            ReaderDisplaySections()

            Section {
                Toggle("Force Landscape", isOn: $preferences.forcesLandscape)
                Toggle("Episodes and Comments Under the Video", isOn: $preferences.showsPanelUnderVideo)
                Toggle("Vertical Videos in the Swipe Feed", isOn: $preferences.opensVerticalInFeed)
                Picker("Swipe Feed Preloads", selection: $preferences.feedPreloadCount) {
                    ForEach(PlaybackPreferences.feedPreloadChoices, id: \.self) { count in
                        Text(count == 0 ? String(localized: "Off") : String(localized: "\(count) Episodes")).tag(count)
                    }
                }
                Toggle("Subtitles in Picture in Picture", isOn: $preferences.subtitlesInPictureInPicture)
                Toggle("Play Next Episode", isOn: $preferences.playsNext)
                Toggle("Remember Server and Quality", isOn: $preferences.remembersQuality)
            } header: {
                Text("Watching")
            } footer: {
                Text("Force Landscape opens episodes in landscape and keeps them there however the phone is held; the player's rotate button still turns it. Held upright otherwise, the video sits at the top with its episodes and comments under it. A series with vertical videos, such as a short drama, moves to the swipe feed and opens there next time. The swipe feed gets the next episodes ready while you watch, so a swipe starts at once; more episodes use more data. The next episode starts five seconds after one ends. Subtitles in Picture in Picture draws subtitles from a separate file into the floating window with Apple's player; it starts more slowly and only from the button, not when you leave the app.")
            }

            Section {
                Picker("Player", selection: $preferences.engine) {
                    Text("Automatic").tag(VideoEngine.automatic)
                    Text("Apple's").tag(VideoEngine.apple)
                    Text(verbatim: "mpv").tag(VideoEngine.mpv)
                }
                Toggle("Draw Styled Subtitles", isOn: $preferences.stylesSubtitles)
            } header: {
                Text("Video Engine")
            } footer: {
                Text("Automatic uses Apple's player, which has picture in picture and AirPlay, and mpv for what it can't play: DASH, MKV, WebM and separate audio. Styled subtitles (ASS) keep their fonts and places in mpv.")
            }

            Section {
                Toggle("Swipe Up or Down for Episodes", isOn: $preferences.swipesBetweenEpisodes)
                Toggle("Swipe for Brightness and Volume", isOn: $preferences.swipesBrightnessAndVolume)
                Toggle("Swipe Sideways to Seek", isOn: $preferences.swipesToSeek)
                Picker("Double Tap", selection: $preferences.doubleTapLength) {
                    ForEach(PlaybackPreferences.doubleTapLengths, id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Picker("Hold to Speed Up", selection: $preferences.holdRate) {
                    ForEach(PlaybackPreferences.holdRates, id: \.self) { rate in
                        Text(rate == 1 ? String(localized: "Off") : String(format: "%gx", rate)).tag(rate)
                    }
                }
                Picker("Double Tap in the Feed", selection: $customization.feedDoubleTap) {
                    Text("Fill the Screen").tag(FeedDoubleTap.fillScreen)
                    Text("Skip Ahead").tag(FeedDoubleTap.skipAhead)
                }
            } header: {
                Text("Gestures")
            } footer: {
                Text("In the swipe feed, a double tap fills the screen or skips ahead by the double tap length.")
            }

            SubtitleStyleSection()

            Section {
                Toggle("Skip Intro Button", isOn: $preferences.showsSkipIntro)
                Picker("Skip Length", selection: $preferences.skipLength) {
                    ForEach(PlaybackPreferences.skipLengths, id: \.self) { seconds in
                        Text("\(seconds) seconds").tag(seconds)
                    }
                }
                Toggle("Skip Intros Automatically", isOn: $preferences.skipsIntroAutomatically)
                Toggle("Find Times with AniSkip", isOn: $preferences.usesAniSkip)
            } header: {
                Text("Skip Intro")
            } footer: {
                Text("Some extensions say where the opening and ending are, and the button jumps exactly past them. Otherwise AniSkip, a list its users keep, is asked for the episode's times, which sends the title and episode number to aniskip.com and anilist.co. When neither knows, the button jumps by the skip length. Automatic skipping needs known times.")
            }

            SimilarTitlesSettingSection()

            Section {
                NavigationLink("Shaders and mpv Settings") { PlayerEngineSettingsView() }
            } footer: {
                Text("For the second video engine: shaders such as Anime4K, your own mpv.conf, and player buttons that run mpv commands.")
            }
        }
        .navigationTitle("Reading and Watching")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func title(of mode: DefaultReadingMode) -> LocalizedStringKey {
        switch mode {
        case .rightToLeft: "Right to Left"
        case .leftToRight: "Left to Right"
        case .vertical: "Vertical"
        case .webtoon: "Webtoon"
        }
    }
}

/// Whether title pages show similar titles from AniList.
private struct SimilarTitlesSettingSection: View {
    @AppStorage(SimilarTitles.settingKey) private var enabled = true
    @AppStorage(PagePreviews.settingKey) private var previews = false

    var body: some View {
        Section {
            Toggle("Similar Titles on Title Pages", isOn: $enabled)
            Toggle("Page Previews on Title Pages", isOn: $previews)
        } footer: {
            Text("Similar Titles shows titles AniList's users recommend with the one you open, and sends the title's name to anilist.co. Page Previews shows the first pages of a manga's first chapter, which it loads from the source each time you open the title.")
        }
    }
}
