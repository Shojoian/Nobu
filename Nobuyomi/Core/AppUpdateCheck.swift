import Foundation
import Observation

/// Looks for a newer release of the app, once a day, unless the person turned that off.
@Observable
final class AppUpdateCheck {
    static let shared = AppUpdateCheck()

    nonisolated struct Release: Codable, Equatable, Sendable {
        let version: String
        let page: URL
    }

    var isOn: Bool {
        didSet {
            defaults.set(isOn, forKey: Keys.isOn)
            if !isOn {
                available = nil
                unannounced = nil
            }
        }
    }
    private(set) var available: Release?
    /// A newer release the person hasn't been told about yet. The app tells them once for each version.
    private(set) var unannounced: Release?
    private(set) var isChecking = false
    private(set) var failure: String?

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let isOn = "nobu_checks_for_app_updates"
        static let last = "nobu_last_app_update_check"
        static let announced = "nobu_announced_app_update"
    }

    private static let address = "https://api.github.com/repos/Shojoian/Nobu/releases/latest"

    private init() {
        isOn = defaults.object(forKey: Keys.isOn) as? Bool ?? true
    }

    func checkIfDue() async {
        let last = defaults.object(forKey: Keys.last) as? Date ?? .distantPast
        guard isOn, Date().timeIntervalSince(last) > 86_400 || available == nil && Date().timeIntervalSince(last) > 3_600 else { return }
        await check()
    }

    func check() async {
        guard !isChecking, let url = URL(string: Self.address) else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let latest = try JSONDecoder().decode(Latest.self, from: data)
            defaults.set(Date(), forKey: Keys.last)
            failure = nil
            let version = latest.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            available = Self.isNewer(version, than: AppVersion.marketing) ? Release(version: version, page: latest.html_url) : nil
            unannounced = available.flatMap { release in
                defaults.string(forKey: Keys.announced) == release.version ? nil : release
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The person has seen the notice about `unannounced`; it doesn't show again for that version.
    func markAnnounced() {
        if let unannounced {
            defaults.set(unannounced.version, forKey: Keys.announced)
        }
        unannounced = nil
    }

    private nonisolated struct Latest: Decodable, Sendable {
        let tag_name: String // swiftlint:disable:this identifier_name
        let html_url: URL // swiftlint:disable:this identifier_name
    }

    /// Whether "0.10.0" is later than "0.9.1".
    nonisolated static func isNewer(_ lhs: String, than rhs: String) -> Bool {
        let left = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let right = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}
