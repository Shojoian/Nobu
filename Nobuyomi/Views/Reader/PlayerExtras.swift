import AVFoundation
import CoreImage
import SourceKit
import SwiftUI

// MARK: - Picture filters

/// Brightness, contrast and saturation for the video, kept for every episode.
@MainActor
@Observable
final class VideoFilters {
    static let shared = VideoFilters()

    var brightness: Double { didSet { save() } }
    var contrast: Double { didSet { save() } }
    var saturation: Double { didSet { save() } }

    var isAdjusted: Bool { brightness != 0 || contrast != 1 || saturation != 1 }

    private init() {
        let defaults = UserDefaults.standard
        brightness = defaults.object(forKey: "player.filter.brightness") as? Double ?? 0
        contrast = defaults.object(forKey: "player.filter.contrast") as? Double ?? 1
        saturation = defaults.object(forKey: "player.filter.saturation") as? Double ?? 1
    }

    func reset() {
        brightness = 0
        contrast = 1
        saturation = 1
    }

    private func save() {
        let defaults = UserDefaults.standard
        defaults.set(brightness, forKey: "player.filter.brightness")
        defaults.set(contrast, forKey: "player.filter.contrast")
        defaults.set(saturation, forKey: "player.filter.saturation")
    }
}

extension View {
    /// Draws the video with the picture filters set in the player.
    func videoFilters() -> some View {
        modifier(VideoFilterModifier())
    }
}

private struct VideoFilterModifier: ViewModifier {
    @State private var filters = VideoFilters.shared

    func body(content: Content) -> some View {
        if filters.isAdjusted {
            content
                .brightness(filters.brightness)
                .contrast(filters.contrast)
                .saturation(filters.saturation)
        } else {
            content
        }
    }
}

/// The player's Picture sheet: sliders for the filters.
struct PlayerPictureSheet: View {
    @State private var filters = VideoFilters.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                filterRow("Brightness", systemImage: "sun.max", value: $filters.brightness, range: -0.5...0.5, neutral: 0)
                filterRow("Contrast", systemImage: "circle.lefthalf.filled", value: $filters.contrast, range: 0.5...1.8, neutral: 1)
                filterRow("Saturation", systemImage: "drop", value: $filters.saturation, range: 0...2, neutral: 1)
                Section {
                    Button("Reset", role: .destructive) { filters.reset() }
                        .disabled(!filters.isAdjusted)
                } footer: {
                    Text("The picture filters stay on for every episode until you reset them.")
                }
            }
            .navigationTitle("Picture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func filterRow(
        _ title: LocalizedStringKey,
        systemImage: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        neutral: Double
    ) -> some View {
        Section {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                Slider(value: value, in: range)
                Text(String(format: "%+.0f%%", (value.wrappedValue - neutral) * 100))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
        } header: {
            Text(title)
        }
    }
}

// MARK: - Seek previews

extension View {
    /// Shows the frame at `time` above the view while the user drags the seek bar. Only Apple's
    /// player can show frames; with mpv the bubble shows the time alone.
    func seekPreview(time: Double?, surface: (any VideoPlaybackSurface)?) -> some View {
        modifier(SeekPreviewModifier(time: time, surface: surface))
    }
}

private struct SeekPreviewModifier: ViewModifier {
    let time: Double?
    let surface: (any VideoPlaybackSurface)?
    @State private var previewer: SeekPreviewer?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let time {
                    GeometryReader { geometry in
                        bubble(time)
                            .position(x: min(max(geometry.size.width * fraction(time), 80), max(geometry.size.width - 80, 80)), y: -64)
                    }
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: time) { _, newTime in
                guard let newTime else {
                    previewer?.stop()
                    previewer = nil
                    return
                }
                if previewer == nil, let player = (surface as? AVPlayerVideoPlaybackSurface)?.player {
                    previewer = SeekPreviewer(source: player)
                }
                previewer?.request(newTime)
            }
            // The preview's silent second player mustn't outlive the screen, as when the player
            // closes during a drag.
            .onDisappear {
                previewer?.stop()
                previewer = nil
            }
    }

    private func fraction(_ time: Double) -> Double {
        guard let length = (surface as? any PlaybackControlling)?.length, length.isFinite, length > 0 else { return 0.5 }
        return min(max(time / length, 0), 1)
    }

    private func bubble(_ time: Double) -> some View {
        VStack(spacing: 4) {
            if let image = previewer?.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 160, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        // Keeps the frame's edge visible over a bright picture.
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                    }
            }
            Text(Duration.seconds(max(time, 0)).formatted(.time(pattern: time >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.black.opacity(0.6), in: Capsule())
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
    }
}

/// Takes frames for the seek bar from a second, silent player on the same stream, which works for
/// HLS too (an image generator doesn't). Requests come in faster than seeks finish; only the
/// newest is kept.
@MainActor
@Observable
final class SeekPreviewer {
    private(set) var image: UIImage?
    private let player: AVPlayer
    private let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
    private var seeking = false
    private var pending: Double?
    private let context = CIContext()

    init?(source: AVPlayer) {
        guard let asset = source.currentItem?.asset else { return nil }
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 1
        item.add(output)
        player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
    }

    func request(_ time: Double) {
        pending = time
        guard !seeking else { return }
        next()
    }

    func stop() {
        pending = nil
        player.replaceCurrentItem(with: nil)
    }

    private func next() {
        guard let time = pending else { return }
        pending = nil
        seeking = true
        let target = CMTime(seconds: time, preferredTimescale: 600)
        let tolerance = CMTime(seconds: 2, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // The frame needs a moment to decode after the seek.
                try? await Task.sleep(for: .milliseconds(120))
                self.capture()
                self.seeking = false
                self.next()
            }
        }
    }

    private func capture() {
        let now = player.currentTime()
        guard let buffer = output.copyPixelBuffer(forItemTime: now, itemTimeForDisplay: nil) else { return }
        let picture = CIImage(cvPixelBuffer: buffer)
        let scale = 180 / max(picture.extent.height, 1)
        let small = picture.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(small, from: small.extent) else { return }
        image = UIImage(cgImage: cgImage)
    }
}

// MARK: - Player buttons

extension VideoPlayerView {
    func iconButton(_ systemImage: String, label: LocalizedStringKey, size: CGFloat = 17, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: max(44, size + 19), height: max(44, size + 19))
        }
        .accessibilityLabel(Text(label))
    }

    /// `compact` is the shorter pill for the video's frame above the episodes.
    func pillButton(_ systemImage: String, title: String?, label: LocalizedStringKey, compact: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                if let title { Text(title) }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, title == nil ? 10 : 12)
            .padding(.vertical, compact ? 5 : 7)
            .nobuGlass(in: Capsule())
            .frame(minHeight: compact ? 32 : 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
    }
}
