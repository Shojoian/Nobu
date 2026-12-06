import Foundation

/// What extensions answered during this launch. Pages that come back on screen (switching tabs, going
/// back) show it again instead of asking the sources once more; pulling to refresh asks again. Nothing
/// is kept after the app quits, so each launch starts fresh.
enum ExtensionSessionCache {
    /// A source's popular or latest list, as far as it was scrolled.
    struct Listing {
        var entries: [ExtensionEntry]
        var page: Int
        var hasNextPage: Bool
    }

    /// A title's page: its details and its chapters, episodes or seasons.
    struct Title {
        var details: ExtensionEntry?
        var items: [ExtensionItem]
        var seasons: [ExtensionEntry]
    }

    static var listings: [String: Listing] = [:]
    static var titles: [String: Title] = [:]

    static func listingKey(_ source: ExtensionSource, _ mode: ExtensionStore.BrowseMode) -> String {
        "\(source.id)|\(mode)"
    }

    static func titleKey(_ source: ExtensionSource, _ entryURL: String) -> String {
        "\(source.id)|\(entryURL)"
    }
}
