import Foundation

/// The sources the person looks in first when moving titles to other extensions, in their order.
/// The mass move starts with them picked, and a single move lists their matches first.
enum MigrationSourcePreferences {
    private static let key = "nobu_migration_sources"

    static var ids: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    /// The saved sources among `available` of these kinds, in the saved order.
    static func sources(from available: [ExtensionSource], kinds: Set<ExtensionKind>) -> [ExtensionSource] {
        let byID = Dictionary(available.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }.filter { kinds.contains($0.kind) }
    }

    /// Saves `chosen` as the order for its kinds, keeping the saved sources of other kinds.
    static func remember(_ chosen: [ExtensionSource], kinds: Set<ExtensionKind>, all: [ExtensionSource]) {
        let kindByID = Dictionary(all.map { ($0.id, $0.kind) }, uniquingKeysWith: { first, _ in first })
        let chosenIDs = chosen.map(\.id)
        let others = ids.filter { id in
            guard !chosenIDs.contains(id) else { return false }
            guard let kind = kindByID[id] else { return true }
            return !kinds.contains(kind)
        }
        UserDefaults.standard.set(chosenIDs + others, forKey: key)
    }
}
