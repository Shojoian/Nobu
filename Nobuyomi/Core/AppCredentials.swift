import Foundation

/// Client IDs for the services Nobuyomi signs in to. Each one belongs to an app registered by
/// whoever uses it, so none is built in: people enter theirs in Settings > Trackers, and sign-in to a
/// service stays unavailable until then. They are read when the app starts.
///
/// All four are free to register. Where a service asks for a redirect (callback) URL, use a `nobu://`
/// one:
/// - AniList: https://anilist.co/settings/developer (redirect `nobu://anilist`)
/// - MyAnimeList: https://myanimelist.net/apiconfig (app type "other", redirect `nobu://myanimelist`)
/// - MangaBaka: its developer settings (redirect `nobu://mangabaka-callback`, see MangaBakaTracker)
/// - Discord Rich Presence: https://discord.com/developers/applications (the application ID)
/// - OpenSubtitles: https://www.opensubtitles.com/en/consumers (the consumer's API key)
nonisolated enum AppCredentials {
    /// The URL scheme sign-in callbacks and deep links (`nobu://repo/add?url=…`) use.
    static let urlScheme = "nobu"

    nonisolated enum Service: String, CaseIterable, Sendable {
        case aniList
        case myAnimeList
        case mangaBaka
        case discord
        case openSubtitles

        var name: String {
            switch self {
            case .aniList: "AniList"
            case .myAnimeList: "MyAnimeList"
            case .mangaBaka: "MangaBaka"
            case .discord: "Discord"
            case .openSubtitles: "OpenSubtitles"
            }
        }

        /// Where to register an app and find its ID.
        var page: URL? {
            switch self {
            case .aniList: URL(string: "https://anilist.co/settings/developer")
            case .myAnimeList: URL(string: "https://myanimelist.net/apiconfig")
            case .mangaBaka: URL(string: "https://mangabaka.org/my/settings/api-and-apps")
            case .discord: URL(string: "https://discord.com/developers/applications")
            case .openSubtitles: URL(string: "https://www.opensubtitles.com/en/consumers")
            }
        }

        /// The redirect address the service asks for.
        var redirect: String? {
            switch self {
            case .aniList: "nobu://anilist"
            case .myAnimeList: "nobu://myanimelist"
            case .mangaBaka: "nobu://mangabaka-callback"
            case .discord, .openSubtitles: nil
            }
        }

        var defaultsKey: String { "nobu_client_id_" + rawValue }

        var clientID: String {
            UserDefaults.standard.string(forKey: defaultsKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }

    static var aniListClientID: String { Service.aniList.clientID }
    static var myAnimeListClientID: String { Service.myAnimeList.clientID }
    static var mangaBakaClientID: String { Service.mangaBaka.clientID }
    static var discordApplicationID: String { Service.discord.clientID }
    /// The API key of an OpenSubtitles consumer, for searching subtitles from the player.
    static var openSubtitlesAPIKey: String { Service.openSubtitles.clientID }
}
