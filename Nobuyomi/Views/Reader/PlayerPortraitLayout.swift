import SwiftUI
import SourceKit

/// What the panel under the video shows while the phone is held upright.
enum PlayerPanelTab: Hashable {
    case episodes
    case comments
}

/// Held upright, the video sits at the top in a 16:9 frame with `panel` under it; turned sideways, or
/// with `isEnabled` off, the video fills the screen. The video keeps its place in the view tree either
/// way, so turning the phone never restarts it.
struct PortraitPlayerLayout<Video: View, Panel: View>: View {
    let isEnabled: Bool
    /// Whether the video is in the frame at the top right now, for the parts of it that leave the
    /// safe area only when it fills the screen.
    @Binding var isActive: Bool
    @ViewBuilder var video: Video
    @ViewBuilder var panel: Panel

    /// More than any safe area inset, so the clip never cuts a video that fills the screen.
    private static var screenEdgeRoom: CGFloat { 200 }

    var body: some View {
        GeometryReader { geometry in
            let active = isEnabled && geometry.size.height > geometry.size.width
            VStack(spacing: 0) {
                video
                    .frame(height: active ? (geometry.size.width * 9 / 16).rounded() : geometry.size.height)
                    // Filling the screen, the video reaches past this frame, under the notch and the home
                    // indicator, so only the 16:9 frame clips it at its edges.
                    .clipShape(Rectangle().inset(by: active ? 0 : -Self.screenEdgeRoom))
                if active {
                    panel
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: active)
            .onAppear { isActive = active }
            .onChange(of: active) { isActive = $0 }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

/// The episodes and the comments under the video, one at a time.
struct PlayerPortraitPanel: View {
    let episodes: [Anime.Episode]
    let currentKey: String
    let comments: CommentsTarget?
    @Binding var tab: PlayerPanelTab
    let play: ((String) -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            if comments != nil {
                Picker("Show", selection: $tab) {
                    Text("Episodes").tag(PlayerPanelTab.episodes)
                    Text("Comments").tag(PlayerPanelTab.comments)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            if tab == .comments, let comments {
                CommentsView(target: comments, isSheet: false)
                    .id(comments.id)
            } else if episodes.isEmpty {
                ContentUnavailableView("No Episodes", systemImage: "list.bullet", description: Text("The extension listed no other episodes."))
            } else {
                PlayerEpisodeList(episodes: episodes, currentKey: currentKey, play: playOther)
                    .listStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
        .environment(\.colorScheme, .dark)
    }

    /// Tapping the episode that's playing leaves it playing.
    private var playOther: ((String) -> Void)? {
        guard let play else { return nil }
        let currentKey = currentKey
        return { key in
            guard key != currentKey else { return }
            play(key)
        }
    }
}

/// The player while it looks for the episode's streams.
struct PlayerLoadingView: View {
    let title: String
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 14) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(1.4)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text("Finding video streams…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PlayerCloseButton(action: close)
                .padding(12)
        }
    }
}

/// The player when the episode didn't load: why, Try Again and Close.
struct PlayerErrorView: View {
    let message: String
    let retry: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Centered when it fits; scrolls in the small frame above the episodes when it doesn't.
            ViewThatFits(in: .vertical) {
                details
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ScrollView { details.padding(.vertical, 56) }
            }

            PlayerCloseButton(action: close)
                .padding(12)
        }
    }

    private var details: some View {
        VStack(spacing: 18) {
            Image(systemName: "play.slash.fill")
                .font(.system(size: 48))
                .foregroundStyle(.white.opacity(0.8))
            Text("This episode didn't load")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
            HStack(spacing: 12) {
                Button("Try Again", action: retry)
                    .buttonStyle(.borderedProminent)
                Button("Close", action: close)
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
        }
        .padding(.horizontal, 32)
    }
}

/// The player's round Close button.
struct PlayerCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .nobuGlass(in: Circle())
        }
        .accessibilityLabel(Text("Close"))
    }
}
