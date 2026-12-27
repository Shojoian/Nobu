@preconcurrency import AVFoundation
import CoreImage
import SourceKit
import UIKit

/// An audio or subtitle track inside the video itself, not one of the extension's separate files.
nonisolated struct PlaybackTrack: Identifiable, Hashable, Sendable {
    nonisolated enum Kind: String, Hashable, Sendable {
        case audio
        case subtitles
    }

    let id: String
    let kind: Kind
    let name: String
    let isSelected: Bool
}

/// Why a video stopped or never started.
nonisolated struct VideoPlaybackFailure: Equatable, Sendable {
    let message: String
    /// The error's kind, for the log.
    var reason = ""
}

/// How subtitles look, and when they show.
nonisolated struct SubtitleStyle: Equatable, Sendable {
    /// 1 is the normal size.
    var scale: Double = 1
    /// How far up the screen, 0 to 1.
    var raise: Double = 0
    var isBold = true
    var hasBackground = true
    /// "#RRGGBB".
    var color = "#FFFFFF"
    /// Seconds later (or, negative, earlier).
    var delay: Double = 0
}

/// What the player's controls do with a video, whichever engine plays it.
@MainActor
protocol PlaybackControlling: VideoPlaybackSurface {
    var isPlaying: Bool { get }
    var isBuffering: Bool { get }
    /// Seconds; not finite until known.
    var position: Double { get }
    var length: Double { get }
    var tracks: [PlaybackTrack] { get }
    /// Called when any of these changes.
    var onChange: (@MainActor () -> Void)? { get set }

    func play()
    func pause()
    func seek(to seconds: Double, then: @escaping @MainActor @Sendable () -> Void)
    func setRate(_ rate: Float)
    func select(_ track: PlaybackTrack)
    func deselectSubtitles()
    /// The picture shown now.
    func screenshot() async -> UIImage?
}

/// AVPlayer, as the controls use it.
@MainActor
final class AVPlayerVideoPlaybackSurface: PlaybackControlling {
    let player: AVPlayer
    private(set) var tracks: [PlaybackTrack] = []
    var onChange: (@MainActor () -> Void)?

    private var rate: Float = 1
    private var statusObservation: NSKeyValueObservation?
    private var itemObservation: NSKeyValueObservation?
    private var groups: [PlaybackTrack.Kind: AVMediaSelectionGroup] = [:]
    private var trackTask: Task<Void, Never>?

    init(player: AVPlayer) {
        self.player = player
        // AVFoundation may call these on any thread.
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in self?.onChange?() }
        }
        itemObservation = player.observe(\.currentItem, options: [.initial, .new]) { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in self?.loadTracks() }
        }
    }

    var isPlaying: Bool { player.timeControlStatus != .paused }
    var isBuffering: Bool { player.timeControlStatus == .waitingToPlayAtSpecifiedRate }
    var position: Double { player.currentTime().seconds }
    var length: Double { player.currentItem?.duration.seconds ?? .nan }

    func play() {
        player.playImmediately(atRate: rate)
    }

    func pause() {
        player.pause()
    }

    func seek(to seconds: Double, then: @escaping @MainActor @Sendable () -> Void) {
        let target = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { @Sendable _ in
            Task { @MainActor in then() }
        }
    }

    func setRate(_ newRate: Float) {
        rate = newRate
        player.defaultRate = newRate
        if player.timeControlStatus != .paused { player.rate = newRate }
    }

    // MARK: - Tracks

    /// HLS streams and files can carry several audio and subtitle tracks.
    private func loadTracks() {
        trackTask?.cancel()
        groups = [:]
        guard let item = player.currentItem else {
            tracks = []
            onChange?()
            return
        }
        let asset = item.asset
        trackTask = Task { [weak self] in
            let audio = try? await asset.loadMediaSelectionGroup(for: .audible)
            let subtitles = try? await asset.loadMediaSelectionGroup(for: .legible)
            guard !Task.isCancelled, let self, self.player.currentItem === item else { return }
            if let audio { Self.selectSavedAudio(in: audio, of: item) }
            if let audio { self.groups[.audio] = audio }
            if let subtitles { self.groups[.subtitles] = subtitles }
            self.publishTracks()
        }
    }

    private func publishTracks() {
        guard let item = player.currentItem else { return }
        var found: [PlaybackTrack] = []
        for kind in [PlaybackTrack.Kind.audio, .subtitles] {
            guard let group = groups[kind] else { continue }
            let selected = item.currentMediaSelection.selectedMediaOption(in: group)
            for (index, option) in Self.options(in: group).enumerated() {
                found.append(PlaybackTrack(
                    id: "\(kind.rawValue)-\(index)", kind: kind, name: option.displayName, isSelected: option == selected
                ))
            }
        }
        tracks = found
        onChange?()
    }

    /// A downloaded episode has only the audio tracks saved with it. When the one chosen isn't among them (the
    /// stream's default, or the person's language, was another), it plays without sound: choose a saved one.
    private static func selectSavedAudio(in group: AVMediaSelectionGroup, of item: AVPlayerItem) {
        guard let cache = (item.asset as? AVURLAsset)?.assetCache else { return }
        let saved = cache.mediaSelectionOptions(in: group)
        guard let first = saved.first else { return }
        let selected = item.currentMediaSelection.selectedMediaOption(in: group)
        if selected.map({ !saved.contains($0) }) ?? true { item.select(first, in: group) }
    }

    private static func options(in group: AVMediaSelectionGroup) -> [AVMediaSelectionOption] {
        group.options.filter { $0.isPlayable && !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
    }

    func select(_ track: PlaybackTrack) {
        guard let item = player.currentItem, let group = groups[track.kind] else { return }
        for (index, option) in Self.options(in: group).enumerated() where "\(track.kind.rawValue)-\(index)" == track.id {
            item.select(option, in: group)
        }
        publishTracks()
    }

    func deselectSubtitles() {
        guard let item = player.currentItem, let group = groups[.subtitles] else { return }
        item.select(nil, in: group)
        publishTracks()
    }

    // MARK: - Screenshot

    func screenshot() async -> UIImage? {
        guard let item = player.currentItem else { return nil }
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        item.add(output)
        defer { item.remove(output) }
        // The output has a picture once the player draws the next one.
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(50))
            guard let buffer = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) else { continue }
            let image = CIImage(cvPixelBuffer: buffer)
            guard let rendered = CIContext().createCGImage(image, from: image.extent) else { return nil }
            return UIImage(cgImage: rendered)
        }
        return nil
    }
}

/// Which engine plays a video.
nonisolated enum VideoEngine: String, CaseIterable, Sendable {
    /// Apple's, unless it can't play the video.
    case automatic
    case apple
    case mpv

    /// Formats AVPlayer doesn't play.
    private static let mpvTypes: Set<String> = [
        "mkv", "webm", "mpd", "avi", "flv", "ts", "m2ts", "mts", "wmv", "ogv", "ogm", "mpg", "mpeg", "vob", "rmvb", "divx"
    ]

    /// The engine to try first: `apple` or `mpv`.
    static func first(for video: Anime.Video, preferred: VideoEngine, stylesSubtitles: Bool) -> VideoEngine {
        guard let url = URL(string: video.url) else { return .apple }
        let type = url.pathExtension.lowercased()
        // HLS saved by AVFoundation, which only it reads.
        if type == "movpkg" { return .apple }
        switch preferred {
        case .apple, .mpv: return preferred
        case .automatic: break
        }
        if mpvTypes.contains(type) || isDASH(video.url) { return .mpv }
        // AVPlayer can't add another file's audio to a stream.
        if video.audioTracks?.isEmpty == false { return .mpv }
        if stylesSubtitles, video.subtitles?.contains(where: { ["ass", "ssa"].contains($0.format) }) == true { return .mpv }
        return .apple
    }

    static func isDASH(_ address: String) -> Bool {
        let lowered = address.lowercased()
        return lowered.contains(".mpd") || lowered.contains("/dash/") || lowered.contains("-dash/")
    }
}
