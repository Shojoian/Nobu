import Combine
import Foundation
import SourceKit

enum VideoPlayerLoadPhase: Equatable {
    case idle
    case loading
    case content
    case failure(String)
}

@MainActor
final class VideoPlayerViewModel: ObservableObject {
    @Published private(set) var loadPhase: VideoPlayerLoadPhase = .idle
    @Published private(set) var videos: [Anime.Video] = []
    @Published private(set) var selectedVideo: Anime.Video?
    @Published private(set) var selectedAudioTrack: Anime.AudioTrack?
    @Published private(set) var selectedSubtitle: Anime.Subtitle?
    @Published private(set) var parsedSubtitles: [VTTCue] = []
    @Published private(set) var currentSubtitleText: String?
    /// Where playback is and how long the video runs, in seconds; 0 until known.
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var playbackSurface: (any VideoPlaybackSurface)?
    @Published private(set) var hasTrackedProgress = false
    /// A saved time in seconds to offer when the episode opens; the view asks whether to
    /// continue from it or start over, and nothing plays until it is answered.
    @Published private(set) var resumeOffer: Double?
    /// A short message over the video: a stream failed and another one is being tried.
    @Published private(set) var notice: String?
    /// The episode played to its end.
    @Published private(set) var hasEnded = false
    /// Subtitles show this many seconds later (or, negative, earlier).
    @Published var subtitleDelay: Double = 0
    /// Servers that weren't asked yet.
    @Published private(set) var moreServers: [VideoServer] = []
    /// The server being asked.
    @Published private(set) var loadingServer: VideoServer?

    let streamLoader: any VideoStreamLoading
    let pluginID: String
    let anime: Anime
    let episode: Anime.Episode
    let playbackCoordinator: any VideoPlaybackCoordinating

    private let dependencies: PreparedVideoPlayerDependencies
    private let mediaIdentity: MediaIdentity
    /// Captured once per player session; every episode in the session shares it.
    private let completionContext: PluginCompletionContext

    private var isActive = true
    private var streamAuthority: NetworkRequestAuthority?
    private var hasPresentedPresence = false
    private var sessionID = UUID()
    private var preparationGeneration: UInt64 = 0
    private var activePlaybackGeneration: UInt64 = 0

    private var streamLoadTask: Task<Void, Never>?
    private var preparationTask: Task<Void, Never>?
    private var subtitleTask: Task<Void, Never>?
    private var progressTask: Task<Void, Never>?

    private var streamLoadOperationID: UUID?
    private var preparationOperationID: UUID?
    private var subtitleOperationID: UUID?
    private var progressOperationID: UUID?
    private var activeSubtitleToken: VideoSubtitleToken?
    private var finalizedLogOperations = Set<UUID>()
    private var deferredActivation: (
        preparation: any VideoPlaybackPreparation,
        session: UUID,
        generation: UInt64
    )?
    private var lastKnownTime: Double?
    /// Where a resumed episode starts, for a stream that takes over before any other played.
    private var resumeTime: Double?
    private var failedVideos: Set<Anime.Video> = []
    private var noticeTask: Task<Void, Never>?
    private var lastSavedTime: Double?
    /// Time writes run one after another so an older write cannot land after a newer one.
    private var timeWriteTask: Task<Void, Never>?

    /// Saved times shorter than this start from the beginning without asking.
    static let minimumResumeTime: Double = 5
    /// How much playback passes between saves of the current time.
    static let timeSaveInterval: Double = 5

#if DEBUG
    private var testingOperationTasks: [UUID: Task<Void, Never>] = [:]
#endif

    init(
        streamLoader: any VideoStreamLoading,
        pluginID: String,
        anime: Anime,
        episode: Anime.Episode,
        dependencies: PreparedVideoPlayerDependencies
    ) {
        self.streamLoader = streamLoader
        self.pluginID = pluginID
        self.anime = anime
        self.episode = episode
        self.dependencies = dependencies
        mediaIdentity = MediaIdentity(pluginId: pluginID, canonicalMediaId: anime.key, mediaKind: .anime)
        completionContext = dependencies.progress.captureCompletionContext(
            media: mediaIdentity,
            mediaKey: anime.key
        )
        playbackCoordinator = dependencies.makePlaybackCoordinator()
        playbackCoordinator.networkRefusalHandler = { [weak self] outcome in
            self?.playbackWasRefused(outcome)
        }
        playbackCoordinator.failureHandler = { [weak self] failure in
            self?.playbackFailed(failure)
        }
        playbackCoordinator.endHandler = { [weak self] in
            self?.playbackEnded()
        }
    }

    // MARK: - Presentation lifecycle

    func start() {
        guard isActive else { return }
        switch loadPhase {
        case .content, .failure:
            return
        case .loading:
            if streamLoadOperationID != nil || preparationOperationID != nil { return }
        case .idle:
            break
        }
        beginStreamLoad()
    }

    func appear() {
        let shouldRestartLoad = !isActive && loadPhase == .loading
        if !isActive {
            isActive = true
            sessionID = UUID()
        }
        hasPresentedPresence = true
        presentPresence(resetTimer: true)
        if shouldRestartLoad {
            beginStreamLoad()
        }
    }

    func episodeDidChange() {
        guard isActive, hasPresentedPresence else { return }
        presentPresence(resetTimer: false)
    }

    func close() {
        playbackCoordinator.pause()
    }

    func disappear() {
        guard isActive else { return }
        // Keep where watching stopped, unless the episode was already counted as watched.
        if !hasTrackedProgress, let lastKnownTime {
            saveTime(lastKnownTime)
        }
        isActive = false
        hasPresentedPresence = false
        noticeTask?.cancel()
        sessionID = UUID()
        resumeOffer = nil
        deferredActivation = nil
        cancelStreamLoad(outcome: .cancelled)
        cancelPreparation(outcome: .cancelled)
        cancelSubtitleLoad(outcome: .cancelled)
        cancelProgress(outcome: .cancelled)
        playbackCoordinator.shutdown()
        dependencies.presence.clearVideoPlayerPresence()
    }

    /// Answers `resumeOffer`: continue from the saved time, or start from the beginning.
    func resolveResumeOffer(continueWatching: Bool) {
        guard isActive,
              let offer = resumeOffer,
              let deferred = deferredActivation,
              deferred.session == sessionID,
              deferred.generation == preparationGeneration else { return }
        resumeOffer = nil
        deferredActivation = nil
        if !continueWatching {
            // Saved now, so closing before the next periodic save does not ask again.
            lastKnownTime = 0
            saveTime(0)
        } else {
            resumeTime = offer
        }
        _ = activate(
            deferred.preparation,
            startTime: continueWatching ? offer : nil,
            session: deferred.session,
            generation: deferred.generation
        )
    }

    // MARK: - Selection intents

    func selectVideo(_ video: Anime.Video) {
        guard isActive else { return }
        failedVideos.remove(video)
        streamLoader.didChoose(video)
        switchTo(video)
    }

    private func switchTo(_ video: Anime.Video) {
        selectedVideo = video
        hasEnded = false
        if let tracks = video.audioTracks, !tracks.contains(where: { $0.url == selectedAudioTrack?.url }) {
            selectedAudioTrack = tracks.first { $0.language == selectedAudioTrack?.language } ?? tracks.first
        }
        // Another server's subtitles are other files: the same language goes on.
        if let shown = selectedSubtitle, let subtitles = video.subtitles, !subtitles.contains(shown) {
            selectedSubtitle = subtitles.first { $0.language == shown.language } ?? Self.preferredSubtitle(in: subtitles)
        }
        beginPreparation(for: video, completesInitialLoad: false)
    }

    /// Starts over after a failure.
    func retry() {
        guard isActive, case .failure = loadPhase else { return }
        failedVideos = []
        notice = nil
        selectedVideo = nil
        loadPhase = .idle
        start()
    }

    /// Asks a server that wasn't asked yet, and plays its first video.
    func load(_ server: VideoServer) {
        guard isActive, loadingServer == nil else { return }
        loadingServer = server
        let session = sessionID
        Task { [weak self, streamLoader] in
            let found = try? await streamLoader.videos(from: server)
            guard let self, self.sessionID == session else { return }
            self.loadingServer = nil
            self.moreServers.removeAll { $0 == server }
            guard let found, let first = found.first else {
                self.show(String(localized: "\(server.name) has no videos."))
                return
            }
            self.videos += found
            self.selectVideo(first)
        }
    }

    // MARK: - Failure and end

    /// Tries the other engine, then the remaining streams; with none left, says why.
    private func playbackFailed(_ failure: VideoPlaybackFailure) {
        guard isActive, let video = selectedVideo else { return }
        if playbackCoordinator.useFallbackEngine(for: video) {
            beginPreparation(for: video, completesInitialLoad: false)
            return
        }
        failedVideos.insert(video)
        if let next = videos.first(where: { !failedVideos.contains($0) }) {
            show(String(localized: "\(video.quality) didn't play. Trying \(next.quality)."))
            switchTo(next)
            return
        }
        playbackCoordinator.shutdown()
        playbackSurface = nil
        loadPhase = .failure(failure.message)
    }

    /// Plays the video with the other engine from where it is.
    func switchEngine() {
        guard isActive, let video = selectedVideo, playbackCoordinator.toggleEngine(for: video) else { return }
        beginPreparation(for: video, completesInitialLoad: false)
    }

    private func playbackEnded() {
        guard isActive else { return }
        hasEnded = true
    }

    /// Playback went on after the end (a seek back).
    func continued() {
        hasEnded = false
    }

    /// A line over the video for a few seconds.
    func show(_ message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    /// The soft subtitle track to show first: one in the preferred subtitle language when there is one,
    /// otherwise the first soft track, or the first track of any kind. Nil when subtitles are off by default.
    static func preferredSubtitle(in subtitles: [Anime.Subtitle]) -> Anime.Subtitle? {
        let preferences = ContentLanguagePreferences.shared
        guard preferences.showsSubtitlesByDefault else { return nil }
        let soft = subtitles.filter { !$0.isHardsub }
        if let match = soft.first(where: { preferences.matchesPreferredSubtitleLanguage($0.language) }) {
            return match
        }
        return soft.first ?? subtitles.first
    }

    func selectAudioTrack(_ track: Anime.AudioTrack) {
        guard isActive else { return }
        selectedAudioTrack = track
        playbackCoordinator.selectAudio(track)
    }

    func selectSubtitle(_ subtitle: Anime.Subtitle?) {
        guard isActive else { return }
        selectedSubtitle = subtitle
        guard let subtitle else {
            _ = playbackCoordinator.showSubtitle(nil)
            cancelSubtitleLoad(outcome: .cancelled)
            parsedSubtitles = []
            currentSubtitleText = nil
            return
        }
        beginSubtitleLoad(subtitle)
    }

    // MARK: - Stream loading and preparation

    private func beginStreamLoad() {
        guard isActive, streamLoadOperationID == nil else { return }

        dependencies.history.recordEpisode(
            of: anime,
            episode: HistoryChapter(episode),
            pluginID: pluginID
        )

        let operationID = UUID()
        let session = sessionID
        let loader = streamLoader
        let anime = anime
        let episode = episode
        streamLoadOperationID = operationID
        loadPhase = .loading
        logStarted(kind: .streamLoad, operationID: operationID)
        let operation = PluginNetworkOperation(purpose: .foregroundReading, operationID: operationID)
        streamAuthority = dependencies.playbackAuthority(pluginID, operation)

        let task = Task { @MainActor [weak self, loader, anime, episode] in
            defer { self?.finishTestingOperation(operationID) }
            do {
                let videos = try await loader.videos(for: anime, episode: episode, operation: operation)
                self?.completeStreamLoad(
                    videos,
                    operationID: operationID,
                    session: session
                )
            } catch {
                self?.failStreamLoad(
                    error,
                    operationID: operationID,
                    session: session
                )
            }
        }
        streamLoadTask = task
        retainTestingOperation(task, operationID: operationID)
    }

    private func completeStreamLoad(
        _ fetchedVideos: [Anime.Video],
        operationID: UUID,
        session: UUID
    ) {
        guard isCurrentStreamLoad(operationID: operationID, session: session) else {
            logFinishedOnce(
                kind: .streamLoad,
                operationID: operationID,
                outcome: .ignoredStale
            )
            return
        }

        streamLoadTask = nil
        streamLoadOperationID = nil
        videos = fetchedVideos
        moreServers = streamLoader.moreServers
        logFinishedOnce(kind: .streamLoad, operationID: operationID, outcome: .succeeded)

        guard let first = streamLoader.initialVideo(among: fetchedVideos) else {
            loadPhase = .content
            return
        }

        selectedVideo = first
        selectedAudioTrack = first.audioTracks?.first
        selectedSubtitle = Self.preferredSubtitle(in: first.subtitles ?? [])
        beginPreparation(for: first, completesInitialLoad: true)
    }

    private func failStreamLoad(
        _ error: any Error,
        operationID: UUID,
        session: UUID
    ) {
        guard isCurrentStreamLoad(operationID: operationID, session: session) else {
            logFinishedOnce(
                kind: .streamLoad,
                operationID: operationID,
                outcome: .ignoredStale
            )
            return
        }

        streamLoadTask = nil
        streamLoadOperationID = nil
        loadPhase = .failure(error.localizedDescription)
        let outcome: PresentationEventOutcome = error is CancellationError
            ? .cancelled
            : .failed(.pluginExecution)
        logFinishedOnce(kind: .streamLoad, operationID: operationID, outcome: outcome)
    }

    private func isCurrentStreamLoad(operationID: UUID, session: UUID) -> Bool {
        isActive
            && sessionID == session
            && streamLoadOperationID == operationID
            && !Task.isCancelled
    }

    private func beginPreparation(
        for video: Anime.Video,
        completesInitialLoad: Bool
    ) {
        guard isActive else { return }
        cancelPreparation(outcome: .cancelled)
        resumeOffer = nil
        deferredActivation = nil
        preparationGeneration &+= 1
        let generation = preparationGeneration
        let operationID = UUID()
        let session = sessionID
        let coordinator = playbackCoordinator
        let authority = streamAuthority
        preparationOperationID = operationID
        logStarted(kind: .playerPreparation, operationID: operationID)

        let task = Task { @MainActor [weak self, coordinator] in
            defer { self?.finishTestingOperation(operationID) }
            do {
                let preparation = try await coordinator.prepare(video: video, authority: authority)
                self?.completePreparation(
                    preparation,
                    operationID: operationID,
                    session: session,
                    generation: generation,
                    completesInitialLoad: completesInitialLoad
                )
            } catch {
                self?.failPreparation(
                    error,
                    operationID: operationID,
                    session: session,
                    generation: generation,
                    completesInitialLoad: completesInitialLoad
                )
            }
        }
        preparationTask = task
        retainTestingOperation(task, operationID: operationID)
    }

    private func completePreparation(
        _ preparation: (any VideoPlaybackPreparation)?,
        operationID: UUID,
        session: UUID,
        generation: UInt64,
        completesInitialLoad: Bool
    ) {
        guard isCurrentPreparation(
            operationID: operationID,
            session: session,
            generation: generation
        ) else {
            logFinishedOnce(
                kind: .playerPreparation,
                operationID: operationID,
                outcome: .ignoredStale
            )
            return
        }

        preparationTask = nil
        preparationOperationID = nil
        let activated: Bool
        if let preparation {
            if completesInitialLoad, let saved = savedResumeTime() {
                // Ask first; `resolveResumeOffer` activates with the answer.
                deferredActivation = (preparation, session, generation)
                resumeOffer = saved
                activated = true
            } else {
                // A new quality or source carries on from the current time.
                activated = activate(
                    preparation,
                    startTime: completesInitialLoad ? nil : lastKnownTime ?? resumeTime,
                    session: session,
                    generation: generation
                )
            }
        } else {
            activated = false
        }

        // A refusal at activation already showed itself as the failure; only a load still in progress completes.
        if completesInitialLoad, loadPhase == .loading {
            loadPhase = .content
        }
        logFinishedOnce(
            kind: .playerPreparation,
            operationID: operationID,
            outcome: activated ? .succeeded : .failed(.unknown)
        )
    }

    /// A preparation the network policy or the system refused. The refusal is shown as what it is, not as a
    /// generic playback failure, and no player is created for it.
    private func failPreparation(
        _ error: any Error,
        operationID: UUID,
        session: UUID,
        generation: UInt64,
        completesInitialLoad: Bool
    ) {
        guard isCurrentPreparation(
            operationID: operationID,
            session: session,
            generation: generation
        ) else {
            logFinishedOnce(kind: .playerPreparation, operationID: operationID, outcome: .ignoredStale)
            return
        }
        preparationTask = nil
        preparationOperationID = nil
        if completesInitialLoad || error is HostNetworkPolicyOutcome {
            loadPhase = .failure(Self.message(for: error))
        }
        logFinishedOnce(
            kind: .playerPreparation,
            operationID: operationID,
            outcome: error is CancellationError ? .cancelled : .failed(.network)
        )
    }

    /// The playing stream was stopped because the network policy no longer admits it.
    private func playbackWasRefused(_ outcome: HostNetworkPolicyOutcome) {
        guard isActive else { return }
        playbackSurface = nil
        loadPhase = .failure(Self.message(for: outcome))
    }

    static func message(for error: any Error) -> String {
        guard let outcome = error as? HostNetworkPolicyOutcome else { return error.localizedDescription }
        switch outcome {
        case .deferred(.offline), .deferred(.unknownPath):
            return String(
                localized: "You're offline. Connect to the internet to play this episode.",
                comment: "Video player error when playback needs a network connection that is not available."
            )
        case .deferred(.policyChanged), .sourceAuthorizationFailure:
            return String(
                localized: "Playback stopped because the source or network settings changed. Try again.",
                comment: "Video player error when settings changed while an episode was loading or playing."
            )
        case .deferred(.expensivePath), .deferred(.constrainedPath), .foregroundPermissionRequired, .hardUserBlocked:
            return String(
                localized: "Your network settings don't allow this episode to play right now.",
                comment: "Video player error when the network policy refuses to start or continue playback."
            )
        }
    }

    private func activate(
        _ preparation: any VideoPlaybackPreparation,
        startTime: Double?,
        session: UUID,
        generation: UInt64
    ) -> Bool {
        let activated = playbackCoordinator.activate(
            preparation,
            startTime: startTime
        ) { [weak self] time, duration in
            self?.playbackTimeDidChange(
                currentTime: time,
                duration: duration,
                session: session,
                preparationGeneration: generation
            )
        }
        if activated {
            activePlaybackGeneration = generation
            playbackSurface = playbackCoordinator.surface
            if let selectedSubtitle {
                beginSubtitleLoad(selectedSubtitle)
            }
        }
        return activated
    }

    private func savedResumeTime() -> Double? {
        guard let saved = dependencies.progress.savedPlaybackTime(
            media: mediaIdentity,
            episodeID: episode.key
        ), saved.isFinite, saved >= Self.minimumResumeTime else { return nil }
        return saved
    }

    private func saveTime(_ seconds: Double) {
        guard seconds.isFinite, seconds >= 0, seconds != lastSavedTime else { return }
        lastSavedTime = seconds
        let operationID = UUID()
        let progress = dependencies.progress
        let identity = mediaIdentity
        let episodeKey = episode.key
        let preceding = timeWriteTask
        let task = Task { @MainActor [weak self, progress] in
            defer { self?.finishTestingOperation(operationID) }
            await preceding?.value
            // Saving the time is best effort; playback carries on if it fails.
            try? await progress.savePlaybackTime(seconds, media: identity, episodeID: episodeKey)
        }
        timeWriteTask = task
        retainTestingOperation(task, operationID: operationID)
    }

    private func isCurrentPreparation(
        operationID: UUID,
        session: UUID,
        generation: UInt64
    ) -> Bool {
        isActive
            && sessionID == session
            && preparationGeneration == generation
            && preparationOperationID == operationID
            && !Task.isCancelled
    }

    // MARK: - Subtitle loading and playback-time effects

    private func beginSubtitleLoad(_ subtitle: Anime.Subtitle) {
        guard isActive else { return }
        if playbackCoordinator.showSubtitle(subtitle) {
            cancelSubtitleLoad(outcome: .cancelled)
            parsedSubtitles = []
            currentSubtitleText = nil
            return
        }
        let token = VideoSubtitleToken(subtitle)
        if subtitleOperationID != nil, activeSubtitleToken == token { return }

        cancelSubtitleLoad(outcome: .cancelled)
        let operationID = UUID()
        let session = sessionID
        let authority = streamAuthority
        let loader = dependencies.subtitleLoader
        activeSubtitleToken = token
        subtitleOperationID = operationID
        logStarted(kind: .subtitleLoad, operationID: operationID)

        let task = Task { @MainActor [weak self, loader] in
            defer { self?.finishTestingOperation(operationID) }
            do {
                let headers = self?.selectedVideo?.headers
                let text = try await loader.text(from: subtitle.url, headers: headers, authority: authority)
                self?.completeSubtitleLoad(
                    SubtitleParser.parse(text),
                    token: token,
                    operationID: operationID,
                    session: session
                )
            } catch {
                self?.failSubtitleLoad(
                    error,
                    token: token,
                    operationID: operationID,
                    session: session
                )
            }
        }
        subtitleTask = task
        retainTestingOperation(task, operationID: operationID)
    }

    private func completeSubtitleLoad(
        _ cues: [VTTCue],
        token: VideoSubtitleToken,
        operationID: UUID,
        session: UUID
    ) {
        guard isCurrentSubtitleLoad(
            token: token,
            operationID: operationID,
            session: session
        ) else {
            logFinishedOnce(
                kind: .subtitleLoad,
                operationID: operationID,
                outcome: .ignoredStale
            )
            return
        }
        subtitleTask = nil
        subtitleOperationID = nil
        activeSubtitleToken = nil
        parsedSubtitles = cues
        logFinishedOnce(kind: .subtitleLoad, operationID: operationID, outcome: .succeeded)
    }

    private func failSubtitleLoad(
        _ error: any Error,
        token: VideoSubtitleToken,
        operationID: UUID,
        session: UUID
    ) {
        guard isCurrentSubtitleLoad(
            token: token,
            operationID: operationID,
            session: session
        ) else {
            logFinishedOnce(
                kind: .subtitleLoad,
                operationID: operationID,
                outcome: .ignoredStale
            )
            return
        }
        subtitleTask = nil
        subtitleOperationID = nil
        activeSubtitleToken = nil
        let outcome: PresentationEventOutcome = error is CancellationError
            ? .cancelled
            : .failed(.network)
        logFinishedOnce(kind: .subtitleLoad, operationID: operationID, outcome: outcome)
    }

    private func isCurrentSubtitleLoad(
        token: VideoSubtitleToken,
        operationID: UUID,
        session: UUID
    ) -> Bool {
        isActive
            && sessionID == session
            && subtitleOperationID == operationID
            && activeSubtitleToken == token
            && selectedSubtitle.map(VideoSubtitleToken.init) == token
            && !Task.isCancelled
    }

    func playbackTimeDidChange(currentTime: Double, duration: Double) {
        playbackTimeDidChange(
            currentTime: currentTime,
            duration: duration,
            session: sessionID,
            preparationGeneration: activePlaybackGeneration
        )
    }

    private func playbackTimeDidChange(
        currentTime: Double,
        duration: Double,
        session: UUID,
        preparationGeneration: UInt64
    ) {
        guard isActive,
              sessionID == session,
              activePlaybackGeneration == preparationGeneration else { return }

        if currentTime.isFinite, currentTime >= 0 {
            lastKnownTime = currentTime
        }
        if !hasTrackedProgress,
           currentTime.isFinite,
           duration.isFinite,
           duration > 0,
           currentTime / duration >= 0.8 {
            hasTrackedProgress = true
            beginProgressEffects()
            // Watched: reopening the episode starts over, and Resume moves to the next one.
            saveTime(0)
        } else if !hasTrackedProgress, currentTime.isFinite, currentTime >= 0,
                  abs(currentTime - (lastSavedTime ?? 0)) >= Self.timeSaveInterval {
            saveTime(currentTime)
        }

        if currentTime.isFinite, currentTime >= 0 { self.currentTime = currentTime }
        if duration.isFinite, duration > 0 { self.duration = duration }

        // Every cue showing now: speakers can overlap. A cue ends as the next begins, so a handover
        // never shows both.
        let shownTime = currentTime - subtitleDelay
        let active = parsedSubtitles.filter { shownTime >= $0.start && shownTime < $0.end }
        let nextText = active.isEmpty ? nil : active.map(\.text).joined(separator: "\n")
        if currentSubtitleText != nextText {
            currentSubtitleText = nextText
        }
    }

    // MARK: - Watched progress

    private func beginProgressEffects() {
        guard isActive, progressOperationID == nil else { return }
        let operationID = UUID()
        let session = sessionID
        let progress = dependencies.progress
        let tracker = dependencies.tracker
        let mediaIdentity = mediaIdentity
        let context = completionContext
        let episode = episode
        let trackerProgress = Self.trackerProgress(for: episode)
        progressOperationID = operationID
        logStarted(kind: .playbackProgress, operationID: operationID)

        let task = Task { @MainActor [weak self, progress, tracker] in
            defer { self?.finishTestingOperation(operationID) }
            do {
                try await progress.markEpisodeWatched(
                    context: context,
                    episodeID: episode.key,
                    episodeNumber: episode.episode
                )
                guard let self,
                      self.isCurrentProgress(operationID: operationID, session: session) else {
                    return
                }
                if let trackerProgress {
                    await tracker.updateVideoProgress(
                        media: mediaIdentity,
                        progress: trackerProgress
                    )
                }
                self.finishProgress(operationID: operationID, outcome: .succeeded)
            } catch {
                self?.finishProgress(
                    operationID: operationID,
                    outcome: .failed(.persistence)
                )
            }
        }
        progressTask = task
        retainTestingOperation(task, operationID: operationID)
    }

    private func isCurrentProgress(operationID: UUID, session: UUID) -> Bool {
        isActive
            && sessionID == session
            && progressOperationID == operationID
            && !Task.isCancelled
    }

    private func finishProgress(
        operationID: UUID,
        outcome: PresentationEventOutcome
    ) {
        guard progressOperationID == operationID else { return }
        progressTask = nil
        progressOperationID = nil
        logFinishedOnce(kind: .playbackProgress, operationID: operationID, outcome: outcome)
    }

    static func trackerProgress(for episode: Anime.Episode) -> Int? {
        if let episodeNumber = episode.episode {
            return Int(episodeNumber)
        }
        return TrackerProgressParser.number(inTitle: episode.title ?? episode.key)
    }

    // MARK: - Presence

    private func presentPresence(resetTimer: Bool) {
        guard isActive else { return }
        let anilistID = dependencies.tracker.videoPlayerAnilistID(for: mediaIdentity)
        let detailsURL = anilistID.map { "https://anilist.co/anime/\($0)" }
        let pluginName = dependencies.pluginMetadata
            .videoPlayerPluginDisplayName(for: pluginID) ?? String(localized: "Unknown Plugin")
        let subgroup = episode.lang?.uppercased() ?? String(localized: "Original", comment: "Discord status: video in its original language")
        let episodeTitle = episode.title
            ?? String(localized: "Episode \(String(episode.chapterNumber ?? 0))", comment: "Discord status: episode number")
        dependencies.presence.presentVideoPlayerPresence(
            VideoPlayerPresence(
                details: anime.title,
                state: String(localized: "Watching \(episodeTitle)", comment: "Discord status: the episode being watched"),
                activityType: 3,
                detailsURL: detailsURL,
                largeImageText: String(localized: "Watching from \(subgroup) at \(pluginName)", comment: "Discord status: language group, then source name"),
                imageURL: anime.cover,
                resetTimer: resetTimer
            )
        )
    }

    // MARK: - Cancellation and typed logging

    private func cancelStreamLoad(outcome: PresentationEventOutcome) {
        if let operationID = streamLoadOperationID {
            logFinishedOnce(kind: .streamLoad, operationID: operationID, outcome: outcome)
        }
        streamLoadTask?.cancel()
        streamLoadTask = nil
        streamLoadOperationID = nil
    }

    private func cancelPreparation(outcome: PresentationEventOutcome) {
        if let operationID = preparationOperationID {
            logFinishedOnce(
                kind: .playerPreparation,
                operationID: operationID,
                outcome: outcome
            )
        }
        preparationTask?.cancel()
        preparationTask = nil
        preparationOperationID = nil
    }

    private func cancelSubtitleLoad(outcome: PresentationEventOutcome) {
        if let operationID = subtitleOperationID {
            logFinishedOnce(kind: .subtitleLoad, operationID: operationID, outcome: outcome)
        }
        subtitleTask?.cancel()
        subtitleTask = nil
        subtitleOperationID = nil
        activeSubtitleToken = nil
    }

    private func cancelProgress(outcome: PresentationEventOutcome) {
        if let operationID = progressOperationID {
            logFinishedOnce(kind: .playbackProgress, operationID: operationID, outcome: outcome)
        }
        progressTask?.cancel()
        progressTask = nil
        progressOperationID = nil
    }

    private func logStarted(kind: PresentationEventKind, operationID: UUID) {
        dependencies.presentationLogger.log(
            .started(feature: .videoPlayer, kind: kind, operationID: operationID)
        )
    }

    private func logFinishedOnce(
        kind: PresentationEventKind,
        operationID: UUID,
        outcome: PresentationEventOutcome
    ) {
        guard finalizedLogOperations.insert(operationID).inserted else { return }
        dependencies.presentationLogger.log(
            .finished(
                feature: .videoPlayer,
                kind: kind,
                operationID: operationID,
                outcome: outcome
            )
        )
    }

    // Exact task joins keep async tests deterministic without timing heuristics.
#if DEBUG
    func waitForCurrentStreamLoadForTesting() async {
        await streamLoadTask?.value
    }

    func waitForCurrentPreparationForTesting() async {
        await preparationTask?.value
    }

    func waitForCurrentSubtitleLoadForTesting() async {
        await subtitleTask?.value
    }

    func waitForCurrentProgressForTesting() async {
        await progressTask?.value
    }

    func waitForAllOperationsForTesting() async {
        while !testingOperationTasks.isEmpty {
            let tasks = Array(testingOperationTasks.values)
            for task in tasks {
                await task.value
            }
        }
    }

    private func retainTestingOperation(
        _ task: Task<Void, Never>,
        operationID: UUID
    ) {
        testingOperationTasks[operationID] = task
    }

    private func finishTestingOperation(_ operationID: UUID) {
        testingOperationTasks[operationID] = nil
    }
#else
    private func retainTestingOperation(
        _: Task<Void, Never>,
        operationID _: UUID
    ) {}

    private func finishTestingOperation(_: UUID) {}
#endif
}

private struct VideoSubtitleToken: Equatable {
    let url: String
    let language: String
    let format: String
    let isHardsub: Bool

    init(_ subtitle: Anime.Subtitle) {
        url = subtitle.url
        language = subtitle.language
        format = subtitle.format
        isHardsub = subtitle.isHardsub
    }
}
