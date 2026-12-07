import Foundation

/// Simkl (anime). Simkl only answers registered apps, so the user registers one on Simkl with
/// Nobuyomi's redirect address and enters its ID and secret; sign-in then runs in the browser.
@MainActor
final class SimklTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "simkl"
    private static let api = "https://api.simkl.com"
    static let redirectURI = "nobu://simkl"

    let identifier = SimklTracker.providerID
    let name = "Simkl"
    let tracksAnime = true
    let tokenCreationURL = URL(string: "https://simkl.com/settings/developer/new/")!
    let signInLinkTitle = String(localized: "Register an App on Simkl")
    let signInNote = String(localized: "Simkl answers only registered apps. Register one with the redirect URI nobu://simkl, then enter its ID and secret here. Nobuyomi keeps them and the sign-in in the Keychain on this device. Simkl tracks anime only.")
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
        let code = try await Self.authorizationCode(url: Self.url("https://simkl.com/oauth/authorize", [
            "client_id": clientID, "redirect_uri": Self.redirectURI, "response_type": "code",
        ]), callbackScheme: AppCredentials.urlScheme)
        let response = try await json("POST", URL(string: "\(Self.api)/oauth/token")!, body: [
            "grant_type": "authorization_code", "client_id": clientID, "client_secret": clientSecret,
            "code": code, "redirect_uri": Self.redirectURI,
        ], signed: false)
        var signedIn = try Self.credentials(fromToken: response)
        signedIn.clientID = clientID
        signedIn.clientSecret = clientSecret
        try await save(signedIn)
        do {
            let settings = try await json("POST", URL(string: "\(Self.api)/users/settings")!) as? [String: Any]
            signedIn.username = (settings?["user"] as? [String: Any])?["name"] as? String
            signedIn.userID = Self.string((settings?["account"] as? [String: Any])?["id"])
            try await save(signedIn)
        } catch {
            try? await logout()
            throw error
        }
    }

    override func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        var headers = super.headers(for: credentials)
        if let clientID = credentials?.clientID ?? self.credentials?.clientID {
            headers["simkl-api-key"] = clientID
        }
        return headers
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let clientID = try signedIn().clientID ?? ""
        let response = try await json("GET", Self.url("\(Self.api)/search/anime", [
            "q": title, "extended": "full", "client_id": clientID,
        ]))
        let items = (response as? [[String: Any]]) ?? []
        return items.compactMap { item in
            let ids = item["ids"] as? [String: Any]
            guard let id = Self.string(ids?["simkl_id"] ?? ids?["simkl"]) else { return nil }
            let poster = item["poster"] as? String
            return TrackerMedia(
                id: Self.mediaID(id, anime: true),
                title: (item["title"] as? String) ?? title,
                titleRomaji: item["title_romaji"] as? String,
                coverImage: poster.map { "https://simkl.in/posters/\($0)_m.jpg" },
                format: (item["type"] as? String)?.uppercased(),
                episodes: Self.int(item["total_episodes"] ?? item["ep_count"]),
                chapters: nil
            )
        }
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        let response = try await json("POST", Self.url("\(Self.api)/sync/watched", ["extended": "counters"]),
                                      body: [["simkl": Int(id) ?? 0]])
        guard let item = (response as? [[String: Any]])?.first, item["result"] as? Bool != false,
              let list = item["list"] as? String else { return nil }
        let watched = Self.int(item["episodes_watched"] ?? item["watched_episodes_count"])
        return TrackerMediaEntry(status: Self.status(fromList: list), progress: watched, score: nil, startDate: nil, finishDate: nil)
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let existing = try await getMediaListEntry(mediaId: mediaId)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        let ids: [String: Any] = ["simkl": Int(id) ?? 0]
        if existing?.status != write.status || existing == nil {
            try await json("POST", URL(string: "\(Self.api)/sync/add-to-list")!,
                           body: ["shows": [["to": Self.list(write.status), "ids": ids] as [String: Any]]])
        }
        if let watched = write.progress, watched > (existing?.progress ?? 0) {
            let episodes = ((existing?.progress ?? 0) + 1...watched).map { ["number": $0] }
            try await json("POST", URL(string: "\(Self.api)/sync/history")!,
                           body: ["shows": [["ids": ids, "episodes": episodes] as [String: Any]]])
        }
    }

    private static func list(_ status: String) -> String {
        switch status {
        case "PLANNING": "plantowatch"
        case "COMPLETED": "completed"
        case "PAUSED": "hold"
        case "DROPPED": "dropped"
        default: "watching"
        }
    }

    private static func status(fromList list: String) -> String? {
        switch list {
        case "watching": "CURRENT"
        case "plantowatch": "PLANNING"
        case "completed": "COMPLETED"
        case "hold": "PAUSED"
        case "dropped": "DROPPED"
        default: nil
        }
    }
}
