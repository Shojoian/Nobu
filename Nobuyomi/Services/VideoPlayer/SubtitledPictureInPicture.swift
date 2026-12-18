@preconcurrency import AVKit
import CoreMedia
import CoreText
import QuartzCore
import UIKit

/// Picture in picture for Apple's player when the subtitles come from a file of their own. iOS draws
/// the picture in picture window itself and shows only subtitles inside the stream, so here the frames
/// are taken from the player, the subtitle is drawn onto each, and they go to a sample buffer layer
/// that picture in picture shows.
final class SubtitledPictureInPicture: NSObject {
    /// Holds the frames. It sits over the video and shows nothing until picture in picture starts.
    let displayLayer: AVSampleBufferDisplayLayer
    let player: AVPlayer

    private weak var playerLayer: AVPlayerLayer?
    private var controller: AVPictureInPictureController?
    private let pump: SubtitleFramePump
    private var isStarting = false
    /// Picture in picture is opening, by a tap or by itself as Nobuyomi goes to the background.
    private(set) var isOpening = false

    init?(player: AVPlayer, playerLayer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return nil }
        let displayLayer = AVSampleBufferDisplayLayer()
        displayLayer.videoGravity = .resizeAspect
        self.displayLayer = displayLayer
        self.player = player
        self.playerLayer = playerLayer
        pump = SubtitleFramePump(layer: displayLayer)
        super.init()
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.requiresLinearPlayback = false
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
    }

    var isActive: Bool { controller?.isPictureInPictureActive ?? false }
    var isInUse: Bool { isActive || isOpening || isStarting }

    /// The subtitle showing now, or nil between lines.
    func show(_ text: String?) {
        pump.text = text
        pump.update(paused: player.rate == 0, length: player.currentItem?.duration.seconds ?? .nan)
    }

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
        stopFrames()
    }

    private func start() async {
        guard let controller, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        beginFrames()
        // A paused video has no new frame to give: start anyway, it shows once playing.
        for _ in 0..<15 where !pump.hasFrames {
            try? await Task.sleep(for: .milliseconds(100))
        }
        controller.startPictureInPicture()
    }

    private func beginFrames() {
        guard let item = player.currentItem else { return }
        pump.update(paused: player.rate == 0, length: item.duration.seconds)
        pump.start(item: item)
        // Attached to its layer, the player would stop in the background; the frames keep coming
        // without it.
        playerLayer?.player = nil
    }

    private func stopFrames() {
        pump.stop()
        if let playerLayer, playerLayer.player == nil { playerLayer.player = player }
    }
}

// MARK: - Picture in picture's questions and commands

extension SubtitledPictureInPicture: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        Task { @MainActor in
            if playing { self.player.play() } else { self.player.pause() }
            self.pump.update(paused: !playing, length: self.player.currentItem?.duration.seconds ?? .nan)
            self.controller?.invalidatePlaybackState()
        }
    }

    nonisolated func pictureInPictureControllerTimeRangeForPlayback(
        _ pictureInPictureController: AVPictureInPictureController
    ) -> CMTimeRange {
        let length = pump.length
        guard length.isFinite, length > 0 else {
            return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
        }
        return CMTimeRange(start: .zero, duration: CMTime(seconds: length, preferredTimescale: 600))
    }

    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        pump.paused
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
            let now = self.player.currentTime().seconds
            guard now.isFinite else {
                done()
                return
            }
            self.player.seek(to: CMTime(seconds: max(0, now + seconds), preferredTimescale: 600)) { _ in done() }
        }
    }
}

extension SubtitledPictureInPicture: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isOpening = true
            // Opened by itself as Nobuyomi left the screen: the frames start now.
            if !self.pump.isRunning { self.beginFrames() }
        }
    }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in self.isOpening = false }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isOpening = false
            self.stopFrames()
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        Task { @MainActor in
            self.isOpening = false
            self.stopFrames()
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}

// MARK: - Frames

/// Takes the player's frames on its own queue, draws the subtitle onto each and hands them to the layer.
/// What the main actor sets is kept under a lock.
private nonisolated final class SubtitleFramePump: @unchecked Sendable {
    private let layer: AVSampleBufferDisplayLayer
    private let queue = DispatchQueue(label: "nobu.pip.subtitled-frames", qos: .userInteractive)
    private let lock = NSLock()
    private var output: AVPlayerItemVideoOutput?
    private var item: AVPlayerItem?
    private var timer: DispatchSourceTimer?
    private var storedText: String?
    private var storedPaused = false
    private var storedLength = Double.nan
    private var frames = 0
    private var timebase: CMTimebase?
    /// The last subtitle laid out, kept while it shows.
    private var laidOut: (text: String, height: Int, framesetter: CTFramesetter)?

    init(layer: AVSampleBufferDisplayLayer) {
        self.layer = layer
        var created: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &created)
        if let created {
            layer.controlTimebase = created
            timebase = created
        }
    }

    var text: String? {
        get { lock.withLock { storedText } }
        set { lock.withLock { storedText = newValue } }
    }

    var paused: Bool { lock.withLock { storedPaused } }
    var length: Double { lock.withLock { storedLength } }
    var hasFrames: Bool { lock.withLock { frames > 0 } }
    var isRunning: Bool { lock.withLock { timer != nil } }

    func update(paused: Bool, length: Double) {
        lock.withLock {
            storedPaused = paused
            storedLength = length
        }
        if let timebase { CMTimebaseSetRate(timebase, rate: paused ? 0 : 1) }
    }

    func start(item: AVPlayerItem) {
        lock.lock()
        defer { lock.unlock() }
        guard timer == nil else { return }
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: String]()
        ])
        item.add(output)
        self.output = output
        self.item = item
        frames = 0
        layer.flush()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in self?.pull() }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        lock.lock()
        let timer = timer
        let output = output
        let item = item
        self.timer = nil
        self.output = nil
        self.item = nil
        frames = 0
        lock.unlock()
        timer?.cancel()
        if let output { item?.remove(output) }
        queue.async { [self] in self.layer.flushAndRemoveImage() }
    }

    private func pull() {
        guard let output = lock.withLock({ self.output }) else { return }
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) else { return }
        if let text, !text.isEmpty { draw(text, on: buffer) }
        if let timebase, time.isValid { CMTimebaseSetTime(timebase, time: time) }
        enqueue(buffer, at: time)
        lock.withLock { frames += 1 }
    }

    /// Draws the subtitle near the bottom of the frame, white on a dark box.
    private func draw(_ text: String, on buffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        guard width > 0, height > 0, let context = CGContext(
            data: base, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return }
        let fontSize = max(CGFloat(height) * 0.06, 12)
        let framesetter = framesetter(for: text, height: height, fontSize: fontSize)
        let maxSize = CGSize(width: CGFloat(width) * 0.9, height: CGFloat(height) * 0.45)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: 0, length: 0), nil, maxSize, nil)
        let box = CGRect(
            x: ((CGFloat(width) - size.width) / 2).rounded(), y: (CGFloat(height) * 0.06).rounded(),
            width: size.width.rounded(.up), height: size.height.rounded(.up)
        )
        let background = box.insetBy(dx: -fontSize * 0.4, dy: -fontSize * 0.2)
        let corner = min(fontSize * 0.3, background.width / 2, background.height / 2)
        context.setFillColor(CGColor(gray: 0, alpha: 0.55))
        context.addPath(CGPath(roundedRect: background, cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.fillPath()
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: box, transform: nil), nil)
        CTFrameDraw(frame, context)
    }

    private func framesetter(for text: String, height: Int, fontSize: CGFloat) -> CTFramesetter {
        if let laidOut, laidOut.text == text, laidOut.height == height { return laidOut.framesetter }
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, fontSize, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        var alignment = CTTextAlignment.center
        let paragraph = withUnsafePointer(to: &alignment) { pointer in
            var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer)
            return CTParagraphStyleCreate(&setting, 1)
        }
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        laidOut = (text, height, framesetter)
        return framesetter
    }

    private func enqueue(_ buffer: CVPixelBuffer, at time: CMTime) {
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
