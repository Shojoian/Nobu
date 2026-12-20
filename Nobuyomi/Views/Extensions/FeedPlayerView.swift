import AVFoundation
import AVKit
import SourceKit
import SwiftUI
import UIKit

/// A title's episodes as a vertical feed, for short dramas and clips: each episode fills the screen and
/// plays when it scrolls into view, a swipe up goes on to the next one, and the feed opens where
/// watching stopped. Any anime source can open it. A stream the feed can't play opens in the full
/// player instead.
struct FeedPlayerView: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    /// The episodes in watching order.
    let episodes: [ExtensionItem]
    /// Opens an episode in the full player, once the feed has closed.
    let onOpenPlayer: (ExtensionItem) -> Void
    /// Closes the feed: the presenting screen clears what shows it.
    let onClose: () -> Void
    /// Goes on with an episode in the small floating player, once the feed has closed.
    let onMinimize: ((ExtensionItem) -> Void)?

    @State private var current: String?
    @State private var playback = FeedPlayback()
    @State private var showingEpisodes = false
    /// The episode whose comments are open over the video, which plays on behind them.
    @State private var comments: CommentsTarget?
    @State private var preferences = PlaybackPreferences.shared
    @State private var customization = CustomizationPreferences.shared
    @Environment(\.dismiss) private var dismiss

    init(
        source: ExtensionSource, entry: ExtensionEntry, episodes: [ExtensionItem], start: ExtensionItem? = nil,
        onClose: @escaping () -> Void = {},
        onMinimize: ((ExtensionItem) -> Void)? = nil,
        onOpenPlayer: @escaping (ExtensionItem) -> Void
    ) {
        self.source = source
        self.entry = entry
        self.episodes = episodes
        self.onOpenPlayer = onOpenPlayer
        self.onClose = onClose
        self.onMinimize = onMinimize
        let resume = ExtensionServices.progress?.lastReadChapter(for: ExtensionReadState.media(source, entry.url))
        let first = start?.url ?? episodes.first { $0.url == resume }?.url ?? episodes.first?.url
        _current = State(initialValue: first)
    }

    var body: some View {
        // The bar stays inside the safe area, below the status bar and clear of the screen's
        // rounded corners; the videos fill the whole screen behind it.
        ZStack(alignment: .top) {
            feed
                .ignoresSafeArea()
            topBar
        }
        // The buttons float over the feed instead of riding in each page: inside the paging scroll
        // view, the scroll's own touch handling could take a tap before the button got it.
        .overlay(alignment: .bottomTrailing) {
            if let episode = episodes.first(where: { $0.url == current }) {
                sideButtons(episode)
                    .padding(.trailing, 16)
                    .padding(.bottom, 20)
            }
        }
        .background(Color.black)
        .overlay(alignment: .leading) { backEdge }
        .statusBarHidden()
        // Only this screen is dark: `preferredColorScheme` would reach up to the window, fight the app's
        // own theme and can leave the cover unable to close.
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showingEpisodes) { episodeList }
        .sheet(item: $comments) { target in
            CommentsView(target: target)
                .presentationDetents([.fraction(0.6), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.6)))
        }
        .task(id: current) { await start() }
        // Swiping to another episode behind open comments shows that episode's.
        .onChange(of: current) { key in
            guard comments != nil, let episode = episodes.first(where: { $0.url == key }) else { return }
            comments = CommentsTarget(source: source, entry: entry, item: episode)
        }
        // A series that opened here because its videos were vertical goes back to the full player
        // when this one turns out to be wide.
        .watchVideoShape(
            of: playback.player, isOn: preferences.opensVerticalInFeed && VerticalTitles.contains(source, entry)
        ) { size in
            guard VerticalTitles.isWide(size), let episode = episodes.first(where: { $0.url == playback.episodeURL }) else { return }
            VerticalTitles.forget(source, entry)
            openPlayer(episode)
        }
        .onDisappear { playback.stop() }
    }

    private var feed: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(episodes) { episode in
                    page(episode)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(episode.url)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
    }

    /// Swiping right from the left edge closes the feed, as going back does elsewhere.
    private var backEdge: some View {
        Color.clear
            .frame(width: 24)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 20).onEnded { drag in
                    if drag.translation.width > 80, abs(drag.translation.height) < drag.translation.width { close() }
                }
            )
            .accessibilityHidden(true)
    }

    private func close() {
        playback.stop()
        onClose()
        dismiss()
    }

    // MARK: - Pages

    private func page(_ episode: ExtensionItem) -> some View {
        let isCurrent = current == episode.url && playback.episodeURL == episode.url
        return ZStack {
            Color.black
            if isCurrent, let player = playback.player {
                FeedVideoSurface(player: player, fills: playback.fills) { playback.attach($0) }
            } else {
                CoverImage(url: episode.previewUrl ?? entry.thumbnailUrl, source: source, entryURL: entry.url)
                    .blur(radius: 24)
                    .opacity(0.35)
                    .clipped()
            }

            // Taps on the picture pause or skip. They sit under the buttons, so a tap on a button
            // reaches the button: on the whole page they took every tap but the close button's.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { if isCurrent { doubleTapped() } }
                .onTapGesture { if isCurrent { playback.togglePause() } }

            if isCurrent { state(of: episode) }

            VStack {
                Spacer()
                HStack(alignment: .bottom, spacing: 12) {
                    info(episode)
                    Spacer(minLength: 0)
                }
                // Room for the floating buttons at the right.
                .padding(.trailing, 64)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                if isCurrent {
                    FeedScrubber(playback: playback)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                } else {
                    Color.clear.frame(height: 36)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Play or Pause")) { playback.togglePause() }
    }

    @ViewBuilder
    private func state(of episode: ExtensionItem) -> some View {
        switch playback.state {
        case .loading:
            ProgressView()
                .controlSize(.large)
                .tint(.white)
        case .paused:
            Image(systemName: "play.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 88, height: 88)
                .nobuGlass(in: Circle(), interactive: false)
                .allowsHitTesting(false)
        case .failed(let message):
            VStack(spacing: 14) {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                HStack(spacing: 10) {
                    Button("Try Again") { Task { await start() } }
                        .frame(minHeight: 44)
                        .padding(.horizontal, 16)
                        .nobuGlass(in: Capsule())
                    Button("Open in Player") { openPlayer(episode) }
                        .frame(minHeight: 44)
                        .padding(.horizontal, 16)
                        .nobuGlass(in: Capsule())
                }
                .foregroundStyle(.white)
            }
            .padding(24)
        case .idle, .playing:
            EmptyView()
        }
    }

    private func info(_ episode: ExtensionItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(episode.name)
                .font(.headline)
                .lineLimit(2)
            if let summary = episode.summary, !summary.isEmpty {
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(2)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.6), radius: 4)
    }

    private func sideButtons(_ episode: ExtensionItem) -> some View {
        VStack(spacing: 14) {
            feedButton("list.bullet", label: "Episodes") { showingEpisodes = true }
            if let target = CommentsTarget(source: source, entry: entry, item: episode) {
                feedButton("text.bubble", label: "Comments") { comments = target }
            }
            feedButton("arrow.up.left.and.arrow.down.right", label: "Open in Player") { openPlayer(episode) }
            if onMinimize != nil {
                feedButton("rectangle.bottomhalf.inset.filled", label: "Mini Player") { minimize(episode) }
            }
            if playback.canPictureInPicture {
                feedButton("pip.enter", label: "Picture in Picture") { playback.togglePictureInPicture() }
            }
            feedButton(
                playback.fills ? "rectangle.arrowtriangle.2.inward" : "rectangle.arrowtriangle.2.outward",
                label: playback.fills ? "Fit to Screen" : "Fill Screen"
            ) { playback.fills.toggle() }
        }
    }

    private func feedButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                // Not interactive glass: its own press handling could keep the tap from the button.
                .nobuGlass(in: Circle(), interactive: false)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    /// Close, and the place in the list. Pulling the bar down also closes the feed.
    private var topBar: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .nobuGlass(in: Circle(), interactive: false)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close"))
            Spacer()
            if let index = episodes.firstIndex(where: { $0.url == current }) {
                Text("\(index + 1) of \(episodes.count)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .nobuGlass(in: Capsule(), interactive: false)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 20).onEnded { drag in
                if drag.translation.height > 60, drag.translation.height > abs(drag.translation.width) { close() }
            }
        )
    }

    private var episodeList: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(episodes) { episode in
                    Button {
                        current = episode.url
                        showingEpisodes = false
                    } label: {
                        HStack {
                            Text(episode.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if episode.url == current {
                                Image(systemName: "play.fill")
                                    .foregroundStyle(.tint)
                                    .accessibilityLabel(Text("Playing"))
                            } else if ExtensionReadState.isRead(source, entry.url, episode) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel(Text("Watched"))
                            }
                        }
                    }
                    .id(episode.url)
                }
                .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
            }
            .navigationTitle(entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingEpisodes = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Playing

    private func start() async {
        guard let current, let item = episodes.first(where: { $0.url == current }) else { return }
        playback.onEnd = { [episodes] in
            guard preferences.playsNext,
                  let index = episodes.firstIndex(where: { $0.url == item.url }),
                  index + 1 < episodes.count else { return }
            withAnimation { self.current = episodes[index + 1].url }
        }
        ExtensionHistory.shared.record(source, entry: entry, item: item)
        await playback.play(item, source: source, entry: entry, episodes: episodes, preloading: preferences.feedPreloadCount)
    }

    /// Fills the screen or skips ahead, as Settings > Reading and Watching says.
    private func doubleTapped() {
        switch customization.feedDoubleTap {
        case .fillScreen: playback.fills.toggle()
        case .skipAhead: playback.skip(by: Double(preferences.doubleTapLength))
        }
    }

    private func openPlayer(_ episode: ExtensionItem) {
        onOpenPlayer(episode)
        close()
    }

    /// Closes the feed and goes on with the episode in the small player, from where it stopped.
    private func minimize(_ episode: ExtensionItem) {
        playback.stop()
        onMinimize?(episode)
        onClose()
        dismiss()
    }
}

/// The feed's one player: it plays the episode on screen, remembers where it stopped, and marks it
/// watched near its end.
@Observable
final class FeedPlayback {
    nonisolated enum State: Equatable {
        case idle
        case loading
        case playing
        case paused
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var player: AVPlayer?
    private(set) var episodeURL: String?
    private(set) var progress: Double = 0
    /// The episode's length in seconds, once known.
    private(set) var duration: Double = 0
    var fills = false
    /// Picture in picture can start: the device has it and a video is on screen.
    private(set) var canPictureInPicture = false

    /// Called when the episode on screen plays to its end.
    @ObservationIgnored var onEnd: (() -> Void)?

    @ObservationIgnored private var context: (source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem)?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var lastSaved: Double = 0
    @ObservationIgnored private var markedWatched = false
    /// Keeps the video playing in a floating window over other apps, or over the rest of Nobuyomi.
    @ObservationIgnored private var pictureInPicture: AVPictureInPictureController?
    /// Episodes after the one on screen, with their stream found and a few seconds loaded.
    @ObservationIgnored private var preloaded: [String: AVPlayer] = [:]
    @ObservationIgnored private var preloadTask: Task<Void, Never>?

    private nonisolated enum Failure: LocalizedError {
        case noVideo

        var errorDescription: String? { String(localized: "This episode has no video the feed can play.") }
    }

    func play(
        _ item: ExtensionItem, source: ExtensionSource, entry: ExtensionEntry, episodes: [ExtensionItem],
        preloading count: Int = 0
    ) async {
        stopCurrent()
        episodeURL = item.url
        context = (source, entry, item)
        state = .loading
        do {
            let player: AVPlayer
            if let ready = preloaded.removeValue(forKey: item.url) {
                player = ready
            } else {
                player = try await Self.makePlayer(for: item, source: source, entry: entry, episodes: episodes)
            }
            guard !Task.isCancelled, episodeURL == item.url, let playerItem = player.currentItem else { return }
            // What a preloaded item buffered ahead is kept; from here it buffers as much as it likes.
            playerItem.preferredForwardBufferDuration = 0
            observe(player, playerItem)
            if let saved = ExtensionReadState.position(source, entry.url, item), saved > 5 {
                await player.seek(to: CMTime(seconds: Double(saved), preferredTimescale: 600))
                guard !Task.isCancelled, episodeURL == item.url else { return }
            }
            // Playback audio, active, lets picture in picture start by itself on leaving Nobuyomi.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            self.player = player
            player.play()
            state = .playing
            preload(after: item, count: count, source: source, entry: entry, episodes: episodes)
        } catch {
            guard !Task.isCancelled, episodeURL == item.url else { return }
            state = .failed(error.localizedDescription)
            preload(after: item, count: count, source: source, entry: entry, episodes: episodes)
        }
    }

    /// A paused player for `item`, with its stream found and its item loading.
    private static func makePlayer(
        for item: ExtensionItem, source: ExtensionSource, entry: ExtensionEntry, episodes: [ExtensionItem]
    ) async throws -> AVPlayer {
        let loader = ExtensionVideoStreamLoader(source: source, episodes: episodes)
        let videos = try await loader.videos(
            for: entry.asAnime(episodes: episodes),
            episode: item.asEpisode,
            operation: PluginNetworkOperation(purpose: .foregroundReading, operationID: UUID())
        )
        guard let video = loader.initialVideo(among: videos), let url = URL(string: video.url) else { throw Failure.noVideo }
        let options: [String: Any] = video.headers.map { ["AVURLAssetHTTPHeaderFieldsKey": $0] } ?? [:]
        let playerItem = AVPlayerItem(asset: AVURLAsset(url: url, options: options))
        // A few seconds are enough for a waiting episode to start at once.
        playerItem.preferredForwardBufferDuration = 6
        let player = AVPlayer(playerItem: playerItem)
        player.pause()
        return player
    }

    /// Gets the `count` episodes after `item` ready, one at a time so the extension isn't flooded, and
    /// lets go of any others.
    private func preload(
        after item: ExtensionItem, count: Int, source: ExtensionSource, entry: ExtensionEntry, episodes: [ExtensionItem]
    ) {
        preloadTask?.cancel()
        let wanted = Self.episodesToPreload(after: item.url, count: count, in: episodes)
        let keys = Set(wanted.map(\.url))
        for key in preloaded.keys where !keys.contains(key) {
            preloaded.removeValue(forKey: key)?.replaceCurrentItem(with: nil)
        }
        let missing = wanted.filter { preloaded[$0.url] == nil }
        guard !missing.isEmpty else { return }
        preloadTask = Task { [weak self] in
            for episode in missing {
                guard !Task.isCancelled else { return }
                // One that can't be got ready now loads when it scrolls into view.
                guard let player = try? await Self.makePlayer(for: episode, source: source, entry: entry, episodes: episodes),
                      !Task.isCancelled, let self else { continue }
                preloaded[episode.url] = player
            }
        }
    }

    /// The episodes after `url`, in watching order, that the feed gets ready.
    nonisolated static func episodesToPreload(after url: String, count: Int, in episodes: [ExtensionItem]) -> [ExtensionItem] {
        guard count > 0, let index = episodes.firstIndex(where: { $0.url == url }) else { return [] }
        return Array(episodes.dropFirst(index + 1).prefix(count))
    }

    func togglePause() {
        guard let player else { return }
        switch state {
        case .playing:
            player.pause()
            state = .paused
            save()
        case .paused:
            player.play()
            state = .playing
        default:
            break
        }
    }

    /// Picture in picture plays the layer on screen. It also starts by itself when Nobuyomi goes to
    /// the background while a video plays.
    func attach(_ layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported(),
              pictureInPicture?.playerLayer !== layer else { return }
        let controller: AVPictureInPictureController? = AVPictureInPictureController(playerLayer: layer)
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
        pictureInPicture = controller
        canPictureInPicture = controller != nil
    }

    func togglePictureInPicture() {
        guard let pictureInPicture else { return }
        if pictureInPicture.isPictureInPictureActive {
            pictureInPicture.stopPictureInPicture()
        } else {
            pictureInPicture.startPictureInPicture()
        }
    }

    /// Moves to `fraction` of the episode, as the scrubber sets it.
    func seek(toFraction fraction: Double) {
        guard let player, duration > 0 else { return }
        let target = min(max(fraction, 0), 1) * duration
        progress = target / duration
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(by seconds: Double) {
        guard let player else { return }
        let target = max(player.currentTime().seconds + seconds, 0)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
    }

    /// Stops the episode on screen and lets go of the episodes waiting after it.
    func stop() {
        stopCurrent()
        preloadTask?.cancel()
        preloadTask = nil
        for player in preloaded.values { player.replaceCurrentItem(with: nil) }
        preloaded = [:]
    }

    /// Stops the episode on screen. Episodes got ready after it stay ready.
    private func stopCurrent() {
        save()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        statusObservation?.invalidate()
        timeObserver = nil
        endObserver = nil
        statusObservation = nil
        player?.pause()
        player = nil
        pictureInPicture?.stopPictureInPicture()
        pictureInPicture = nil
        canPictureInPicture = false
        episodeURL = nil
        context = nil
        progress = 0
        duration = 0
        lastSaved = 0
        markedWatched = false
        state = .idle
    }

    private func observe(_ player: AVPlayer, _ item: AVPlayerItem) {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.ended() }
        }
        statusObservation = item.observe(\.status, options: [.new]) { @Sendable [weak self] item, _ in
            guard item.status == .failed else { return }
            let message = item.error?.localizedDescription ?? String(localized: "The video couldn't play.")
            Task { @MainActor in self?.state = .failed(message) }
        }
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, let duration = player?.currentItem?.duration.seconds, duration.isFinite, duration > 0 else { return }
        self.duration = duration
        progress = min(max(seconds / duration, 0), 1)
        if abs(seconds - lastSaved) >= 5 { save() }
        if !markedWatched, seconds >= duration * 0.9 { markWatched() }
    }

    private func ended() {
        markWatched()
        state = .paused
        onEnd?()
    }

    private func markWatched() {
        guard !markedWatched, let context else { return }
        markedWatched = true
        Task { await ExtensionReadState.setRead(true, context.source, context.entry.url, [context.item]) }
    }

    private func save() {
        guard let context, let seconds = player?.currentTime().seconds, seconds.isFinite, seconds > 0 else { return }
        lastSaved = seconds
        let media = ExtensionReadState.media(context.source, context.entry.url)
        let key = context.item.url
        Task { try? await ExtensionServices.progress?.savePosition(media: media, chapterKey: key, position: seconds) }
    }
}

/// The feed's progress bar, which also moves through the episode: drag it and let go. The times
/// show while dragging.
private struct FeedScrubber: View {
    let playback: FeedPlayback

    @State private var dragged: Double?

    var body: some View {
        VStack(spacing: 2) {
            if let dragged, playback.duration > 0 {
                Text("\(Self.time(dragged * playback.duration)) / \(Self.time(playback.duration))")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 2)
                    .transition(.opacity)
            }
            Slider(
                value: Binding(get: { dragged ?? playback.progress }, set: { dragged = $0 }),
                in: 0...1
            ) { editing in
                if !editing, let dragged {
                    playback.seek(toFraction: dragged)
                    self.dragged = nil
                }
            }
            .tint(.white)
            .disabled(playback.duration <= 0)
            .accessibilityLabel(Text("Progress"))
            .accessibilityValue(Text(Self.time(playback.progress * playback.duration)))
        }
        .animation(.easeOut(duration: 0.15), value: dragged == nil)
    }

    private static func time(_ seconds: Double) -> String { FeedScrubberTime.format(seconds) }
}

/// A time on the feed's scrubber, such as 1:15 or 1:02:05.
nonisolated enum FeedScrubberTime {
    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600, minutes = total % 3600 / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

/// The feed's picture, filling the page or fitting inside it.
private struct FeedVideoSurface: UIViewRepresentable {
    let player: AVPlayer
    let fills: Bool
    /// Hands the layer on for picture in picture.
    let onLayer: (AVPlayerLayer) -> Void

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = fills ? .resizeAspectFill : .resizeAspect
        // After this update: picture in picture shows a button, which changes the view.
        let layer = view.playerLayer
        Task { @MainActor in onLayer(layer) }
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
        view.playerLayer.videoGravity = fills ? .resizeAspectFill : .resizeAspect
    }
}
