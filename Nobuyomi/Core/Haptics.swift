import SwiftUI
import UIKit

/// Small taps from the phone's Taptic Engine that confirm an action: saving a title, marking chapters,
/// starting a download, picking titles. Haptic Feedback, in Settings > Appearance, turns them off.
@MainActor
enum Haptics {
    static let settingKey = "kura.hapticFeedback"

    /// Whether the person wants them; on unless turned off.
    static var isOn: Bool {
        UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true
    }

    /// Something was added or finished: a title saved, chapters marked as read.
    static func success() {
        guard isOn else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Something was taken away: a title removed, a mark cleared, a download deleted.
    static func removal() {
        guard isOn else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
    }

    /// A light tap for a small step: a download queued, a bookmark set.
    static func tap() {
        guard isOn else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// A pick changed: a title selected, a chip turned on.
    static func selection() {
        guard isOn else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// The Haptic Feedback switch, in Settings > Appearance.
struct HapticsSection: View {
    @AppStorage(Haptics.settingKey) private var isOn = true

    var body: some View {
        Section {
            Toggle("Haptic Feedback", isOn: $isOn)
        } footer: {
            Text("A light tap when you save a title, mark chapters or episodes, start a download, select titles, or double-tap or hold in the player.")
        }
    }
}
