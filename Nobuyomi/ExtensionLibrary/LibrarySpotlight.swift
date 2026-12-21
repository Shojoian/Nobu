import CoreSpotlight
import Foundation
import Observation
import UniformTypeIdentifiers

/// Puts Library titles in Spotlight, so searching on the Home Screen finds them, and opens the one
/// picked there.
@Observable
final class LibrarySpotlight {
    static let shared = LibrarySpotlight()
    nonisolated static let domain = "kura.library"

    /// A title Spotlight asked to open, waiting for the Library to show it.
    var pendingTitleID: String?
    private var indexedIDs: Set<String> = []

    /// Sends the Library to Spotlight when it changed since the last time.
    func index(_ titles: [SavedTitle]) {
        let ids = Set(titles.map(\.id))
        guard ids != indexedIDs else { return }
        indexedIDs = ids
        Task {
            let index = CSSearchableIndex.default()
            try? await index.deleteSearchableItems(withDomainIdentifiers: [Self.domain])
            try? await index.indexSearchableItems(titles.map(Self.item))
        }
    }

    /// Spotlight opened Kura on a title.
    func open(_ activity: NSUserActivity) {
        guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
        pendingTitleID = id
    }

    /// The title waiting to open, if the Library has it; clears the request either way.
    func takePending(from titles: [SavedTitle]) -> SavedTitle? {
        guard let id = pendingTitleID else { return nil }
        pendingTitleID = nil
        return titles.first { $0.id == id }
    }

    nonisolated static func item(_ title: SavedTitle) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = title.entry.title
        attributes.contentDescription = [title.entry.author, title.source.name]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        attributes.keywords = title.entry.genres + [title.source.kind == .anime ? "anime" : "manga"]
        return CSSearchableItem(uniqueIdentifier: title.id, domainIdentifier: domain, attributeSet: attributes)
    }
}
