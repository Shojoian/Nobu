import Foundation
import Observation
import WebKit

/// The app's view of the extension host: repositories, installed extensions and their sources.
@Observable
final class ExtensionStore {
    static let shared = ExtensionStore()

    nonisolated enum Status: Equatable {
        case idle
        case starting
        case ready
        case notBundled
        case failed(String)
    }

    private(set) var status: Status = .idle
    private(set) var installed: [InstalledExtension] = []
    private(set) var sources: [ExtensionSource] = []
    private(set) var repos: [String: ExtensionRepo] = [:]
    private(set) var repoURLs: [String]
    /// The user agent the host and the Cloudflare web view share (WebKit's own).
    private(set) var userAgent: String?

    /// A repository has newer versions of these installed extensions.
    var availableUpdates: [(update: RepoExtension, repoURL: String)] {
        installed.compactMap { ext in
            var best: (update: RepoExtension, repoURL: String)?
            for (url, repo) in repos where isRepoEnabled(url) {
                if let candidate = repo.extensions.first(where: { $0.packageName == ext.packageName }),
                   candidate.versionCode > (best?.update.versionCode ?? ext.versionCode) {
                    best = (candidate, url)
                }
            }
            return best
        }
        .sorted { $0.update.name.localizedCaseInsensitiveCompare($1.update.name) == .orderedAscending }
    }

    private let runtime = ExtensionRuntime.shared
    private var bootTask: Task<Void, Never>?
    private static let repoURLsKey = "extensionRepoURLs"
    private static let disabledRepoURLsKey = "kura.disabledRepoURLs"
    static let autoUpdateKey = "kura.updateExtensionsAutomatically"

    /// Repositories that are kept but turned off: they offer no installs or updates until turned on.
    private(set) var disabledRepoURLs: Set<String>
    /// The extensions the last automatic update brought up to date, and the ones it couldn't.
    private(set) var lastAutomaticUpdate: (updated: [String], failed: [String])?

    private init() {
        repoURLs = UserDefaults.standard.stringArray(forKey: Self.repoURLsKey) ?? []
        disabledRepoURLs = Set(UserDefaults.standard.stringArray(forKey: Self.disabledRepoURLsKey) ?? [])
    }

    // MARK: - Runtime

    /// Starts the runtime the first time, and again after a failure.
    /// Every caller waits for the same start.
    func bootstrap() async {
        if let bootTask { return await bootTask.value }
        switch status {
        case .idle, .failed, .starting: break
        case .ready, .notBundled: return
        }
        let task = Task { await boot() }
        bootTask = task
        await task.value
        bootTask = nil
    }

    private func boot() async {
        guard runtime.isBundled else {
            status = .notBundled
            return
        }
        status = .starting
        do {
            try await runtime.start()
            status = .ready
            await applyNetwork()
            await syncUserAgent()
            await refreshInstalled()
            // The indexes give Browse its extension icons and the language filter its languages.
            Task {
                await loadAllRepos()
                await updateAutomaticallyIfWanted()
            }
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func refreshInstalled() async {
        guard status == .ready else { return }
        do {
            let modules = ModuleRuntime.shared
            let installedModules: [InstalledExtension] = (try? await modules.call("installed")) ?? []
            let moduleSources: [ExtensionSource] = (try? await modules.call("sources")) ?? []
            let aidoku = AidokuRuntime.shared
            installed = try await runtime.call("installed") + installedModules + aidoku.installed() + StremioAddons.installed
            let loaded: [ExtensionSource] = try await runtime.call("sources") + moduleSources + aidoku.sources() + StremioAddons.sources
            ExtensionCovers.setHeaders(Dictionary(loaded.map { ($0.id, $0.headers ?? [:]) }, uniquingKeysWith: { first, _ in first }))
            sources = loaded + LocalLibrary.sources
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    // MARK: - Cloudflare

    /// Gives the host WebKit's user agent. Cloudflare ties a clearance to the browser that earned it,
    /// so the host's requests and the challenge web view must present the same one.
    func syncUserAgent() async {
        let probe = WKWebView(frame: .zero)
        let custom = NetworkExtras.shared.userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        let own = custom.isEmpty ? try? await probe.evaluateJavaScript("navigator.userAgent") as? String : custom
        guard let agent = own, !agent.isEmpty else { return }
        await ModuleRuntime.shared.setUserAgent(agent)
        AidokuRuntime.shared.setUserAgent(agent)
        do {
            let _: String = try await runtime.call("setUserAgent", ["userAgent": agent])
            userAgent = agent
        } catch {
            // The host keeps its default; challenges may then need solving more often.
        }
    }

    /// The web view's cookies for the site of `url` (including its parent domains).
    func webViewCookies(for url: URL) async -> [HTTPCookie] {
        guard let host = url.host()?.lowercased() else { return [] }
        let all = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return all.filter { cookie in
            let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return host == domain || host.hasSuffix("." + domain)
        }
    }

    /// Passes cookies (Cloudflare's clearance among them) to the host's requests.
    func passCookiesToHost(_ cookies: [HTTPCookie], for url: URL) async throws {
        let payload = cookies.map(Self.json(for:))
        let data = try JSONSerialization.data(withJSONObject: payload)
        let json = String(bytes: data, encoding: .utf8) ?? "[]"
        let _: Int = try await runtime.call("setCookies", ["url": url.absoluteString, "cookies": json])
        // Cover images load through the app's own URL sessions, which read the shared storage.
        for cookie in cookies { HTTPCookieStorage.shared.setCookie(cookie) }
    }

    /// Forgets the site's old clearance, so a new one shows that the check passed.
    func removeClearance(for url: URL) async {
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        for cookie in await webViewCookies(for: url) where cookie.isSiteClearance {
            await cookieStore.deleteCookie(cookie)
        }
    }

    /// A cookie as the extension host takes it.
    static func json(for cookie: HTTPCookie) -> [String: Any] {
        var item: [String: Any] = [
            "name": cookie.name,
            "value": cookie.value,
            "domain": cookie.domain,
            "path": cookie.path,
            "secure": cookie.isSecure,
            "httpOnly": cookie.isHTTPOnly
        ]
        if let expires = cookie.expiresDate { item["expiresAt"] = Int64(expires.timeIntervalSince1970 * 1000) }
        return item
    }

    /// The cookies extensions have for the site of `url`.
    func hostCookies(for url: URL) async -> [HTTPCookie] {
        guard status == .ready,
              let found: [HostCookie] = try? await runtime.call("cookies", ["url": url.absoluteString]) else { return [] }
        return found.compactMap(\.cookie)
    }

    /// Signs out of the site of `url`, or of every site: forgets its cookies here and in the extensions.
    func clearCookies(for url: URL?) async {
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        var here = await cookieStore.allCookies()
        if let url { here = await webViewCookies(for: url) }
        for cookie in here {
            await cookieStore.deleteCookie(cookie)
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }
        guard status == .ready else { return }
        _ = try? await runtime.call("clearCookies", url.map { ["url": $0.absoluteString] } ?? [:], as: Int.self)
    }

    /// Has the extensions connect as Settings > Network says: `NetworkExtras`' DNS provider, and
    /// iOS's TLS or Java's.
    func applyNetwork() async {
        guard status == .ready else { return }
        _ = try? await runtime.call("setDns", ["provider": NetworkExtras.shared.dns.rawValue], as: Bool.self)
        _ = try? await runtime.call("setNativeTls", ["enabled": String(NetworkExtras.shared.appleTls)], as: Bool.self)
    }

    /// The page of a title, or of one of its chapters or episodes, on the source's site.
    func webURL(_ source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem? = nil) async throws -> URL {
        // A Stremio addon has no site of its own for a title.
        if source.isStremio { throw URLError(.unsupportedURL) }
        var params: [String: String]
        if let item {
            params = itemParams(source, item)
            params["item"] = "true"
        } else {
            params = entryParams(source, entry)
        }
        let address: String = try await sourceCall("webUrl", params)
        guard let url = URL(string: address) else {
            throw ExtensionRuntime.RuntimeError.invalidResponse(address)
        }
        return url
    }

    // MARK: - Repositories

    func addRepo(_ url: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !repoURLs.contains(trimmed) else { return }
        repoURLs.append(trimmed)
        UserDefaults.standard.set(repoURLs, forKey: Self.repoURLsKey)
    }

    func removeRepo(_ url: String) {
        repoURLs.removeAll { $0 == url }
        repos[url] = nil
        UserDefaults.standard.set(repoURLs, forKey: Self.repoURLsKey)
        setRepo(url, enabled: true)
    }

    func isRepoEnabled(_ url: String) -> Bool { !disabledRepoURLs.contains(url) }

    /// Turns a repository off without removing it, or on again. An installed extension from a
    /// repository that is off keeps working; it just gets no updates from it.
    func setRepo(_ url: String, enabled: Bool) {
        if enabled { disabledRepoURLs.remove(url) } else { disabledRepoURLs.insert(url) }
        UserDefaults.standard.set(disabledRepoURLs.sorted(), forKey: Self.disabledRepoURLsKey)
        if enabled, repos[url] == nil, repoURLs.contains(url) {
            Task { _ = try? await loadRepo(url) }
        }
    }

    /// Loads a repository's index: a Mihon or Aniyomi repository, or a list of JavaScript extensions
    /// (a Mangayomi or LNReader index, or a Sora or Seanime manifest).
    @discardableResult
    func loadRepo(_ url: String) async throws -> ExtensionRepo {
        if StremioAddons.isManifestAddress(url) {
            let addon = try await StremioAddons.repo(url)
            repos[url] = addon
            return addon
        }
        let repo: ExtensionRepo
        // A JSON file is most likely a module list; a Mihon repository is its folder's address.
        let moduleFirst = URL(string: url)?.pathExtension.lowercased() == "json"
            && !url.lowercased().hasSuffix("index.min.json")
        if moduleFirst, let modules: ExtensionRepo = try? await ModuleRuntime.shared.call("repo", ["url": url]) {
            repo = modules
        } else {
            do {
                repo = try await runtime.call("repo", ["url": url])
            } catch {
                // An Aidoku source list, or a module list at an address that doesn't end in .json.
                if let sources = try? await AidokuRuntime.shared.repo(url) {
                    repo = sources
                } else {
                    guard let modules: ExtensionRepo = try? await ModuleRuntime.shared.call("repo", ["url": url]) else { throw error }
                    repo = modules
                }
            }
        }
        repos[url] = repo
        return repo
    }

    /// Loads every added repository's index, skipping ones that fail.
    func loadAllRepos() async {
        for url in repoURLs where repos[url] == nil && isRepoEnabled(url) {
            _ = try? await loadRepo(url)
        }
    }

    // MARK: - Extensions

    func installedVersion(of packageName: String) -> InstalledExtension? {
        installed.first { $0.packageName == packageName }
    }

    /// The icon of the extension `packageName`, from any loaded repository index.
    func iconURL(for packageName: String) -> URL? {
        for repo in repos.values {
            if let ext = repo.extensions.first(where: { $0.packageName == packageName }),
               let icon = ext.iconUrl {
                return URL(string: icon)
            }
        }
        return nil
    }

    /// An extension in an added repository, with the repository it comes from.
    struct RepoMatch: Sendable {
        let ext: RepoExtension
        let repoURL: String
    }

    /// The extension in the added repositories that gives `source`, for a saved title whose extension
    /// isn't installed. Repository indexes that haven't loaded yet are loaded first.
    func repoExtension(providing source: ExtensionSource) async -> RepoMatch? {
        func find() -> RepoMatch? {
            for url in repoURLs where isRepoEnabled(url) {
                guard let extensions = repos[url]?.extensions else { continue }
                if let ext = extensions.first(where: { $0.packageName == source.packageName })
                    ?? extensions.first(where: { $0.sources.contains { $0.id == source.id } }) {
                    return RepoMatch(ext: ext, repoURL: url)
                }
            }
            return nil
        }
        if let match = find() { return match }
        await loadAllRepos()
        return find()
    }

    /// Every source language the installed sources and loaded repositories cover.
    var knownLanguages: [String] {
        var languages = Set(sources.map(\.lang))
        for repo in repos.values {
            for ext in repo.extensions {
                languages.formUnion(ext.sources.map(\.lang))
            }
        }
        return ContentLanguagePreferences.sorted(languages)
    }

    /// Installs `ext`. A repository that doesn't publish its signing key can't vouch for its extensions:
    /// the first install then fails with `needsTrust`, and passing `trust` accepts the extension's signer.
    /// Later updates signed the same way install without asking again.
    func install(_ ext: RepoExtension, from repoURL: String, trust: Bool = false) async throws {
        if ext.packageName.hasPrefix(StremioAddons.prefix) {
            try await StremioAddons.install(repoURL)
            await refreshInstalled()
            return
        }
        var params = ["repo": repoURL, "package": ext.packageName]
        if trust { params["trust"] = "true" }
        let _: InstalledExtension = try await runtime.call("install", params)
        await refreshInstalled()
    }

    /// Installs an extension APK the person picked in Files. No repository vouches for it, so the
    /// first install fails with `needsTrust` until they accept its signer, as for a repository
    /// without a key; later versions signed the same way install without asking.
    func installFile(at url: URL, trust: Bool = false) async throws -> InstalledExtension {
        let copy = try Self.readableCopy(of: url)
        defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
        // An Aidoku source runs sandboxed in WebAssembly, so it needs no signer to trust.
        if copy.pathExtension.lowercased() == "aix" {
            let installed = try await AidokuRuntime.shared.installFile(at: copy)
            await refreshInstalled()
            return installed
        }
        var params = ["path": copy.path]
        if trust { params["trust"] = "true" }
        let installed: InstalledExtension = try await runtime.call("installFile", params)
        await refreshInstalled()
        return installed
    }

    /// A copy of a picked file in the app's own temporary folder, where the runtime can read it.
    nonisolated static func readableCopy(of url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picked-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent(url.lastPathComponent.isEmpty ? "extension.apk" : url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: copy)
        return copy
    }

    /// Whether extensions update by themselves when Kura starts (off unless turned on).
    var updatesAutomatically: Bool {
        get { UserDefaults.standard.bool(forKey: Self.autoUpdateKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoUpdateKey) }
    }

    /// Brings every extension with a newer version up to date, when the person turned that on.
    /// Each update goes through the same signature checks as one by hand: an extension whose signer
    /// changed doesn't update, and is listed as failed.
    func updateAutomaticallyIfWanted() async {
        guard updatesAutomatically else { return }
        let names = availableUpdates.map(\.update.name)
        guard !names.isEmpty else { return }
        let failed = await updateAll()
        lastAutomaticUpdate = (names.filter { !failed.contains($0) }, failed)
    }

    /// Whether `error` means the extension's signer has to be trusted before it installs.
    nonisolated static func needsTrust(_ error: Error) -> Bool {
        if case let .host(_, type) = error as? ExtensionRuntime.RuntimeError {
            return type == "UntrustedSignerException"
        }
        return false
    }

    /// Updates every extension with a newer version. Returns the names that failed.
    func updateAll() async -> [String] {
        var failed: [String] = []
        for (update, repoURL) in availableUpdates {
            do {
                if update.packageName.hasPrefix(StremioAddons.prefix) {
                    try await StremioAddons.install(repoURL)
                } else {
                    let _: InstalledExtension = try await runtime.call("install", ["repo": repoURL, "package": update.packageName])
                }
            } catch {
                failed.append(update.name)
            }
        }
        await refreshInstalled()
        return failed
    }

    /// The installed source with this id.
    func source(_ id: String) -> ExtensionSource? { sources.first { $0.id == id } }

    func uninstall(_ packageName: String) async throws {
        if packageName.hasPrefix(StremioAddons.prefix) {
            StremioAddons.remove(packageName: packageName)
            await refreshInstalled()
            return
        }
        let _: Bool = try await runtime.call("uninstall", ["package": packageName])
        await refreshInstalled()
    }

    // MARK: - Sources

    func browse(
        _ source: ExtensionSource, mode: BrowseMode, query: String, page: Int, filters: [ExtensionFilter] = [],
        passesChallenges: Bool = true
    ) async throws -> ExtensionEntriesPage {
        if source.isLocal { return LocalLibrary.browse(source, query: mode == .search ? query : "") }
        if source.isStremio { return try await StremioAddons.browse(source, mode: mode, query: query, page: page) }
        var params = ["source": source.id, "page": String(page)]
        let method: String
        switch mode {
        case .popular: method = "popular"
        case .latest: method = "latest"
        case .search:
            method = "search"
            params["query"] = query
            if !filters.isEmpty, let data = try? JSONEncoder().encode(filters) {
                params["filters"] = String(bytes: data, encoding: .utf8)
            }
        }
        return try await sourceCall(method, params, passesChallenges: passesChallenges)
    }

    /// The source's search filters, with their default values.
    func filters(_ source: ExtensionSource) async throws -> [ExtensionFilter] {
        if source.isLocal || source.isStremio { return [] }
        return try await sourceCall("filters", ["source": source.id])
    }

    /// Starts the runtime the way Browse does (user agent, installed sources) before a call from
    /// anywhere else, such as a Library title opened right after launch.
    private func ready() async throws {
        await bootstrap()
        if case .failed(let message) = status { throw ExtensionRuntime.RuntimeError.host(message: message, type: nil) }
    }

    /// Calls a source. When its site shows a Cloudflare check, passes that in a hidden web view and
    /// tries once more. A check the hidden view can't pass, because it wants a tap, opens over the screen
    /// that asked, unless nobody is waiting on the call (`CloudflarePrompt.isQuiet`).
    private func sourceCall<Value: Decodable & Sendable>(
        _ method: String, _ params: [String: String], passesChallenges: Bool = true
    ) async throws -> Value {
        try await ready()
        do {
            return try await runtime.call(method, params)
        } catch let ExtensionRuntime.RuntimeError.host(message, type)
            where ExtensionFailure(message: message, type: type).isTransient {
            // A busy site or a dropped answer often works a moment later; asked once more, by itself.
            let busy = ExtensionFailure(message: message, type: type) == .http(429)
            try await Task.sleep(for: .seconds(busy ? 3 : 1.5))
            return try await runtime.call(method, params)
        } catch let ExtensionRuntime.RuntimeError.cloudflare(url, message) {
            guard passesChallenges else { throw ExtensionRuntime.RuntimeError.cloudflare(url: url, message: message) }
            var passed = await CloudflareSolver.shared.solve(url)
            if !passed { passed = await CloudflarePrompt.shared.ask(url) }
            guard passed else { throw ExtensionRuntime.RuntimeError.cloudflare(url: url, message: message) }
            return try await runtime.call(method, params)
        }
    }

    func details(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> ExtensionEntry {
        if source.isLocal { return LocalLibrary.details(source, entry: entry) }
        if source.isStremio { return try await StremioAddons.details(source, entry: entry) }
        return try await sourceCall("details", entryParams(source, entry))
    }

    /// The title a link on a source's site opens: through the source itself where it reads links
    /// (Aidoku sources), otherwise by asking the source for the details at the link's path, as
    /// sources keep a title's address relative to their site. Nil when the link isn't a title there.
    func linked(_ source: ExtensionSource, link: URL) async throws -> ExtensionEntry? {
        guard !source.isLocal, !source.isStremio, SourceLinks.matches(link, base: source.baseUrl) else { return nil }
        if AidokuRuntime.handles(["source": source.id]) {
            let found: ExtensionEntry? = try await sourceCall("deepLink", ["source": source.id, "link": link.absoluteString])
            return found
        }
        guard let path = SourceLinks.path(link) else { return nil }
        let asked = ExtensionEntry(
            url: path, title: "", thumbnailUrl: nil, author: nil, artist: nil, description: nil,
            genres: [], status: 0, initialized: false, memo: nil
        )
        let found = try await details(source, entry: asked)
        guard !found.title.isEmpty else { return nil }
        return found.url.isEmpty ? SourceLinks.entry(found, url: path) : found
    }

    func items(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> [ExtensionItem] {
        if source.isLocal { return LocalLibrary.items(source, entry: entry) }
        if source.isStremio { return try await StremioAddons.items(source, entry: entry) }
        return try await sourceCall(source.kind == .manga ? "chapters" : "episodes", entryParams(source, entry))
    }

    private func entryParams(_ source: ExtensionSource, _ entry: ExtensionEntry) -> [String: String] {
        var params = ["source": source.id, "url": entry.url, "title": entry.title]
        if let memo = entry.memo { params["memo"] = memo }
        return params
    }

    /// The seasons of an anime that has those instead of episodes.
    func seasons(_ source: ExtensionSource, entry: ExtensionEntry) async throws -> [ExtensionEntry] {
        if source.isLocal || source.isStremio { return [] }
        return try await sourceCall("seasons", entryParams(source, entry))
    }

    /// The whole chapter or episode, as Mihon passes it: sources read its name, scanlator and memo.
    private func itemParams(_ source: ExtensionSource, _ item: ExtensionItem) -> [String: String] {
        var params = [
            "source": source.id,
            "url": item.url,
            "name": item.name,
            "number": String(item.number),
            "dateUpload": String(item.dateUpload)
        ]
        if let scanlator = item.scanlator { params["scanlator"] = scanlator }
        if let summary = item.summary { params["summary"] = summary }
        if let preview = item.previewUrl { params["previewUrl"] = preview }
        // Some sources keep data they need in the chapter's memo.
        if let memo = item.memo { params["memo"] = memo }
        return params
    }

    func pages(_ source: ExtensionSource, chapter: ExtensionItem) async throws -> [ExtensionPage] {
        try await sourceCall("pages", itemParams(source, chapter))
    }

    /// A novel chapter's text, as HTML.
    func text(_ source: ExtensionSource, chapter: ExtensionItem) async throws -> String {
        try await sourceCall("text", itemParams(source, chapter))
    }

    func image(_ source: ExtensionSource, page: ExtensionPage) async throws -> ExtensionImage {
        var params = ["source": source.id, "index": String(page.index), "url": page.url]
        if let imageUrl = page.imageUrl { params["imageUrl"] = imageUrl }
        return try await sourceCall("image", params)
    }

    func videos(_ source: ExtensionSource, episode: ExtensionItem) async throws -> [ExtensionHoster] {
        if source.isStremio { return try await StremioAddons.videos(source, item: episode) }
        return try await sourceCall("videos", itemParams(source, episode))
    }

    /// The videos of a server that wasn't asked with the others.
    func videos(_ source: ExtensionSource, server key: String) async throws -> ExtensionHoster {
        if source.isStremio { throw StremioAddons.Failure.noStreams }
        return try await sourceCall("hoster", ["source": source.id, "hoster": key])
    }

    // MARK: - Settings

    /// A cookie as the extension host gives it.
    private nonisolated struct HostCookie: Decodable, Sendable {
        let name: String
        let value: String
        let domain: String
        let path: String
        let expiresAt: Int64?
        let secure: Bool

        var cookie: HTTPCookie? {
            var properties: [HTTPCookiePropertyKey: Any] = [.name: name, .value: value, .domain: domain, .path: path]
            if let expiresAt { properties[.expires] = Date(timeIntervalSince1970: TimeInterval(expiresAt) / 1000) }
            if secure { properties[.secure] = "TRUE" }
            return HTTPCookie(properties: properties)
        }
    }

    /// The source's settings, empty when it has none.
    func preferences(_ source: ExtensionSource) async throws -> [ExtensionPreference] {
        if source.isStremio { return try StremioAddons.preferences(source) }
        return try await runtime.call("preferences", ["source": source.id])
    }

    /// Saves one setting; `value` is the text, "true"/"false", or a JSON array for a multi-select.
    /// Returns the settings as they are now.
    func setPreference(_ source: ExtensionSource, key: String, value: String) async throws -> [ExtensionPreference] {
        if source.isStremio {
            let preferences = try await StremioAddons.setPreference(source, key: key, value: value)
            await refreshInstalled()
            return preferences
        }
        return try await runtime.call("setPreference", ["source": source.id, "key": key, "value": value])
    }

    nonisolated enum BrowseMode: Hashable {
        case popular
        case latest
        case search
    }
}
