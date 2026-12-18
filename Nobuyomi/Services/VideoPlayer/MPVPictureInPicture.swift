#if canImport(Libmpv)
@preconcurrency import AVKit
import CoreMedia
import Foundation

/// Picture in picture for mpv. mpv draws into a Metal layer, which picture in picture can't show, so
/// while it is on mpv draws each frame into memory instead and the frames go to a sample buffer layer.
@MainActor
final class MPVPictureInPicture: NSObject {
    /// Holds the frames. It sits under mpv's layer, since picture in picture needs it in the window.
    let displayLayer = AVSampleBufferDisplayLayer()
    weak var surface: MPVPlaybackSurface?

    private var controller: AVPictureInPictureController?
    private let state = SharedState()
    private var timebase: CMTimebase?
    private var isStarting = false

    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = CGColor(gray: 0, alpha: 1)
        var created: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &created)
        if let created {
            displayLayer.controlTimebase = created
            timebase = created
        }
        guard Self.isSupported else { return }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.requiresLinearPlayback = false
        // Leaving Nobuyomi while a video plays opens picture in picture by itself; the frames start
        // as it opens (see `pictureInPictureControllerWillStartPictureInPicture`).
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
    }

    var isActive: Bool { controller?.isPictureInPictureActive ?? false }
    /// Picture in picture is opening, by a tap or by itself as Nobuyomi goes to the background.
    private(set) var isOpening = false

    func toggle() {
        if isActive {
            controller?.stopPictureInPicture()
        } else {
            Task { await start() }
        }
    }

    /// Ends picture in picture, as the player closes.
    func end() {
        if isActive { controller?.stopPictureInPicture() }
    }

    /// Turns frames on, waits for the first one, then opens picture in picture.
    private func start() async {
        guard let surface, let controller, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        displayLayer.flush()
        state.resetFrames()
        nonisolated(unsafe) let layer = displayLayer
        let state = state
        let timebase = timebase.map { TimebaseBox(timebase: $0) }
        let started = await surface.startFrames { buffer in
            Self.enqueue(buffer, to: layer, at: timebase.map { CMTimebaseGetTime($0.timebase) } ?? .zero)
            state.frameDrawn()
        }
        guard started else { return }
        // mpv restarts the video on the new output; give it up to three seconds.
        for _ in 0..<30 where !state.hasFrames {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard state.hasFrames else {
            surface.stopFrames()
            return
        }
        controller.startPictureInPicture()
    }

    /// Keeps picture in picture's progress and play button in step with the player.
    func update(position: Double, length: Double, paused: Bool, rate: Float) {
        let changed = state.update(length: length, paused: paused)
        if let timebase, position.isFinite {
            let now = CMTimebaseGetTime(timebase).seconds
            if abs(now - position) > 1 || changed {
                CMTimebaseSetTime(timebase, time: CMTime(seconds: position, preferredTimescale: 600))
            }
            CMTimebaseSetRate(timebase, rate: paused ? 0 : Double(rate))
        }
        if changed { controller?.invalidatePlaybackState() }
    }

    private nonisolated static func enqueue(_ buffer: CVPixelBuffer, to layer: AVSampleBufferDisplayLayer, at time: CMTime) {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: buffer, formatDescriptionOut: &format)
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: buffer, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample
        )
        guard let sample else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                first,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }
        if layer.status == .failed { layer.flush() }
        layer.enqueue(sample)
    }
}

// MARK: - Picture in picture's questions and commands

extension MPVPictureInPicture: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        Task { @MainActor in
            if playing { self.surface?.play() } else { self.surface?.pause() }
        }
    }

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(
        _ pictureInPictureController: AVPictureInPictureController
    ) -> CMTimeRange {
        let length = state.length
        guard length.isFinite, length > 0 else {
            return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
        }
        return CMTimeRange(start: .zero, duration: CMTime(seconds: length, preferredTimescale: 600))
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        state.paused
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        didTransitionToRenderSize newRenderSize: CMVideoDimensions
    ) {}

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        skipByInterval skipInterval: CMTime,
        completion completionHandler: @escaping () -> Void
    ) {
        nonisolated(unsafe) let done = completionHandler
        let seconds = skipInterval.seconds
        Task { @MainActor in
            guard let surface = self.surface, surface.position.isFinite else {
                done()
                return
            }
            surface.seek(to: max(0, surface.position + seconds)) { done() }
        }
    }
}

extension MPVPictureInPicture: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isOpening = true
            // Opened by itself: mpv still draws into its own layer, so turn the frames on now.
            guard !self.isStarting, !self.state.hasFrames, let surface = self.surface else { return }
            self.displayLayer.flush()
            self.state.resetFrames()
            nonisolated(unsafe) let layer = self.displayLayer
            let state = self.state
            let timebase = self.timebase.map { TimebaseBox(timebase: $0) }
            _ = await surface.startFrames { buffer in
                Self.enqueue(buffer, to: layer, at: timebase.map { CMTimebaseGetTime($0.timebase) } ?? .zero)
                state.frameDrawn()
            }
        }
    }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isOpening = false }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isOpening = false
            self.surface?.stopFrames()
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        Task { @MainActor in
            self.isOpening = false
            self.surface?.stopFrames()
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}

/// What picture in picture asks from its own thread, kept under a lock.
private nonisolated final class SharedState: @unchecked Sendable {
    private let lock = NSLock()
    private var storedLength = Double.nan
    private var storedPaused = false
    private var frames = 0

    var length: Double { lock.withLock { storedLength } }
    var paused: Bool { lock.withLock { storedPaused } }
    var hasFrames: Bool { lock.withLock { frames > 0 } }

    func resetFrames() { lock.withLock { frames = 0 } }
    func frameDrawn() { lock.withLock { frames += 1 } }

    /// Returns whether picture in picture should ask again.
    func update(length: Double, paused: Bool) -> Bool {
        lock.withLock {
            let lengthChanged = length.isFinite != storedLength.isFinite || (length.isFinite && abs(length - storedLength) > 1)
            let changed = lengthChanged || paused != storedPaused
            storedLength = length
            storedPaused = paused
            return changed
        }
    }
}

/// A timebase handed to the frame queue; CMTimebase is safe to read from any thread.
private nonisolated struct TimebaseBox: @unchecked Sendable {
    let timebase: CMTimebase
}
#endif
