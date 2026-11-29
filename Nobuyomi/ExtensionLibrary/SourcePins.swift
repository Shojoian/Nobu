import Foundation
import Observation

/// Pinned sources, and the last one used.
@Observable
final class SourcePins {
    static let shared = SourcePins()

    private(set) var pinnedIDs: Set<String>
    private(set) var lastUsedID: String?

    private let defaults: UserDefaults
    private static let pinnedKey = "nobu_pinned_sources"
    private static let lastUsedKey = "nobu_last_used_source"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        pinnedIDs = Set(defaults.stringArray(forKey: Self.pinnedKey) ?? [])
        lastUsedID = defaults.string(forKey: Self.lastUsedKey)
    }

    func isPinned(_ source: ExtensionSource) -> Bool { pinnedIDs.contains(source.id) }

    func toggle(_ source: ExtensionSource) {
        pinnedIDs.formSymmetricDifference([source.id])
        defaults.set(pinnedIDs.sorted(), forKey: Self.pinnedKey)
    }

    func markUsed(_ source: ExtensionSource) {
        lastUsedID = source.id
        defaults.set(source.id, forKey: Self.lastUsedKey)
    }

    func pinned(among sources: [ExtensionSource]) -> [ExtensionSource] { sources.filter { pinnedIDs.contains($0.id) } }

    func lastUsed(among sources: [ExtensionSource]) -> [ExtensionSource] { sources.filter { $0.id == lastUsedID } }
}
