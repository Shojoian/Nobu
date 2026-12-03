import Foundation
import SourceKit

/// Plays each video with the engine that suits it: AVPlayer (picture in picture, AirPlay, least battery)
/// for what it can play, and mpv for the rest.
@MainActor
final class HybridVideoPlaybackCoordinator: VideoPlaybackCoordinating {
    var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)? {
        didSet {
            apple.networkRefusalHandler = networkRefusalHandler
            other?.networkRefusalHandler = networkRefusalHandler
        }
    }
    var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)? {
        didSet {
            apple.failureHandler = reporting("AVPlayer")
            other?.failureHandler = reporting("mpv")
        }
    }
    var endHandler: (@MainActor () -> Void)? {
        didSet {
            apple.endHandler = endHandler
            other?.endHandler = endHandler
        }
    }

    private let apple = AVPlayerVideoPlaybackCoordinator()
    private var other: (any VideoPlaybackCoordinating)?
    private var isAppleActive = true
    /// Videos that didn't play with the engine first chosen for them.
    private var fallbacks: Set<String> = []

    var surface: (any VideoPlaybackSurface)? { isAppleActive ? apple.surface : other?.surface }

    private func engine(for video: Anime.Video) -> VideoEngine {
        let preferences = PlaybackPreferences.shared
        let first = VideoEngine.first(for: video, preferred: preferences.engine, stylesSubtitles: preferences.stylesSubtitles)
        guard fallbacks.contains(video.url) else { return first }
        return first == .apple ? .mpv : .apple
    }

    private func reporting(_ engine: String) -> @MainActor (VideoPlaybackFailure) -> Void {
        { [weak self] failure in
            AppLogger.player.error(
                """
                \(engine, privacy: .public) couldn't play the video: \
                \(AppLogMessage.withoutAddresses(failure.message), privacy: .public) \(failure.reason, privacy: .public)
                """
            )
            self?.failureHandler?(failure)
        }
    }

    private func mpv() -> (any VideoPlaybackCoordinating)? {
        #if canImport(Libmpv)
        if let other { return other }
        let made = MPVVideoPlaybackCoordinator()
        made.networkRefusalHandler = networkRefusalHandler
        made.failureHandler = reporting("mpv")
        made.endHandler = endHandler
        other = made
        return made
        #else
        return nil
        #endif
    }

    func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)? {
        let chosen = engine(for: video)
        let address = URL(string: video.url)
        AppLogger.player.info(
            """
            Opening \(address?.pathExtension.lowercased() ?? "", privacy: .public) from \
            \(address?.host ?? "this device", privacy: .public) with \(chosen == .mpv ? "mpv" : "AVPlayer", privacy: .public)
            """
        )
        if chosen == .mpv, let mpv = mpv() {
            return try await mpv.prepare(video: video, authority: authority)
        }
        return try await apple.prepare(video: video, authority: authority)
    }

    func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
    ) -> Bool {
        if preparation is AVPlayerVideoPlaybackPreparation {
            isAppleActive = true
            other?.shutdown()
            return apple.activate(preparation, startTime: startTime, onTimeUpdate: onTimeUpdate)
        }
        isAppleActive = false
        apple.shutdown()
        return other?.activate(preparation, startTime: startTime, onTimeUpdate: onTimeUpdate) ?? false
    }

    func useFallbackEngine(for video: Anime.Video) -> Bool {
        guard mpv() != nil, PlaybackPreferences.shared.engine == .automatic,
              URL(string: video.url)?.pathExtension.lowercased() != "movpkg" else { return false }
        return fallbacks.insert(video.url).inserted
    }

    func toggleEngine(for video: Anime.Video) -> Bool {
        guard mpv() != nil else { return false }
        if !fallbacks.insert(video.url).inserted { fallbacks.remove(video.url) }
        return true
    }

    func showSubtitle(_ subtitle: Anime.Subtitle?) -> Bool {
        isAppleActive ? false : other?.showSubtitle(subtitle) ?? false
    }

    func selectAudio(_ track: Anime.AudioTrack) {
        if !isAppleActive { other?.selectAudio(track) }
    }

    func play() {
        if isAppleActive { apple.play() } else { other?.play() }
    }

    func pause() {
        if isAppleActive { apple.pause() } else { other?.pause() }
    }

    func shutdown() {
        apple.shutdown()
        other?.shutdown()
    }
}
