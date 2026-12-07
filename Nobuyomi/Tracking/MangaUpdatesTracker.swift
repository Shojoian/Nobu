import Foundation

/// MangaUpdates (manga and novels). Signs in with the account's user name and password; the
/// session token it returns is kept in the Keychain. Progress is the chapter on the user's lists.
@MainActor
final class MangaUpdatesTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "mangaupdates"
    private static let api = "https://api.mangaupdates.com/v1"

    let identifier = MangaUpdatesTracker.providerID
    let name = "MangaUpdates"
    let tracksAnime = false
    let tokenCreationURL = URL(string: "https://www.mangaupdates.com/register.html")!
    let signInLinkTitle = String(localized: "Create a MangaUpdates Account")
    let signInNote = String(localized: "Nobuyomi sends these to MangaUpdates only, and keeps the session MangaUpdates returns in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [
            TrackerSignInField(key: "username", label: String(localized: "User Name")),
            TrackerSignInField(key: "password", label: String(localized: "Password"), isSecret: true),
        ]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "User Name"))
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let user = try Self.required(values, "username", String(localized: "User Name"))
        let password = try Self.required(values, "password", String(localized: "Password"))
        let response = try await json("PUT", URL(string: "\(Self.api)/account/login")!,
                                      body: ["username": user, "password": password], signed: false)
        let context = (response as? [String: Any])?["context"] as? [String: Any]
        guard let token = context?["session_token"] as? String else { throw WebTrackerError.unexpectedResponse }
        var signedIn = WebTrackerCredentials(accessToken: token)
        signedIn.userID = Self.string(context?["uid"])
        signedIn.username = user
        try await save(signedIn)
    }

    override func logout() async throws {
        if credentials != nil {
            _ = try? await json("DELETE", URL(string: "\(Self.api)/account/logout")!)
        }
        try await super.logout()
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let response = try await json("POST", URL(string: "\(Self.api)/series/search")!,
                                      body: ["search": title, "perpage": 20] as [String: Any], signed: false)
        let results = ((response as? [String: Any])?["results"] as? [[String: Any]]) ?? []
        return results.compactMap { result in
            guard let record = result["record"] as? [String: Any] else { return nil }
            let image = (record["image"] as? [String: Any])?["url"] as? [String: Any]
            return TrackerMedia(
                id: Self.mediaID(record["series_id"], anime: false),
                title: (record["title"] as? String).map(Self.plain) ?? title,
                titleRomaji: nil,
                coverImage: (image?["thumb"] as? String) ?? (image?["original"] as? String),
                format: (record["type"] as? String)?.uppercased(),
                episodes: nil,
                chapters: nil
            )
        }
    }

    /// Search results mark matches with HTML.
    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        guard let item = try await json("GET", URL(string: "\(Self.api)/lists/series/\(id)")!, allowMissing: true)
            as? [String: Any] else { return nil }
        let progress = Self.int((item["status"] as? [String: Any])?["chapter"])
        return TrackerMediaEntry(
            status: Self.status(fromList: Self.int(item["list_id"])),
            progress: progress,
            score: nil,
            startDate: nil,
            finishDate: nil
        )
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let existing = try await getMediaListEntry(mediaId: mediaId)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        guard let seriesID = Int64(id) else { throw WebTrackerError.invalidMediaID }
        var item: [String: Any] = ["series": ["id": seriesID], "list_id": Self.listID(write.status)]
        if let chapter = write.progress { item["status"] = ["chapter": chapter] }
        let path = existing == nil ? "lists/series" : "lists/series/update"
        try await json("POST", URL(string: "\(Self.api)/\(path)")!, body: [item])
    }

    /// MangaUpdates' fixed lists: reading, wish, complete, unfinished, on hold.
    private static func listID(_ status: String) -> Int {
        switch status {
        case "PLANNING": 1
        case "COMPLETED": 2
        case "DROPPED": 3
        case "PAUSED": 4
        default: 0
        }
    }

    private static func status(fromList list: Int?) -> String? {
        switch list {
        case 0: "CURRENT"
        case 1: "PLANNING"
        case 2: "COMPLETED"
        case 3: "DROPPED"
        case 4: "PAUSED"
        default: "CURRENT"
        }
    }
}
