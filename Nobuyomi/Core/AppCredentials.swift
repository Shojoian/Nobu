import Foundation

/// Client IDs for the services Nobuyomi signs in to. Each one belongs to an app registered by
/// whoever publishes Nobuyomi, so they are left empty here: sign-in to a service stays unavailable
/// until its ID is filled in.
///
/// All four are free to register. Where a service asks for a redirect (callback) URL, use a `nobu://`
/// one:
/// - AniList: https://anilist.co/settings/developer (redirect `nobu://anilist`)
/// - MyAnimeList: https://myanimelist.net/apiconfig (app type "other", redirect `nobu://myanimelist`)
/// - MangaBaka: its developer settings (redirect `nobu://mangabaka-callback`, see MangaBakaTracker)
/// - Discord Rich Presence: https://discord.com/developers/applications (the application ID)
nonisolated enum AppCredentials {
    /// The URL scheme sign-in callbacks and deep links (`nobu://repo/add?url=…`) use.
    static let urlScheme = "nobu"

    static let aniListClientID = ""
    static let myAnimeListClientID = ""
    static let mangaBakaClientID = ""
    static let discordApplicationID = ""
}
