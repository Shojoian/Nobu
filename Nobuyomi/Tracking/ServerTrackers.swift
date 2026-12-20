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

/// Suwayomi, the Tachiyomi-style server people run themselves. Talks to the server's GraphQL API;
/// a title links to a manga in the server's library, and reading marks its chapters read there.
/// The user name and password are only for servers that ask for them (Basic sign-in).
@MainActor
final class SuwayomiTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "suwayomi"

    let identifier = SuwayomiTracker.providerID
    let name = "Suwayomi"
    let tracksAnime = false
    let tokenCreationURL = URL(string: "https://github.com/Suwayomi/Suwayomi-Server")!
    let signInLinkTitle = String(localized: "About Suwayomi")
    let signInNote = String(localized: "Leave the user name and password empty if your server doesn't ask for them. Kura sends them to your Suwayomi server only and keeps them in the Keychain on this device.")
    var signInFields: [TrackerSignInField] {
        [
            ServerTracker.serverField,
            TrackerSignInField(key: "username", label: String(localized: "User Name"), isOptional: true),
            TrackerSignInField(key: "password", label: String(localized: "Password"), isSecret: true, isOptional: true)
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
        let user = values["username"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let password = values["password"] ?? ""
        var signedIn = WebTrackerCredentials(accessToken: user.isEmpty ? "" : KomgaTracker.basic(user: user, password: password))
        signedIn.server = server
        signedIn.username = user.isEmpty ? nil : user
        try await save(signedIn)
        do {
            let about = try await graphQL("query { aboutServer { name version } }")["aboutServer"] as? [String: Any]
            guard about?["version"] != nil else { throw WebTrackerError.unexpectedResponse }
        } catch {
            try? await logout()
            throw error
        }
    }

    override func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        guard let token = credentials?.accessToken, !token.isEmpty else { return [:] }
        return ["Authorization": "Basic \(token)"]
    }

    /// The `data` of a GraphQL answer; an answer with errors in it is a failure.
    private func graphQL(_ query: String, _ variables: [String: Any] = [:]) async throws -> [String: Any] {
        guard let server = try signedIn().server else { throw WebTrackerError.notSignedIn }
        let answer = try await json("POST", URL(string: "\(server)/api/graphql")!, body: ["query": query, "variables": variables])
            as? [String: Any]
        if let errors = answer?["errors"] as? [Any], !errors.isEmpty { throw WebTrackerError.unexpectedResponse }
        guard let data = answer?["data"] as? [String: Any] else { throw WebTrackerError.unexpectedResponse }
        return data
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let query = """
        query Search($title: String!) {
          mangas(filter: { title: { includesInsensitive: $title } }, first: 20) {
            nodes { id title inLibrary chapters { totalCount } }
          }
        }
        """
        let mangas = try await graphQL(query, ["title": title])["mangas"] as? [String: Any]
        let nodes = (mangas?["nodes"] as? [[String: Any]]) ?? []
        // Titles in the server's library first: those are the ones it keeps reading progress for.
        let ordered = nodes.filter { $0["inLibrary"] as? Bool == true } + nodes.filter { $0["inLibrary"] as? Bool != true }
        return ordered.compactMap { manga in
            guard let id = Self.string(manga["id"]) else { return nil }
            return TrackerMedia(
                id: Self.mediaID(id, anime: false),
                title: (manga["title"] as? String) ?? title,
                titleRomaji: nil,
                coverImage: nil,
                format: "MANGA",
                episodes: nil,
                chapters: Self.int((manga["chapters"] as? [String: Any])?["totalCount"])
            )
        }
    }

    /// A manga's chapters on the server: id, whole chapter number and whether it is read.
    nonisolated struct Chapter: Equatable {
        let id: Int
        let number: Int
        let isRead: Bool
    }

    nonisolated static func chapters(from nodes: [[String: Any]]) -> [Chapter] {
        nodes.compactMap { node in
            guard let id = int(node["id"]), let number = (node["chapterNumber"] as? NSNumber)?.doubleValue, number >= 0 else { return nil }
            return Chapter(id: id, number: Int(number), isRead: node["isRead"] as? Bool ?? false)
        }
    }

    /// The last chapter read in order: the highest number among read chapters.
    nonisolated static func progress(_ chapters: [Chapter]) -> Int {
        chapters.filter(\.isRead).map(\.number).max() ?? 0
    }

    /// The unread chapters that reading up to `number` marks read (all of them for `nil`).
    nonisolated static func toMark(_ chapters: [Chapter], upTo number: Int?) -> [Int] {
        chapters.filter { chapter in
            !chapter.isRead && (number.map { chapter.number <= $0 } ?? true)
        }
        .map(\.id)
        .sorted()
    }

    private func chapters(_ id: String) async throws -> [Chapter] {
        guard let mangaID = Int(id) else { throw WebTrackerError.invalidMediaID }
        let query = """
        query Chapters($id: Int!) {
          chapters(condition: { mangaId: $id }) { nodes { id chapterNumber isRead } }
        }
        """
        let list = try await graphQL(query, ["id": mangaID])["chapters"] as? [String: Any]
        return Self.chapters(from: (list?["nodes"] as? [[String: Any]]) ?? [])
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        let list = try await chapters(id)
        let read = list.filter(\.isRead).count
        return TrackerMediaEntry(
            status: ServerTracker.status(read: read, total: list.count),
            progress: Self.progress(list),
            score: nil,
            startDate: nil,
            finishDate: nil
        )
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let list = try await chapters(id)
        let existing = TrackerMediaEntry(
            status: ServerTracker.status(read: list.filter(\.isRead).count, total: list.count),
            progress: Self.progress(list), score: nil, startDate: nil, finishDate: nil
        )
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        // Suwayomi has no lists: Completed marks every chapter read, other statuses only move the progress.
        let ids: [Int]
        if write.status == "COMPLETED" {
            ids = Self.toMark(list, upTo: nil)
        } else {
            guard let number = write.progress, number > (existing.progress ?? 0) else { return }
            ids = Self.toMark(list, upTo: number)
        }
        guard !ids.isEmpty else { return }
        let mutation = """
        mutation Read($ids: [Int!]!) {
          updateChapters(input: { ids: $ids, patch: { isRead: true } }) { chapters { id } }
        }
        """
        _ = try await graphQL(mutation, ["ids": ids])
    }
}

/// Jellyfin, a media server people run themselves. Signs in with the server account's user name
/// and password; a title links to a series in the server's library, and watching marks its
/// episodes played there. Episodes count in order across seasons, leaving out specials.
@MainActor
final class JellyfinTracker: WebTracker, TrackerProvider, TrackerFormAuthenticating {
    nonisolated static let providerID = "jellyfin"

    let identifier = JellyfinTracker.providerID
    let name = "Jellyfin"
    let tracksAnime = true
    let tokenCreationURL = URL(string: "https://jellyfin.org/docs/")!
    let signInLinkTitle = String(localized: "About Jellyfin")
    let signInNote = String(localized: "Kura sends these to your Jellyfin server only, and keeps the sign-in in the Keychain on this device. A title links to a series on the server, and watching marks its episodes played in order.")
    var signInFields: [TrackerSignInField] {
        [
            ServerTracker.serverField,
            TrackerSignInField(key: "username", label: String(localized: "User Name")),
            TrackerSignInField(key: "password", label: String(localized: "Password"), isSecret: true, isOptional: true)
        ]
    }

    /// The device id for the sign-in under way, before it is saved with the session.
    private var signingInDevice: String?

    init(store: any TrackerCredentialStoring, session: URLSession) {
        super.init(providerID: Self.providerID, store: store, session: session)
    }

    func authenticate(using oauthManager: OAuthManager) async throws {
        throw WebTrackerError.missingField(String(localized: "Server Address"))
    }

    /// The header Jellyfin wants on every request: who is asking, and the session once signed in.
    nonisolated static func authorization(device: String, token: String?) -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        var value = "MediaBrowser Client=\"Kura\", Device=\"iOS\", DeviceId=\"\(device)\", Version=\"\(version)\""
        if let token { value += ", Token=\"\(token)\"" }
        return value
    }

    func authenticate(token: String) async throws {
        let values = Self.formValues(from: token)
        let typed = try Self.required(values, "server", String(localized: "Server Address"))
        guard let server = ServerTracker.normalizedServer(typed) else { throw WebTrackerError.missingField(String(localized: "Server Address")) }
        let user = try Self.required(values, "username", String(localized: "User Name"))
        let device = UUID().uuidString
        signingInDevice = device
        let answer = try await json("POST", URL(string: "\(server)/Users/AuthenticateByName")!,
                                    body: ["Username": user, "Pw": values["password"] ?? ""], signed: false) as? [String: Any]
        guard let session = answer?["AccessToken"] as? String,
              let account = answer?["User"] as? [String: Any], let userID = Self.string(account["Id"]) else {
            throw WebTrackerError.unexpectedResponse
        }
        var signedIn = WebTrackerCredentials(accessToken: session)
        signedIn.server = server
        signedIn.clientID = device
        signedIn.userID = userID
        signedIn.username = account["Name"] as? String ?? user
        try await save(signedIn)
    }

    override func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        let device = credentials?.clientID ?? self.credentials?.clientID ?? signingInDevice ?? "kura"
        let token = credentials?.accessToken
        return ["Authorization": Self.authorization(device: device, token: token?.isEmpty == false ? token : nil)]
    }

    private func account() throws -> (server: String, user: String) {
        let signedIn = try signedIn()
        guard let server = signedIn.server, let user = signedIn.userID else { throw WebTrackerError.notSignedIn }
        return (server, user)
    }

    func searchMedia(title: String, isAnime: Bool) async throws -> [TrackerMedia] {
        let (server, user) = try account()
        let answer = try await json("GET", Self.url("\(server)/Items", [
            "searchTerm": title, "IncludeItemTypes": "Series", "Recursive": "true", "Limit": "20", "userId": user
        ])) as? [String: Any]
        let items = (answer?["Items"] as? [[String: Any]]) ?? []
        return items.compactMap { item in
            guard let id = Self.string(item["Id"]) else { return nil }
            return TrackerMedia(
                id: Self.mediaID(id, anime: true),
                title: (item["Name"] as? String) ?? title,
                titleRomaji: item["OriginalTitle"] as? String,
                coverImage: nil,
                format: "TV",
                episodes: nil,
                chapters: nil
            )
        }
    }

    /// A series' episodes on the server, in order: id and whether it is played.
    nonisolated struct Episode: Equatable {
        let id: String
        let isPlayed: Bool
    }

    /// The episodes in watching order: by season, then number, leaving out specials (season 0).
    nonisolated static func episodes(from items: [[String: Any]]) -> [Episode] {
        let numbered = items.compactMap { item -> (season: Int, number: Int, episode: Episode)? in
            guard let id = string(item["Id"]) else { return nil }
            let season = int(item["ParentIndexNumber"]) ?? 1
            guard season > 0 else { return nil }
            let played = (item["UserData"] as? [String: Any])?["Played"] as? Bool ?? false
            return (season, int(item["IndexNumber"]) ?? Int.max, Episode(id: id, isPlayed: played))
        }
        return numbered.sorted { ($0.season, $0.number) < ($1.season, $1.number) }.map(\.episode)
    }

    /// The last episode watched in order: the position of the last played one.
    nonisolated static func progress(_ episodes: [Episode]) -> Int {
        (episodes.lastIndex(where: \.isPlayed) ?? -1) + 1
    }

    /// The unplayed episodes that watching up to `number` marks played (all of them for `nil`).
    nonisolated static func toMark(_ episodes: [Episode], upTo number: Int?) -> [String] {
        episodes.prefix(number ?? episodes.count).filter { !$0.isPlayed }.map(\.id)
    }

    private func episodes(_ id: String) async throws -> [Episode] {
        let (server, user) = try account()
        let answer = try await json("GET", Self.url("\(server)/Shows/\(id)/Episodes", ["userId": user])) as? [String: Any]
        return Self.episodes(from: (answer?["Items"] as? [[String: Any]]) ?? [])
    }

    private func entry(_ list: [Episode]) -> TrackerMediaEntry {
        TrackerMediaEntry(
            status: ServerTracker.status(read: list.filter(\.isPlayed).count, total: list.count),
            progress: Self.progress(list), score: nil, startDate: nil, finishDate: nil
        )
    }

    func getMediaListEntry(mediaId: String) async throws -> TrackerMediaEntry? {
        let (_, id) = try Self.parse(mediaId)
        return entry(try await episodes(id))
    }

    func updateProgress(mediaId: String, progress: Int?, status: String?) async throws {
        let (_, id) = try Self.parse(mediaId)
        let list = try await episodes(id)
        let existing = entry(list)
        guard let write = Self.plannedWrite(existing: existing, progress: progress, status: status) else { return }
        // Jellyfin has no lists: Completed marks every episode played, other statuses only move the progress.
        let ids: [String]
        if write.status == "COMPLETED" {
            ids = Self.toMark(list, upTo: nil)
        } else {
            guard let number = write.progress, number > (existing.progress ?? 0) else { return }
            ids = Self.toMark(list, upTo: number)
        }
        let (server, user) = try account()
        for episode in ids {
            try await json("POST", URL(string: "\(server)/Users/\(user)/PlayedItems/\(episode)")!)
        }
    }
}
