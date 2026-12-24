import Foundation
import SwiftUI

/// Handoff of a title page: a title open on one device shows on the others signed in to the same
/// Apple Account, and opening it there opens the same title from that device's Library. The title
/// has to be in that Library too, as it is when both devices sync it (Settings > Sync).
nonisolated enum TitleHandoff {
    static let activityType = "Na.Shojoian.Nobu.title"
    private static let idKey = "id"

    /// Fills in the activity for the title `id` called `name`. Not tied to the main actor: iOS can ask
    /// for the activity's contents from a thread of its own when it saves it.
    static func describe(_ activity: NSUserActivity, id: String, name: String) {
        activity.title = name
        activity.userInfo = [idKey: id]
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = false
        activity.isEligibleForPrediction = false
    }

    /// Another device handed over a title: the Library opens it when it has it, or opens anyway.
    @MainActor
    static func open(_ activity: NSUserActivity) {
        guard let id = activity.userInfo?[idKey] as? String else { return }
        if ExtensionLibrary.shared.titles.contains(where: { $0.id == id }) {
            LibrarySpotlight.shared.pendingTitleID = id
        } else {
            QuickActions.shared.pending = .library
        }
    }
}

extension View {
    /// Offers the title `id`, when it is in the Library, to the person's other devices.
    func titleHandoff(id: String, name: String, isSaved: Bool) -> some View {
        userActivity(TitleHandoff.activityType, isActive: isSaved) { @Sendable activity in
            TitleHandoff.describe(activity, id: id, name: name)
        }
    }
}
