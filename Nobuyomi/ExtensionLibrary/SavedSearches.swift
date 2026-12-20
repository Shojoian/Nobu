import Foundation
import Observation

/// A search kept for a source: its words and its filters, to run again with a tap.
nonisolated struct SavedSearch: Codable, Sendable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name: String
    var query: String
    var filters: [ExtensionFilter]
}

/// Searches saved for each source, shown as chips under its search field.
@Observable
final class SavedSearches {
    static let shared = SavedSearches()

    private static let key = "kura.savedSearches"
    private let defaults: UserDefaults
    private(set) var bySource: [String: [SavedSearch]]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        bySource = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: [SavedSearch]].self, from: $0) } ?? [:]
    }

    func searches(for source: ExtensionSource) -> [SavedSearch] { bySource[source.id] ?? [] }

    /// Saves a search under `name`. A search with the same name for this source is replaced.
    @discardableResult
    func save(name: String, query: String, filters: [ExtensionFilter], for source: ExtensionSource) -> SavedSearch? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !words.isEmpty || !filters.isEmpty else { return nil }
        var list = bySource[source.id] ?? []
        let search = SavedSearch(name: trimmed, query: words, filters: filters)
        if let index = list.firstIndex(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            list[index] = search
        } else {
            list.append(search)
        }
        bySource[source.id] = list
        persist()
        return search
    }

    func remove(_ search: SavedSearch, for source: ExtensionSource) {
        bySource[source.id]?.removeAll { $0.id == search.id }
        if bySource[source.id]?.isEmpty == true { bySource[source.id] = nil }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(bySource) { defaults.set(data, forKey: Self.key) }
    }
}
