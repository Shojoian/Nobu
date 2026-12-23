import Foundation

/// Two-way sync with trackers: progress made elsewhere (another app, the tracker's website) comes
/// back. When a saved title opens, each signed-in tracker that follows it is asked how far it is,
/// and chapters or episodes up to the furthest one are marked read here. Kura already sends its own
/// progress to trackers, so together the two directions keep them level.
///
/// It follows "Sync Trackers to Local Library" in Settings > Trackers, and asks each title at most
/// once every ten minutes.
@MainActor
enum TrackerPull {
    private static var asked: [String: Date] = [:]
    private static let interval: TimeInterval = 600

    /// The furthest progress any linked tracker reports for the title, or nil.
    static func progress(_ source: ExtensionSource, entryURL: String) async -> Int? {
        guard ExtensionServices.settings?.autoSyncTrackersToLocal == true,
              let trackers = ExtensionServices.trackers else { return nil }
        let key = ExtensionLibrary.key(source, entryURL)
        if let last = asked[key], Date().timeIntervalSince(last) < interval { return nil }
        asked[key] = Date()
        let media = ExtensionReadState.media(source, entryURL)
        var furthest: Int?
        for provider in trackers.authenticatedProviders {
            guard let remote = trackers.trackerId(for: media, providerId: provider.identifier) else { continue }
            guard let entry = try? await provider.getMediaListEntry(mediaId: remote), let done = entry.progress, done > 0 else { continue }
            furthest = max(furthest ?? 0, done)
        }
        return furthest
    }
}
