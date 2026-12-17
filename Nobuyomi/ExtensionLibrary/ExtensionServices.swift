import Foundation
import SourceKit

/// The app's services as the extension screens and stores use them: settings, read marks, trackers.
enum ExtensionServices {
    static var settings: AppSettingsStore? { bootstrap?.settingsStore }
    static var progress: ReadProgressManager? { bootstrap?.readProgressManager }
    static var trackers: TrackerManager? { bootstrap?.trackerManager }

    /// Makes tracker sheets.
    static var tracking: TrackingViewFactory? {
        bootstrap?.appScope?.viewFactory.mediaDetailViewFactory?.trackingViewFactory
    }

    /// The services' owner, once the database is open. Before that, and while it can't be opened,
    /// there are none: making the bootstrap opens the database, which would stop the app.
    private static var bootstrap: DurableStateBootstrap? {
        AppDatabase.isOpen ? DurableStateBootstrap.shared : nil
    }

    /// Whether downloads may use the network right now (Settings > Network > Download Network).
    static var allowsDownloads: Bool {
        guard let settings else { return true }
        let policy = settings.networkPolicy
        return isAllowed(policy.projection(path: policy.observedPath ?? .unknown).bulkDownloads)
    }

    /// Whether checking for new chapters by itself may use the network right now.
    static var allowsAutomaticChecks: Bool {
        guard let settings else { return true }
        let policy = settings.networkPolicy
        return isAllowed(policy.projection(path: policy.observedPath ?? .unknown).automaticChecks)
    }

    private static func isAllowed(_ decision: NetworkDecision) -> Bool {
        switch decision {
        case .allow: true
        case .wait: false
        }
    }
}

/// Read and watched marks of extension titles, in the app's progress store.
enum ExtensionReadState {
    static func media(_ source: ExtensionSource, _ entryURL: String) -> MediaIdentity {
        MediaIdentity(
            pluginId: ExtensionPluginID.make(source),
            canonicalMediaId: entryURL,
            mediaKind: source.kind == .anime ? .anime : .manga
        )
    }

    static func isRead(_ source: ExtensionSource, _ entryURL: String, _ item: ExtensionItem) -> Bool {
        ExtensionServices.progress?.isRead(
            media: media(source, entryURL),
            chapterId: item.url,
            chapterNum: item.number >= 0 ? item.number : nil
        ) ?? false
    }

    static func setRead(_ read: Bool, _ source: ExtensionSource, _ entryURL: String, _ items: [ExtensionItem]) async {
        guard !items.isEmpty else { return }
        try? await ExtensionServices.progress?.setRead(
            read,
            media: media(source, entryURL),
            chapters: items.map { ($0.url, $0.number >= 0 ? $0.number : nil) }
        )
        ExtensionLibrary.shared.recountUnread(source, entryURL: entryURL)
    }

    /// The page (or second) reading stopped at in `item`, when it is the last one opened.
    static func position(_ source: ExtensionSource, _ entryURL: String, _ item: ExtensionItem) -> Int? {
        ExtensionServices.progress?
            .savedPosition(media: media(source, entryURL), chapterKey: item.url)
            .map { Int($0) }
    }
}

/// What the reader and player report about extension titles: an opened or finished chapter or episode.
enum ExtensionReadingEvents {
    /// A chapter or episode was opened in the reader or player (not in incognito).
    static func opened(pluginID: String, entryURL: String, itemURL: String) {
        guard let sourceID = ExtensionPluginID.sourceID(pluginID) else { return }
        ExtensionHistory.shared.continued(sourceID: sourceID, entryURL: entryURL, itemURL: itemURL)
    }

    /// A chapter was read, or an episode watched, to its end.
    static func finished(media: MediaIdentity, itemURL: String) {
        guard let sourceID = ExtensionPluginID.sourceID(media.pluginId) else { return }
        ExtensionLibrary.shared.recountUnread(sourceID: sourceID, entryURL: media.canonicalMediaId)
        ExtensionDownloads.shared.finished(sourceID: sourceID, entryURL: media.canonicalMediaId, itemURL: itemURL)
    }
}
