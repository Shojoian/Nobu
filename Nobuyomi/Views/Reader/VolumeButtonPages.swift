import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

/// Turns pages with the volume buttons, as Mihon's reader can: up goes back, down goes forward.
/// iOS gives apps no button events, so this watches the volume, sets it back after each press
/// through a hidden volume view (which also keeps the volume overlay away), and keeps the volume
/// off the very top and bottom so both buttons always register.
@MainActor
final class VolumeButtonWatcher {
    private var observation: NSKeyValueObservation?
    private var volume: Float = 0.5
    private var startVolume: Float?
    private var changedCategory = false
    private var resetting = false
    private weak var slider: UISlider?
    private var onPress: ((Bool) -> Void)?

    /// The volume kept while watching, so a press up or down always changes it.
    nonisolated static func usable(_ volume: Float) -> Float { min(max(volume, 0.0625), 0.9375) }

    /// Whether a change from `old` to `new` is the down button, which turns forward.
    nonisolated static func isForward(from old: Float, to new: Float) -> Bool { new < old }

    func start(slider: UISlider?, onPress: @escaping (Bool) -> Void) {
        guard observation == nil else { return }
        self.slider = slider
        self.onPress = onPress
        let session = AVAudioSession.sharedInstance()
        // Watching needs an active session. One the app set up for playing keeps its category;
        // the default one would stop other apps' sound, so it becomes one that mixes in.
        if session.category == .soloAmbient {
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            changedCategory = true
        }
        try? session.setActive(true)
        startVolume = session.outputVolume
        volume = Self.usable(session.outputVolume)
        if volume != session.outputVolume { set(volume) }
        observation = session.observe(\.outputVolume, options: [.new, .old]) { [weak self] _, change in
            guard let new = change.newValue else { return }
            Task { @MainActor in self?.changed(to: new) }
        }
    }

    func stop() {
        observation = nil
        onPress = nil
        if let startVolume, startVolume != volume { set(startVolume) }
        startVolume = nil
        if changedCategory {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            try? AVAudioSession.sharedInstance().setCategory(.soloAmbient)
            changedCategory = false
        }
    }

    private func changed(to new: Float) {
        guard !resetting else {
            if abs(new - volume) < 0.01 { resetting = false }
            return
        }
        guard abs(new - volume) >= 0.01 else { return }
        onPress?(Self.isForward(from: volume, to: new))
        set(volume)
    }

    private func set(_ value: Float) {
        guard let slider else { return }
        resetting = true
        slider.value = value
        slider.sendActions(for: .valueChanged)
        // A reset that iOS doesn't report back mustn't swallow the next press.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.resetting = false
        }
    }
}

/// A volume view the person can't see: it lets the app set the volume and hides the system overlay.
private struct HiddenVolumeView: UIViewRepresentable {
    let onSlider: (UISlider?) -> Void

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: -200, y: -200, width: 100, height: 40))
        view.alpha = 0.0001
        view.isUserInteractionEnabled = false
        DispatchQueue.main.async {
            onSlider(view.subviews.compactMap { $0 as? UISlider }.first)
        }
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

private struct VolumeButtonPages: ViewModifier {
    let isOn: Bool
    let onPress: (Bool) -> Void
    @State private var watcher = VolumeButtonWatcher()
    @State private var slider: UISlider?
    @Environment(\.scenePhase) private var scenePhase

    private var isWatching: Bool { isOn && slider != nil && scenePhase == .active }

    func body(content: Content) -> some View {
        content
            .background {
                if isOn {
                    HiddenVolumeView { slider = $0 }
                        .frame(width: 1, height: 1)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: isWatching) { _, watching in update(watching) }
            .onAppear { update(isWatching) }
            .onDisappear { watcher.stop() }
    }

    private func update(_ watching: Bool) {
        if watching {
            watcher.start(slider: slider, onPress: onPress)
        } else {
            watcher.stop()
        }
    }
}

extension View {
    /// Turns pages with the volume buttons while `isOn`: `onPress(true)` for down (forward).
    func volumeButtonPages(_ isOn: Bool, onPress: @escaping (Bool) -> Void) -> some View {
        modifier(VolumeButtonPages(isOn: isOn, onPress: onPress))
    }
}
