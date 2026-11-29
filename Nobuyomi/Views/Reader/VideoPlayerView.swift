import AVKit
import Combine
import SwiftUI
import SourceKit

/// The episode player: the video, Nobuyomi's own controls (laid out inside the safe area, so nothing is
/// clipped by the notch or the home indicator), subtitles drawn over the video, picture in picture and AirPlay.
struct VideoPlayerView: View {
    @StateObject private var viewModel: VideoPlayerViewModel
    @StateObject private var chrome = PlayerChromeModel()
    /// Plays the next episode; nil when there is none.
    private let onNextEpisode: (() -> Void)?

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

    @Environment(\.dismiss) private var dismiss

    /// `viewModel` is evaluated once, when SwiftUI first creates this view's state.
    init(
        viewModel: @autoclosure @escaping () -> VideoPlayerViewModel,
        onNextEpisode: (() -> Void)? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onNextEpisode = onNextEpisode
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch viewModel.loadPhase {
            case .idle, .loading:
                loadingView
            case .failure(let error):
                errorView(error)
            case .content:
                contentView
            }
        }
        .statusBarHidden(!controlsVisible)
        .persistentSystemOverlays(controlsVisible ? .automatic : .hidden)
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
            viewModel.appear()
            scheduleHide()
            if preferences.forcesLandscape { OrientationLock.lockLandscape() }
        }
        .onChange(of: viewModel.episode.key) { _ in
            viewModel.episodeDidChange()
        }
        .onChange(of: viewModel.currentTime) { now in
            skipOpeningAutomatically(at: now)
        }
        .onDisappear {
            hideTask?.cancel()
            viewModel.disappear()
            OrientationLock.release()
        }
    }

    // MARK: - States

    private var loadingView: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 14) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(1.4)
                Text(viewModel.episode.title ?? viewModel.anime.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text("Finding video streams…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            closeButton
                .padding(12)
        }
    }

    private func errorView(_ error: String) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 18) {
                Image(systemName: "play.slash.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.white.opacity(0.8))
                Text("This episode didn't load")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                Button("Close", action: close)
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            closeButton
                .padding(12)
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if let surface = viewModel.playbackSurface as? AVPlayerVideoPlaybackSurface,
           let video = viewModel.selectedVideo {
            ZStack {
                PlayerSurfaceView(player: surface.player, gravity: chrome.gravity, chrome: chrome)
                    .ignoresSafeArea()
                    .onAppear { chrome.attach(surface.player) }
                    .onChange(of: ObjectIdentifier(surface.player)) { _ in chrome.attach(surface.player) }

                subtitleLayer

                gestureLayer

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

                if !locked, let offer = skipOffer {
                    skipButton(offer)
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
                Button("Close", action: close)
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
        }
    }

    // MARK: - Subtitles

    private var subtitleLayer: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            VStack {
                Spacer()
                if let text = viewModel.currentSubtitleText {
                    Text(text)
                        .font(.system(size: landscape ? 22 : 17, weight: .semibold, design: .default))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black, radius: 1)
                        .shadow(color: .black, radius: 2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.horizontal, landscape ? 60 : 16)
                        .padding(.bottom, controlsVisible && !locked ? (landscape ? 96 : 120) : 18)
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
        let segments = viewModel.selectedVideo?.segments ?? []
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
              let opening = viewModel.selectedVideo?.segments?.first(where: {
                  $0.kind == .opening && now >= $0.start && now < $0.end - 2
              }),
              skippedOpenings.insert(opening.start).inserted else { return }
        chrome.seek(to: min(opening.end, max(viewModel.duration - 1, 0)))
    }

    // MARK: - Gestures

    /// Tap shows or hides the controls; a double tap on either half seeks 10 seconds.
    private var gestureLayer: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { doubleTapSeek(-10) }
                .onTapGesture { toggleControls() }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { doubleTapSeek(10) }
                .onTapGesture { toggleControls() }
        }
        .ignoresSafeArea()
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
            .ignoresSafeArea()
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
            closeButton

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

            AirPlayButton()
                .frame(width: 32, height: 32)

            if chrome.isPictureInPicturePossible {
                iconButton("pip.enter", label: "Picture in Picture") { chrome.togglePictureInPicture() }
            }

            settingsMenu(video: video)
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

            Picker(selection: Binding(get: { chrome.rate }, set: { chrome.setRate($0) })) {
                ForEach(PlayerChromeModel.rates, id: \.self) { rate in
                    Text(PlayerChromeModel.rateLabel(rate)).tag(rate)
                }
            } label: {
                Label("Speed", systemImage: "gauge.with.dots.needle.67percent")
                Text(PlayerChromeModel.rateLabel(chrome.rate))
            }
            .pickerStyle(.menu)
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.14), in: Circle())
        }
        .accessibilityLabel(Text("Playback Settings"))
        .simultaneousGesture(TapGesture().onEnded { hideTask?.cancel() })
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
                .tint(.accentColor)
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
                    chrome.gravity == .resizeAspectFill ? "rectangle.arrowtriangle.2.inward" : "rectangle.arrowtriangle.2.outward",
                    title: nil,
                    label: "Fill Screen"
                ) {
                    chrome.toggleGravity()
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

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "chevron.down")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.14), in: Circle())
        }
        .accessibilityLabel(Text("Close"))
    }

    private func iconButton(_ systemImage: String, label: LocalizedStringKey, size: CGFloat = 17, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size + 19, height: size + 19)
                .background(.white.opacity(size > 20 ? 0 : 0.14), in: Circle())
        }
        .accessibilityLabel(Text(label))
    }

    private func pillButton(_ systemImage: String, title: String?, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                if let title { Text(title) }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, title == nil ? 10 : 12)
            .padding(.vertical, 7)
            .background(.white.opacity(0.16), in: Capsule())
        }
        .accessibilityLabel(Text(label))
    }

    private func close() {
        viewModel.close()
        dismiss()
    }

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

// MARK: - Seek flash

private struct SeekFlash: Equatable {
    let id = UUID()
    let seconds: Double
}

private struct SeekFlashView: View {
    let flash: SeekFlash

    var body: some View {
        HStack {
            if flash.seconds > 0 { Spacer() }
            Label(
                flash.seconds > 0 ? "+\(Int(flash.seconds))s" : "\(Int(flash.seconds))s",
                systemImage: flash.seconds > 0 ? "goforward" : "gobackward"
            )
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.black.opacity(0.45), in: Capsule())
            .padding(.horizontal, 48)
            if flash.seconds < 0 { Spacer() }
        }
    }
}

// MARK: - Player model

/// The player's state for the controls: playing or not, buffering, speed, fit or fill, a seek in flight,
/// and picture in picture.
final class PlayerChromeModel: ObservableObject {
    static let rates: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]

    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published private(set) var rate: Float = 1
    @Published private(set) var gravity: AVLayerVideoGravity = .resizeAspect
    /// Where a seek is going, until it lands, so the scrubber doesn't jump back.
    @Published private(set) var pendingSeek: Double?
    @Published private(set) var isPictureInPicturePossible = false

    private weak var player: AVPlayer?
    private var statusObservation: NSKeyValueObservation?
    private var pictureInPicture: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?

    func attach(_ player: AVPlayer) {
        guard self.player !== player else { return }
        self.player = player
        // Playback (not ambient) audio keeps sound with the mute switch on and allows picture in picture.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        statusObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { @Sendable [weak self] _, _ in
            // AVFoundation may call this on any thread.
            Task { @MainActor [weak self] in self?.refreshStatus() }
        }
    }

    private func refreshStatus() {
        let status = player?.timeControlStatus ?? .paused
        isPlaying = status != .paused
        isBuffering = status == .waitingToPlayAtSpecifiedRate
    }

    func attachLayer(_ layer: AVPlayerLayer) {
        guard pictureInPicture == nil, AVPictureInPictureController.isPictureInPictureSupported(),
              let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        pictureInPicture = controller
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { @Sendable [weak self] _, change in
            // From the change, not the controller: AVKit may only allow reading it on the main actor.
            let possible = change.newValue ?? false
            Task { @MainActor [weak self] in
                self?.isPictureInPicturePossible = possible
            }
        }
    }

    func togglePlay() {
        guard let player else { return }
        if player.timeControlStatus == .paused {
            player.playImmediately(atRate: rate)
        } else {
            player.pause()
        }
    }

    func skip(by seconds: Double) {
        guard let player else { return }
        let now = pendingSeek ?? player.currentTime().seconds
        guard now.isFinite else { return }
        var target = max(0, now + seconds)
        let duration = player.currentItem?.duration.seconds ?? .nan
        if duration.isFinite, duration > 0 { target = min(target, duration - 1) }
        seek(to: target)
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        pendingSeek = seconds
        let target = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                if self?.pendingSeek == seconds { self?.pendingSeek = nil }
            }
        }
    }

    func setRate(_ newRate: Float) {
        rate = newRate
        guard let player else { return }
        player.defaultRate = newRate
        if player.timeControlStatus != .paused { player.rate = newRate }
    }

    func toggleGravity() {
        gravity = gravity == .resizeAspect ? .resizeAspectFill : .resizeAspect
    }

    func togglePictureInPicture() {
        guard let pictureInPicture else { return }
        if pictureInPicture.isPictureInPictureActive {
            pictureInPicture.stopPictureInPicture()
        } else {
            pictureInPicture.startPictureInPicture()
        }
    }

    static func rateLabel(_ rate: Float) -> String {
        rate == 1 ? String(localized: "Normal") : String(format: "%gx", rate)
    }
}

// MARK: - Video surface

/// The video, drawn by an AVPlayerLayer, which also backs picture in picture.
private struct PlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    let gravity: AVLayerVideoGravity
    let chrome: PlayerChromeModel

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = gravity
        chrome.attachLayer(view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
        if view.playerLayer.videoGravity != gravity { view.playerLayer.videoGravity = gravity }
    }
}

private final class PlayerLayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        (layer as? AVPlayerLayer) ?? AVPlayerLayer()
    }
}

/// The system AirPlay button.
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor.tintColor
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
