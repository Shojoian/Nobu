import Foundation
import Observation

/// One row of the Feed: a source's latest titles, or one of its saved searches.
nonisolated struct FeedItem: Codable, Sendable, Identifiable, Hashable {
    var id = UUID().uuidString
    var sourceID: String
    /// A saved search of the source to run; nil lists its latest titles (popular where it has no latest).
    var savedSearchID: String?
}

/// The sources and saved searches the Feed shows, in order.
@Observable
final class SourceFeed {
    static let shared = SourceFeed()
    /// Each row is a call to an extension, so the Feed keeps to a few.
    static let limit = 12

    private static let key = "kura.feed"
    private let defaults: UserDefaults
    private(set) var items: [FeedItem]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([FeedItem].self, from: $0) } ?? []
    }

    var isFull: Bool { items.count >= Self.limit }

    func contains(sourceID: String, savedSearchID: String? = nil) -> Bool {
        items.contains { $0.sourceID == sourceID && $0.savedSearchID == savedSearchID }
    }

    /// Adds a row at the end, unless it is there already or the Feed is full.
    @discardableResult
    func add(sourceID: String, savedSearchID: String? = nil) -> Bool {
        guard !isFull, !contains(sourceID: sourceID, savedSearchID: savedSearchID) else { return false }
        items.append(FeedItem(sourceID: sourceID, savedSearchID: savedSearchID))
        persist()
        return true
    }

    func remove(sourceID: String, savedSearchID: String? = nil) {
        items.removeAll { $0.sourceID == sourceID && $0.savedSearchID == savedSearchID }
        persist()
    }

    func remove(atOffsets offsets: IndexSet) {
        items = items.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        persist()
    }

    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        var moved = items
        let picked = offsets.sorted().map { moved[$0] }
        let before = offsets.filter { $0 < destination }.count
        for offset in offsets.sorted(by: >) { moved.remove(at: offset) }
        moved.insert(contentsOf: picked, at: destination - before)
        items = moved
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: Self.key) }
    }
}
