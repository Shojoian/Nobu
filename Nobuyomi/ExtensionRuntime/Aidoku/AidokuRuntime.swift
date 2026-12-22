import Foundation
import ZIPFoundation

/// Runs Aidoku sources: WebAssembly packages (`.aix`) listed by Aidoku source lists. Their sources
/// have ids starting with `aidoku:` and answer the same calls, with the same results, as the
/// extension host's, so the rest of the app treats them like any other source.
///
/// Each source runs on a thread of its own (AidokuWorker), where its requests wait for their answers.
/// Files, in Application Support/Aidoku:
///   installed.json          the installed sources
///   sources/<id>/           each source's main.wasm, source.json, filters.json, settings.json, icon.png
///   sources/<id>/defaults.json  its settings
nonisolated final class AidokuRuntime: @unchecked Sendable {
    static let shared = AidokuRuntime()

    /// Source and package names this runtime answers for.
    static let prefix = "aidoku:"

    static func handles(_ params: [String: String]) -> Bool {
        params["source"]?.hasPrefix(prefix) == true || params["package"]?.hasPrefix(prefix) == true
    }

    nonisolated struct Record: Codable, Sendable {
        let id: String
        let name: String
        let version: Int
        let languages: [String]
        let nsfw: Bool
        let baseURL: String?
        let repoURL: String?
        let iconURL: String?
        let listings: [AidokuListing]
        var fromFile: Bool?
        /// The titles of the sections of the source's home page that list titles, when it has one.
        var homeSections: [String]?
        /// Whether its chapters are text, once a chapter showed it.
        var novel: Bool?

        /// A novel source: one whose chapters were text, or, until a chapter shows it, one whose
        /// name says novels.
        var isNovel: Bool {
            novel ?? "\(id) \(name)".lowercased().contains("novel")
        }

        var packageName: String { AidokuRuntime.prefix + id }

        var lang: String { languages.count == 1 ? languages[0] : "all" }

        /// The listing for "Latest", when the source has one.
        var latestListing: AidokuListing? {
            listings.first { listing in
                let words = "\(listing.id) \(listing.name)".lowercased()
                return ["latest", "update", "recent", "new"].contains { words.contains($0) }
            }
        }

        var popularListing: AidokuListing? {
            listings.first { "\($0.id) \($0.name)".lowercased().contains("popular") }
        }

        /// The home page section for Latest or Popular, for sources without such a listing.
        var latestHomeSection: String? { AidokuHome.section(homeSections, matching: AidokuHome.latestWords) }
        var popularHomeSection: String? { AidokuHome.section(homeSections, matching: AidokuHome.popularWords) }
    }

    private let folder: URL
    private let session: URLSession
    private let lock = NSLock()
    private var records: [String: Record] = [:]
    private var lists: [String: [AidokuSourceList.Item]] = [:]
    private var workers: [String: AidokuWorker] = [:]
    private var agent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = .shared
        configuration.httpShouldSetCookies = true
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 60
        session = URLSession(configuration: configuration)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = support.appendingPathComponent("Aidoku", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("sources"), withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: folder.appendingPathComponent("installed.json")),
           let saved = try? JSONDecoder().decode([String: Record].self, from: data) {
            records = saved
        }
    }

    private func sourceFolder(_ id: String) -> URL {
        folder.appendingPathComponent("sources", isDirectory: true)
            .appendingPathComponent(id.replacingOccurrences(of: "/", with: "_"), isDirectory: true)
    }

    private func save() {
        lock.lock()
        let snapshot = records
        lock.unlock()
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: folder.appendingPathComponent("installed.json"), options: .atomic)
        }
    }

    private func record(_ packageName: String?) -> Record? {
        guard let packageName else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return records[packageName]
    }

    /// Gives sources the browser's user agent, as the extension host gets it.
    func setUserAgent(_ agent: String) {
        lock.lock()
        self.agent = agent
        lock.unlock()
    }

    private var userAgent: String {
        lock.lock()
        defer { lock.unlock() }
        return agent
    }

    // MARK: - Calls

    /// Calls a runtime method (the extension host's names and parameters) and decodes its result.
    func call<Result: Decodable>(
        _ method: String,
        _ params: [String: String] = [:],
        as type: Result.Type = Result.self
    ) async throws -> Result {
        do {
            let data: Data
            switch method {
            case "repo": data = try Self.json(try await repo(params["url"] ?? ""))
            case "install": data = try Self.json(try await install(repo: params["repo"] ?? "", package: params["package"] ?? ""))
            case "uninstall": data = try Self.json(uninstall(params["package"] ?? ""))
            case "installed": data = try Self.json(installed())
            case "sources": data = try Self.json(sources())
            case "image": data = try Self.json(try await image(params, address: params["url"] ?? ""))
            case "cover": data = try Self.json(try await image(params, address: params["url"] ?? "", cover: true))
            default: data = try await sourceCall(method, params)
            }
            return try JSONDecoder().decode(Result.self, from: data)
        } catch let error as ExtensionRuntime.RuntimeError {
            throw error
        } catch {
            let message = AppLogMessage.withoutAddresses(error.localizedDescription)
            AppLogger.plugin.error("An Aidoku source's \(method, privacy: .public) failed: \(message, privacy: .public)")
            throw ExtensionRuntime.RuntimeError.host(message: error.localizedDescription, type: "AidokuException")
        }
    }

    private static func json<Value: Encodable>(_ value: Value) throws -> Data {
        try JSONEncoder().encode(value)
    }

    nonisolated enum Failure: LocalizedError {
        case notASourceList
        case notListed(String)
        case notInstalled(String)
        case badPackage
        case http(Int)

        var errorDescription: String? {
            switch self {
            case .notASourceList: return String(localized: "This address isn't an Aidoku source list.")
            case let .notListed(name): return String(localized: "The source list no longer has \(name).")
            case let .notInstalled(name): return String(localized: "\(name) isn't installed.")
            case .badPackage: return String(localized: "This file isn't an Aidoku source.")
            case let .http(status): return String(localized: "The download didn't work (HTTP \(status)).")
            }
        }
    }

    // MARK: - Source lists

    private func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        return data
    }

    /// The sources a list's address offers. The address can be the list file or its folder.
    func repo(_ address: String) async throws -> ExtensionRepo {
        guard var url = URL(string: address), url.scheme != nil else { throw Failure.notASourceList }
        if url.pathExtension.lowercased() != "json" { url = url.appendingPathComponent("index.min.json") }
        guard let list = try? JSONDecoder().decode(AidokuSourceList.self, from: try await download(url)),
              !list.sources.isEmpty else { throw Failure.notASourceList }
        lock.withLock { lists[address] = list.sources }
        let host = url.host() ?? address
        let extensions = list.sources.map { item -> RepoExtension in
            let languages = item.languages ?? []
            return RepoExtension(
                name: item.name,
                packageName: Self.prefix + item.id,
                kind: .manga,
                versionName: String(item.version),
                versionCode: Int64(item.version),
                libVersion: 0,
                nsfw: (item.contentRating ?? 0) >= 1,
                torrent: false,
                apkUrl: URL(string: item.downloadURL, relativeTo: url)?.absoluteString ?? item.downloadURL,
                jarUrl: nil,
                iconUrl: item.iconURL.flatMap { URL(string: $0, relativeTo: url)?.absoluteString },
                sources: [RepoSource(id: Self.prefix + item.id, name: item.name,
                                     lang: languages.count == 1 ? languages[0] : "all", baseUrl: item.baseURL)]
            )
        }
        return ExtensionRepo(
            baseUrl: address,
            name: list.name.flatMap { AidokuConvert.nonEmpty($0) } ?? String(localized: "Aidoku sources · \(host)"),
            signingKey: nil,
            extensions: extensions
        )
    }

    // MARK: - Installing

    func install(repo address: String, package packageName: String) async throws -> InstalledExtension {
        var listed = lock.withLock { lists[address] }
        if listed == nil {
            _ = try await repo(address)
            listed = lock.withLock { lists[address] }
        }
        guard let item = listed?.first(where: { Self.prefix + $0.id == packageName }) else {
            throw Failure.notListed(packageName)
        }
        guard let base = URL(string: address), let packageURL = URL(string: item.downloadURL, relativeTo: base) else {
            throw Failure.notASourceList
        }
        let listURL = base.pathExtension.lowercased() == "json" ? base : base.appendingPathComponent("index.min.json")
        let resolved = URL(string: item.downloadURL, relativeTo: listURL) ?? packageURL
        let data = try await download(resolved)
        let icon = item.iconURL.flatMap { URL(string: $0, relativeTo: listURL)?.absoluteString }
        return try await install(package: data, repoURL: address, iconURL: icon, fromFile: false)
    }

    /// Installs a `.aix` file the person picked in Files.
    func installFile(at url: URL) async throws -> InstalledExtension {
        try await install(package: try Data(contentsOf: url), repoURL: nil, iconURL: nil, fromFile: true)
    }

    /// Files a package may hold; anything else in it is ignored.
    private static let packageFiles: Set<String> = ["main.wasm", "source.json", "filters.json", "settings.json", "icon.png"]

    private func install(package data: Data, repoURL: String?, iconURL: String?, fromFile: Bool) async throws -> InstalledExtension {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("aidoku-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let packageFile = scratch.appendingPathComponent("package.aix")
        try data.write(to: packageFile)
        let unpacked = scratch.appendingPathComponent("files", isDirectory: true)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let archive = try Archive(url: packageFile, accessMode: .read)
        for entry in archive where entry.type == .file {
            let name = (entry.path as NSString).lastPathComponent
            guard Self.packageFiles.contains(name) else { continue }
            var contents = Data()
            _ = try archive.extract(entry, bufferSize: 64 * 1024, skipCRC32: false) { contents.append($0) }
            try contents.write(to: unpacked.appendingPathComponent(name))
        }
        guard let manifestData = try? Data(contentsOf: unpacked.appendingPathComponent("source.json")),
              let manifest = try? JSONDecoder().decode(AidokuSourceManifest.self, from: manifestData),
              FileManager.default.fileExists(atPath: unpacked.appendingPathComponent("main.wasm").path) else {
            throw Failure.badPackage
        }

        // Load it once, so a source that can't run here fails now rather than when it's opened.
        let agent = userAgent
        let check = AidokuWorker(name: manifest.info.id) { [session = self.session] in
            let defaults = AidokuDefaults(file: unpacked.appendingPathComponent("defaults.json"), fallback: [:])
            return try AidokuSource(folder: unpacked, manifest: manifest, defaults: defaults, userAgent: agent, session: session)
        }
        let listings = try await check.run { source in
            try JSONEncoder().encode(source.dynamicListings() ?? manifest.listings ?? [])
        }
        // Its home page's sections, for Latest and Popular when it has no such listings. A home page
        // that doesn't load now just leaves those to its search.
        let homeSections = try? await check.run { source in
            try source.home()?.filter { !$0.entries.isEmpty || $0.listing != nil }.compactMap(\.title)
        }
        check.stop()

        let packageName = Self.prefix + manifest.info.id
        let destination = sourceFolder(manifest.info.id)
        let old = lock.withLock { workers.removeValue(forKey: packageName) }
        old?.stop()
        let keptDefaults = try? Data(contentsOf: destination.appendingPathComponent("defaults.json"))
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for name in Self.packageFiles {
            let file = unpacked.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.copyItem(at: file, to: destination.appendingPathComponent(name))
            }
        }
        try keptDefaults?.write(to: destination.appendingPathComponent("defaults.json"))

        let record = Record(
            id: manifest.info.id,
            name: manifest.info.name,
            version: manifest.info.version,
            languages: manifest.info.languages ?? [],
            nsfw: (manifest.info.contentRating ?? 0) >= 1,
            baseURL: manifest.baseURL,
            repoURL: repoURL,
            iconURL: iconURL,
            listings: (try? JSONDecoder().decode([AidokuListing].self, from: listings)) ?? [],
            fromFile: fromFile ? true : nil,
            homeSections: homeSections
        )
        lock.withLock { records[packageName] = record }
        save()
        return installedExtension(record)
    }

    func uninstall(_ packageName: String) -> Bool {
        lock.lock()
        let record = records.removeValue(forKey: packageName)
        let worker = workers.removeValue(forKey: packageName)
        lock.unlock()
        worker?.stop()
        guard let record else { return false }
        try? FileManager.default.removeItem(at: sourceFolder(record.id))
        save()
        return true
    }

    private func installedExtension(_ record: Record) -> InstalledExtension {
        InstalledExtension(
            packageName: record.packageName,
            name: record.name,
            kind: .manga,
            versionName: String(record.version),
            versionCode: Int64(record.version),
            libVersion: 0,
            repoBaseUrl: record.repoURL,
            nsfw: record.nsfw,
            fromFile: record.fromFile
        )
    }

    func installed() -> [InstalledExtension] {
        lock.lock()
        let all = records.values.sorted { $0.name < $1.name }
        lock.unlock()
        return all.map(installedExtension)
    }

    func sources() -> [ExtensionSource] {
        lock.lock()
        let all = records.values.sorted { $0.name < $1.name }
        lock.unlock()
        return all.map { record in
            ExtensionSource(
                id: record.packageName,
                name: record.name,
                lang: record.lang,
                kind: .manga,
                packageName: record.packageName,
                supportsLatest: record.latestListing != nil || record.latestHomeSection != nil,
                baseUrl: record.baseURL,
                headers: record.baseURL.map { ["Referer": $0.hasSuffix("/") ? $0 : $0 + "/"] } ?? [:],
                novel: record.isNovel,
                searchOnly: false
            )
        }
    }

    // MARK: - Sources

    private func worker(for record: Record) -> AidokuWorker {
        let agent = userAgent
        let folder = sourceFolder(record.id)
        lock.lock()
        defer { lock.unlock() }
        if let worker = workers[record.packageName] { return worker }
        let worker = AidokuWorker(name: record.id) { [session = self.session] in
            let manifestData = try Data(contentsOf: folder.appendingPathComponent("source.json"))
            let manifest = try JSONDecoder().decode(AidokuSourceManifest.self, from: manifestData)
            let settings = AidokuSettings(data: try? Data(contentsOf: folder.appendingPathComponent("settings.json")))
            let defaults = AidokuDefaults(file: folder.appendingPathComponent("defaults.json"), fallback: settings.defaults)
            return try AidokuSource(folder: folder, manifest: manifest, defaults: defaults, userAgent: agent, session: session)
        }
        workers[record.packageName] = worker
        return worker
    }

    private func sourceCall(_ method: String, _ params: [String: String]) async throws -> Data {
        guard let record = self.record(params["source"]) else { throw Failure.notInstalled(params["source"] ?? "") }
        let folder = sourceFolder(record.id)
        let agent = userAgent
        do {
            return try await worker(for: record).run { source in
                source.host.userAgent = agent
                source.host.challenge = nil
                do {
                    let (data, empty) = try AidokuCalls.answer(method, params, source: source, record: record, folder: folder)
                    if empty, let challenge = source.host.challenge { throw Self.challenge(challenge) }
                    return data
                } catch let error as ExtensionRuntime.RuntimeError {
                    throw error
                } catch {
                    if let challenge = source.host.challenge { throw Self.challenge(challenge) }
                    throw error
                }
            }
        } catch is AidokuCalls.TextPages {
            markNovel(record.packageName)
            throw ExtensionRuntime.RuntimeError.host(
                message: String(localized: "This source's chapters are text. Kura now opens them in the novel reader: open the chapter again."),
                type: "AidokuException"
            )
        }
    }

    /// Remembers that a source's chapters are text, and has the app read it as a novel source.
    private func markNovel(_ packageName: String) {
        lock.withLock { records[packageName]?.novel = true }
        save()
        Task { @MainActor in await ExtensionStore.shared.refreshInstalled() }
    }

    private static func challenge(_ url: URL) -> ExtensionRuntime.RuntimeError {
        .cloudflare(url: url, message: String(localized: "The site asks for a browser check first."))
    }

    /// Images load here rather than in the source: the source only says where and with which headers.
    private func image(_ params: [String: String], address: String, cover: Bool = false) async throws -> ExtensionImage {
        let page: (url: String, context: [String: String]?) = cover ? (address, nil) : AidokuConvert.pageAddress(address)
        guard let record = self.record(params["source"]), let url = URL(string: page.url) else {
            throw ExtensionRuntime.RuntimeError.invalidResponse(page.url)
        }
        let agent = userAgent
        let request = try await worker(for: record).run { source in
            try? source.imageRequest(url: page.url, context: page.context)
        }
        var urlRequest = request ?? URLRequest(url: url)
        if urlRequest.value(forHTTPHeaderField: "User-Agent") == nil { urlRequest.setValue(agent, forHTTPHeaderField: "User-Agent") }
        if request == nil, let base = record.baseURL { urlRequest.setValue(base.hasSuffix("/") ? base : base + "/", forHTTPHeaderField: "Referer") }
        let (data, response) = try await session.data(for: urlRequest)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else {
            throw ExtensionRuntime.RuntimeError.host(message: String(localized: "The image didn't load (HTTP \(status))."), type: "IOException")
        }
        var image = data
        var contentType = response.mimeType
        if !cover {
            // Sources for sites that cut their pages up put them back together here.
            let sent = urlRequest
            var headers: [String: String] = [:]
            for (name, value) in (response as? HTTPURLResponse)?.allHeaderFields ?? [:] {
                if let name = name as? String, let value = value as? String { headers[name.lowercased()] = value }
            }
            let received = headers
            let context = page.context
            let processed = try await worker(for: record).run { source in
                try source.processedPage(data, status: status, headers: received, request: sent, context: context)
            }
            if let processed {
                image = processed
                contentType = "image/png"
            }
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aidoku-image-\(UUID().uuidString)")
        try image.write(to: file)
        return ExtensionImage(path: file.path, contentType: contentType, size: Int64(image.count))
    }
}

/// A thread that runs one source's calls, one at a time, loading the source on first use.
nonisolated final class AidokuWorker: @unchecked Sendable {
    private static let stackSize = 16 << 20

    private let lock = NSCondition()
    private var jobs: [() -> Void] = []
    private var stopped = false
    private var source: AidokuSource?
    private let load: @Sendable () throws -> AidokuSource

    init(name: String, load: @escaping @Sendable () throws -> AidokuSource) {
        self.load = load
        let thread = Thread { [self] in loop() }
        thread.name = "Aidoku-\(name)"
        thread.stackSize = Self.stackSize
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    /// Lets the thread end once its queued calls are done.
    func stop() {
        lock.lock()
        stopped = true
        lock.signal()
        lock.unlock()
    }

    func run<Answer: Sendable>(_ body: @escaping @Sendable (AidokuSource) throws -> Answer) async throws -> Answer {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            jobs.append { [self] in
                do {
                    let source = try self.source ?? load()
                    self.source = source
                    continuation.resume(returning: try body(source))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            lock.signal()
            lock.unlock()
        }
    }

    private func loop() {
        while true {
            lock.lock()
            while jobs.isEmpty && !stopped { lock.wait() }
            if jobs.isEmpty {
                lock.unlock()
                source = nil
                return
            }
            let job = jobs.removeFirst()
            lock.unlock()
            autoreleasepool { job() }
        }
    }
}
