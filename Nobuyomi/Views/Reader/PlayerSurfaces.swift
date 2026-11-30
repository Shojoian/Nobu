import AVKit
import SwiftUI

// MARK: - Seek flash

struct SeekFlash: Equatable {
    let id = UUID()
    let seconds: Double
}

struct SeekFlashView: View {
    let flash: SeekFlash

    var body: some View {
        HStack {
            if flash.seconds > 0 { Spacer() }
            Label(
                flash.seconds > 0 ? "+\(Int(flash.seconds))s" : "\(Int(flash.seconds))s",
                systemImage: flash.seconds > 0 ? "goforward" : "gobackward"
            )
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.black.opacity(0.45), in: Capsule())
            .padding(.horizontal, 48)
            if flash.seconds < 0 { Spacer() }
        }
    }
}

// MARK: - Video surface

/// The video, drawn by an AVPlayerLayer, which also backs picture in picture.
struct PlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    let gravity: AVLayerVideoGravity
    let chrome: PlayerChromeModel

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = gravity
        chrome.attachLayer(view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
        if view.playerLayer.videoGravity != gravity { view.playerLayer.videoGravity = gravity }
    }
}

final class PlayerLayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        (layer as? AVPlayerLayer) ?? AVPlayerLayer()
    }
}

#if canImport(Libmpv)
/// mpv's picture. The view belongs to the surface, which outlives SwiftUI's updates.
struct MPVSurfaceView: UIViewRepresentable {
    let surface: MPVPlaybackSurface

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard surface.view.superview !== container else { return }
        for old in container.subviews { old.removeFromSuperview() }
        surface.view.frame = container.bounds
        surface.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(surface.view)
    }
}
#endif

extension View {
    /// A short text over the video.
    func playerMessage() -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.black.opacity(0.6), in: Capsule())
            .padding(.horizontal, 24)
    }
}

/// The system AirPlay button.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor.tintColor
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
