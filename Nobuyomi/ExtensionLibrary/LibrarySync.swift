import CryptoKit
import Foundation
import Observation
import UIKit

/// What one device leaves for the others: its Library and progress, and the titles it removed.
nonisolated struct SyncFile: Codable, Sendable {
    var version = 1
    var date: Date
    var device: String
    var backup: ExtensionBackup
    /// Library title id → when it was removed on some device.
    var removed: [String: Date]
}

/// Where the sync file is kept.
nonisolated enum SyncPlace: String, CaseIterable, Sendable {
    case off
    /// A folder in Files, such as one in iCloud Drive, picked on each device.
    case folder
    /// A WebDAV server.
    case webDAV
}

/// Keeps the Library, read marks, history and bookmarks the same on several devices through one
/// file in a shared place. Each sync reads the other devices' file, merges it in, and writes the
/// result back. For a title changed on both devices since they last synced, this device's change
/// stays; titles removed on one device leave the others, unless they were changed there since.
@Observable
final class LibrarySync {
    static let shared = LibrarySync()
    nonisolated static let fileName = "Kura Sync.json"
    /// Removals older than this are forgotten.
    nonisolated static let removalMemory: TimeInterval = 90 * 24 * 3600

    private(set) var isSyncing = false
    private(set) var lastSync: Date?
    private(set) var lastError: String?

    var place: SyncPlace {
        didSet { defaults.set(place.rawValue, forKey: Keys.place) }
    }
    var syncsOnOpen: Bool {
        didSet { defaults.set(syncsOnOpen, forKey: Keys.onOpen) }
    }
    private(set) var folderName: String?
    var webDAVAddress: String {
        didSet { defaults.set(webDAVAddress, forKey: Keys.address) }
    }
    var webDAVUser: String {
        didSet { defaults.set(webDAVUser, forKey: Keys.user) }
    }

    private let defaults: UserDefaults
    private(set) var removed: [String: Date]

    private enum Keys {
        static let place = "kura.sync.place"
        static let onOpen = "kura.sync.onOpen"
        static let folder = "kura.sync.folderBookmark"
        static let folderName = "kura.sync.folderName"
        static let address = "kura.sync.webdavAddress"
        static let user = "kura.sync.webdavUser"
        static let last = "kura.sync.last"
        static let removed = "kura.sync.removed"
    }
    private static let keychainService = "Na.Shojoian.Nobu.sync.webdav"
    private static let baseFile = "sync-base.json"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        place = defaults.string(forKey: Keys.place).flatMap(SyncPlace.init(rawValue:)) ?? .off
        syncsOnOpen = defaults.object(forKey: Keys.onOpen) as? Bool ?? true
        folderName = defaults.string(forKey: Keys.folderName)
        webDAVAddress = defaults.string(forKey: Keys.address) ?? ""
        webDAVUser = defaults.string(forKey: Keys.user) ?? ""
        lastSync = defaults.object(forKey: Keys.last) as? Date
        removed = (defaults.dictionary(forKey: Keys.removed) as? [String: Date]) ?? [:]
    }

    // MARK: - Settings

    /// Keeps access to a folder the person picked in Files.
    func setFolder(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(bookmark, forKey: Keys.folder)
        folderName = url.lastPathComponent
        defaults.set(folderName, forKey: Keys.folderName)
    }

    var hasWebDAVPassword: Bool {
        SystemKeychainSecurityClient().copyTokenData(service: Self.keychainService, account: webDAVUser).1 != nil
    }

    /// Keeps the WebDAV password in the Keychain, never in settings.
    func setWebDAVPassword(_ password: String) {
        let client = SystemKeychainSecurityClient()
        let data = Data(password.utf8)
        _ = client.deleteTokenData(service: Self.keychainService, account: webDAVUser)
        if !password.isEmpty { _ = client.addTokenData(data, service: Self.keychainService, account: webDAVUser) }
    }

    var isReady: Bool {
        switch place {
        case .off: false
        case .folder: defaults.data(forKey: Keys.folder) != nil
        case .webDAV: URL(string: webDAVAddress)?.scheme?.hasPrefix("http") == true
        }
    }

    // MARK: - Removals

    func noteRemoved(_ id: String) {
        removed[id] = Date()
        defaults.set(removed, forKey: Keys.removed)
    }

    func noteAdded(_ id: String) {
        guard removed[id] != nil else { return }
        removed[id] = nil
        defaults.set(removed, forKey: Keys.removed)
    }

    // MARK: - Syncing

    func syncIfWanted() async {
        guard syncsOnOpen, isReady else { return }
        await sync()
    }

    func sync() async {
        guard !isSyncing, isReady, let target = target() else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            if let data = try await target.read() {
                try await merge(try Self.decode(data))
            }
            let file = SyncFile(
                date: Date(), device: UIDevice.current.name, backup: try await ExtensionBackups.make(),
                removed: Self.pruned(removed, now: Date())
            )
            try await target.write(try Self.encode(file))
            ExtensionDataFile.save(Self.fingerprints(ExtensionLibrary.shared.titles), to: Self.baseFile)
            lastSync = Date()
            defaults.set(lastSync, forKey: Keys.last)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func merge(_ remote: SyncFile) async throws {
        let library = ExtensionLibrary.shared
        let base = ExtensionDataFile.load([String: String].self, from: Self.baseFile) ?? [:]
        let local = Dictionary(library.titles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let plan = Self.plan(remote: remote, local: local, base: base, removedHere: removed)
        for id in plan.removals {
            guard let title = local[id] else { continue }
            library.remove(title.source, entryURL: title.entry.url, offersUndo: false)
        }
        for (id, date) in remote.removed where (removed[id] ?? .distantPast) < date { removed[id] = date }
        removed = Self.pruned(removed, now: Date())
        defaults.set(removed, forKey: Keys.removed)
        try await ExtensionBackups.mergeForSync(remote.backup) { plan.takes.contains($0.id) }
    }

    nonisolated struct Plan: Equatable {
        /// Remote titles to bring in or over the local copy.
        var takes: Set<String>
        /// Local titles another device removed.
        var removals: Set<String>
    }

    /// Decides, title by title, what this device takes from another device's file. A title this
    /// device changed since its last sync keeps its own copy.
    nonisolated static func plan(
        remote: SyncFile, local: [String: SavedTitle], base: [String: String], removedHere: [String: Date]
    ) -> Plan {
        func unchangedHere(_ title: SavedTitle) -> Bool { base[title.id] == fingerprint(title) }
        var takes = Set<String>()
        for title in remote.backup.titles {
            if let mine = local[title.id] {
                if unchangedHere(mine) { takes.insert(title.id) }
            } else if removedHere[title.id].map({ $0 < title.dateAdded }) ?? true {
                // New to this device, or added again after this device removed it.
                takes.insert(title.id)
            }
        }
        var removals = Set<String>()
        for (id, date) in remote.removed {
            guard let mine = local[id], mine.dateAdded < date, unchangedHere(mine) else { continue }
            removals.insert(id)
        }
        return Plan(takes: takes.subtracting(removals), removals: removals)
    }

    /// What the person chose about a title, without what refreshes change by themselves.
    nonisolated static func fingerprint(_ title: SavedTitle) -> String {
        struct Choices: Encodable {
            let categories: [String]?, notes: String?, pinned: Bool?, customCover: String?
            let edits: EntryEdits?, mergedInto: String?, downloadsNew: Bool?
        }
        let choices = Choices(
            categories: title.categories?.sorted(), notes: title.notes, pinned: title.pinned, customCover: title.customCover,
            edits: title.edits, mergedInto: title.mergedInto, downloadsNew: title.downloadsNew
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(choices)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func fingerprints(_ titles: [SavedTitle]) -> [String: String] {
        Dictionary(titles.map { ($0.id, fingerprint($0)) }, uniquingKeysWith: { first, _ in first })
    }

    nonisolated static func pruned(_ removed: [String: Date], now: Date) -> [String: Date] {
        removed.filter { now.timeIntervalSince($0.value) < removalMemory }
    }

    nonisolated static func encode(_ file: SyncFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(file)
    }

    nonisolated static func decode(_ data: Data) throws -> SyncFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SyncFile.self, from: data)
    }

    // MARK: - Places

    private func target() -> (any SyncTarget)? {
        switch place {
        case .off:
            return nil
        case .folder:
            guard let bookmark = defaults.data(forKey: Keys.folder) else { return nil }
            return FolderSyncTarget(bookmark: bookmark)
        case .webDAV:
            guard let folder = URL(string: webDAVAddress) else { return nil }
            let password = SystemKeychainSecurityClient().copyTokenData(service: Self.keychainService, account: webDAVUser).1
                .flatMap { String(data: $0, encoding: .utf8) }
            return WebDAVSyncTarget(folder: folder, user: webDAVUser, password: password)
        }
    }
}

nonisolated protocol SyncTarget: Sendable {
    /// The sync file's contents, or nil when no device has written one yet.
    func read() async throws -> Data?
    func write(_ data: Data) async throws
}

nonisolated enum SyncError: LocalizedError {
    case folderUnavailable
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .folderUnavailable: String(localized: "Kura can't open the sync folder anymore. Choose it again in Sync.")
        case .server(let code): String(localized: "The WebDAV server answered with an error (HTTP \(code)).")
        }
    }
}

/// The sync file in a folder the person picked in Files, such as one in iCloud Drive.
nonisolated struct FolderSyncTarget: SyncTarget {
    let bookmark: Data

    private func withFolder<T>(_ body: (URL) throws -> T) throws -> T {
        var stale = false
        guard let folder = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale),
              folder.startAccessingSecurityScopedResource() else { throw SyncError.folderUnavailable }
        defer { folder.stopAccessingSecurityScopedResource() }
        return try body(folder.appendingPathComponent(LibrarySync.fileName))
    }

    func read() async throws -> Data? {
        try withFolder { file in
            var result: Data?
            var failure: Error?
            var coordination: NSError?
            NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &coordination) { url in
                do {
                    result = FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
                } catch {
                    failure = error
                }
            }
            if let error = coordination ?? failure { throw error }
            return result
        }
    }

    func write(_ data: Data) async throws {
        try withFolder { file in
            var failure: Error?
            var coordination: NSError?
            NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordination) { url in
                do { try data.write(to: url, options: .atomic) } catch { failure = error }
            }
            if let error = coordination ?? failure { throw error }
        }
    }
}

/// The sync file in a folder on a WebDAV server.
nonisolated struct WebDAVSyncTarget: SyncTarget {
    let folder: URL
    let user: String
    let password: String?

    private var file: URL { folder.appendingPathComponent(LibrarySync.fileName) }

    private func request(_ method: String) -> URLRequest {
        var request = URLRequest(url: file)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if !user.isEmpty || password != nil {
            let token = Data("\(user):\(password ?? "")".utf8).base64EncodedString()
            request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    func read() async throws -> Data? {
        let (data, response) = try await URLSession.shared.data(for: request("GET"))
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { return nil }
        guard (200..<300).contains(code) else { throw SyncError.server(code) }
        return data
    }

    func write(_ data: Data) async throws {
        var request = request("PUT")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await URLSession.shared.upload(for: request, from: data)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw SyncError.server(code) }
    }
}
