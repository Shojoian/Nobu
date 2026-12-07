import Foundation

/// Shikimori (anime and manga). Shikimori only lets registered apps sign in, so the user registers
/// one on Shikimori with Nobuyomi's redirect address and enters its ID and secret; sign-in then
/// runs in the browser like the other trackers.
@MainActor
final class ShikimoriTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "shikimori"
    private static let site = "https://shikimori.io"
    static let redirectURI = "nobu://shikimori"

    let identifier = ShikimoriTracker.providerID
    let name = "Shikimori"
    let tracksAnime = true
    let tokenCreationURL = URL(string: "https://shikimori.io/oauth/applications/new")!
    let signInLinkTitle = String(localized: "Register an App on Shikimori")
    let signInNote = String(localized: "Shikimori lets only registered apps sign in. Register one with the redirect URI nobu://shikimori and the user_rates scope, then enter its ID and secret here. Nobuyomi keeps them and the sign-in in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [
            TrackerSignInField(key: "clientID", label: String(localized: "Client ID")),
            TrackerSignInField(key: "clientSecret", label: String(localized: "Client Secret"), isSecret: true),
        ]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Client ID"))
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let clientID = try Self.required(values, "clientID", String(localized: "Client ID"))
        let clientSecret = try Self.required(values, "clientSecret", String(localized: "Client Secret"))
        let code = try await Self.authorizationCode(url: Self.url("\(Self.site)/oauth/authorize", [
            "client_id": clientID, "redirect_uri": Self.redirectURI, "response_type": "code", "scope": "user_rates",
        ]), callbackScheme: AppCredentials.urlScheme)
        let response = try await json("POST", URL(string: "\(Self.site)/oauth/token")!, form: [
            "grant_type": "authorization_code", "client_id": clientID, "client_secret": clientSecret,
            "code": code, "redirect_uri": Self.redirectURI,
        ], signed: false)
        var signedIn = try Self.credentials(fromToken: response)
        signedIn.clientID = clientID
        signedIn.clientSecret = clientSecret
        try await save(signedIn)
        do {
            let me = try await json("GET", URL(string: "\(Self.site)/api/users/whoami")!) as? [String: Any]
            signedIn.userID = Self.string(me?["id"])
            signedIn.username = me?["nickname"] as? String
            guard signedIn.userID != nil else { throw WebTrackerError.unexpectedResponse }
            try await save(signedIn)
        } catch {
            try? await logout()
            throw error
        }
    }

    override func refresh(_ credentials: WebTrackerCredentials) async throws -> WebTrackerCredentials? {
        guard let refreshToken = credentials.refreshToken, let clientID = credentials.clientID,
              let clientSecret = credentials.clientSecret else { return nil }
        let response = try await json("POST", URL(string: "\(Self.site)/oauth/token")!, form: [
            "grant_type": "refresh_token", "client_id": clientID, "client_secret": clientSecret,
            "refresh_token": refreshToken,
        ], signed: false)
        return try Self.credentials(fromToken: response, keeping: credentials)
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let path = isAnime ? "animes" : "mangas"
        let response = try await json("GET", Self.url("\(Self.site)/api/\(path)", ["search": title, "limit": "20"]), signed: false)
        let items = (response as? [[String: Any]]) ?? []
        return items.map { item in
            let preview = (item["image"] as? [String: Any])?["preview"] as? String
            return TrackerMedia(
                id: Self.mediaID(item["id"], anime: isAnime),
                title: (item["name"] as? String) ?? title,
                titleRomaji: item["russian"] as? String,
                coverImage: preview.map { $0.hasPrefix("http") ? $0 : Self.site + $0 },
                format: (item["kind"] as? String)?.uppercased(),
                episodes: Self.int(item["episodes"]),
                chapters: Self.int(item["chapters"])
            )
        }
    }

    private func rate(_ mediaID: String) async throws -> (id: String, entry: TrackerMediaEntry)? {
        let (anime, id) = try Self.parse(mediaID)
        let user = try signedIn().userID ?? ""
        let response = try await json("GET", Self.url("\(Self.site)/api/v2/user_rates", [
            "user_id": user, "target_id": id, "target_type": anime ? "Anime" : "Manga",
        ]))
        guard let item = (response as? [[String: Any]])?.first, let rateID = Self.string(item["id"]) else { return nil }
        let score = Self.int(item["score"]) ?? 0
        return (rateID, TrackerMediaEntry(
            status: Self.status(fromShikimori: item["status"] as? String),
            progress: Self.int(item[anime ? "episodes" : "chapters"]),
            score: score > 0 ? Double(score) : nil,
            startDate: nil,
            finishDate: nil
        ))
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        try await rate(mediaId)?.entry
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (anime, id) = try Self.parse(mediaId)
        let existing = try await rate(mediaId)
        guard let write = Self.plannedWrite(existing: existing?.entry, progress: progress, status: status) else { return }
        var fields: [String: Any] = ["status": Self.shikimoriStatus(write.status)]
        if let value = write.progress { fields[anime ? "episodes" : "chapters"] = value }
        if let existing {
            try await json("PATCH", URL(string: "\(Self.site)/api/v2/user_rates/\(existing.id)")!, body: ["user_rate": fields])
        } else {
            let user = try signedIn().userID ?? ""
            fields["user_id"] = Int(user) ?? 0
            fields["target_id"] = Int(id) ?? 0
            fields["target_type"] = anime ? "Anime" : "Manga"
            try await json("POST", URL(string: "\(Self.site)/api/v2/user_rates")!, body: ["user_rate": fields])
        }
    }

    private static func shikimoriStatus(_ status: String) -> String {
        switch status {
        case "PLANNING": "planned"
        case "COMPLETED": "completed"
        case "PAUSED": "on_hold"
        case "DROPPED": "dropped"
        case "REPEATING": "rewatching"
        default: "watching"
        }
    }

    private static func status(fromShikimori status: String?) -> String? {
        switch status {
        case "watching": "CURRENT"
        case "planned": "PLANNING"
        case "completed": "COMPLETED"
        case "on_hold": "PAUSED"
        case "dropped": "DROPPED"
        case "rewatching": "REPEATING"
        default: nil
        }
    }
}
