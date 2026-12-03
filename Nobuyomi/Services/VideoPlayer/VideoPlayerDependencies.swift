import AVFoundation
import Combine
import Foundation
import SourceKit

@MainActor
protocol VideoStreamLoading: AnyObject {
    func videos(for anime: Anime, episode: Anime.Episode, operation: PluginNetworkOperation) async throws -> [Anime.Video]
    /// Which of the videos plays first.
    func initialVideo(among videos: [Anime.Video]) -> Anime.Video?
    /// The person picked this one.
    func didChoose(_ video: Anime.Video)
    /// Servers that are only asked when picked.
    var moreServers: [VideoServer] { get }
    func videos(from server: VideoServer) async throws -> [Anime.Video]
}

/// A server of an episode that hasn't been asked for its videos yet.
nonisolated struct VideoServer: Identifiable, Hashable, Sendable {
    var id: String { key }
    let name: String
    let key: String
}

extension VideoStreamLoading {
    func initialVideo(among videos: [Anime.Video]) -> Anime.Video? { videos.first }
    func didChoose(_ video: Anime.Video) {}
    var moreServers: [VideoServer] { [] }
    func videos(from server: VideoServer) async throws -> [Anime.Video] { [] }
}

@MainActor
final class SourceRunnerVideoStreamLoader: VideoStreamLoading {
    let runner: SourceRunner
    private let pluginID: String
    private let contexts: PluginNetworkContexts

    init(runner: SourceRunner, pluginID: String, contexts: PluginNetworkContexts) {
        self.runner = runner
        self.pluginID = pluginID
        self.contexts = contexts
    }

    func videos(for anime: Anime, episode: Anime.Episode, operation: PluginNetworkOperation) async throws -> [Anime.Video] {
        let context = contexts.context(pluginID: pluginID, operation)
        return try await pluginCall {
            try await runner.getEpisodeVideos(anime: anime, episode: episode, context: context)
        }
    }
}

@MainActor
protocol VideoSubtitleTextLoading: AnyObject {
    func text(from urlString: String, authority: NetworkRequestAuthority?) async throws -> String
}

extension VideoSubtitleTextLoading {
    func text(from urlString: String) async throws -> String {
        try await text(from: urlString, authority: nil)
    }

    /// Downloads a subtitle file with the stream's headers (Referer, User-Agent, cookies), which many
    /// sources require for their subtitle files as for their videos.
    func text(from urlString: String, headers: [String: String]?, authority: NetworkRequestAuthority?) async throws -> String {
        if let loader = self as? URLSessionVideoSubtitleLoader {
            return try await loader.text(from: urlString, sending: headers ?? [:], authority: authority)
        }
        return try await text(from: urlString, authority: authority)
    }
}

enum VideoSubtitleLoaderError: Error {
    case invalidURL
    case nonUTF8Data
}

@MainActor
final class URLSessionVideoSubtitleLoader: VideoSubtitleTextLoading {
    private let session: URLSession
    /// Where the subtitle download gets its authority. A subtitle is part of what the viewer asked to watch, so it
    /// is foreground reading; without a provider (tests) the request is not gated.
    private let authorities: AppNetworkAuthorityProvider?

    init(session: URLSession = URLSession(configuration: .default), authorities: AppNetworkAuthorityProvider? = nil) {
        self.session = session
        self.authorities = authorities
    }

    func text(from urlString: String, authority: NetworkRequestAuthority?) async throws -> String {
        try await text(from: urlString, sending: [:], authority: authority)
    }

    func text(from urlString: String, sending headers: [String: String], authority: NetworkRequestAuthority?) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw VideoSubtitleLoaderError.invalidURL
        }
        // Downloaded subtitles are read from the device.
        if url.isFileURL {
            return try Self.decode(try Data(contentsOf: url))
        }
        var request = URLRequest(url: url)
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let transport = PolicyHTTPTransport(session: session, authority: authority ?? authorities?.authority(purpose: .foregroundReading))
        let (data, _) = try await transport.data(for: request)
        return try Self.decode(data)
    }

    /// Subtitle files come in UTF-8 most often, but also UTF-16 (with a byte order mark) and Windows-1252.
    nonisolated static func decode(_ data: Data) throws -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) {
            return text
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        if let text = String(data: data, encoding: .isoLatin1) { return text }
        throw VideoSubtitleLoaderError.nonUTF8Data
    }
}

@MainActor
protocol VideoPlaybackSurface: AnyObject {}

@MainActor
protocol VideoPlaybackPreparation: AnyObject {}

@MainActor
protocol VideoPlaybackCoordinating: AnyObject {
    var surface: (any VideoPlaybackSurface)? { get }

    /// Called when a live policy change stops admitting the playing stream, after playback was stopped.
    var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)? { get set }
    /// Called when the video can't be played, or stops being playable.
    var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)? { get set }
    /// Called when the video played to its end.
    var endHandler: (@MainActor () -> Void)? { get set }

    /// Admits and prepares `video`. A refusal by the network policy is thrown as its typed outcome before any
    /// remote asset exists; a nil result is a video that cannot be played for another reason.
    func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)?
    /// Starts playing `preparation`, from `startTime` seconds when given.
    func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
    ) -> Bool
    func play()
    func pause()
    func shutdown()
    /// Has the next `prepare` of `video` use another engine. False when it was already tried, or there is none.
    func useFallbackEngine(for video: Anime.Video) -> Bool
    /// Has the next `prepare` of `video` use the engine that isn't playing it. False when there is none.
    func toggleEngine(for video: Anime.Video) -> Bool
    /// Has the engine draw this subtitle file (nil for none). False when the app must draw it.
    func showSubtitle(_ subtitle: Anime.Subtitle?) -> Bool
    /// Plays one of the extension's separate audio files.
    func selectAudio(_ track: Anime.AudioTrack)
}

@MainActor
final class AVPlayerVideoPlaybackPreparation: VideoPlaybackPreparation {
    let item: AVPlayerItem
    let authority: NetworkRequestAuthority?

    init(item: AVPlayerItem, authority: NetworkRequestAuthority?) {
        self.item = item
        self.authority = authority
    }
}

extension VideoPlaybackCoordinating {
    var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)? {
        get { nil }
        set { _ = newValue }
    }

    var endHandler: (@MainActor () -> Void)? {
        get { nil }
        set { _ = newValue }
    }

    func useFallbackEngine(for video: Anime.Video) -> Bool { false }
    func toggleEngine(for video: Anime.Video) -> Bool { false }
    func showSubtitle(_ subtitle: Anime.Subtitle?) -> Bool { false }
    func selectAudio(_ track: Anime.AudioTrack) {}

    func prepare(video: Anime.Video) async throws -> (any VideoPlaybackPreparation)? {
        try await prepare(video: video, authority: nil)
    }
}

/// Plays through `AVPlayer`.
///
/// What the network policy can enforce here is limited by AVFoundation. It is decided before the asset is
/// constructed and again when playback is activated; the system's expensive and constrained network flags are
/// set on the asset from the same decision; and a later policy change that stops admitting the stream stops it
/// at once. AVFoundation fetches HLS playlists, segments, keys and their adaptive retries internally, without a
/// per-request or redirect hook, so none of those individual requests is checked. The two flags are the only
/// per-request control, and they are the system's rule, not the host's policy. Video playback is therefore
/// outside any strict offline guarantee.
@MainActor
final class AVPlayerVideoPlaybackCoordinator: VideoPlaybackCoordinating {
    private(set) var surface: (any VideoPlaybackSurface)?
    var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)?
    var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)?
    var endHandler: (@MainActor () -> Void)?

    private var failureObservation: NSKeyValueObservation?
    private var itemNotifications: [AnyCancellable] = []
    private var startWatch: Task<Void, Never>?
    /// How long a stream may take to start.
    static let startTimeout: TimeInterval = 25

    private var player: AVPlayer?
    private var periodicObserverToken: Any?
    private var observerGeneration: UInt64 = 0
    private var timeUpdate: (@MainActor (Double, Double) -> Void)?
    private var readyObservation: NSKeyValueObservation?
    private var policyObservation: AnyCancellable?
    private var networkObservationID: UUID?
#if DEBUG
    var onPolicyEvaluation: (() -> Void)?
#endif
    /// True from activation until the seek to the start time finishes: until then the player
    /// reports 0:00, which must not reach (and be saved by) the caller.
    private var isSeekingToStart = false

    func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)? {
        guard let url = URL(string: video.url) else { return nil }
        var options = Self.assetOptions(for: video)
        let scheme = url.scheme?.lowercased()
        let remoteAuthority = scheme == "http" || scheme == "https" ? authority : nil
        if let authority = remoteAuthority {
            // Refused before an asset exists: nothing of this stream is requested.
            try authority.check()
            options[AVURLAssetAllowsExpensiveNetworkAccessKey] = authority.admitsExpensivePath
            options[AVURLAssetAllowsConstrainedNetworkAccessKey] = authority.admitsConstrainedPath
        }
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = false
        return AVPlayerVideoPlaybackPreparation(item: item, authority: remoteAuthority)
    }

    static func assetOptions(for video: Anime.Video) -> [String: Any] {
        guard let headers = video.headers, !headers.isEmpty else { return [:] }
        return ["AVURLAssetHTTPHeaderFieldsKey": headers]
    }

    func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
    ) -> Bool {
        guard let preparation = preparation as? AVPlayerVideoPlaybackPreparation else {
            return false
        }
        // Decided again at activation: the path or the settings may have changed since preparation.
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

        timeUpdate = onTimeUpdate
        readyObservation = nil
        if let player {
            player.replaceCurrentItem(with: preparation.item)
        } else {
            let player = AVPlayer(playerItem: preparation.item)
            self.player = player
            surface = AVPlayerVideoPlaybackSurface(player: player)
        }
        installPeriodicObserverIfNeeded()
        watch(preparation.item)
        if let startTime, startTime > 0 {
            isSeekingToStart = true
            playWhenReady(preparation.item, from: startTime)
        } else {
            isSeekingToStart = false
            player?.play()
        }
        return true
    }

    // MARK: - Failure and end

    private func watch(_ item: AVPlayerItem) {
        failureObservation = item.observe(\.status, options: [.initial, .new]) { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in self?.itemStatusChanged() }
        }
        let center = NotificationCenter.default
        itemNotifications = [
            center.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: item).sink { @Sendable [weak self] _ in
                Task { @MainActor in self?.endHandler?() }
            },
            center.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: item).sink { @Sendable [weak self] _ in
                Task { @MainActor in self?.fail(self?.player?.currentItem?.error) }
            }
        ]
        startWatch?.cancel()
        startWatch = Task { [weak self] in await self?.watchStart(of: item) }
    }

    private func itemStatusChanged() {
        guard let item = player?.currentItem, item.status == .failed else { return }
        fail(item.error)
    }

    /// A stream that never starts, or plays sound without its picture (a video format AVPlayer doesn't know),
    /// counts as failed.
    private func watchStart(of item: AVPlayerItem) async {
        var played = 0.0
        for _ in 0..<Int(Self.startTimeout) {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let player, player.currentItem === item else { return }
            if item.status == .readyToPlay {
                if item.presentationSize != .zero { return }
                if player.timeControlStatus == .playing { played += 1 }
                if played >= 6 {
                    fail(nil, message: String(localized: "The video's format isn't supported."))
                    return
                }
                // Paused before the picture came: nothing to judge.
                if player.timeControlStatus == .paused, !isSeekingToStart { return }
            }
        }
        guard item.status != .readyToPlay else { return }
        fail(nil, message: String(localized: "The server didn't send the video."))
    }

    private func fail(_ error: (any Error)?, message: String? = nil) {
        startWatch?.cancel()
        failureObservation = nil
        itemNotifications = []
        let text = message ?? error?.localizedDescription ?? String(localized: "The video stopped unexpectedly.")
        var reason: AppLogMessage = ""
        if let error { reason = "\(error)" }
        failureHandler?(VideoPlaybackFailure(message: text, reason: reason.text))
    }

    private func stopWatching() {
        startWatch?.cancel()
        startWatch = nil
        failureObservation = nil
        itemNotifications = []
    }

    /// Seeks once the item can play, then starts playback; a seek before then may be dropped.
    private func playWhenReady(_ item: AVPlayerItem, from startTime: Double) {
        let target = CMTime(seconds: startTime, preferredTimescale: 600)
        readyObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            guard item.status == .readyToPlay else { return }
            Task { @MainActor [weak self] in
                guard let self, self.player?.currentItem === item, self.readyObservation != nil else {
                    return
                }
                self.readyObservation = nil
                item.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard self?.player?.currentItem === item else { return }
                        self?.isSeekingToStart = false
                        self?.player?.play()
                    }
                }
            }
        }
    }

    func play() {
        player?.play()
    }

    func pause() {
        player?.pause()
    }

    /// Best-effort stop of this stream on a source, revision or path refusal. Internal AVFoundation requests
    /// already in flight are outside the delegate boundary.
    private func observePolicy(_ authority: NetworkRequestAuthority) {
        let id = UUID()
        networkObservationID = id
        policyObservation = authority.changes.sink { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self, self.networkObservationID == id else { return }
#if DEBUG
                defer { self.onPolicyEvaluation?() }
#endif
                do {
                    try authority.checkLiveSurface()
                } catch let outcome as HostNetworkPolicyOutcome {
                    self.stopForRefusal(outcome)
                } catch {}
            }
        }
    }

    private func stopForRefusal(_ outcome: HostNetworkPolicyOutcome) {
        stopWatching()
        policyObservation = nil
        networkObservationID = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        networkRefusalHandler?(outcome)
    }

    func shutdown() {
        stopWatching()
        policyObservation = nil
        networkObservationID = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        timeUpdate = nil
        readyObservation = nil
        observerGeneration &+= 1
        if let periodicObserverToken, let player {
            player.removeTimeObserver(periodicObserverToken)
            self.periodicObserverToken = nil
        }
    }

    private func installPeriodicObserverIfNeeded() {
        guard periodicObserverToken == nil, let player else { return }
        observerGeneration &+= 1
        let generation = observerGeneration
        periodicObserverToken = player.addPeriodicTimeObserver(
            // Often enough for subtitles to follow speech.
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self,
                      self.periodicObserverToken != nil,
                      self.observerGeneration == generation,
                      !self.isSeekingToStart,
                      let timeUpdate = self.timeUpdate else { return }
                let duration = self.player?.currentItem?.duration.seconds ?? .nan
                timeUpdate(time.seconds, duration)
            }
        }
    }

    deinit {
        MainActor.assumeIsolated {
            shutdown()
        }
    }
}

@MainActor
protocol VideoPlayerProgressTracking: PluginCompletionScopeCapturing, AnyObject {
    func markEpisodeWatched(
        context: PluginCompletionContext,
        episodeID: String,
        episodeNumber: Float?
    ) async throws
    /// Seconds into `episodeID` where watching stopped, if it is the last episode watched.
    func savedPlaybackTime(media: MediaIdentity, episodeID: String) -> Double?
    func savePlaybackTime(_ seconds: Double, media: MediaIdentity, episodeID: String) async throws
}

extension ReadProgressManager: VideoPlayerProgressTracking {
    func markEpisodeWatched(
        context: PluginCompletionContext,
        episodeID: String,
        episodeNumber: Float?
    ) async throws {
        try await markAsWatched(
            context: context,
            episodeId: episodeID,
            episodeNum: episodeNumber
        )
    }

    func savedPlaybackTime(media: MediaIdentity, episodeID: String) -> Double? {
        savedPosition(media: media, chapterKey: episodeID)
    }

    func savePlaybackTime(_ seconds: Double, media: MediaIdentity, episodeID: String) async throws {
        try await savePosition(media: media, chapterKey: episodeID, position: seconds)
    }
}

@MainActor
protocol VideoPlayerHistoryRecording: AnyObject {
    func recordEpisode(of anime: Anime, episode: HistoryChapter, pluginID: String)
}

extension HistoryManager: VideoPlayerHistoryRecording {
    func recordEpisode(of anime: Anime, episode: HistoryChapter, pluginID: String) {
        recordAnime(anime, episode: episode, pluginId: pluginID)
    }
}

@MainActor
protocol VideoPlayerTrackerUpdating: AnyObject {
    func videoPlayerAnilistID(for media: MediaIdentity) -> String?
    func updateVideoProgress(media: MediaIdentity, progress: Int) async
}

extension TrackerManager: VideoPlayerTrackerUpdating {
    func videoPlayerAnilistID(for media: MediaIdentity) -> String? {
        trackerId(for: media, providerId: "anilist")
    }

    func updateVideoProgress(media: MediaIdentity, progress: Int) async {
        await updateProgress(media: media, progress: progress)
    }
}

nonisolated struct VideoPlayerPresence: Equatable, Sendable {
    let details: String
    let state: String
    let activityType: Int
    let detailsURL: String?
    let largeImageText: String
    let imageURL: String?
    let resetTimer: Bool
}

@MainActor
protocol VideoPlayerPresencePresenting: AnyObject {
    func presentVideoPlayerPresence(_ presence: VideoPlayerPresence)
    func clearVideoPlayerPresence()
}

extension DiscordRPCManager: VideoPlayerPresencePresenting {
    func presentVideoPlayerPresence(_ presence: VideoPlayerPresence) {
        setActivity(
            details: presence.details,
            state: presence.state,
            activityType: presence.activityType,
            detailsUrl: presence.detailsURL,
            largeImageText: presence.largeImageText,
            imageUrl: presence.imageURL,
            resetTimer: presence.resetTimer
        )
    }

    func clearVideoPlayerPresence() {
        clearActivity()
    }
}

@MainActor
protocol VideoPlayerPluginMetadataProviding: AnyObject {
    func videoPlayerPluginDisplayName(for pluginID: String) -> String?
}

extension PluginManager: VideoPlayerPluginMetadataProviding {
    func videoPlayerPluginDisplayName(for pluginID: String) -> String? {
        installedPlugins[pluginID]?.info.name
    }
}

@MainActor
struct PreparedVideoPlayerDependencies {
    let progress: any VideoPlayerProgressTracking
    let history: any VideoPlayerHistoryRecording
    let tracker: any VideoPlayerTrackerUpdating
    let presence: any VideoPlayerPresencePresenting
    let pluginMetadata: any VideoPlayerPluginMetadataProviding
    let subtitleLoader: any VideoSubtitleTextLoading
    let makePlaybackCoordinator: () -> any VideoPlaybackCoordinating
    let presentationLogger: any PresentationEventLogging
    /// The authority for one playback operation of a source, or nil where no network policy exists (tests, previews).
    var playbackAuthority: @MainActor (String, PluginNetworkOperation) -> NetworkRequestAuthority? = { _, _ in nil }

    static func production(
        readProgressManager: ReadProgressManager,
        historyManager: HistoryManager,
        trackerManager: TrackerManager,
        discordRPCManager: DiscordRPCManager,
        pluginManager: PluginManager,
        presentationLogger: any PresentationEventLogging
    ) -> Self {
        let contexts = pluginManager.pluginSettingsStore.networkContexts
        let authorities = AppNetworkAuthorityProvider()
        authorities.set(contexts)
        return Self(
            progress: readProgressManager,
            history: historyManager,
            tracker: trackerManager,
            presence: discordRPCManager,
            pluginMetadata: pluginManager,
            subtitleLoader: URLSessionVideoSubtitleLoader(authorities: authorities),
            makePlaybackCoordinator: { HybridVideoPlaybackCoordinator() },
            presentationLogger: presentationLogger,
            playbackAuthority: { pluginID, operation in
                NetworkRequestAuthority(contexts: contexts, context: contexts.context(pluginID: pluginID, operation))
            }
        )
    }

    static func unavailable() -> Self {
        let unavailable = UnavailableVideoPlayerDependencies()
        return Self(
            progress: unavailable,
            history: unavailable,
            tracker: unavailable,
            presence: unavailable,
            pluginMetadata: unavailable,
            subtitleLoader: unavailable,
            makePlaybackCoordinator: { UnavailableVideoPlaybackCoordinator() },
            presentationLogger: OSLogPresentationEventLogger()
        )
    }
}

@MainActor
private final class UnavailableVideoPlayerDependencies:
    VideoPlayerProgressTracking,
    VideoPlayerHistoryRecording,
    VideoPlayerTrackerUpdating,
    VideoPlayerPresencePresenting,
    VideoPlayerPluginMetadataProviding,
    VideoSubtitleTextLoading {
    func captureCompletionContext(
        media: MediaIdentity,
        mediaKey: String
    ) -> PluginCompletionContext {
        PluginCompletionContext(media: media, mediaKey: mediaKey, originatingEpoch: nil)
    }

    func markEpisodeWatched(
        context: PluginCompletionContext,
        episodeID: String,
        episodeNumber: Float?
    ) async throws {
        _ = context
        _ = episodeID
        _ = episodeNumber
    }

    func savedPlaybackTime(media: MediaIdentity, episodeID: String) -> Double? {
        _ = media
        _ = episodeID
        return nil
    }

    func savePlaybackTime(_ seconds: Double, media: MediaIdentity, episodeID: String) async throws {
        _ = seconds
        _ = media
        _ = episodeID
    }

    func recordEpisode(of anime: Anime, episode: HistoryChapter, pluginID: String) {
        _ = anime
        _ = episode
        _ = pluginID
    }

    func videoPlayerAnilistID(for media: MediaIdentity) -> String? {
        _ = media
        return nil
    }

    func updateVideoProgress(media: MediaIdentity, progress: Int) async {
        _ = media
        _ = progress
    }

    func presentVideoPlayerPresence(_ presence: VideoPlayerPresence) {
        _ = presence
    }

    func clearVideoPlayerPresence() {}

    func videoPlayerPluginDisplayName(for pluginID: String) -> String? {
        _ = pluginID
        return nil
    }

    func text(from urlString: String, authority: NetworkRequestAuthority?) async throws -> String {
        _ = urlString
        throw VideoSubtitleLoaderError.invalidURL
    }
}

@MainActor
private final class UnavailableVideoPlaybackCoordinator: VideoPlaybackCoordinating {
    var surface: (any VideoPlaybackSurface)? { nil }
    var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)?

    func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)? {
        _ = video
        _ = authority
        return nil
    }

    func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
    ) -> Bool {
        _ = preparation
        _ = startTime
        _ = onTimeUpdate
        return false
    }

    func play() {}
    func pause() {}
    func shutdown() {}
}
