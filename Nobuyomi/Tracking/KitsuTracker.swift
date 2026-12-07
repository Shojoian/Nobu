import Foundation

/// Kitsu (anime and manga). Signs in with the account's email and password through Kitsu's own
/// OAuth password grant, with the public client Kitsu documents for apps.
@MainActor
final class KitsuTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "kitsu"
    private static let api = "https://kitsu.app/api/edge"
    private static let tokenURL = URL(string: "https://kitsu.app/api/oauth/token")!
    private static let clientID = "dd031b32d2f56c990b1425efe6c42ad847e7fe3ab46bf1299f05ecd856bdb7dd"
    private static let clientSecret = "54d7307928f63414defd96399fc31ba847961ceaecef3a5fd93144e960c0e151"

    let identifier = KitsuTracker.providerID
    let name = "Kitsu"
    let tracksAnime = true
    let tokenCreationURL = URL(string: "https://kitsu.app/password-reset")!
    let signInLinkTitle = String(localized: "Forgot Your Password?")
    let signInNote = String(localized: "Nobuyomi sends these to Kitsu only, and keeps the sign-in Kitsu returns in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [
            TrackerSignInField(key: "username", label: String(localized: "Email")),
            TrackerSignInField(key: "password", label: String(localized: "Password"), isSecret: true),
        ]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Email"))
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let user = try Self.required(values, "username", String(localized: "Email"))
        let password = try Self.required(values, "password", String(localized: "Password"))
        let response = try await json("POST", Self.tokenURL, form: [
            "grant_type": "password", "username": user, "password": password,
            "client_id": Self.clientID, "client_secret": Self.clientSecret,
        ], signed: false)
        var signedIn = try Self.credentials(fromToken: response)
        try await save(signedIn)
        do {
            let me = try await json("GET", Self.url("\(Self.api)/users", ["filter[self]": "true"])) as? [String: Any]
            let first = (me?["data"] as? [[String: Any]])?.first
            signedIn.userID = Self.string(first?["id"])
            signedIn.username = (first?["attributes"] as? [String: Any])?["name"] as? String
            guard signedIn.userID != nil else { throw WebTrackerError.unexpectedResponse }
            try await save(signedIn)
        } catch {
            try? await logout()
            throw error
        }
    }

    override func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        var headers = super.headers(for: credentials)
        headers["Accept"] = "application/vnd.api+json"
        return headers
    }

    override func refresh(_ credentials: WebTrackerCredentials) async throws -> WebTrackerCredentials? {
        guard let refreshToken = credentials.refreshToken else { return nil }
        let response = try await json("POST", Self.tokenURL, form: [
            "grant_type": "refresh_token", "refresh_token": refreshToken,
            "client_id": Self.clientID, "client_secret": Self.clientSecret,
        ], signed: false)
        return try Self.credentials(fromToken: response, keeping: credentials)
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let kind = isAnime ? "anime" : "manga"
        let response = try await json("GET", Self.url("\(Self.api)/\(kind)", ["filter[text]": title, "page[limit]": "20"]), signed: false)
        let items = ((response as? [String: Any])?["data"] as? [[String: Any]]) ?? []
        return items.map { item in
            let attributes = item["attributes"] as? [String: Any] ?? [:]
            let titles = attributes["titles"] as? [String: Any]
            return TrackerMedia(
                id: Self.mediaID(item["id"], anime: isAnime),
                title: (titles?["en"] as? String) ?? (attributes["canonicalTitle"] as? String) ?? title,
                titleRomaji: titles?["en_jp"] as? String,
                coverImage: (attributes["posterImage"] as? [String: Any])?["small"] as? String,
                format: (attributes["subtype"] as? String)?.uppercased(),
                episodes: Self.int(attributes["episodeCount"]),
                chapters: Self.int(attributes["chapterCount"])
            )
        }
    }

    private func entry(_ mediaID: String) async throws -> (id: String, entry: TrackerMediaEntry)? {
        let (anime, id) = try Self.parse(mediaID)
        let user = try signedIn().userID ?? ""
        let response = try await json("GET", Self.url("\(Self.api)/library-entries", [
            "filter[userId]": user, (anime ? "filter[animeId]" : "filter[mangaId]"): id,
        ]))
        guard let item = ((response as? [String: Any])?["data"] as? [[String: Any]])?.first,
              let entryID = Self.string(item["id"]) else { return nil }
        let attributes = item["attributes"] as? [String: Any] ?? [:]
        let rating = Self.int(attributes["ratingTwenty"])
        return (entryID, TrackerMediaEntry(
            status: Self.status(fromKitsu: attributes["status"] as? String, rewatching: attributes["reconsuming"] as? Bool == true),
            progress: Self.int(attributes["progress"]),
            score: rating.map { Double($0) / 2 },
            startDate: Self.date(attributes["startedAt"]),
            finishDate: Self.date(attributes["finishedAt"])
        ))
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        try await entry(mediaId)?.entry
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (anime, id) = try Self.parse(mediaId)
        let existing = try await entry(mediaId)
        guard let write = Self.plannedWrite(existing: existing?.entry, progress: progress, status: status) else { return }
        var attributes: [String: Any] = [
            "status": Self.kitsuStatus(write.status),
            "reconsuming": write.status == "REPEATING",
        ]
        if let value = write.progress { attributes["progress"] = value }
        let type = "application/vnd.api+json"
        if let existing {
            let body: [String: Any] = ["data": ["type": "libraryEntries", "id": existing.id, "attributes": attributes] as [String: Any]]
            try await json("PATCH", URL(string: "\(Self.api)/library-entries/\(existing.id)")!, body: body, contentType: type)
        } else {
            let user = try signedIn().userID ?? ""
            let relationships: [String: Any] = [
                "user": ["data": ["type": "users", "id": user]],
                (anime ? "anime" : "manga"): ["data": ["type": anime ? "anime" : "manga", "id": id]],
            ]
            let body: [String: Any] = ["data": ["type": "libraryEntries", "attributes": attributes, "relationships": relationships] as [String: Any]]
            try await json("POST", URL(string: "\(Self.api)/library-entries")!, body: body, contentType: type)
        }
    }

    private static func kitsuStatus(_ status: String) -> String {
        switch status {
        case "PLANNING": "planned"
        case "COMPLETED": "completed"
        case "PAUSED": "on_hold"
        case "DROPPED": "dropped"
        default: "current"
        }
    }

    private static func status(fromKitsu status: String?, rewatching: Bool) -> String? {
        switch status {
        case "current": rewatching ? "REPEATING" : "CURRENT"
        case "planned": "PLANNING"
        case "completed": "COMPLETED"
        case "on_hold": "PAUSED"
        case "dropped": "DROPPED"
        default: nil
        }
    }
}
