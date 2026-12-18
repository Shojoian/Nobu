import AVKit
import Combine
import SwiftUI
import SourceKit

/// The episode player: the video, Nobuyomi's own controls (laid out inside the safe area, so nothing is
/// clipped by the notch or the home indicator), subtitles drawn over the video, picture in picture and AirPlay.
struct VideoPlayerView: View {
    @StateObject private var viewModel: VideoPlayerViewModel
    @StateObject private var chrome: PlayerChromeModel
    /// The series' episodes, for the player once it's minimized.
    private let queue: PlayerQueue?
    /// Plays the next episode; nil when there is none.
    private let onNextEpisode: (() -> Void)?
    /// Plays another episode of the series.
    private let onPlayEpisode: ((String) -> Void)?
    /// Hands a vertical (9:16) video to the swipe feed; nil where there's no feed.
    private let onVerticalVideo: (() -> Void)?

    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var scrubTime: Double?
    @State private var locked = false
    @State private var seekFlash: SeekFlash?
    @State private var preferences = PlaybackPreferences.shared
    /// Skip Intro's fixed jump was used, so it isn't offered again in this episode.
    @State private var usedFixedSkip = false
    /// Where each opening skipped by itself began: going back into one plays it.
    @State private var skippedOpenings: Set<Double> = []
    /// AniSkip's times for the episode, when its extension gives none.
    @State private var aniSkipSegments: [Anime.Video.Segment] = []
    /// The outside player that couldn't be opened, for the alert saying it isn't installed.
    @State private var missingPlayer: ExternalPlayer?
    @State private var adjustment: PlayerAdjustment?
    /// The value a swipe began at.
    @State private var adjustmentStart: Double = 0
    @State private var showingEpisodes = false
    @State private var showingSubtitleStyle = false
    @State private var showingPicture = false
    @State private var showingSubtitleSearch = false
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var nowPlaying = NowPlaying()
    @State private var sleepTimer = SleepTimer.shared
    @State private var screenshot: SharedPage?
    /// The sheets pause the video and resume it when they close.
    @State private var resumesAfterSheet = false
    /// Held upright, the video is in a frame at the top with the panel under it.
    @State private var portrait = false
    @State private var panelTab: PlayerPanelTab = .episodes
    @State private var showingComments = false

    @Environment(\.dismiss) private var dismiss

    /// `viewModel` is evaluated once, when SwiftUI first creates this view's state. A minimized player
    /// opened again passes its `chrome` along, so speed and tracks stay as they were.
    init(
        viewModel: @autoclosure @escaping () -> VideoPlayerViewModel,
        chrome: PlayerChromeModel? = nil,
        queue: PlayerQueue? = nil,
        onNextEpisode: (() -> Void)? = nil,
        onPlayEpisode: ((String) -> Void)? = nil,
        onVerticalVideo: (() -> Void)? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel())
        _chrome = StateObject(wrappedValue: chrome ?? PlayerChromeModel())
        self.queue = queue
        self.onNextEpisode = onNextEpisode
        self.onPlayEpisode = onPlayEpisode
        self.onVerticalVideo = onVerticalVideo
    }

    var body: some View {
        PortraitPlayerLayout(isEnabled: showsPanel, isActive: $portrait) {
            player
        } panel: {
            PlayerPortraitPanel(
                episodes: viewModel.anime.episodes ?? [], currentKey: viewModel.episode.key,
                comments: commentsTarget, tab: $panelTab, play: onPlayEpisode
            )
        }
        .sheet(isPresented: $showingComments) {
            if let commentsTarget {
                CommentsView(target: commentsTarget)
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
        }
        .sheet(isPresented: $showingEpisodes, onDismiss: sheetClosed) {
            PlayerEpisodesSheet(
                episodes: viewModel.anime.episodes ?? [],
                currentKey: viewModel.episode.key,
                play: { onPlayEpisode?($0) }
            )
        }
        .sheet(isPresented: $showingSubtitleStyle) {
            SubtitleStyleSheet(delay: $viewModel.subtitleDelay)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(item: $screenshot, onDismiss: sheetClosed) { ActivityView(items: [$0.image]) }
        .sheet(isPresented: $showingPicture, onDismiss: sheetClosed) { PlayerPictureSheet().presentationDetents([.medium]) }
        .sheet(isPresented: $showingSubtitleSearch, onDismiss: sheetClosed) {
            OpenSubtitlesSheet(title: viewModel.anime.title, episode: viewModel.episode.episode.map { Int($0) }) { viewModel.selectSubtitle($0) }
        }
        .alert(
            Text("\(missingPlayer?.name ?? "") Isn't Installed"),
            isPresented: Binding(get: { missingPlayer != nil }, set: { if !$0 { missingPlayer = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Install it from the App Store to open episodes in it.")
        }
        .onChange(of: preferences.subtitleStyle) { _ in applySubtitleStyle() }
        .onChange(of: viewModel.subtitleDelay) { _ in applySubtitleStyle() }
        .onChange(of: viewModel.hasEnded) { ended in
            if ended { episodeEnded() }
        }
        .onChange(of: chrome.isPlaying) { playing in
            UIApplication.shared.isIdleTimerDisabled = playing
            updateNowPlaying()
            if playing, countdown == nil { viewModel.continued() }
        }
        .task { await watchSleepTimer() }
        // AniSkip is asked once the video's length is known, which it uses to match the cut.
        .task(id: "\(viewModel.episode.key) \(viewModel.duration > 0)") {
            aniSkipSegments = []
            guard preferences.usesAniSkip else { return }
            let found = await AniSkip.segments(
                for: viewModel.episode, of: viewModel.anime, video: viewModel.selectedVideo, length: viewModel.duration
            )
            if !Task.isCancelled { aniSkipSegments = found }
        }
        .background { keyCommands }
        .watchVideoShape(
            of: (viewModel.playbackSurface as? AVPlayerVideoPlaybackSurface)?.player,
            isOn: onVerticalVideo != nil && preferences.opensVerticalInFeed
        ) { if VerticalTitles.isVertical($0) { onVerticalVideo?() } }
    }

    /// The panel under the video, when the phone is held upright and there's something to show in it.
    private var showsPanel: Bool {
        preferences.showsPanelUnderVideo && !preferences.forcesLandscape && (onPlayEpisode != nil || commentsTarget != nil)
    }

    private var commentsTarget: CommentsTarget? { queue?.comments?(viewModel.episode.key) }

    /// Filling the screen, the video and its shading reach under the notch and the home indicator.
    private var bleed: Edge.Set { portrait ? [] : .all }

    /// A keyboard's space, arrows and escape.
    private var keyCommands: some View {
        Group {
            Button("Play or Pause") { chrome.togglePlay() }
                .keyboardShortcut(.space, modifiers: [])
            Button("Back 10 Seconds") { chrome.skip(by: -10) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("Forward 10 Seconds") { chrome.skip(by: 10) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button("Close", action: close)
                .keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private var player: some View {
        ZStack {
            Color.black.ignoresSafeArea(edges: bleed)

            switch viewModel.loadPhase {
            case .idle, .loading:
                PlayerLoadingView(title: viewModel.episode.title ?? viewModel.anime.title, close: close)
            case .failure(let error):
                PlayerErrorView(message: error, retry: { viewModel.retry() }, close: close)
            case .content:
                contentView
            }
        }
        .statusBarHidden(!controlsVisible && !portrait)
        .persistentSystemOverlays(controlsVisible || portrait ? .automatic : .hidden)
        .alert(
            "Continue Watching?",
            // The buttons answer the offer; closing the alert by itself never closes the player.
            // Some iOS versions reset this binding before running the tapped button's action,
            // so a setter that closed the player would close it on Continue and Start Over too.
            isPresented: Binding(
                get: { viewModel.resumeOffer != nil },
                set: { _ in }
            )
        ) {
            Button("Continue from \(Self.formattedTime(viewModel.resumeOffer ?? 0))") {
                viewModel.resolveResumeOffer(continueWatching: true)
            }
            Button("Start Over") {
                viewModel.resolveResumeOffer(continueWatching: false)
            }
            // Nothing is playing and the player has no controls yet, so Cancel (also the
            // escape gesture and keyboard) closes it.
            Button("Cancel", role: .cancel) {
                close()
            }
        } message: {
            Text("You stopped this episode at \(Self.formattedTime(viewModel.resumeOffer ?? 0)).")
        }
        .task {
            viewModel.start()
        }
        .onAppear {
            MiniPlayer.shared.giveWay(to: viewModel)
            viewModel.appear()
            scheduleHide()
            if preferences.forcesLandscape { OrientationLock.lockLandscape() }
            SystemVolume.shared.show()
            beginNowPlaying()
        }
        .onChange(of: viewModel.episode.key) { _ in
            viewModel.episodeDidChange()
        }
        .onChange(of: viewModel.currentTime) { now in
            skipOpeningAutomatically(at: now)
        }
        .onDisappear {
            hideTask?.cancel()
            countdownTask?.cancel()
            // A minimized episode plays on in its window.
            if !MiniPlayer.shared.isHolding(viewModel) { viewModel.disappear() }
            nowPlaying.end()
            SystemVolume.shared.hide()
            UIApplication.shared.isIdleTimerDisabled = false
            OrientationLock.release()
        }
    }

    // MARK: - States

    @ViewBuilder
    private var contentView: some View {
        if let playing = viewModel.playbackSurface as? any PlaybackControlling,
           let video = viewModel.selectedVideo {
            ZStack {
                surfaceView(playing)
                    .videoFilters()
                    .ignoresSafeArea(edges: bleed)
                    .onAppear { attach(playing) }
                    .onChange(of: ObjectIdentifier(playing)) { _ in attach(playing) }

                subtitleLayer

                gestureLayer

                if let adjustment { PlayerAdjustmentView(adjustment: adjustment) }
                messages

                if let seekFlash {
                    SeekFlashView(flash: seekFlash)
                        .allowsHitTesting(false)
                }

                if controlsVisible {
                    if locked {
                        lockedControls
                    } else {
                        controls(video: video)
                            .transition(.opacity)
                    }
                }

                if !locked, countdown == nil, let offer = skipOffer {
                    skipButton(offer)
                }

                if let countdown {
                    NextEpisodeCard(seconds: countdown, playNow: playNext, cancel: cancelCountdown)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: controlsVisible)
        } else if viewModel.resumeOffer != nil {
            // Nothing plays until Continue or Start Over is chosen.
            Color.clear
        } else {
            VStack(spacing: 16) {
                Text("No playable streams found.")
                    .foregroundStyle(.white)
                Text("The extension found no videos for this episode. An update of it, or another extension, may have them.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                ForEach(viewModel.moreServers) { server in
                    Button(server.name) { viewModel.load(server) }
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
                Button("Close", action: close)
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
            .padding(.horizontal, 32)
        }
    }

    // MARK: - Subtitles

    private var subtitleLayer: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            VStack {
                Spacer()
                if let text = viewModel.currentSubtitleText {
                    let style = preferences.subtitleStyle
                    Text(text)
                        .font(.system(size: (landscape ? 22 : 17) * style.scale, weight: style.isBold ? .semibold : .regular))
                        .foregroundStyle(style.swiftUIColor)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black, radius: 1)
                        .shadow(color: .black, radius: 2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.black.opacity(style.hasBackground ? 0.35 : 0), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.horizontal, landscape ? 60 : 16)
                        .padding(.bottom, (controlsVisible && !locked ? (landscape ? 96 : 120) : 18) + geometry.size.height * 0.6 * style.raise)
                        .animation(.easeOut(duration: 0.2), value: controlsVisible)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Skip intro

    private struct SkipOffer {
        let label: LocalizedStringKey
        let target: Double
        let isFixedJump: Bool
    }

    /// What can be skipped now: the part the source says is playing, or a jump of the chosen length
    /// early in an episode whose source doesn't give times.
    private var skipOffer: SkipOffer? {
        guard preferences.showsSkipIntro, viewModel.duration > 0, chrome.pendingSeek == nil else { return nil }
        let now = viewModel.currentTime
        if let segment = segments.first(where: { now >= $0.start && now < $0.end - 1 }) {
            let label: LocalizedStringKey = switch segment.kind {
            case .opening: "Skip Intro"
            case .ending: "Skip Ending"
            case .recap: "Skip Recap"
            }
            return SkipOffer(label: label, target: min(segment.end, viewModel.duration - 1), isFixedJump: false)
        }
        let knowsOpening = segments.contains { $0.kind == .opening }
        guard !knowsOpening, !usedFixedSkip, controlsVisible, viewModel.duration > 600, now < 300 else { return nil }
        return SkipOffer(label: "Skip Intro", target: now + Double(preferences.skipLength), isFixedJump: true)
    }

    /// The episode's skippable parts: the extension's, or else AniSkip's.
    private var segments: [Anime.Video.Segment] {
        if let own = viewModel.selectedVideo?.segments, !own.isEmpty { return own }
        return aniSkipSegments
    }

    private func skipButton(_ offer: SkipOffer) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button {
                    if offer.isFixedJump { usedFixedSkip = true }
                    chrome.seek(to: offer.target)
                } label: {
                    Label(offer.label, systemImage: "forward.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.92), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, controlsVisible ? 96 : 24)
    }

    private func skipOpeningAutomatically(at now: Double) {
        guard preferences.skipsIntroAutomatically,
              let opening = segments.first(where: {
                  $0.kind == .opening && now >= $0.start && now < $0.end - 2
              }),
              skippedOpenings.insert(opening.start).inserted else { return }
        chrome.seek(to: min(opening.end, max(viewModel.duration - 1, 0)))
    }

    // MARK: - Gestures

    private var gestureLayer: some View {
        PlayerGestureView(handlers: PlayerGestureView.Handlers(
            tap: { toggleControls() },
            doubleTap: { place in
                // The middle pauses; the sides jump.
                if place > 0.35, place < 0.65 {
                    if !locked { chrome.togglePlay() }
                } else {
                    doubleTapSeek(Double(preferences.doubleTapLength) * (place < 0.5 ? -1 : 1))
                }
            },
            holdBegan: { if !locked { chrome.hold(at: Float(preferences.holdRate)) } },
            holdEnded: { chrome.releaseHold() },
            verticalBegan: { place in beginVerticalSwipe(at: place) },
            verticalMoved: { moved in moveVerticalSwipe(moved) },
            horizontalBegan: { beginSeekSwipe() },
            horizontalMoved: { moved in moveSeekSwipe(moved) },
            swipeEnded: { endSwipe() },
            verticalEnded: { moved, speed, upright in swipedEpisodes(EpisodeSwipe.direction(moved: moved, speed: speed), upright) },
            verticalBegins: { upright in !pagesEpisodes(upright) },
            pinched: { out in if !locked { setFillsScreen(out) } }
        ))
        .ignoresSafeArea(edges: bleed)
    }

    private func beginVerticalSwipe(at place: CGFloat) {
        guard !locked, preferences.swipesBrightnessAndVolume else { return }
        if place < 0.5 {
            adjustmentStart = UIScreen.main.brightness
            adjustment = .brightness(adjustmentStart)
        } else {
            adjustmentStart = SystemVolume.shared.value
            adjustment = .volume(adjustmentStart)
        }
    }

    private func moveVerticalSwipe(_ moved: CGFloat) {
        let value = min(max(adjustmentStart + Double(moved) * 1.3, 0), 1)
        switch adjustment {
        case .brightness:
            UIScreen.main.brightness = value
            adjustment = .brightness(value)
        case .volume:
            SystemVolume.shared.value = value
            adjustment = .volume(value)
        case .seek, nil:
            break
        }
    }

    /// Upright, up and down swipes move between episodes instead.
    private func pagesEpisodes(_ upright: Bool) -> Bool {
        upright && !locked && preferences.swipesBetweenEpisodes && queue != nil
    }

    private func swipedEpisodes(_ swipe: EpisodeSwipe?, _ upright: Bool) {
        guard pagesEpisodes(upright), let swipe, let queue else { return }
        if swipe == .next, onNextEpisode != nil {
            playNext()
        } else if swipe == .previous, let before = queue.previous(before: viewModel.episode.key), let onPlayEpisode {
            cancelCountdown()
            onPlayEpisode(before)
        } else {
            viewModel.show(swipe == .next ? String(localized: "This is the last episode.") : String(localized: "This is the first episode."))
        }
    }

    private func beginSeekSwipe() {
        guard !locked, preferences.swipesToSeek, viewModel.duration > 0 else { return }
        adjustmentStart = chrome.pendingSeek ?? viewModel.currentTime
        adjustment = .seek(adjustmentStart)
    }

    /// A full-width swipe covers three minutes, or the whole of a shorter video.
    private func moveSeekSwipe(_ moved: CGFloat) {
        guard case .seek = adjustment else { return }
        let span = min(viewModel.duration, 180)
        adjustment = .seek(min(max(adjustmentStart + Double(moved) * span, 0), viewModel.duration))
    }

    private func endSwipe() {
        if case .seek(let target) = adjustment { chrome.seek(to: target) }
        adjustment = nil
    }

    private func doubleTapSeek(_ seconds: Double) {
        guard !locked else { return }
        chrome.skip(by: seconds)
        let flash = SeekFlash(seconds: seconds)
        seekFlash = flash
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            if seekFlash?.id == flash.id { seekFlash = nil }
        }
    }

    // MARK: - Surface

    @ViewBuilder
    private func surfaceView(_ playing: any PlaybackControlling) -> some View {
        if let surface = playing as? AVPlayerVideoPlaybackSurface {
            PlayerSurfaceView(player: surface.player, gravity: chrome.gravity, chrome: chrome)
        } else {
            #if canImport(Libmpv)
            if let surface = playing as? MPVPlaybackSurface { MPVSurfaceView(surface: surface) }
            #endif
        }
    }

    private func attach(_ playing: any PlaybackControlling) {
        chrome.attach(playing)
        chrome.followSubtitles(of: viewModel)
        if !(playing is AVPlayerVideoPlaybackSurface) { chrome.detachLayer() }
        #if canImport(Libmpv)
        if let pictureInPicture = (playing as? MPVPlaybackSurface)?.pictureInPicture {
            chrome.attachEnginePictureInPicture { pictureInPicture.toggle() }
        }
        #endif
        setFillsScreen(chrome.fillsScreen)
        applySubtitleStyle()
        updateNowPlaying()
    }

    private func setFillsScreen(_ fills: Bool) {
        chrome.setFillsScreen(fills)
        #if canImport(Libmpv)
        (viewModel.playbackSurface as? MPVPlaybackSurface)?.setFillsScreen(fills)
        #endif
    }

    private func applySubtitleStyle() {
        #if canImport(Libmpv)
        var style = preferences.subtitleStyle
        style.delay = viewModel.subtitleDelay
        (viewModel.playbackSurface as? MPVPlaybackSurface)?.apply(style)
        #endif
    }

    /// A stream that was replaced, the hold speed, and the server being asked.
    private var messages: some View {
        VStack(spacing: 8) {
            if let rate = chrome.heldRate {
                Label(String(format: "%gx", rate), systemImage: "forward.fill")
                    .playerMessage()
            }
            if let server = viewModel.loadingServer {
                Text("Asking \(server.name)…")
                    .playerMessage()
            }
            if let notice = viewModel.notice {
                Text(notice)
                    .playerMessage()
            }
            Spacer()
        }
        .padding(.top, 60)
        .allowsHitTesting(false)
    }

    // MARK: - End of the episode

    private func episodeEnded() {
        controlsVisible = true
        hideTask?.cancel()
        if sleepTimer.stopsAtEnd() { return }
        guard preferences.playsNext, onNextEpisode != nil else { return }
        countdownTask?.cancel()
        countdownTask = Task {
            for second in stride(from: 5, through: 1, by: -1) {
                countdown = second
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            playNext()
        }
    }

    private func playNext() {
        cancelCountdown()
        onNextEpisode?()
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }

    private func watchSleepTimer() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            if sleepTimer.isDue() {
                cancelCountdown()
                chrome.pause()
                controlsVisible = true
            }
            updateNowPlaying()
        }
    }

    // MARK: - Sheets

    private func present(_ sheet: Binding<Bool>) {
        resumesAfterSheet = chrome.isPlaying
        chrome.pause()
        sheet.wrappedValue = true
    }

    private func sheetClosed() {
        if resumesAfterSheet { chrome.play() }
        resumesAfterSheet = false
    }

    private func takeScreenshot() {
        Task {
            guard let image = await chrome.screenshot() else { return }
            resumesAfterSheet = chrome.isPlaying
            chrome.pause()
            screenshot = SharedPage(image: image)
        }
    }

    // MARK: - Lock screen

    private func beginNowPlaying() {
        var next: (@MainActor () -> Void)?
        if onNextEpisode != nil { next = { onNextEpisode?() } }
        nowPlaying.begin(
            title: episodeLabel,
            series: viewModel.anime.title,
            actions: NowPlaying.Actions(
                play: { chrome.play() },
                pause: { chrome.pause() },
                skip: { chrome.skip(by: $0) },
                seek: { chrome.seek(to: $0) },
                next: next
            )
        )
    }

    private func updateNowPlaying() {
        nowPlaying.update(
            position: viewModel.currentTime, length: viewModel.duration, isPlaying: chrome.isPlaying, rate: chrome.rate
        )
    }

    private func toggleControls() {
        controlsVisible.toggle()
        scheduleHide()
    }

    /// Hides the controls after a few seconds of playback without interaction.
    private func scheduleHide() {
        hideTask?.cancel()
        guard controlsVisible else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, chrome.isPlaying, scrubTime == nil else { return }
            controlsVisible = false
        }
    }

    // MARK: - Controls

    private func controls(video: Anime.Video) -> some View {
        ZStack {
            // Shading so white controls read over bright video.
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170)
            }
            .ignoresSafeArea(edges: bleed)
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar(video: video)
                Spacer()
                centerControls
                Spacer()
                bottomBar
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private func topBar(video: Anime.Video) -> some View {
        HStack(spacing: 12) {
            roundButton("chevron.down", label: "Minimize", action: minimize)

            VStack(alignment: .leading, spacing: 1) {
                Text(viewModel.anime.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(episodeLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)

            // The player's buttons in one pill, as on the app's other screens.
            HStack(spacing: 0) {
                if viewModel.playbackSurface is AVPlayerVideoPlaybackSurface {
                    AirPlayButton()
                        .frame(width: 44, height: 44)
                }
                if chrome.isPictureInPicturePossible {
                    iconButton("pip.enter", label: "Picture in Picture") { chrome.togglePictureInPicture() }
                }
                if onPlayEpisode != nil, !portrait {
                    iconButton("list.bullet", label: "Episodes") { present($showingEpisodes) }
                }
                if commentsTarget != nil, !portrait {
                    iconButton("text.bubble", label: "Comments") { showingComments = true }
                }
                settingsMenu(video: video)
            }
            .padding(.horizontal, 3)
            .nobuGlass(in: Capsule())

            closeButton
        }
    }

    private var episodeLabel: String {
        if let title = viewModel.episode.title, !title.isEmpty { return title }
        if let number = viewModel.episode.episode {
            return String(localized: "Episode \(Self.formattedNumber(number))")
        }
        return ""
    }

    private func settingsMenu(video: Anime.Video) -> some View {
        Menu {
            streamItems(video)
            audioItems(video)
            subtitleItems(video)
            playbackItems
            Button { present($showingSubtitleSearch) } label: { Label("Search Subtitles", systemImage: "text.magnifyingglass") }
            Button { present($showingPicture) } label: { Label("Picture", systemImage: "camera.filters") }
            ExternalPlayerMenu(video: video, pause: chrome.pause) { missingPlayer = $0 }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(Text("Playback Settings"))
        .simultaneousGesture(TapGesture().onEnded { hideTask?.cancel() })
    }

    @ViewBuilder
    private func streamItems(_ video: Anime.Video) -> some View {
        if viewModel.videos.count > 1 {
            Picker(selection: Binding(
                get: { viewModel.videos.firstIndex(where: { $0.url == video.url && $0.quality == video.quality }) ?? 0 },
                set: { index in
                    if viewModel.videos.indices.contains(index) { viewModel.selectVideo(viewModel.videos[index]) }
                }
            )) {
                ForEach(Array(viewModel.videos.enumerated()), id: \.offset) { index, item in
                    Text(item.quality).tag(index)
                }
            } label: {
                Label("Quality", systemImage: "sparkles.tv")
                Text(video.quality)
            }
            .pickerStyle(.menu)
        }

        if !viewModel.moreServers.isEmpty {
            Menu {
                ForEach(viewModel.moreServers) { server in
                    Button(server.name) { viewModel.load(server) }
                }
            } label: {
                Label("More Servers", systemImage: "server.rack")
            }
        }
    }

    @ViewBuilder
    private func audioItems(_ video: Anime.Video) -> some View {
        trackPicker(.audio, label: "Audio", systemImage: "speaker.wave.2")

        if let tracks = video.audioTracks, tracks.count > 1 {
            Picker(selection: Binding(
                get: { tracks.firstIndex(where: { $0.url == viewModel.selectedAudioTrack?.url }) ?? -1 },
                set: { index in
                    if tracks.indices.contains(index) { viewModel.selectAudioTrack(tracks[index]) }
                }
            )) {
                ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                    Text(track.language).tag(index)
                }
            } label: {
                Label("Audio", systemImage: "speaker.wave.2")
                Text(viewModel.selectedAudioTrack?.language ?? "")
            }
            .pickerStyle(.menu)
        }
    }

    @ViewBuilder
    private func subtitleItems(_ video: Anime.Video) -> some View {
        if let subtitles = video.subtitles, !subtitles.isEmpty {
            Picker(selection: Binding(
                get: { subtitles.firstIndex(where: { $0.url == viewModel.selectedSubtitle?.url }) ?? -1 },
                set: { index in
                    viewModel.selectSubtitle(subtitles.indices.contains(index) ? subtitles[index] : nil)
                }
            )) {
                Text("Off").tag(-1)
                ForEach(Array(subtitles.enumerated()), id: \.offset) { index, subtitle in
                    Text(subtitle.isHardsub
                         ? String(localized: "\(subtitle.language) (burned in)", comment: "Subtitle track drawn into the video")
                         : subtitle.language)
                        .tag(index)
                }
            } label: {
                Label("Subtitles", systemImage: "captions.bubble")
                Text(viewModel.selectedSubtitle?.language ?? String(localized: "Off"))
            }
            .pickerStyle(.menu)
        }

        trackPicker(.subtitles, label: "Built-in Subtitles", systemImage: "captions.bubble.fill")

        Button {
            showingSubtitleStyle = true
        } label: {
            Label("Subtitle Look and Delay", systemImage: "textformat.size")
        }
    }

    @ViewBuilder
    private var playbackItems: some View {
        Picker(selection: Binding(get: { chrome.rate }, set: { chrome.setRate($0) })) {
            ForEach(PlayerChromeModel.rates, id: \.self) { rate in
                Text(PlayerChromeModel.rateLabel(rate)).tag(rate)
            }
        } label: {
            Label("Speed", systemImage: "gauge.with.dots.needle.67percent")
            Text(PlayerChromeModel.rateLabel(chrome.rate))
        }
        .pickerStyle(.menu)

        Picker(selection: Binding(get: { sleepTimer.choice }, set: { sleepTimer.set($0) })) {
            Text("Off").tag(SleepTimer.Choice.off)
            ForEach(SleepTimer.minutes, id: \.self) { Text("\($0) minutes").tag(SleepTimer.Choice.minutes($0)) }
            Text("End of Episode").tag(SleepTimer.Choice.endOfEpisode)
        } label: {
            Label("Sleep Timer", systemImage: "moon.zzz")
        }
        .pickerStyle(.menu)

        Toggle(isOn: $preferences.playsNext) {
            Label("Play Next Episode", systemImage: "forward.end")
        }

        Button(action: takeScreenshot) {
            Label("Screenshot", systemImage: "camera")
        }

        Button {
            viewModel.switchEngine()
        } label: {
            Label(
                viewModel.playbackSurface is AVPlayerVideoPlaybackSurface ? "Play with mpv" : "Play with Apple's Player",
                systemImage: "arrow.triangle.swap"
            )
        }
    }

    /// Tracks inside the video, when there is a choice.
    @ViewBuilder
    private func trackPicker(_ kind: PlaybackTrack.Kind, label: LocalizedStringKey, systemImage: String) -> some View {
        let tracks = chrome.tracks.filter { $0.kind == kind }
        if tracks.count > (kind == .audio ? 1 : 0) {
            Picker(selection: Binding(
                get: { tracks.first(where: \.isSelected)?.id ?? "" },
                set: { id in
                    if let track = tracks.first(where: { $0.id == id }) {
                        chrome.select(track)
                    } else {
                        chrome.deselectSubtitles()
                    }
                }
            )) {
                if kind == .subtitles { Text("Off").tag("") }
                ForEach(tracks) { Text($0.name).tag($0.id) }
            } label: {
                Label(label, systemImage: systemImage)
                Text(tracks.first(where: \.isSelected)?.name ?? String(localized: "Off"))
            }
            .pickerStyle(.menu)
        }
    }

    private var centerControls: some View {
        HStack(spacing: 44) {
            iconButton("gobackward.10", label: "Back 10 Seconds", size: 26) { chrome.skip(by: -10); scheduleHide() }
            Button {
                chrome.togglePlay()
                scheduleHide()
            } label: {
                ZStack {
                    if chrome.isBuffering {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(1.3)
                    } else {
                        Image(systemName: chrome.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 70, height: 70)
                .background(.white.opacity(0.16), in: Circle())
            }
            .accessibilityLabel(Text(chrome.isPlaying ? "Pause" : "Play"))
            iconButton("goforward.10", label: "Forward 10 Seconds", size: 26) { chrome.skip(by: 10); scheduleHide() }
        }
    }

    private var bottomBar: some View {
        let duration = max(viewModel.duration, 0)
        let shown = scrubTime ?? chrome.pendingSeek ?? viewModel.currentTime
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(Self.formattedTime(shown))
                    .monospacedDigit()
                Slider(
                    value: Binding(
                        get: { min(shown, max(duration, 1)) },
                        set: { scrubTime = $0 }
                    ),
                    in: 0...max(duration, 1),
                    onEditingChanged: { editing in
                        if editing {
                            hideTask?.cancel()
                        } else if let target = scrubTime {
                            chrome.seek(to: target)
                            scrubTime = nil
                            scheduleHide()
                        }
                    }
                )
                .tint(.nobuAccent)
                .seekPreview(time: scrubTime, surface: viewModel.playbackSurface)
                Text(duration > 0 ? Self.formattedTime(duration) : "--:--")
                    .monospacedDigit()
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.white)

            HStack(spacing: 8) {
                pillButton("lock.fill", title: nil, label: "Lock Controls") {
                    locked = true
                    scheduleHide()
                }
                pillButton(
                    chrome.fillsScreen ? "rectangle.arrowtriangle.2.inward" : "rectangle.arrowtriangle.2.outward",
                    title: nil,
                    label: "Fill Screen"
                ) {
                    setFillsScreen(!chrome.fillsScreen)
                }
                pillButton("rotate.right", title: nil, label: "Rotate") {
                    OrientationLock.toggle()
                }
                Spacer()
                pillButton("forward.fill", title: "+\(preferences.skipLength)s", label: "Skip Forward") {
                    chrome.skip(by: Double(preferences.skipLength))
                    scheduleHide()
                }
                if let onNextEpisode {
                    pillButton("forward.end.fill", title: String(localized: "Next"), label: "Next Episode") {
                        onNextEpisode()
                    }
                }
            }
        }
    }

    private var lockedControls: some View {
        VStack {
            Spacer()
            Button {
                locked = false
                scheduleHide()
            } label: {
                Label("Unlock", systemImage: "lock.open.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(.white)
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Pieces

    private var closeButton: some View { roundButton("xmark", label: "Close", action: close) }

    private func roundButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .nobuGlass(in: Circle())
        }
        .accessibilityLabel(Text(label))
    }

    private func close() {
        viewModel.close()
        MiniPlayer.shared.release(viewModel)
        dismiss()
    }

    /// Keeps the episode playing in a small window over the rest of the app.
    private func minimize() {
        MiniPlayer.shared.minimize(viewModel, chrome: chrome, queue: queue)
        dismiss()
    }
}
