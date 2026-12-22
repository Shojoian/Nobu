#if canImport(Libmpv)
import Combine
import CoreVideo
import Foundation
import SourceKit
import UIKit

/// The layer mpv draws into.
private nonisolated final class MPVLayer: CAMetalLayer {
    /// MoltenVK sets 1x1 to finish a frame; keeping that would flicker.
    override var drawableSize: CGSize {
        get { super.drawableSize }
        set {
            if newValue.width > 1, newValue.height > 1 { super.drawableSize = newValue }
        }
    }
}

/// Shows mpv's picture.
final class MPVVideoView: UIView {
    fileprivate let metalLayer = MPVLayer()
    /// Picture in picture's layer, under mpv's.
    fileprivate var underlay: CALayer? {
        didSet {
            oldValue?.removeFromSuperlayer()
            if let underlay { layer.insertSublayer(underlay, below: metalLayer) }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        metalLayer.framebufferOnly = true
        metalLayer.backgroundColor = UIColor.black.cgColor
        metalLayer.contentsScale = UIScreen.main.nativeScale
        metalLayer.frame = UIScreen.main.bounds
        layer.addSublayer(metalLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Sizes mpv's layer to the view again. mpv sets up a new output when picture in picture ends, which
    /// can leave the picture at the size or place it had before, off the player.
    func refreshDrawable() {
        setNeedsLayout()
        layoutIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.frame = bounds
        underlay?.frame = bounds
        metalLayer.drawableSize = CGSize(
            width: bounds.width * metalLayer.contentsScale,
            height: bounds.height * metalLayer.contentsScale
        )
        CATransaction.commit()
    }
}

/// mpv, as the controls use it.
@MainActor
final class MPVPlaybackSurface: PlaybackControlling {
    let view = MPVVideoView()
    private(set) var isPlaying = false
    private(set) var isBuffering = true
    private(set) var position = Double.nan
    private(set) var length = Double.nan
    private(set) var tracks: [PlaybackTrack] = []
    var onChange: (@MainActor () -> Void)?

    fileprivate var onFailure: ((String) -> Void)?
    fileprivate var onEnd: (() -> Void)?
    fileprivate var onTime: ((Double, Double) -> Void)?

    private var core: MPVCore?
    private var isPaused = false
    private var waitsForCache = false
    private var isLoaded = false
    private var pendingSeek: (@MainActor @Sendable () -> Void)?
    private var subtitleURL: String?
    private var audioURL: String?
    private var style = SubtitleStyle()
    private var backgroundObservers: [AnyCancellable] = []
    private var rate: Float = 1
    /// Nil where the device has no picture in picture.
    private(set) var pictureInPicture: MPVPictureInPicture?

    init?(certificates: String?) {
        // The person's own mpv.conf and shaders come after the app's options, so theirs win.
        var options = Self.options + MPVUserConfig.currentOptions()
        if let certificates {
            options += [("tls-ca-file", certificates), ("tls-verify", "yes")]
        }
        guard let core = MPVCore(layer: view.metalLayer, options: options, onEvent: { [weak self] event in
            Task { @MainActor [weak self] in self?.receive(event) }
        }) else { return nil }
        self.core = core
        pictureInPicture = MPVPictureInPicture.isSupported ? MPVPictureInPicture() : nil
        pictureInPicture?.surface = self
        view.underlay = pictureInPicture?.displayLayer
        // Drawing in the background isn't allowed, except into memory for picture in picture.
        backgroundObservers = [
            NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification).sink { @Sendable [weak self] _ in
                Task { @MainActor in self?.enterBackground() }
            },
            NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification).sink { @Sendable [weak self] _ in
                Task { @MainActor in
                    guard let self, self.pictureInPicture?.isActive != true else { return }
                    self.core?.set("vid", "auto")
                    self.refreshDrawableSoon()
                }
            }
        ]
    }

    #if targetEnvironment(simulator)
    private static let hwdec = "no"
    private static let copyingHwdec = "no"
    #else
    private static let hwdec = "videotoolbox"
    /// The software renderer needs frames in memory.
    private static let copyingHwdec = "videotoolbox-copy"
    #endif

    private static let kinds: [String: PlaybackTrack.Kind] = ["audio": .audio, "sub": .subtitles]

    private static let options: [(String, String)] = {
        var options: [(String, String)] = [
            ("config", "no"),
            ("terminal", "no"),
            ("idle", "yes"),
            ("keep-open", "yes"),
            ("osc", "no"),
            ("osd-level", "0"),
            ("input-default-bindings", "no"),
            ("vo", "gpu-next"),
            ("gpu-api", "vulkan"),
            ("gpu-context", "moltenvk"),
            ("profile", "fast"),
            ("video-rotate", "no"),
            ("sub-auto", "no"),
            ("audio-file-auto", "no"),
            ("cache", "yes"),
            ("demuxer-max-bytes", "64MiB"),
            ("demuxer-max-back-bytes", "24MiB"),
            ("network-timeout", "30"),
            ("hls-bitrate", "max"),
            // Servers hide segments behind other files' names.
            ("demuxer-lavf-o", "extension_picky=0,allowed_segment_extensions=ALL"),
            ("screenshot-format", "png")
        ]
        options.append(("hwdec", hwdec))
        return options
    }()

    // MARK: - Opening

    func open(_ video: Anime.Video, startTime: Double?) {
        isLoaded = false
        isPaused = false
        waitsForCache = true
        position = .nan
        length = .nan
        tracks = []
        subtitleURL = nil
        audioURL = video.audioTracks?.first?.url
        refresh()

        var headers = video.headers ?? [:]
        func take(_ name: String) -> String {
            guard let key = headers.keys.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { return "" }
            return headers.removeValue(forKey: key) ?? ""
        }
        var properties: [(String, String)] = [
            ("user-agent", take("User-Agent")),
            ("referrer", take("Referer")),
            ("start", startTime.map { String(format: "%.3f", $0) } ?? "none"),
            ("pause", "no")
        ].filter { !($0.0 == "user-agent" && $0.1.isEmpty) }
        for (name, value) in (video.options ?? [:]).sorted(by: { $0.key < $1.key }) where Self.admits(option: name) {
            properties.append((name, value))
        }
        // Compressed playlists and byte ranges are the engine's own business.
        _ = take("Accept-Encoding")
        _ = take("Range")
        core?.load(Self.address(video.url), properties: properties, lists: [
            ("http-header-fields", headers.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })
        ])
        apply(style)
    }

    /// What mpv opens: files by their path.
    private static func address(_ url: String) -> String {
        guard let parsed = URL(string: url), parsed.isFileURL else { return url }
        return parsed.path
    }

    /// Options an extension may set: how the stream is read, never files or scripts.
    static func admits(option: String) -> Bool {
        ["demuxer-lavf-", "stream-lavf-o", "force-seekable", "http-", "hls-", "user-agent", "referrer", "cookies", "tls-verify"]
            .contains { option.hasPrefix($0) } && option != "cookies-file"
    }

    private func receive(_ event: MPVCore.Event) {
        switch event {
        case .loaded:
            isLoaded = true
            if let audioURL { core?.command(["audio-add", Self.address(audioURL), "select"]) }
            if let subtitleURL { core?.command(["sub-add", Self.address(subtitleURL), "select"]) }
        case .failed(let message):
            waitsForCache = false
            onFailure?(message)
        case .ended:
            onEnd?()
        case .position(let seconds):
            position = seconds
            waitsForCache = waitsForCache && !isLoaded
            onTime?(seconds, length)
        case .length(let seconds):
            length = seconds
        case .paused(let paused):
            isPaused = paused
        case .buffering(let buffering):
            waitsForCache = buffering
        case .restarted:
            waitsForCache = false
            let landed = pendingSeek
            pendingSeek = nil
            landed?()
        case .tracks(let found):
            tracks = found.compactMap { track in
                guard !track.isExternal, let kind = Self.kinds[track.type] else { return nil }
                let language = track.language.map { Locale.current.localizedString(forIdentifier: $0) ?? $0 }
                let name = [track.title, language].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                return PlaybackTrack(
                    id: "\(track.type)-\(track.id)",
                    kind: kind,
                    name: name.isEmpty ? String(localized: "Track \(track.id)") : name,
                    isSelected: track.isSelected
                )
            }
        }
        refresh()
    }

    private func refresh() {
        isPlaying = !isPaused
        isBuffering = !isLoaded || waitsForCache
        pictureInPicture?.update(position: position, length: length, paused: isPaused, rate: rate)
        onChange?()
    }

    private func enterBackground() {
        guard pictureInPicture?.isActive != true, pictureInPicture?.isOpening != true else { return }
        core?.set("pause", "yes")
        core?.set("vid", "no")
    }

    // MARK: - Controls

    func play() {
        core?.set("pause", "no")
    }

    func pause() {
        core?.set("pause", "yes")
    }

    func seek(to seconds: Double, then: @escaping @MainActor @Sendable () -> Void) {
        pendingSeek?()
        pendingSeek = then
        core?.command(["seek", String(format: "%.3f", seconds), "absolute+exact"])
    }

    func setRate(_ rate: Float) {
        self.rate = rate
        core?.set("speed", String(format: "%.2f", rate))
    }

    // MARK: - Picture in picture

    /// Draws frames into memory for picture in picture, instead of into the view.
    func startFrames(onFrame: @escaping @Sendable (CVPixelBuffer) -> Void) async -> Bool {
        guard let core, isLoaded else { return false }
        return await core.startFrames(maxWidth: 960, hwdec: Self.copyingHwdec, onFrame: onFrame)
    }

    /// Draws into the view again, or, with the app in the background, pauses with the video off.
    func stopFrames() {
        let inBackground = UIApplication.shared.applicationState == .background
        core?.stopFrames(vo: "gpu-next", hwdec: Self.hwdec, showsVideo: !inBackground)
        if inBackground { core?.set("pause", "yes") }
        refreshDrawableSoon()
    }

    /// Puts the picture back in place once mpv's new output is up.
    private func refreshDrawableSoon() {
        Task { @MainActor [weak view] in
            for wait in [250, 750] {
                try? await Task.sleep(for: .milliseconds(wait))
                view?.refreshDrawable()
            }
        }
    }

    func setFillsScreen(_ fills: Bool) {
        core?.set("panscan", fills ? "1.0" : "0.0")
    }

    func select(_ track: PlaybackTrack) {
        let number = track.id.split(separator: "-").last.map(String.init) ?? "auto"
        core?.set(track.kind == .audio ? "aid" : "sid", number)
    }

    func deselectSubtitles() {
        core?.set("sid", "no")
    }

    /// Runs a line of mpv commands from a player button. Returns mpv's error, or nil when it worked.
    func runCommandLine(_ text: String) async -> String? {
        guard let core else { return String(localized: "The player isn't ready.") }
        return await core.commandLine(text)
    }

    /// Text from a player button, with mpv's `${property}` parts filled in.
    func expandText(_ text: String) async -> String {
        guard text.contains("${"), let core else { return text }
        return await core.expandText(text) ?? text
    }

    /// One of mpv's properties, such as "vo-configured".
    func property(_ name: String) async -> String? {
        await core?.string(name)
    }

    func screenshot() async -> UIImage? {
        guard let core else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("screenshot-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        guard await core.commandSucceeds(["screenshot-to-file", file.path, "subtitles"]) else { return nil }
        return UIImage(contentsOfFile: file.path).flatMap { image in
            // Read now: the file goes away.
            image.preparingForDisplay() ?? image
        }
    }

    // MARK: - The extension's separate files

    fileprivate func showSubtitle(_ url: String?) {
        guard url != subtitleURL else { return }
        subtitleURL = url
        guard let url else {
            core?.set("sid", "no")
            return
        }
        if isLoaded { core?.command(["sub-add", Self.address(url), "select"]) }
    }

    fileprivate func playAudio(_ url: String) {
        guard url != audioURL else { return }
        audioURL = url
        if isLoaded { core?.command(["audio-add", Self.address(url), "select"]) }
    }

    func apply(_ newStyle: SubtitleStyle) {
        style = newStyle
        core?.set("sub-scale", String(format: "%.2f", newStyle.scale))
        core?.set("sub-pos", String(format: "%.0f", 100 - newStyle.raise * 60))
        core?.set("sub-bold", newStyle.isBold ? "yes" : "no")
        core?.set("sub-color", newStyle.color)
        core?.set("sub-border-style", newStyle.hasBackground ? "background-box" : "outline-and-shadow")
        core?.set("sub-back-color", newStyle.hasBackground ? "#60000000" : "#00000000")
        core?.set("sub-delay", String(format: "%.2f", newStyle.delay))
    }

    func shutdown() {
        pictureInPicture?.end()
        backgroundObservers = []
        onFailure = nil
        onEnd = nil
        onTime = nil
        guard let core else { return }
        self.core = nil
        let view = view
        // The view stays until mpv no longer draws into it.
        core.destroy { view.removeFromSuperview() }
    }
}

@MainActor
final class MPVVideoPlaybackPreparation: VideoPlaybackPreparation {
    let video: Anime.Video
    let authority: NetworkRequestAuthority?

    init(video: Anime.Video, authority: NetworkRequestAuthority?) {
        self.video = video
        self.authority = authority
    }
}

/// Plays through mpv. The network policy is decided before a stream opens, and a later change that stops
/// admitting it stops it, as with AVPlayer.
@MainActor
final class MPVVideoPlaybackCoordinator: VideoPlaybackCoordinating {
    private(set) var surface: (any VideoPlaybackSurface)?
    var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)?
    var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)?
    var endHandler: (@MainActor () -> Void)?

    private var player: MPVPlaybackSurface?
    private var policyObservation: AnyCancellable?
    private var observationID: UUID?
    private var certificates: String?

    func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)? {
        let scheme = URL(string: video.url)?.scheme?.lowercased()
        let isRemote = scheme == "http" || scheme == "https"
        let remoteAuthority = isRemote ? authority : nil
        try remoteAuthority?.check()
        if isRemote, certificates == nil, ExtensionRuntime.shared.isBundled {
            certificates = try? await ExtensionRuntime.shared.call("certificates")
        }
        return MPVVideoPlaybackPreparation(video: video, authority: remoteAuthority)
    }

    func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
    ) -> Bool {
        guard let preparation = preparation as? MPVVideoPlaybackPreparation else { return false }
        if let authority = preparation.authority {
            do {
                try authority.check()
            } catch let outcome as HostNetworkPolicyOutcome {
                networkRefusalHandler?(outcome)
                return false
            } catch {
                return false
            }
            observePolicy(authority)
        } else {
            policyObservation = nil
        }

        guard let player = player ?? MPVPlaybackSurface(certificates: certificates) else {
            failureHandler?(VideoPlaybackFailure(message: String(localized: "The video engine didn't start.")))
            return false
        }
        self.player = player
        surface = player
        player.onTime = { onTimeUpdate($0, $1) }
        player.onEnd = { [weak self] in self?.endHandler?() }
        player.onFailure = { [weak self] message in
            self?.failureHandler?(VideoPlaybackFailure(message: message))
        }
        player.apply(PlaybackPreferences.shared.subtitleStyle)
        player.open(preparation.video, startTime: startTime)
        return true
    }

    private func observePolicy(_ authority: NetworkRequestAuthority) {
        let id = UUID()
        observationID = id
        policyObservation = authority.changes.sink { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self, self.observationID == id else { return }
                do {
                    try authority.checkLiveSurface()
                } catch let outcome as HostNetworkPolicyOutcome {
                    self.shutdown()
                    self.networkRefusalHandler?(outcome)
                } catch {}
            }
        }
    }

    func play() { player?.play() }
    func pause() { player?.pause() }

    func showSubtitle(_ subtitle: Anime.Subtitle?) -> Bool {
        guard let player else { return false }
        player.showSubtitle(subtitle?.url)
        return true
    }

    func selectAudio(_ track: Anime.AudioTrack) {
        player?.playAudio(track.url)
    }

    func shutdown() {
        policyObservation = nil
        observationID = nil
        player?.shutdown()
        player = nil
        surface = nil
    }

    deinit {
        MainActor.assumeIsolated {
            shutdown()
        }
    }
}
#endif
