import SwiftUI

/// Settings > Reading and Watching: how manga opens, and how the player behaves.
struct ReadingAndWatchingSettingsView: View {
    @State private var preferences = PlaybackPreferences.shared

    var body: some View {
        Form {
            Section {
                Picker("Default Mode", selection: $preferences.readingMode) {
                    ForEach(DefaultReadingMode.allCases, id: \.self) { mode in
                        Text(Self.title(of: mode)).tag(mode)
                    }
                }
                Toggle("Webtoon for Manhwa and Manhua", isOn: $preferences.opensLongStripsAsWebtoon)
            } header: {
                Text("Reading")
            } footer: {
                Text("A mode picked inside the reader is kept for that series and comes first.")
            }

            ReaderDisplaySections()

            Section {
                Toggle("Force Landscape", isOn: $preferences.forcesLandscape)
            } header: {
                Text("Watching")
            } footer: {
                Text("Episodes open in landscape and stay there however the phone is held. The player's rotate button still turns it.")
            }

            Section {
                Toggle("Skip Intro Button", isOn: $preferences.showsSkipIntro)
                Picker("Skip Length", selection: $preferences.skipLength) {
                    ForEach(PlaybackPreferences.skipLengths, id: \.self) { seconds in
                        Text("\(seconds) seconds").tag(seconds)
                    }
                }
                Toggle("Skip Intros Automatically", isOn: $preferences.skipsIntroAutomatically)
            } header: {
                Text("Skip Intro")
            } footer: {
                Text("Some extensions say where the opening and ending are, and the button jumps exactly past them. For the rest it jumps by the skip length. Automatic skipping needs the extension's times.")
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
