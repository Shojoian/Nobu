import AVKit
import Observation
import SwiftUI
import SourceKit

/// The series' other episodes, so a player can go on to them after the page that opened it is gone
/// (a minimized player opened again from its window).
struct PlayerQueue {
    /// Episode keys in watching order.
    let order: [String]
    /// A player for one of the series' episodes; nil for a key it doesn't have.
    let make: (String) -> VideoPlayerViewModel?
    /// What the Comments button shows for an episode's key; nil where there are none.
    var comments: ((String) -> CommentsTarget?)?

    func next(after key: String) -> String? {
        guard let index = order.firstIndex(of: key), index + 1 < order.count else { return nil }
        return order[index + 1]
    }

    func previous(before key: String) -> String? {
        guard let index = order.firstIndex(of: key), index > 0 else { return nil }
        return order[index - 1]
    }
}

/// The episode that keeps playing in a small window while the rest of the app is used. Minimizing
/// hands the player's screen model and controls here; tapping the window opens the full player on
/// them again, from where they are.
@Observable
final class MiniPlayer {
    static let shared = MiniPlayer()

    struct Playing {
        let id = UUID()
        let viewModel: VideoPlayerViewModel
        let chrome: PlayerChromeModel
        let queue: PlayerQueue?
    }

    private(set) var playing: Playing?
    /// The full player is open on `playing`.
    private(set) var isExpanded = false
    /// What the full player opened from the window shows. It stays after the player closes, so the
    /// player doesn't empty while it slides away.
    private(set) var shown: Playing?

    func isHolding(_ viewModel: VideoPlayerViewModel) -> Bool {
        playing?.viewModel === viewModel
    }

    func minimize(_ viewModel: VideoPlayerViewModel, chrome: PlayerChromeModel, queue: PlayerQueue?) {
        if !isHolding(viewModel) {
            end()
            playing = Playing(viewModel: viewModel, chrome: chrome, queue: queue)
        }
        isExpanded = false
    }

    /// Starts an episode straight in the window, without the full player: the swipe feed's, when it's
    /// minimized. It goes on from where the feed stopped.
    func start(_ viewModel: VideoPlayerViewModel, queue: PlayerQueue?) {
        end()
        playing = Playing(viewModel: viewModel, chrome: PlayerChromeModel(), queue: queue)
        isExpanded = false
        viewModel.appear()
        viewModel.start()
    }

    func expand() {
        guard let playing else { return }
        shown = playing
        isExpanded = true
    }

    func collapse() {
        isExpanded = false
    }

    /// Another episode of the series, in the open player.
    func play(_ key: String) {
        guard let current = playing, let queue = current.queue, let viewModel = queue.make(key) else { return }
        // The old episode's player closes as usual once it's no longer held here.
        let next = Playing(viewModel: viewModel, chrome: PlayerChromeModel(), queue: queue)
        playing = next
        shown = next
    }

    /// The full player closed itself; it stops as usual.
    func release(_ viewModel: VideoPlayerViewModel) {
        guard isHolding(viewModel) else { return }
        playing = nil
        isExpanded = false
    }

    /// Stops the minimized episode, keeping where it got to.
    func end() {
        guard let current = playing else { return }
        playing = nil
        isExpanded = false
        current.viewModel.close()
        current.viewModel.disappear()
    }

    /// A player opened on another episode takes the place of the minimized one.
    func giveWay(to viewModel: VideoPlayerViewModel) {
        if let current = playing, current.viewModel !== viewModel { end() }
    }
}

// MARK: - Window

/// The minimized player's window over the app: it can be dragged to any corner, tapped to open the
/// full player, paused, or closed.
struct MiniPlayerOverlay: View {
    @State private var mini = MiniPlayer.shared
    @AppStorage("miniPlayerCorner") private var cornerName = Corner.bottomTrailing.rawValue
    @State private var drag: CGSize = .zero

    private var corner: Corner {
        get { Corner(rawValue: cornerName) ?? .bottomTrailing }
        nonmutating set { cornerName = newValue.rawValue }
    }

    enum Corner: String {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        var alignment: Alignment {
            switch self {
            case .topLeading: .topLeading
            case .topTrailing: .topTrailing
            case .bottomLeading: .bottomLeading
            case .bottomTrailing: .bottomTrailing
            }
        }

        var isLeading: Bool { self == .topLeading || self == .bottomLeading }
        var isTop: Bool { self == .topLeading || self == .topTrailing }
    }

    /// Room kept around the window: the tab bar below it.
    private let margin = EdgeInsets(top: 8, leading: 12, bottom: 60, trailing: 12)

    var body: some View {
        GeometryReader { geometry in
            if let playing = mini.playing, !mini.isExpanded {
                let size = windowSize(in: geometry.size)
                MiniPlayerWindow(
                    viewModel: playing.viewModel,
                    chrome: playing.chrome,
                    expand: { mini.expand() },
                    close: { withAnimation(.spring(duration: 0.3)) { mini.end() } }
                )
                .frame(width: size.width, height: size.height)
                .offset(drag)
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation }
                        .onEnded { value in settle(value, size: size, in: geometry.size) }
                )
                .padding(margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
                .transition(.scale(scale: 0.6, anchor: corner.isTop ? .top : .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: mini.playing?.id)
        .animation(.spring(duration: 0.3), value: mini.isExpanded)
        .fullScreenCover(
            isPresented: Binding(get: { mini.isExpanded && mini.shown != nil }, set: { if !$0 { mini.collapse() } })
        ) {
            if let playing = mini.shown {
                VideoPlayerView(
                    viewModel: playing.viewModel,
                    chrome: playing.chrome,
                    queue: playing.queue,
                    onNextEpisode: playing.queue?.next(after: playing.viewModel.episode.key).map { key -> () -> Void in { mini.play(key) } },
                    onPlayEpisode: playing.queue.map { _ -> (String) -> Void in { mini.play($0) } }
                )
                .id(playing.id)
            }
        }
    }

    /// A 16:9 window, about half the width of a phone held upright.
    private func windowSize(in space: CGSize) -> CGSize {
        let width = min(max(space.width * 0.46, 160), 300)
        return CGSize(width: width, height: (width * 9 / 16).rounded())
    }

    /// Moves the window to the corner nearest where the drag would have carried it.
    private func settle(_ value: DragGesture.Value, size: CGSize, in space: CGSize) {
        let startX = corner.isLeading ? margin.leading + size.width / 2 : space.width - margin.trailing - size.width / 2
        let startY = corner.isTop ? margin.top + size.height / 2 : space.height - margin.bottom - size.height / 2
        let endX = startX + value.predictedEndTranslation.width
        let endY = startY + value.predictedEndTranslation.height
        let leading = endX < space.width / 2
        let top = endY < space.height / 2
        withAnimation(.spring(duration: 0.35)) {
            switch (top, leading) {
            case (true, true): corner = .topLeading
            case (true, false): corner = .topTrailing
            case (false, true): corner = .bottomLeading
            case (false, false): corner = .bottomTrailing
            }
            drag = .zero
        }
    }
}

/// The minimized video with play or pause, close, and how far along it is.
private struct MiniPlayerWindow: View {
    @ObservedObject var viewModel: VideoPlayerViewModel
    @ObservedObject var chrome: PlayerChromeModel
    let expand: () -> Void
    let close: () -> Void

    @State private var nowPlaying = NowPlaying()

    var body: some View {
        ZStack {
            Color.black
            surface
            subtitle
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: expand)
            controls
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(viewModel.anime.title))
        .onAppear(perform: beginNowPlaying)
        .onDisappear { nowPlaying.end() }
        .onChange(of: chrome.isPlaying) { _ in updateNowPlaying() }
        // An episode started here has no Continue Watching alert: it goes on from where it stopped.
        .onChange(of: viewModel.resumeOffer) { offer in
            if offer != nil { viewModel.resolveResumeOffer(continueWatching: true) }
        }
    }

    @ViewBuilder
    private var surface: some View {
        if let playing = viewModel.playbackSurface as? any PlaybackControlling {
            Group {
                if let surface = playing as? AVPlayerVideoPlaybackSurface {
                    PlayerSurfaceView(player: surface.player, gravity: .resizeAspect, chrome: chrome)
                } else {
                    #if canImport(Libmpv)
                    if let surface = playing as? MPVPlaybackSurface { MPVSurfaceView(surface: surface) }
                    #endif
                }
            }
            .allowsHitTesting(false)
            .onAppear {
                chrome.attach(playing)
                chrome.followSubtitles(of: viewModel)
            }
            .onChange(of: ObjectIdentifier(playing)) { _ in chrome.attach(playing) }
        } else if case .failure = viewModel.loadPhase {
            Image(systemName: "play.slash.fill")
                .font(.title2)
                .foregroundStyle(.white.opacity(0.8))
        } else {
            ProgressView()
                .tint(.white)
        }
    }

    /// The subtitle the full player would show, small. mpv draws its own into the video.
    @ViewBuilder
    private var subtitle: some View {
        if let text = viewModel.currentSubtitleText {
            VStack {
                Spacer()
                Text(text)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .shadow(color: .black, radius: 1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
            }
            .allowsHitTesting(false)
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                button(systemImage: "xmark", label: "Close", action: close)
            }
            Spacer()
            HStack {
                if viewModel.playbackSurface != nil {
                    button(
                        systemImage: chrome.isPlaying ? "pause.fill" : "play.fill",
                        label: chrome.isPlaying ? "Pause" : "Play",
                        action: { chrome.togglePlay() }
                    )
                }
                Spacer()
            }
            progress
        }
    }

    private var progress: some View {
        GeometryReader { geometry in
            let fraction = viewModel.duration > 0 ? min(max(viewModel.currentTime / viewModel.duration, 0), 1) : 0
            Rectangle()
                .fill(Color.nobuAccent)
                .frame(width: geometry.size.width * fraction)
        }
        .frame(height: 3)
        .background(.white.opacity(0.2))
        .allowsHitTesting(false)
    }

    private func button(systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(.black.opacity(0.5), in: Circle())
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private func beginNowPlaying() {
        nowPlaying.begin(
            title: viewModel.episode.title
                ?? viewModel.episode.episode.map { String(localized: "Episode \(VideoPlayerView.formattedNumber($0))") } ?? "",
            series: viewModel.anime.title,
            actions: NowPlaying.Actions(
                play: { chrome.play() },
                pause: { chrome.pause() },
                skip: { chrome.skip(by: $0) },
                seek: { chrome.seek(to: $0) },
                next: nil
            )
        )
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        nowPlaying.update(
            position: viewModel.currentTime, length: viewModel.duration, isPlaying: chrome.isPlaying, rate: chrome.rate
        )
    }
}

// MARK: - Formatting

extension VideoPlayerView {
    /// "12:34", or "1:02:03" past an hour.
    static func formattedTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    static func formattedNumber(_ number: Float) -> String {
        number.rounded() == number ? String(Int(number)) : String(number)
    }
}
