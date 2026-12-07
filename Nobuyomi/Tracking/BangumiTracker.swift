import Foundation

/// Bangumi (anime and books). Signs in with an access token the user creates on Bangumi.
@MainActor
final class BangumiTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "bangumi"
    private static let api = "https://api.bgm.tv"

    let identifier = BangumiTracker.providerID
    let name = "Bangumi"
    let tracksAnime = true
    let tokenCreationURL = URL(string: "https://next.bgm.tv/demo/access-token")!
    let signInLinkTitle = String(localized: "Create a Token on Bangumi")
    let signInNote = String(localized: "Create an access token on Bangumi, then paste it here. Nobuyomi keeps it in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [TrackerSignInField(key: "token", label: String(localized: "Access Token"), isSecret: true)]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Access Token"))
    }

    func authenticate(token: String) async throws {
        let value = try Self.required(Self.formValues(from: token), "token", String(localized: "Access Token"))
        var signedIn = WebTrackerCredentials(accessToken: value)
        try await save(signedIn)
        do {
            let me = try await json("GET", URL(string: "\(Self.api)/v0/me")!) as? [String: Any]
            signedIn.userID = Self.string(me?["id"])
            signedIn.username = (me?["username"] as? String) ?? (me?["nickname"] as? String)
            guard signedIn.username != nil else { throw TrackerTokenError.rejected }
            try await save(signedIn)
        } catch {
            try? await logout()
            if case WebTrackerError.http(401)? = error as? WebTrackerError { throw TrackerTokenError.rejected }
            throw error
        }
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let body: [String: Any] = ["keyword": title, "filter": ["type": [isAnime ? 2 : 1]]]
        let response = try await json("POST", Self.url("\(Self.api)/v0/search/subjects", ["limit": "20"]), body: body, signed: false)
        let items = ((response as? [String: Any])?["data"] as? [[String: Any]]) ?? []
        return items.map { item in
            let chinese = item["name_cn"] as? String
            let original = item["name"] as? String
            return TrackerMedia(
                id: Self.mediaID(item["id"], anime: isAnime),
                title: (chinese?.isEmpty == false ? chinese : original) ?? title,
                titleRomaji: original,
                coverImage: (item["images"] as? [String: Any])?["common"] as? String,
                format: (item["platform"] as? String)?.uppercased(),
                episodes: isAnime ? Self.int(item["eps"]) : nil,
                chapters: isAnime ? nil : Self.int(item["eps"])
            )
        }
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        let user = try signedIn().username ?? "-"
        guard let item = try await json("GET", URL(string: "\(Self.api)/v0/users/\(user)/collections/\(id)")!, allowMissing: true)
            as? [String: Any] else { return nil }
        let rate = Self.int(item["rate"]) ?? 0
        return TrackerMediaEntry(
            status: Self.status(fromType: Self.int(item["type"])),
            progress: Self.int(item["ep_status"]),
            score: rate > 0 ? Double(rate) : nil,
            startDate: nil,
            finishDate: nil
        )
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let existing = try await getMediaListEntry(mediaId: mediaId)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        var body: [String: Any] = ["type": Self.collectionType(write.status)]
        if let value = write.progress { body["ep_status"] = value }
        // Creates the collection entry or changes it.
        try await json("POST", URL(string: "\(Self.api)/v0/users/-/collections/\(id)")!, body: body)
    }

    /// Bangumi's collection types: wish, done, doing, on hold, dropped.
    private static func collectionType(_ status: String) -> Int {
        switch status {
        case "PLANNING": 1
        case "COMPLETED": 2
        case "PAUSED": 4
        case "DROPPED": 5
        default: 3
        }
    }

    private static func status(fromType type: Int?) -> String? {
        switch type {
        case 1: "PLANNING"
        case 2: "COMPLETED"
        case 3: "CURRENT"
        case 4: "PAUSED"
        case 5: "DROPPED"
        default: nil
        }
    }
}
