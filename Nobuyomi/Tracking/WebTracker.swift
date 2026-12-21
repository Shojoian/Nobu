import Combine
import Foundation

/// One field of a tracker's sign-in form.
nonisolated struct TrackerSignInField: Equatable, Sendable, Identifiable {
    let key: String
    let label: String
    var isSecret = false
    /// A field the form may leave empty, such as a password for servers that don't ask for one.
    var isOptional = false

    var id: String { key }
}

/// A tracker the user signs in to with a form: a user name and password, a token, or the ID and
/// secret of an app they registered on the tracker. The form's values reach `authenticate(token:)`
/// as a JSON object of field keys to values (`WebTracker.formValues(from:)`).
@MainActor
protocol TrackerFormAuthenticating: TrackerTokenAuthenticating {
    var signInFields: [TrackerSignInField] { get }
    /// What the user needs to know before signing in, under the fields.
    var signInNote: String { get }
    /// The title of the link to `tokenCreationURL`.
    var signInLinkTitle: String { get }
}

/// What a form-based tracker keeps in the Keychain, as JSON.
nonisolated struct WebTrackerCredentials: Codable, Sendable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date?
    var userID: String?
    var username: String?
    /// The user's own app on the tracker, for trackers that need one.
    var clientID: String?
    var clientSecret: String?
    /// The address of the user's own server, for trackers that run on one (Komga, Kavita).
    var server: String?
}

nonisolated enum WebTrackerError: Error, Equatable, Sendable, LocalizedError, TrackerUserFacingError {
    case notSignedIn
    case missingField(String)
    case http(Int)
    case unexpectedResponse
    case invalidMediaID

    var errorDescription: String? { userMessage }

    var userMessage: String {
        switch self {
        case .notSignedIn: String(localized: "Sign in to this tracker in Settings first.")
        case .missingField(let name): String(localized: "Fill in \(name).")
        case .http(401), .http(403): String(localized: "The tracker didn't accept the sign-in. Sign in again in Settings.")
        case .http(let code): String(localized: "The tracker answered with error \(code).")
        case .unexpectedResponse: String(localized: "The tracker answered with something unexpected.")
        case .invalidMediaID: String(localized: "This tracker link is invalid. Link the title again.")
        }
    }
}

/// The shared part of the Kitsu, MangaUpdates, Shikimori, Simkl and Bangumi trackers: their
/// credentials in the Keychain, JSON requests, and the rules every tracker follows when the app
/// syncs progress on its own (create the entry if needed, never lower progress).
@MainActor
class WebTracker: ObservableObject {
    nonisolated static let userAgent = "Kura (https://github.com/Shojoian/Nobu)"

    let providerID: String
    private let store: any TrackerCredentialStoring
    let session: URLSession
    @Published private(set) var credentials: WebTrackerCredentials?

    init(providerID: String, store: any TrackerCredentialStoring, session: URLSession) {
        self.providerID = providerID
        self.store = store
        self.session = session
    }

    var isAuthenticated: Bool { credentials != nil }
    var username: String? { credentials?.username }

    // MARK: Credentials

    /// Loads the saved credentials. Returns false when the Keychain can't be read yet.
    func bootstrapCredentials() async -> Bool {
        do {
            if let json = try await store.token(for: providerID),
               let data = json.data(using: .utf8) {
                credentials = try? JSONDecoder().decode(WebTrackerCredentials.self, from: data)
            }
            return true
        } catch {
            return false
        }
    }

    func save(_ new: WebTrackerCredentials) async throws {
        let data = try JSONEncoder().encode(new)
        guard let json = String(bytes: data, encoding: .utf8) else { throw WebTrackerError.unexpectedResponse }
        try await store.setToken(json, for: providerID)
        credentials = new
    }

    func logout() async throws {
        try await store.removeToken(for: providerID)
        credentials = nil
    }

    func signedIn() throws -> WebTrackerCredentials {
        guard let credentials else { throw WebTrackerError.notSignedIn }
        return credentials
    }

    /// The sign-in form's values, from the JSON the form sends.
    nonisolated static func formValues(from token: String) -> [String: String] {
        guard let data = token.data(using: .utf8),
              let values = try? JSONDecoder().decode([String: String].self, from: data) else {
            return ["token": token]
        }
        return values.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    nonisolated static func required(_ values: [String: String], _ key: String, _ label: String) throws -> String {
        guard let value = values[key], !value.isEmpty else { throw WebTrackerError.missingField(label) }
        return value
    }

    /// Signs in in the browser (OAuth's authorization-code flow) and returns the code.
    static func authorizationCode(url: URL, callbackScheme: String) async throws -> String {
        let callback = try await OAuthManager.shared.authenticate(url: url, callbackScheme: callbackScheme)
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw WebTrackerError.unexpectedResponse
        }
        return code
    }

    // MARK: Requests

    /// Headers every request to this tracker carries, such as its sign-in.
    func headers(for credentials: WebTrackerCredentials?) -> [String: String] {
        guard let token = credentials?.accessToken else { return [:] }
        return ["Authorization": "Bearer \(token)"]
    }

    /// Renews an expired access token; trackers whose tokens don't expire keep this.
    func refresh(_ credentials: WebTrackerCredentials) async throws -> WebTrackerCredentials? { nil }

    /// Sends a request and returns its JSON (`nil` for an empty body, or for 404 when `allowMissing`).
    @discardableResult
    func json(
        _ method: String,
        _ url: URL,
        body: Any? = nil,
        form: [String: String]? = nil,
        contentType: String = "application/json",
        signed: Bool = true,
        allowMissing: Bool = false
    ) async throws -> Any? {
        var current = credentials
        if signed { current = try signedIn() }
        if signed, let saved = current, let expiry = saved.expiresAt, expiry < Date().addingTimeInterval(60),
           let renewed = try await refresh(saved) {
            try await save(renewed)
            current = renewed
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (name, value) in headers(for: signed ? current : nil) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let form {
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Self.formEncoded(form).data(using: .utf8)
        } else if let body {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404, allowMissing { return nil }
        guard (200..<300).contains(status) else { throw WebTrackerError.http(status) }
        if data.isEmpty { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// The characters a form value keeps as they are (RFC 3986's unreserved set). Only ASCII:
    /// `CharacterSet.alphanumerics` also holds letters such as "é", which must be percent-encoded.
    private nonisolated static let formUnreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    nonisolated static func formEncoded(_ values: [String: String]) -> String {
        values.map { key, value in
            let name = key.addingPercentEncoding(withAllowedCharacters: formUnreserved) ?? key
            return "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: formUnreserved) ?? value)"
        }
        .sorted()
        .joined(separator: "&")
    }

    nonisolated static func url(_ base: String, _ query: [String: String] = [:]) -> URL {
        var components = URLComponents(string: base)!
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return components.url!
    }

    /// Credentials from an OAuth token response.
    nonisolated static func credentials(
        fromToken object: Any?,
        keeping old: WebTrackerCredentials? = nil
    ) throws -> WebTrackerCredentials {
        let token = object as? [String: Any]
        guard let access = token?["access_token"] as? String else { throw WebTrackerError.unexpectedResponse }
        var result = old ?? WebTrackerCredentials(accessToken: access)
        result.accessToken = access
        result.refreshToken = token?["refresh_token"] as? String ?? old?.refreshToken
        // A renewed token without an expiry must not keep the old one's, or every request would
        // see it as expired and refresh again.
        result.expiresAt = ((token?["expires_in"] as? NSNumber)?.doubleValue).map { Date().addingTimeInterval($0) }
        return result
    }

    // MARK: Media IDs

    /// Media IDs carry their kind, as "anime:123" or "manga:123".
    nonisolated static func mediaID(_ id: Any?, anime: Bool) -> String {
        "\(anime ? "anime" : "manga"):\(Self.string(id) ?? "")"
    }

    nonisolated static func parse(_ mediaID: String) throws -> (anime: Bool, id: String) {
        let parts = mediaID.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[1].isEmpty else { throw WebTrackerError.invalidMediaID }
        return (parts[0] == "anime", parts[1])
    }

    nonisolated static func string(_ value: Any?) -> String? {
        switch value {
        case let text as String: text
        case let number as NSNumber: number.stringValue
        default: nil
        }
    }

    nonisolated static func int(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: number.intValue
        case let text as String: Int(text) ?? Double(text).map { Int($0) }
        default: nil
        }
    }

    nonisolated static func date(_ value: Any?) -> Date? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        let full = ISO8601DateFormatter()
        full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = full.date(from: text) { return date }
        full.formatOptions = [.withInternetDateTime]
        if let date = full.date(from: text) { return date }
        full.formatOptions = [.withFullDate]
        return full.date(from: String(text.prefix(10)))
    }

    // MARK: Progress

    /// What a write should send: `nil` when an automatic sync (no status) wouldn't move anything,
    /// since automatic syncs only ever raise progress. A new entry starts as Current.
    nonisolated static func plannedWrite(
        existing: TrackerMediaEntry?,
        progress: Int?,
        status: String?
    ) -> (status: String, progress: Int?)? {
        if let status {
            return (status, progress)
        }
        guard let progress else { return nil }
        guard let existing else { return ("CURRENT", progress) }
        if progress <= (existing.progress ?? 0) { return nil }
        let keep = existing.status ?? "CURRENT"
        return (keep == "PLANNING" ? "CURRENT" : keep, progress)
    }
}
