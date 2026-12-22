#if canImport(Libmpv)
import CoreVideo
import Foundation
private import Libmpv
import QuartzCore

/// One mpv player. Every call to mpv runs on this object's queue, so none waits on the main thread.
nonisolated final class MPVCore: @unchecked Sendable {
    nonisolated struct Track: Sendable, Equatable {
        let id: Int64
        /// "video", "audio" or "sub".
        let type: String
        let title: String?
        let language: String?
        let isSelected: Bool
        /// Added from another file, not part of the video.
        let isExternal: Bool
    }

    nonisolated enum Event: Sendable {
        /// The video is open and its tracks are known.
        case loaded
        case failed(String)
        case ended
        case position(Double)
        case length(Double)
        case paused(Bool)
        case buffering(Bool)
        /// A seek landed.
        case restarted
        case tracks([Track])
    }

    private let queue = DispatchQueue(label: "Nobuyomi.mpv", qos: .userInitiated)
    private let onEvent: @Sendable (Event) -> Void
    /// Only used on `queue` once `init` is done.
    private var handle: OpaquePointer?
    private var lastPosition = -1.0
    /// Draws the video into memory while picture in picture shows it. Only used on `queue`.
    private var frames: MPVFrameRenderer?

    private enum Observed: UInt64 {
        case position = 1
        case length
        case pause
        case pausedForCache
        case ended
        case trackCount
        case audioID
        case subtitleID
    }

    /// `options` are mpv's, set before it starts; ones it doesn't know are ignored.
    init?(layer: CAMetalLayer?, options: [(String, String)], onEvent: @escaping @Sendable (Event) -> Void) {
        guard let created = mpv_create() else { return nil }
        self.onEvent = onEvent
        handle = created
        if let layer {
            var window = Int64(Int(bitPattern: Unmanaged.passUnretained(layer).toOpaque()))
            mpv_set_option(created, "wid", MPV_FORMAT_INT64, &window)
        }
        for (name, value) in options {
            mpv_set_option_string(created, name, value)
        }
        guard mpv_initialize(created) >= 0 else {
            mpv_terminate_destroy(created)
            handle = nil
            return nil
        }
        mpv_request_log_messages(created, "error")
        mpv_observe_property(created, Observed.position.rawValue, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(created, Observed.length.rawValue, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(created, Observed.pause.rawValue, "pause", MPV_FORMAT_FLAG)
        mpv_observe_property(created, Observed.pausedForCache.rawValue, "paused-for-cache", MPV_FORMAT_FLAG)
        mpv_observe_property(created, Observed.ended.rawValue, "eof-reached", MPV_FORMAT_FLAG)
        mpv_observe_property(created, Observed.trackCount.rawValue, "track-list/count", MPV_FORMAT_INT64)
        mpv_observe_property(created, Observed.audioID.rawValue, "aid", MPV_FORMAT_STRING)
        mpv_observe_property(created, Observed.subtitleID.rawValue, "sid", MPV_FORMAT_STRING)
        mpv_set_wakeup_callback(created, { context in
            guard let context else { return }
            Unmanaged<MPVCore>.fromOpaque(context).takeUnretainedValue().wake()
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    /// Stops mpv. `then` runs on the main thread once nothing uses the layer any more.
    func destroy(then: @escaping @MainActor @Sendable () -> Void) {
        queue.async { [self] in
            if let handle {
                self.handle = nil
                frames?.close()
                frames = nil
                mpv_set_wakeup_callback(handle, nil, nil)
                mpv_terminate_destroy(handle)
            }
            Task { @MainActor in then() }
        }
    }

    // MARK: - Commands

    func command(_ arguments: [String]) {
        queue.async { [self] in run(arguments) }
    }

    func set(_ property: String, _ value: String) {
        queue.async { [self] in
            guard let handle else { return }
            mpv_set_property_string(handle, property, value)
        }
    }

    /// Opens `address`. `lists` are list options (such as headers) replaced as a whole.
    func load(_ address: String, properties: [(String, String)], lists: [(String, [String])]) {
        queue.async { [self] in
            guard let handle else { return }
            lastPosition = -1
            for (name, value) in properties {
                mpv_set_property_string(handle, name, value)
            }
            for (name, items) in lists {
                run(["change-list", name, "clr", ""])
                for item in items { run(["change-list", name, "append", item]) }
            }
            let status = run(["loadfile", address, "replace"])
            if status < 0 { onEvent(.failed(Self.message(status))) }
        }
    }

    func string(_ property: String) async -> String? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: read(property)) }
        }
    }

    /// Runs a command that writes a file, and returns whether it worked.
    func commandSucceeds(_ arguments: [String]) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: run(arguments) >= 0) }
        }
    }

    /// Runs a line of mpv commands as input.conf writes them, and returns mpv's error, or nil when it worked.
    func commandLine(_ text: String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            queue.async { [self] in
                guard let handle else { return continuation.resume(returning: Self.message(-1)) }
                let status = mpv_command_string(handle, text)
                continuation.resume(returning: status < 0 ? Self.message(status) : nil)
            }
        }
    }

    /// `text` with mpv's `${property}` parts filled in.
    func expandText(_ text: String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            queue.async { [self] in
                guard let handle else { return continuation.resume(returning: nil) }
                let words: [String] = ["expand-text", text]
                var pointers: [UnsafePointer<CChar>?] = words.map { UnsafePointer(strdup($0)) }
                pointers.append(nil)
                defer {
                    for pointer in pointers { free(UnsafeMutablePointer(mutating: pointer)) }
                }
                var node = mpv_node()
                guard mpv_command_ret(handle, &pointers, &node) >= 0 else { return continuation.resume(returning: nil) }
                defer { mpv_free_node_contents(&node) }
                guard node.format == MPV_FORMAT_STRING, let string = node.u.string else { return continuation.resume(returning: nil) }
                continuation.resume(returning: String(cString: string))
            }
        }
    }

    @discardableResult
    private func run(_ arguments: [String]) -> Int32 {
        guard let handle else { return -1 }
        var pointers: [UnsafePointer<CChar>?] = arguments.map { UnsafePointer(strdup($0)) }
        pointers.append(nil)
        defer {
            for pointer in pointers { free(UnsafeMutablePointer(mutating: pointer)) }
        }
        return mpv_command(handle, &pointers)
    }

    private func read(_ property: String) -> String? {
        guard let handle, let value = mpv_get_property_string(handle, property) else { return nil }
        defer { mpv_free(value) }
        return String(cString: value)
    }

    private static func message(_ status: Int32) -> String {
        String(cString: mpv_error_string(status))
    }

    // MARK: - Frames in memory

    /// Draws the video into memory, at most `maxWidth` pixels wide, and hands each frame to `onFrame`
    /// instead of the layer. `hwdec` is the decoder to use meanwhile: one that copies frames back.
    func startFrames(maxWidth: Int, hwdec: String, onFrame: @escaping @Sendable (CVPixelBuffer) -> Void) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: beginFrames(maxWidth, hwdec, onFrame)) }
        }
    }

    private func beginFrames(_ maxWidth: Int, _ hwdec: String, _ onFrame: @escaping @Sendable (CVPixelBuffer) -> Void) -> Bool {
        guard let handle else { return false }
        if frames != nil { return true }
        guard let width = read("dwidth").flatMap(Int.init), let height = read("dheight").flatMap(Int.init),
              width > 0, height > 0 else { return false }
        let scale = min(1, Double(maxWidth) / Double(width))
        let size = (width: Int((Double(width) * scale / 2).rounded()) * 2, height: Int((Double(height) * scale / 2).rounded()) * 2)
        guard let renderer = MPVFrameRenderer(handle: handle, width: size.width, height: size.height, onFrame: onFrame) else {
            return false
        }
        frames = renderer
        let video = read("vid") ?? "auto"
        mpv_set_property_string(handle, "hwdec", hwdec)
        mpv_set_property_string(handle, "vo", "libmpv")
        // The video restarts on the new output.
        mpv_set_property_string(handle, "vid", "no")
        mpv_set_property_string(handle, "vid", video == "no" ? "auto" : video)
        return true
    }

    /// Draws into the layer again; `vo` and `hwdec` are the usual ones. With `showsVideo` false the video
    /// stays off, as it must while the app is in the background.
    func stopFrames(vo: String, hwdec: String, showsVideo: Bool) {
        queue.async { [self] in
            guard let handle, let frames else { return }
            self.frames = nil
            let video = read("vid") ?? "auto"
            mpv_set_property_string(handle, "vo", vo)
            mpv_set_property_string(handle, "hwdec", hwdec)
            // Freeing the renderer turns the video off; it comes back on the layer.
            frames.close()
            mpv_set_property_string(handle, "vid", "no")
            if showsVideo { mpv_set_property_string(handle, "vid", video == "no" ? "auto" : video) }
        }
    }

    // MARK: - Events

    private func wake() {
        queue.async { [self] in drain() }
    }

    private func drain() {
        while let handle, let event = mpv_wait_event(handle, 0), event.pointee.event_id != MPV_EVENT_NONE {
            receive(event.pointee)
        }
    }

    private func receive(_ event: mpv_event) {
        switch event.event_id {
        case MPV_EVENT_FILE_LOADED:
            onEvent(.loaded)
            onEvent(.tracks(tracks()))
        case MPV_EVENT_PLAYBACK_RESTART:
            onEvent(.restarted)
        case MPV_EVENT_END_FILE:
            guard let data = event.data else { return }
            let end = data.assumingMemoryBound(to: mpv_event_end_file.self).pointee
            if end.reason == MPV_END_FILE_REASON_ERROR {
                onEvent(.failed(Self.message(end.error)))
            }
        case MPV_EVENT_LOG_MESSAGE:
            guard let data = event.data else { return }
            let log = data.assumingMemoryBound(to: mpv_event_log_message.self).pointee
            let text = AppLogMessage.withoutAddresses(String(cString: log.text)).trimmingCharacters(in: .whitespacesAndNewlines)
            AppLogger.player.error("mpv \(String(cString: log.prefix), privacy: .public): \(text, privacy: .public)")
        case MPV_EVENT_PROPERTY_CHANGE:
            guard let data = event.data else { return }
            changed(data.assumingMemoryBound(to: mpv_event_property.self).pointee, Observed(rawValue: event.reply_userdata))
        default:
            break
        }
    }

    private func changed(_ property: mpv_event_property, _ observed: Observed?) {
        switch observed {
        case .position:
            guard let value = double(property), abs(value - lastPosition) >= 0.2 else { return }
            lastPosition = value
            onEvent(.position(value))
        case .length:
            if let value = double(property) { onEvent(.length(value)) }
        case .pause:
            if let value = flag(property) { onEvent(.paused(value)) }
        case .pausedForCache:
            if let value = flag(property) { onEvent(.buffering(value)) }
        case .ended:
            if flag(property) == true { onEvent(.ended) }
        case .trackCount, .audioID, .subtitleID:
            onEvent(.tracks(tracks()))
        case nil:
            break
        }
    }

    private func double(_ property: mpv_event_property) -> Double? {
        guard property.format == MPV_FORMAT_DOUBLE, let data = property.data else { return nil }
        return data.assumingMemoryBound(to: Double.self).pointee
    }

    private func flag(_ property: mpv_event_property) -> Bool? {
        guard property.format == MPV_FORMAT_FLAG, let data = property.data else { return nil }
        return data.assumingMemoryBound(to: Int32.self).pointee != 0
    }

    private func tracks() -> [Track] {
        let count = read("track-list/count").flatMap(Int.init) ?? 0
        return (0..<count).compactMap { index in
            guard let type = read("track-list/\(index)/type"), let id = read("track-list/\(index)/id").flatMap(Int64.init) else { return nil }
            return Track(
                id: id,
                type: type,
                title: read("track-list/\(index)/title"),
                language: read("track-list/\(index)/lang"),
                isSelected: read("track-list/\(index)/selected") == "yes",
                isExternal: read("track-list/\(index)/external") == "yes"
            )
        }
    }
}
/// mpv's software renderer: frames drawn into pixel buffers on its own queue, at the video's pace.
private nonisolated final class MPVFrameRenderer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Nobuyomi.mpv.frames", qos: .userInteractive)
    /// Only used on `queue` after `init`.
    private var context: OpaquePointer?
    private var pool: CVPixelBufferPool?
    /// mpv's name of the pixel layout drawn: BGRA when it draws that, else BGR with a filler byte.
    private var format = "bgra"
    private let width: Int
    private let height: Int
    private let onFrame: @Sendable (CVPixelBuffer) -> Void

    init?(handle: OpaquePointer, width: Int, height: Int, onFrame: @escaping @Sendable (CVPixelBuffer) -> Void) {
        self.width = width
        self.height = height
        self.onFrame = onFrame
        var created: OpaquePointer?
        let status: Int32 = "sw".withCString { api in
            var params = [
                mpv_render_param(type: MPV_RENDER_PARAM_API_TYPE, data: UnsafeMutableRawPointer(mutating: api)),
                mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil)
            ]
            return mpv_render_context_create(&created, handle, &params)
        }
        guard status >= 0, let created else { return nil }
        context = created
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferBytesPerRowAlignmentKey as String: 64,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        mpv_render_context_set_update_callback(created, { context in
            guard let context else { return }
            Unmanaged<MPVFrameRenderer>.fromOpaque(context).takeUnretainedValue().frameReady()
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    /// Stops drawing and frees mpv's renderer. Waits for a frame being drawn.
    func close() {
        queue.sync {
            guard let context else { return }
            self.context = nil
            mpv_render_context_set_update_callback(context, nil, nil)
            mpv_render_context_free(context)
        }
    }

    /// Called by mpv on its own thread: no mpv call may happen here.
    private func frameReady() {
        queue.async { [self] in draw() }
    }

    private func draw() {
        guard let context, mpv_render_context_update(context) & UInt64(MPV_RENDER_UPDATE_FRAME.rawValue) != 0,
              let pool else { return }
        var created: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created) == kCVReturnSuccess, let buffer = created else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        var status: Int32 = -1
        if let base = CVPixelBufferGetBaseAddress(buffer) {
            status = render(context, into: base, stride: CVPixelBufferGetBytesPerRow(buffer))
            if status < 0, format == "bgra" {
                format = "bgr0"
                status = render(context, into: base, stride: CVPixelBufferGetBytesPerRow(buffer))
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        if status >= 0 { onFrame(buffer) }
    }

    private func render(_ context: OpaquePointer, into base: UnsafeMutableRawPointer, stride: Int) -> Int32 {
        var size: [Int32] = [Int32(width), Int32(height)]
        var bytesPerRow = stride
        return size.withUnsafeMutableBufferPointer { size in
            withUnsafeMutablePointer(to: &bytesPerRow) { bytesPerRow in
                format.withCString { format in
                    var params = [
                        mpv_render_param(type: MPV_RENDER_PARAM_SW_SIZE, data: UnsafeMutableRawPointer(size.baseAddress)),
                        mpv_render_param(type: MPV_RENDER_PARAM_SW_FORMAT, data: UnsafeMutableRawPointer(mutating: format)),
                        mpv_render_param(type: MPV_RENDER_PARAM_SW_STRIDE, data: UnsafeMutableRawPointer(bytesPerRow)),
                        mpv_render_param(type: MPV_RENDER_PARAM_SW_POINTER, data: base),
                        mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil)
                    ]
                    return mpv_render_context_render(context, &params)
                }
            }
        }
    }
}
#endif
