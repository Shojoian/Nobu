import AVKit
import Combine
import MediaPlayer
import Observation
import SourceKit
import SwiftUI

/// The player's state for the controls: playing or not, buffering, speed, fit or fill, a seek in flight,
/// tracks, and picture in picture.
final class PlayerChromeModel: ObservableObject {
    static let rates: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published private(set) var rate: Float = 1
    @Published private(set) var fillsScreen = false
    /// Where a seek is going, until it lands, so the scrubber doesn't jump back.
    @Published private(set) var pendingSeek: Double?
    @Published private(set) var isPictureInPicturePossible = false
    /// Audio and subtitle tracks inside the video.
    @Published private(set) var tracks: [PlaybackTrack] = []
    /// The speed while a finger holds the video.
    @Published private(set) var heldRate: Float?

    private weak var surface: (any PlaybackControlling)?
    private var pictureInPicture: AVPictureInPictureController?
    /// Starts or stops picture in picture run by the engine itself (mpv).
    private var engineToggle: (@MainActor () -> Void)?
    private var possibleObservation: NSKeyValueObservation?
    /// Picture in picture that draws the subtitles, for a subtitle file on Apple's player.
    private var subtitled: SubtitledPictureInPicture?
    private weak var host: PlayerLayerView?
    private var usesOverlaySubtitles = false
    private var subtitleWatch: AnyCancellable?

    var gravity: AVLayerVideoGravity { fillsScreen ? .resizeAspectFill : .resizeAspect }

    func attach(_ newSurface: any PlaybackControlling) {
        guard surface !== newSurface else { return }
        surface?.onChange = nil
        surface = newSurface
        pendingSeek = nil
        // Playback (not ambient) audio keeps sound with the mute switch on and allows picture in picture.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        newSurface.onChange = { [weak self] in self?.refresh() }
        if rate != 1 { newSurface.setRate(rate) }
        refresh()
    }

    private func refresh() {
        guard let surface else { return }
        if isPlaying != surface.isPlaying { isPlaying = surface.isPlaying }
        if isBuffering != surface.isBuffering { isBuffering = surface.isBuffering }
        if tracks != surface.tracks { tracks = surface.tracks }
    }

    func attachLayer(_ layer: AVPlayerLayer, in view: PlayerLayerView? = nil) {
        if let view, view !== host {
            if subtitled?.isInUse != true { endSubtitledPictureInPicture() }
            host = view
        }
        defer { refreshSubtitledPictureInPicture() }
        guard AVPictureInPictureController.isPictureInPictureSupported(),
              let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        engineToggle = nil
        pictureInPicture = controller
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { @Sendable [weak self] _, change in
            // From the change, not the controller: AVKit may only allow reading it on the main actor.
            let possible = change.newValue ?? false
            Task { @MainActor [weak self] in
                self?.isPictureInPicturePossible = possible
            }
        }
    }

    func detachLayer() {
        endSubtitledPictureInPicture()
        host = nil
        possibleObservation = nil
        pictureInPicture = nil
        engineToggle = nil
        isPictureInPicturePossible = false
    }

    /// Picture in picture the engine runs itself; it starts once the engine's frames are ready.
    func attachEnginePictureInPicture(toggle: @escaping @MainActor () -> Void) {
        detachLayer()
        engineToggle = toggle
        isPictureInPicturePossible = true
    }

    func togglePlay() {
        guard let surface else { return }
        if surface.isPlaying { surface.pause() } else { surface.play() }
    }

    func play() { surface?.play() }
    func pause() { surface?.pause() }

    func skip(by seconds: Double) {
        guard let surface else { return }
        let now = pendingSeek ?? surface.position
        guard now.isFinite else { return }
        seek(to: now + seconds)
    }

    func seek(to seconds: Double) {
        guard let surface else { return }
        var target = max(0, seconds)
        let length = surface.length
        if length.isFinite, length > 0 { target = min(target, max(length - 1, 0)) }
        pendingSeek = target
        surface.seek(to: target) { [weak self] in
            if self?.pendingSeek == target { self?.pendingSeek = nil }
        }
    }

    func setRate(_ newRate: Float) {
        rate = newRate
        surface?.setRate(newRate)
    }

    /// Plays faster while a finger stays on the video.
    func hold(at newRate: Float) {
        guard isPlaying, newRate != 1 else { return }
        heldRate = newRate
        surface?.setRate(newRate)
    }

    func releaseHold() {
        guard heldRate != nil else { return }
        heldRate = nil
        surface?.setRate(rate)
    }

    func setFillsScreen(_ fills: Bool) {
        guard fills != fillsScreen else { return }
        fillsScreen = fills
    }

    func select(_ track: PlaybackTrack) { surface?.select(track) }
    func deselectSubtitles() { surface?.deselectSubtitles() }
    func screenshot() async -> UIImage? { await surface?.screenshot() }

    func togglePictureInPicture() {
        if let engineToggle {
            engineToggle()
            return
        }
        if let subtitled {
            subtitled.toggle()
            return
        }
        guard let pictureInPicture else { return }
        if pictureInPicture.isPictureInPictureActive {
            pictureInPicture.stopPictureInPicture()
        } else {
            pictureInPicture.startPictureInPicture()
        }
    }

    // MARK: - Subtitles in picture in picture

    /// Keeps picture in picture's subtitles in step with the ones the player draws over the video.
    func followSubtitles(of viewModel: VideoPlayerViewModel) {
        subtitleWatch = viewModel.$selectedSubtitle.combineLatest(viewModel.$currentSubtitleText)
            .sink { [weak self] subtitle, text in
                guard let self else { return }
                let overlay = subtitle.map { !$0.isHardsub } ?? false
                if overlay != self.usesOverlaySubtitles {
                    self.usesOverlaySubtitles = overlay
                    self.refreshSubtitledPictureInPicture()
                }
                self.subtitled?.show(text)
            }
    }

    /// With a subtitle file on Apple's player, picture in picture draws the subtitles itself;
    /// otherwise the player's own picture in picture runs, which shows the stream's subtitles.
    private func refreshSubtitledPictureInPicture() {
        // The next episode, or another stream, plays on a new player.
        if let subtitled, !subtitled.isInUse, subtitled.player !== host?.playerLayer.player {
            endSubtitledPictureInPicture()
        }
        let wanted = usesOverlaySubtitles && PlaybackPreferences.shared.subtitlesInPictureInPicture
        if wanted, let host, subtitled == nil,
           let player = host.playerLayer.player,
           let made = SubtitledPictureInPicture(player: player, playerLayer: host.playerLayer) {
            subtitled = made
            host.overlay = made.displayLayer
        } else if !wanted, subtitled?.isInUse != true {
            endSubtitledPictureInPicture()
        }
        pictureInPicture?.canStartPictureInPictureAutomaticallyFromInline = subtitled == nil
    }

    private func endSubtitledPictureInPicture() {
        subtitled?.end()
        if let subtitled, host?.overlay === subtitled.displayLayer { host?.overlay = nil }
        subtitled = nil
        pictureInPicture?.canStartPictureInPictureAutomaticallyFromInline = true
    }

    static func rateLabel(_ rate: Float) -> String {
        rate == 1 ? String(localized: "Normal") : String(format: "%gx", rate)
    }
}

// MARK: - Lock screen

/// What the lock screen and Control Center show and do for the playing episode.
final class NowPlaying {
    struct Actions {
        let play: @MainActor () -> Void
        let pause: @MainActor () -> Void
        let skip: @MainActor (Double) -> Void
        let seek: @MainActor (Double) -> Void
        let next: (@MainActor () -> Void)?
    }

    /// The lock screen shows the player that began last: minimizing or opening a player again shows
    /// the next one before the last is gone.
    private static var current: ObjectIdentifier?

    private var actions: Actions?
    private var targets: [(MPRemoteCommand, Any)] = []
    private var info: [String: Any] = [:]

    func begin(title: String, series: String, actions: Actions) {
        end()
        Self.current = ObjectIdentifier(self)
        self.actions = actions
        info = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: series,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        add(center.playCommand) { $0.play() }
        add(center.pauseCommand) { $0.pause() }
        add(center.skipForwardCommand) { $0.skip(10) }
        add(center.skipBackwardCommand) { $0.skip(-10) }
        if actions.next != nil { add(center.nextTrackCommand) { $0.next?() } }
        center.changePlaybackPositionCommand.isEnabled = true
        let target = center.changePlaybackPositionCommand.addTarget { @Sendable [weak self] event in
            guard let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            Task { @MainActor [weak self] in self?.actions?.seek(seconds) }
            return .success
        }
        targets.append((center.changePlaybackPositionCommand, target))
    }

    private func add(_ command: MPRemoteCommand, _ run: @escaping @MainActor @Sendable (Actions) -> Void) {
        command.isEnabled = true
        let target = command.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in
                if let actions = self?.actions { run(actions) }
            }
            return .success
        }
        targets.append((command, target))
    }

    func update(position: Double, length: Double, isPlaying: Bool, rate: Float) {
        guard actions != nil, Self.current == ObjectIdentifier(self) else { return }
        if length > 0 { info[MPMediaItemPropertyPlaybackDuration] = length }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = position
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? Double(rate) : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    func setArtwork(_ image: UIImage) {
        guard actions != nil, Self.current == ObjectIdentifier(self) else { return }
        info[MPMediaItemPropertyArtwork] = Self.artwork(image)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// The system asks for the picture on its own threads.
    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
    }

    func end() {
        guard actions != nil else { return }
        actions = nil
        for (command, target) in targets { command.removeTarget(target) }
        targets = []
        guard Self.current == ObjectIdentifier(self) else { return }
        Self.current = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}

// MARK: - Volume

/// The device's volume, which only the system's own slider can change.
final class SystemVolume {
    static let shared = SystemVolume()
    private let view = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 1, height: 1))

    /// Players on screen: going to the next episode shows one before the last is gone.
    private var users = 0

    private var slider: UISlider? { view.subviews.compactMap { $0 as? UISlider }.first }

    /// Puts the slider on screen (out of sight), which also hides the system's volume display.
    func show() {
        users += 1
        guard view.superview == nil else { return }
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        view.alpha = 0.01
        window?.addSubview(view)
    }

    func hide() {
        users = max(users - 1, 0)
        if users == 0 { view.removeFromSuperview() }
    }

    var value: Double {
        get { Double(AVAudioSession.sharedInstance().outputVolume) }
        set { slider?.value = Float(min(max(newValue, 0), 1)) }
    }
}

// MARK: - Sleep timer

/// Stops playback after a while, across episodes.
@Observable
final class SleepTimer {
    static let shared = SleepTimer()

    nonisolated enum Choice: Hashable, Sendable {
        case off
        case minutes(Int)
        case endOfEpisode
    }

    private(set) var choice: Choice = .off
    private(set) var deadline: Date?

    static let minutes = [15, 30, 45, 60, 90]

    func set(_ newChoice: Choice) {
        choice = newChoice
        if case .minutes(let count) = newChoice {
            deadline = Date().addingTimeInterval(TimeInterval(count * 60))
        } else {
            deadline = nil
        }
    }

    /// Whether time is up; that also turns the timer off.
    func isDue() -> Bool {
        guard let deadline, deadline < Date() else { return false }
        set(.off)
        return true
    }

    /// Whether the end of an episode stops playback; that also turns the timer off.
    func stopsAtEnd() -> Bool {
        guard choice == .endOfEpisode else { return false }
        set(.off)
        return true
    }
}
