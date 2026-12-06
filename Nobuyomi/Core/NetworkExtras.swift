import Foundation
import Observation

/// Settings > Network for extensions: their DNS, TLS and user agent.
@Observable
final class NetworkExtras {
    static let shared = NetworkExtras()

    nonisolated enum DNS: String, CaseIterable, Sendable {
        /// The network's own.
        case system = ""
        case cloudflare
        case google
        case adguard

        var title: String {
            switch self {
            case .system: String(localized: "Off")
            case .cloudflare: "Cloudflare"
            case .google: "Google"
            case .adguard: "AdGuard"
            }
        }
    }

    /// Looks names up over HTTPS instead of with the network's DNS.
    var dns: DNS {
        didSet { UserDefaults.standard.set(dns.rawValue, forKey: Keys.dns) }
    }
    /// Extensions' secure connections are made by iOS (as Safari's are) instead of Java.
    var appleTls: Bool {
        didSet { UserDefaults.standard.set(appleTls, forKey: Keys.appleTls) }
    }
    /// Empty for WebKit's own.
    var userAgent: String {
        didSet { UserDefaults.standard.set(userAgent, forKey: Keys.userAgent) }
    }

    private enum Keys {
        static let dns = "nobu_secure_dns"
        static let appleTls = "nobu_apple_tls"
        static let userAgent = "nobu_custom_user_agent"
    }

    private init() {
        dns = UserDefaults.standard.string(forKey: Keys.dns).flatMap(DNS.init(rawValue:)) ?? .system
        appleTls = UserDefaults.standard.object(forKey: Keys.appleTls) as? Bool ?? true
        userAgent = UserDefaults.standard.string(forKey: Keys.userAgent) ?? ""
    }
}
