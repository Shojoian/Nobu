import Foundation
import Observation

/// JSON files under Application Support/ExtensionData: the library, history and download index.
nonisolated enum ExtensionDataFile {
    static var directory: URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("ExtensionData", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}

/// A title saved to the Library from an extension source.
nonisolated struct SavedTitle: Codable, Sendable, Identifiable, Hashable {
    var id: String { ExtensionLibrary.key(source, entry.url) }
    var source: ExtensionSource
    var entry: ExtensionEntry
    var dateAdded: Date
    var lastOpened: Date?
    /// Chapters or episodes not read yet, as of the last refresh.
    var unreadCount: Int?
    var itemCount: Int?
    var lastChecked: Date?
}

/// The Library: titles saved with the heart on their page.
@Observable
final class ExtensionLibrary {
    static let shared = ExtensionLibrary()

    private(set) var titles: [SavedTitle]
    private(set) var isRefreshing = false
    private(set) var refreshedCount = 0

    private static let file = "library.json"

    private init() {
        titles = ExtensionDataFile.load([SavedTitle].self, from: Self.file) ?? []
    }

    nonisolated static func key(_ source: ExtensionSource, _ url: String) -> String { source.id + "|" + url }

    func contains(_ source: ExtensionSource, _ entry: ExtensionEntry) -> Bool {
        titles.contains { $0.id == Self.key(source, entry.url) }
    }

    func toggle(_ source: ExtensionSource, _ entry: ExtensionEntry) {
        if contains(source, entry) {
            remove(source, entryURL: entry.url)
        } else {
            titles.insert(SavedTitle(source: source, entry: entry, dateAdded: Date()), at: 0)
            save()
        }
    }

    func remove(_ source: ExtensionSource, entryURL: String) {
        titles.removeAll { $0.id == Self.key(source, entryURL) }
        save()
    }

    /// Keeps the saved copy's title, cover and description current when the page loads them.
    func update(_ source: ExtensionSource, entry: ExtensionEntry, items: [ExtensionItem]? = nil, unread: Int? = nil) {
        guard let index = titles.firstIndex(where: { $0.id == Self.key(source, entry.url) }) else { return }
        titles[index].entry = entry
        if let items { titles[index].itemCount = items.count }
        if let unread { titles[index].unreadCount = unread }
        save()
    }

    func markOpened(_ source: ExtensionSource, entryURL: String) {
        guard let index = titles.firstIndex(where: { $0.id == Self.key(source, entryURL) }) else { return }
        titles[index].lastOpened = Date()
        save()
    }

    /// Checks every saved title for chapters or episodes, one at a time, and counts the unread ones.
    func refresh(isRead: (SavedTitle, ExtensionItem) -> Bool) async {
        guard !isRefreshing else { return }
        let store = ExtensionStore.shared
        await store.bootstrap()
        guard store.status == .ready else { return }
        isRefreshing = true
        refreshedCount = 0
        defer { isRefreshing = false }
        for title in titles {
            if Task.isCancelled { break }
            let source = store.sources.first { $0.id == title.source.id } ?? title.source
            if let items = try? await store.items(source, entry: title.entry),
               let index = titles.firstIndex(where: { $0.id == title.id }) {
                titles[index].itemCount = items.count
                titles[index].unreadCount = items.filter { !isRead(title, $0) }.count
                titles[index].lastChecked = Date()
            }
            refreshedCount += 1
        }
        save()
    }

    private func save() {
        ExtensionDataFile.save(titles, to: Self.file)
    }
}

/// The last chapter or episode opened of a title.
nonisolated struct HistoryRecord: Codable, Sendable, Identifiable, Hashable {
    var id: String { ExtensionLibrary.key(source, entry.url) }
    var source: ExtensionSource
    var entry: ExtensionEntry
    var item: ExtensionItem
    var date: Date
}

/// History: what was read or watched last, one row per title, newest first.
@Observable
final class ExtensionHistory {
    static let shared = ExtensionHistory()

    private(set) var records: [HistoryRecord]

    private static let file = "history.json"
    private static let limit = 500

    private init() {
        records = ExtensionDataFile.load([HistoryRecord].self, from: Self.file) ?? []
    }

    func record(_ source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem) {
        let record = HistoryRecord(source: source, entry: entry, item: item, date: Date())
        records.removeAll { $0.id == record.id }
        records.insert(record, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
        save()
    }

    func remove(_ record: HistoryRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    func clear() {
        records = []
        save()
    }

    private func save() {
        ExtensionDataFile.save(records, to: Self.file)
    }
}
