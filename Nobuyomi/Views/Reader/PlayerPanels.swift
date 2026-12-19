import SourceKit
import SwiftUI

/// How subtitles look and when they show.
struct SubtitleStyleSheet: View {
    @Binding var delay: Double
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $delay, in: -30...30, step: 0.1) {
                        LabeledContent("Delay", value: String(format: "%+.1f s", delay))
                    }
                    if delay != 0 { Button("Reset") { delay = 0 } }
                } footer: {
                    Text("Later (+) or earlier (-) than the video. For this episode only.")
                }
                SubtitleStyleSection()
            }
            .navigationTitle("Subtitles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// The look of subtitles, in the player and in Settings.
struct SubtitleStyleSection: View {
    @State private var preferences = PlaybackPreferences.shared

    private static let colors: [(name: LocalizedStringKey, value: String)] = [
        ("White", "#FFFFFF"), ("Yellow", "#FFE45C"), ("Cyan", "#7CF2FF"), ("Green", "#9CFF8F")
    ]

    var body: some View {
        Section {
            HStack {
                Image(systemName: "textformat.size.smaller")
                Slider(value: $preferences.subtitleStyle.scale, in: 0.6...2, step: 0.1) { Text("Size") }
                Image(systemName: "textformat.size.larger")
            }
            HStack {
                Image(systemName: "arrow.down.to.line")
                Slider(value: $preferences.subtitleStyle.raise, in: 0...1, step: 0.05) { Text("Height") }
                Image(systemName: "arrow.up.to.line")
            }
            Picker("Color", selection: $preferences.subtitleStyle.color) {
                ForEach(Self.colors, id: \.value) { Text($0.name).tag($0.value) }
            }
            Toggle("Bold", isOn: $preferences.subtitleStyle.isBold)
            Toggle("Background", isOn: $preferences.subtitleStyle.hasBackground)
        } header: {
            Text("Subtitle Look")
        }
    }
}

extension SubtitleStyle {
    var swiftUIColor: Color {
        var value: UInt64 = 0
        Scanner(string: String(color.dropFirst())).scanHexInt64(&value)
        return Color(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255
        )
    }
}

/// The episodes of the series, to jump to one from the player.
struct PlayerEpisodesSheet: View {
    let episodes: [Anime.Episode]
    let currentKey: String
    let play: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlayerEpisodeList(episodes: episodes, currentKey: currentKey) { key in
                dismiss()
                if key != currentKey { play(key) }
            }
            .navigationTitle("Episodes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// The series' episodes in watching order, the one playing marked and in view.
struct PlayerEpisodeList: View {
    let episodes: [Anime.Episode]
    let currentKey: String
    /// Called with the tapped episode's key, the playing one's too; nil where the player can't change
    /// episodes.
    let play: ((String) -> Void)?

    static func ordered(_ episodes: [Anime.Episode]) -> [Anime.Episode] {
        episodes.enumerated()
            .sorted { lhs, rhs in
                switch (lhs.element.episode, rhs.element.episode) {
                case let (left?, right?) where left != right: left < right
                // Sources list the newest first.
                default: lhs.offset > rhs.offset
                }
            }
            .map(\.element)
    }

    var body: some View {
        ScrollViewReader { proxy in
            List(Self.ordered(episodes), id: \.key) { episode in
                Button {
                    play?(episode.key)
                } label: {
                    HStack {
                        Text(Self.name(of: episode))
                            .foregroundStyle(episode.key == currentKey ? Color.nobuAccent : Color.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        if episode.key == currentKey {
                            Image(systemName: "play.fill")
                                .foregroundStyle(Color.nobuAccent)
                        }
                    }
                }
                .disabled(play == nil && episode.key != currentKey)
                .id(episode.key)
            }
            .onAppear { proxy.scrollTo(currentKey, anchor: .center) }
            .onChange(of: currentKey) { key in
                withAnimation { proxy.scrollTo(key, anchor: .center) }
            }
        }
    }

    private static func name(of episode: Anime.Episode) -> String {
        if let title = episode.title, !title.isEmpty { return title }
        if let number = episode.episode { return String(localized: "Episode \(VideoPlayerView.formattedNumber(number))") }
        return ""
    }
}

/// Counts down to the next episode.
struct NextEpisodeCard: View {
    let seconds: Int
    let playNow: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Next episode in \(seconds)")
                .font(.headline)
                .monospacedDigit()
            HStack(spacing: 10) {
                Button("Cancel", action: cancel)
                    .buttonStyle(.bordered)
                    .tint(.white)
                Button("Play Now", action: playNow)
                    .buttonStyle(.borderedProminent)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(24)
    }
}
