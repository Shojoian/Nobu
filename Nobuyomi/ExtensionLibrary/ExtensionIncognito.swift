import Foundation
import Observation

/// Extensions whose titles leave no history, like Incognito Mode but for one extension at a time.
@Observable
final class ExtensionIncognito {
    static let shared = ExtensionIncognito()

    private static let key = "kura.incognitoExtensions"
    private let defaults: UserDefaults
    private(set) var packages: Set<String>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        packages = Set(defaults.stringArray(forKey: Self.key) ?? [])
    }

    func contains(_ packageName: String) -> Bool { packages.contains(packageName) }

    func set(_ packageName: String, incognito: Bool) {
        if incognito { packages.insert(packageName) } else { packages.remove(packageName) }
        defaults.set(packages.sorted(), forKey: Self.key)
    }

    /// Whether reading or watching from this extension is kept out of History and reading time:
    /// when Incognito Mode is on for everything, or for this extension.
    func hides(_ packageName: String, everywhere: Bool) -> Bool {
        everywhere || contains(packageName)
    }
}
