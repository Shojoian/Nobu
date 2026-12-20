import Foundation

/// What the self-hosted server trackers share: the server's address from the sign-in form.
nonisolated enum ServerTracker {
    /// The server's address as typed, with `https://` added when no scheme was given and without a
    /// trailing slash. Nil when it isn't an address.
    static func normalizedServer(_ text: String) -> String? {
        var address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while address.hasSuffix("/") { address.removeLast() }
        guard !address.isEmpty else { return nil }
        if !address.lowercased().hasPrefix("http://") && !address.lowercased().hasPrefix("https://") {
            address = "https://" + address
        }
        guard let url = URL(string: address), url.host() != nil else { return nil }
        return address
    }

    /// The reading status for a series from how many of its books are read.
    static func status(read: Int, total: Int, inProgress: Int = 0) -> String {
        if total > 0, read >= total { return "COMPLETED" }
        return read > 0 || inProgress > 0 ? "CURRENT" : "PLANNING"
    }

    static let serverField = TrackerSignInField(key: "server", label: String(localized: "Server Address"))
}

/// Komga, a comics and manga server people run themselves. Signs in to the server with the
/// account's email and password (HTTP Basic); progress is the last book read in order, as Komga
/// keeps it for reader apps (its `read-progress/tachiyomi` endpoints).
@MainActor
final class KomgaTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "komga"

    let identifier = KomgaTracker.providerID
    let name = "Komga"
    let tracksAnime = false
    let tokenCreationURL = URL(string: "https://komga.org/docs/introduction")!
    let signInLinkTitle = String(localized: "About Komga")
    let signInNote = String(localized: "Kura sends these to your Komga server only, and keeps them in the Keychain on this device. A title links to a series on the server, and reading marks its books read in order.")
    var signInFields: [TrackerSignInField] {
        [
            ServerTracker.serverField,
            TrackerSignInField(key: "username", label: String(localized: "Email")),
            TrackerSignInField(key: "password", label: String(localized: "Password"), isSecret: true)
        ]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Server Address"))
    }

    nonisolated static func basic(user: String, password: String) -> String {
        Data("\(user):\(password)".utf8).base64EncodedString()
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let typed = try Self.required(values, "server", String(localized: "Server Address"))
        guard let server = ServerTracker.normalizedServer(typed) else { throw WebTrackerError.missingField(String(localized: "Server Address")) }
        let user = try Self.required(values, "username", String(localized: "Email"))
        let password = try Self.required(values, "password", String(localized: "Password"))
        var signedIn = WebTrackerCredentials(accessToken: Self.basic(user: user, password: password))
        signedIn.server = server
        signedIn.username = user
        try await save(signedIn)
        do {
            let me = try await json("GET", URL(string: "\(server)/api/v2/users/me")!) as? [String: Any]
            guard me?["email"] != nil || me?["id"] != nil else { throw WebTrackerError.unexpectedResponse }
            signedIn.userID = Self.string(me?["id"])
            try await save(signedIn)
        } catch {
            try? await logout()
            throw error
        }
    }

    override func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        guard let token = credentials?.accessToken else { return [:] }
        return ["Authorization": "Basic \(token)"]
    }

    private func serverAddress() throws -> String {
        guard let server = try signedIn().server else { throw WebTrackerError.notSignedIn }
        return server
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let server = try serverAddress()
        let response = try await json("GET", Self.url("\(server)/api/v1/series", ["search": title, "size": "20"])) as? [String: Any]
        let content = (response?["content"] as? [[String: Any]]) ?? []
        return content.compactMap { series in
            guard let id = Self.string(series["id"]) else { return nil }
            let metadata = series["metadata"] as? [String: Any]
            return TrackerMedia(
                id: Self.mediaID(id, anime: false),
                title: (metadata?["title"] as? String) ?? (series["name"] as? String) ?? title,
                titleRomaji: nil,
                // The server's covers need the sign-in, which images here don't send.
                coverImage: nil,
                format: "MANGA",
                episodes: nil,
                chapters: Self.int(series["booksCount"])
            )
        }
    }

    private func readProgress(_ id: String) async throws -> [String: Any]? {
        try await json("GET", URL(string: "\(try serverAddress())/api/v2/series/\(id)/read-progress/tachiyomi")!, allowMissing: true)
            as? [String: Any]
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        guard let progress = try await readProgress(id) else { return nil }
        let read = Self.int(progress["booksReadCount"]) ?? 0
        let total = Self.int(progress["booksCount"]) ?? 0
        return TrackerMediaEntry(
            status: ServerTracker.status(read: read, total: total, inProgress: Self.int(progress["booksInProgressCount"]) ?? 0),
            progress: Self.int(progress["lastReadContinuousNumberSort"]),
            score: nil,
            startDate: nil,
            finishDate: nil
        )
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let existing = try await getMediaListEntry(mediaId: mediaId)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        var number = write.progress
        // Komga has no lists: Completed marks every book read, other statuses only move the progress.
        if write.status == "COMPLETED", let last = Self.int(try await readProgress(id)?["maxNumberSort"]) {
            number = max(number ?? 0, last)
        }
        guard let number, number > (existing?.progress ?? 0) else { return }
        try await json("PUT", URL(string: "\(try serverAddress())/api/v2/series/\(id)/read-progress/tachiyomi")!,
                       body: ["lastBookNumberSortRead": number])
    }
}

/// Kavita, a reading server people run themselves. Signs in with the API key from the user's
/// Kavita settings, which Kavita trades for a session; progress is the last chapter read, through
/// the endpoints Kavita keeps for reader apps (`api/Tachiyomi`).
@MainActor
final class KavitaTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "kavita"

    let identifier = KavitaTracker.providerID
    let name = "Kavita"
    let tracksAnime = false
    let tokenCreationURL = URL(string: "https://wiki.kavitareader.com")!
    let signInLinkTitle = String(localized: "About Kavita")
    let signInNote = String(localized: "Your API key is in Kavita's settings, under your account. Kura sends it to your Kavita server only and keeps it in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [
            ServerTracker.serverField,
            TrackerSignInField(key: "apiKey", label: String(localized: "API Key"), isSecret: true)
        ]
    }

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Server Address"))
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let typed = try Self.required(values, "server", String(localized: "Server Address"))
        guard let server = ServerTracker.normalizedServer(typed) else { throw WebTrackerError.missingField(String(localized: "Server Address")) }
        let key = try Self.required(values, "apiKey", String(localized: "API Key"))
        var signedIn = try await openSession(server: server, key: key)
        signedIn.server = server
        signedIn.clientSecret = key
        try await save(signedIn)
    }

    /// A session for the API key. Kavita's sessions expire, so it is renewed with the key a day later.
    private func openSession(server: String, key: String) async throws -> WebTrackerCredentials {
        let url = Self.url("\(server)/api/Plugin/authenticate", ["apiKey": key, "pluginName": "Kura"])
        let user = try await json("POST", url, signed: false) as? [String: Any]
        guard let token = user?["token"] as? String else { throw WebTrackerError.unexpectedResponse }
        var signedIn = WebTrackerCredentials(accessToken: token)
        signedIn.username = user?["username"] as? String
        signedIn.expiresAt = Date().addingTimeInterval(24 * 3600)
        return signedIn
    }

    override func refresh(_ credentials: WebTrackerCredentials) async throws -> WebTrackerCredentials? {
        guard let server = credentials.server, let key = credentials.clientSecret else { return nil }
        var renewed = try await openSession(server: server, key: key)
        renewed.server = server
        renewed.clientSecret = key
        return renewed
    }

    private func serverAddress() throws -> String {
        guard let server = try signedIn().server else { throw WebTrackerError.notSignedIn }
        return server
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let server = try serverAddress()
        let response = try await json("GET", Self.url("\(server)/api/Search/search", ["queryString": title])) as? [String: Any]
        let series = (response?["series"] as? [[String: Any]]) ?? []
        return series.compactMap { item in
            guard let id = Self.string(item["seriesId"]) else { return nil }
            return TrackerMedia(
                id: Self.mediaID(id, anime: false),
                title: (item["name"] as? String) ?? (item["localizedName"] as? String) ?? title,
                titleRomaji: item["originalName"] as? String,
                coverImage: nil,
                format: "MANGA",
                episodes: nil,
                chapters: nil
            )
        }
    }

    /// The number of a chapter as Kavita returns it, as a whole chapter count.
    nonisolated static func chapterNumber(_ chapter: [String: Any]?) -> Int? {
        guard let chapter else { return nil }
        if let number = (chapter["minNumber"] as? NSNumber)?.doubleValue, number >= 0 { return Int(number) }
        if let text = chapter["number"] as? String, let number = Double(text), number >= 0 { return Int(number) }
        return nil
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        let latest = try await json("GET", Self.url("\(try serverAddress())/api/Tachiyomi/latest-chapter", ["seriesId": id]),
                                    allowMissing: true) as? [String: Any]
        let progress = Self.chapterNumber(latest) ?? 0
        return TrackerMediaEntry(
            status: ServerTracker.status(read: progress, total: 0),
            progress: progress,
            score: nil,
            startDate: nil,
            finishDate: nil
        )
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let existing = try await getMediaListEntry(mediaId: mediaId)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status),
              let number = write.progress, number > (existing?.progress ?? 0) else { return }
        let url = Self.url("\(try serverAddress())/api/Tachiyomi/mark-chapter-until-as-read", ["seriesId": id, "chapterNumber": String(number)])
        try await json("POST", url)
    }
}
