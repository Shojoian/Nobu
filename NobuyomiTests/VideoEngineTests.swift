import SourceKit
import XCTest
@testable import Nobuyomi

/// The second video engine opens what AVPlayer can't, and the player moves on when a stream fails.
@MainActor
final class VideoEngineTests: XCTestCase {
    // MARK: - Choosing

    private func video(_ url: String, audio: [Anime.AudioTrack]? = nil, subtitles: [Anime.Subtitle]? = nil) -> Anime.Video {
        Anime.Video(url: url, quality: "Test", audioTracks: audio, subtitles: subtitles)
    }

    private func first(_ video: Anime.Video, _ preferred: VideoEngine = .automatic, styled: Bool = false) -> VideoEngine {
        VideoEngine.first(for: video, preferred: preferred, stylesSubtitles: styled)
    }

    func testEngineFollowsTheFormat() {
        XCTAssertEqual(first(video("https://host.invalid/master.m3u8")), .apple)
        XCTAssertEqual(first(video("https://host.invalid/video.mp4?token=1")), .apple)
        XCTAssertEqual(first(video("https://host.invalid/video.mkv")), .mpv)
        XCTAssertEqual(first(video("https://host.invalid/video.webm")), .mpv)
        XCTAssertEqual(first(video("https://host.invalid/manifest.mpd?x=1")), .mpv)
        XCTAssertEqual(first(video("https://host.invalid/video/mp4-dash/show/9")), .mpv)
        XCTAssertEqual(first(video("file:///Downloads/episode.movpkg"), .mpv), .apple)
        XCTAssertEqual(first(video("https://host.invalid/video.mkv"), .apple), .apple)
    }

    func testSeparateAudioAndStyledSubtitlesNeedMPV() {
        let audio = [Anime.AudioTrack(url: "https://host.invalid/a.m4a", language: "en")]
        XCTAssertEqual(first(video("https://host.invalid/v.m3u8", audio: audio)), .mpv)
        let styled = [Anime.Subtitle(url: "https://host.invalid/s.ass", language: "en", format: "ass")]
        XCTAssertEqual(first(video("https://host.invalid/v.m3u8", subtitles: styled)), .apple)
        XCTAssertEqual(first(video("https://host.invalid/v.m3u8", subtitles: styled), styled: true), .mpv)
    }

    func testExtensionsOnlySetHowAStreamIsRead() {
        XCTAssertTrue(MPVPlaybackSurface.admits(option: "demuxer-lavf-o"))
        XCTAssertTrue(MPVPlaybackSurface.admits(option: "http-header-fields"))
        for refused in ["script", "stream-record", "input-ipc-server", "config-dir", "log-file", "cookies-file"] {
            XCTAssertFalse(MPVPlaybackSurface.admits(option: refused), refused)
        }
    }

    // MARK: - mpv

    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var failure: String?
        private var tracks: [MPVCore.Track] = []
        let loaded = XCTestExpectation(description: "loaded")
        let played = XCTestExpectation(description: "played")
        let ended = XCTestExpectation(description: "ended")
        let failed = XCTestExpectation(description: "failed")

        init() {
            for expectation in [loaded, played, ended, failed] { expectation.assertForOverFulfill = false }
        }

        func receive(_ event: MPVCore.Event) {
            switch event {
            case .loaded: loaded.fulfill()
            case .position(let seconds): if seconds > 0.4 { played.fulfill() }
            case .ended: ended.fulfill()
            case .failed(let message):
                lock.withLock { failure = message }
                failed.fulfill()
            case .tracks(let found): lock.withLock { tracks = found }
            case .length, .paused, .buffering, .restarted: break
            }
        }

        var message: String? { lock.withLock { failure } }
        var found: [MPVCore.Track] { lock.withLock { tracks } }
    }

    private func core(_ recorder: Recorder) throws -> MPVCore {
        try XCTUnwrap(MPVCore(
            layer: nil,
            options: [("config", "no"), ("vo", "null"), ("ao", "null"), ("idle", "yes"), ("keep-open", "yes"), ("hwdec", "no")],
            onEvent: { recorder.receive($0) }
        ))
    }

    private func fixture(_ name: String, _ type: String) throws -> String {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: type), "\(name).\(type) isn't in the test bundle").path
    }

    private func play(_ path: String) async throws -> Recorder {
        let recorder = Recorder()
        let core = try core(recorder)
        core.load(path, properties: [("start", "none"), ("pause", "no")], lists: [("http-header-fields", ["A: b, c"])])
        await fulfillment(of: [recorder.loaded, recorder.played, recorder.ended], timeout: 40)
        XCTAssertNil(recorder.message)
        await withCheckedContinuation { continuation in core.destroy { continuation.resume() } }
        return recorder
    }

    func testPlaysMatroskaWithItsTracks() async throws {
        let recorder = try await play(try fixture("sample-matroska", "mkv"))
        XCTAssertEqual(recorder.found.filter { $0.type == "audio" }.map(\.language), ["jpn"])
        XCTAssertEqual(recorder.found.filter { $0.type == "sub" }.map(\.language), ["eng"])
    }

    func testPlaysVP9WebM() async throws {
        _ = try await play(try fixture("sample-vp9", "webm"))
    }

    func testPlaysDASH() async throws {
        _ = try await play(try fixture("sample-dash", "mpd"))
    }

    /// The whole way to the screen: Metal, through MoltenVK. (Reading the picture back, for a screenshot,
    /// crashes the Simulator's own driver.)
    func testDrawsIntoItsView() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let surface = try XCTUnwrap(MPVPlaybackSurface(certificates: nil))
        surface.view.frame = window.bounds
        window.addSubview(surface.view)
        window.isHidden = false
        defer {
            surface.shutdown()
            window.isHidden = true
        }
        surface.open(video(URL(fileURLWithPath: try fixture("sample-vp9", "webm")).absoluteString), startTime: nil)
        for _ in 0..<60 {
            try await Task.sleep(for: .milliseconds(250))
            if surface.position > 0.3 { break }
        }
        XCTAssertGreaterThan(surface.position, 0.3)
        let output = await surface.property("current-vo")
        let configured = await surface.property("vo-configured")
        let context = await surface.property("current-gpu-context")
        XCTAssertEqual(output, "gpu-next")
        XCTAssertEqual(configured, "yes", "context \(context ?? "none")")
    }

    func testReportsWhatItCannotOpen() async throws {
        let recorder = Recorder()
        let core = try core(recorder)
        core.load("/nonexistent/video.mkv", properties: [], lists: [])
        await fulfillment(of: [recorder.failed], timeout: 20)
        XCTAssertNotNil(recorder.message)
        await withCheckedContinuation { continuation in core.destroy { continuation.resume() } }
    }

    // MARK: - Moving on

    private final class Surface: VideoPlaybackSurface {}

    private final class Preparation: VideoPlaybackPreparation {
        let video: Anime.Video
        init(_ video: Anime.Video) { self.video = video }
    }

    private final class Coordinator: VideoPlaybackCoordinating {
        var surface: (any VideoPlaybackSurface)? = Surface()
        var networkRefusalHandler: (@MainActor (HostNetworkPolicyOutcome) -> Void)?
        var failureHandler: (@MainActor (VideoPlaybackFailure) -> Void)?
        var endHandler: (@MainActor () -> Void)?
        var otherEngine: Set<String> = []
        private(set) var activated: [String] = []
        private(set) var starts: [Double?] = []
        private var timeUpdate: (@MainActor (Double, Double) -> Void)?

        func prepare(video: Anime.Video, authority: NetworkRequestAuthority?) async throws -> (any VideoPlaybackPreparation)? {
            Preparation(video)
        }

        func activate(
            _ preparation: any VideoPlaybackPreparation, startTime: Double?, onTimeUpdate: @escaping @MainActor (Double, Double) -> Void
        ) -> Bool {
            guard let preparation = preparation as? Preparation else { return false }
            activated.append(preparation.video.url)
            starts.append(startTime)
            timeUpdate = onTimeUpdate
            return true
        }

        func useFallbackEngine(for video: Anime.Video) -> Bool { otherEngine.remove(video.url) != nil }
        func advance(to seconds: Double) { timeUpdate?(seconds, 1000) }
        func play() {}
        func pause() {}
        func shutdown() {}
    }

    private func player(_ videos: [Anime.Video]) async -> (VideoPlayerViewModel, Coordinator) {
        let subject = makeVideoPlayerSubject()
        let coordinator = Coordinator()
        subject.streamLoader.responses = [.success(videos)]
        let model = VideoPlayerViewModel(
            streamLoader: subject.streamLoader,
            pluginID: "plugin",
            anime: Anime(key: "anime", title: "Anime"),
            episode: Anime.Episode(key: "episode", episode: 1),
            dependencies: PreparedVideoPlayerDependencies(
                progress: subject.progress,
                history: subject.history,
                tracker: subject.tracker,
                presence: subject.presence,
                pluginMetadata: subject.metadata,
                subtitleLoader: subject.subtitleLoader,
                makePlaybackCoordinator: { coordinator },
                presentationLogger: subject.logger
            )
        )
        model.start()
        await model.waitForAllOperationsForTesting()
        return (model, coordinator)
    }

    func testAFailedStreamTriesTheOtherEngineThenTheNextStream() async {
        let (model, coordinator) = await player([video("one"), video("two")])
        coordinator.otherEngine = ["one"]
        XCTAssertEqual(coordinator.activated, ["one"])
        coordinator.advance(to: 42)

        coordinator.failureHandler?(VideoPlaybackFailure(message: "no"))
        await model.waitForAllOperationsForTesting()
        XCTAssertEqual(coordinator.activated, ["one", "one"])

        coordinator.failureHandler?(VideoPlaybackFailure(message: "no"))
        await model.waitForAllOperationsForTesting()
        XCTAssertEqual(coordinator.activated, ["one", "one", "two"])
        XCTAssertEqual(coordinator.starts.last, 42)
        XCTAssertEqual(model.selectedVideo?.url, "two")
        XCTAssertNotNil(model.notice)

        coordinator.failureHandler?(VideoPlaybackFailure(message: "gone"))
        XCTAssertEqual(model.loadPhase, .failure("gone"))
    }

    func testTheEndIsReportedUntilPlaybackGoesOn() async {
        let (model, coordinator) = await player([video("one")])
        coordinator.endHandler?()
        XCTAssertTrue(model.hasEnded)
        model.continued()
        XCTAssertFalse(model.hasEnded)
    }
}
