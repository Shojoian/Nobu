import CryptoKit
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

    /// One queue for every background write, so writes of a file land in the order they were asked for.
    private static let writes = DispatchQueue(label: "Na.Shojoian.Nobu.extension-data", qos: .utility)

    /// Encodes and writes off the main thread. A large Library takes a while to encode.
    static func saveInBackground<T: Encodable & Sendable>(_ value: T, to name: String) {
        writes.async { save(value, to: name) }
    }

    /// Returns once the background writes asked for so far are on disk.
    static func waitForWrites() {
        writes.sync {}
    }

    /// A short, file-safe name for a key.
    static func hash(_ key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

/// Writes a JSON file a moment after the last change, in the background, so a run of changes (a Library
/// check goes through every title) is one write instead of one each.
@MainActor
final class DebouncedDataFile<Value: Encodable & Sendable> {
    private let name: String
    private let delay: Duration
    private var latest: Value?
    private var pending: Task<Void, Never>?

    init(_ name: String, delay: Duration = .milliseconds(400)) {
        self.name = name
        self.delay = delay
    }

    var hasPendingWrite: Bool { latest != nil }

    func save(_ value: Value) {
        latest = value
        guard pending == nil else { return }
        pending = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes the last value now, as when the app goes to the background.
    func flush() {
        pending?.cancel()
        pending = nil
        guard let value = latest else { return }
        latest = nil
        ExtensionDataFile.saveInBackground(value, to: name)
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
    /// Ids of the categories it is in; none is the default category.
    var categories: [String]?
    /// When a new chapter or episode was last found.
    var lastUpdated: Date?
    /// Downloads new chapters by itself: nil follows the setting.
    var downloadsNew: Bool?
    /// The file of a cover the person chose, under ExtensionData/covers.
    var customCover: String?
    /// What the person wrote about it.
    var notes: String?
    /// Comes before the others.
    var pinned: Bool?
    /// Details the person changed: title, author, description, tags or status.
    var edits: EntryEdits?
    /// The id of the title this one is merged into: the same story from another source, shown in the
    /// Library as that title's card.
    var mergedInto: String?

    var isCompleted: Bool { [2, 4, 5].contains(entry.status) }
    var isStarted: Bool { (itemCount ?? 0) > 0 && (unreadCount ?? 0) < (itemCount ?? 0) }
}

/// A named group of Library titles.
nonisolated struct ExtensionCategory: Codable, Sendable, Identifiable, Hashable {
    let id: String
    var name: String
    /// Kept out of the Library's category row, and its titles out of the list of all titles.
    var hidden: Bool?

    var isHidden: Bool { hidden == true }
}

/// The Library: titles saved with the heart on their page.
@Observable
final class ExtensionLibrary {
    static let shared = ExtensionLibrary()

    private(set) var titles: [SavedTitle] {
        didSet {
            positions = nil
            let covers = Self.customCovers(in: titles)
            if covers != customCovers { customCovers = covers }
        }
    }
    /// Chosen cover files by Library key. Covers read this, not `titles`, so a cover redraws only when its
    /// own file changes and not each time any title is counted.
    private(set) var customCovers: [String: String] = [:]
    /// Where each title is in `titles`, by key; built when first needed after a change.
    @ObservationIgnored private var positions: [String: Int]?
    private let writer: DebouncedDataFile<[SavedTitle]>
    private(set) var categories: [ExtensionCategory]
    private(set) var isRefreshing = false
    private(set) var refreshedCount = 0
    private(set) var refreshTotal = 0
    /// Titles that couldn't be checked in the last refresh, and why.
    private(set) var refreshFailures: [RefreshFailure] = []
    private var refreshQueue: [SavedTitle] = []
    /// Titles checked side by side. The extension host takes three calls at once; one stays free.
    private static let parallelChecks = 2

    nonisolated struct RefreshFailure: Identifiable, Hashable, Sendable {
        var id: String { title.id }
        let title: SavedTitle
        let message: String
    }
    private var repairedThisSession = false

    private static let file = "library.json"
    private static let categoriesFile = "categories.json"

    private init() {
        let saved = ExtensionDataFile.load([SavedTitle].self, from: Self.file) ?? []
        titles = saved
        categories = ExtensionDataFile.load([ExtensionCategory].self, from: Self.categoriesFile) ?? []
        customCovers = Self.customCovers(in: saved)
        writer = DebouncedDataFile(Self.file)
        ExtensionCovers.keep(titles.compactMap { title in title.entry.thumbnailUrl.map { (title.source.id, $0) } })
    }

    nonisolated static func key(_ source: ExtensionSource, _ url: String) -> String { source.id + "|" + url }

    func title(_ source: ExtensionSource, _ entryURL: String) -> SavedTitle? {
        let all = titles
        guard let index = position(of: Self.key(source, entryURL)), all.indices.contains(index) else { return nil }
        return all[index]
    }

    /// The first title with this key, found through `positions` rather than by going through them all.
    private func position(of id: String) -> Int? {
        if let positions { return positions[id] }
        var built: [String: Int] = [:]
        built.reserveCapacity(titles.count)
        for (index, title) in titles.enumerated() where built[title.id] == nil { built[title.id] = index }
        positions = built
        return built[id]
    }

    nonisolated static func customCovers(in titles: [SavedTitle]) -> [String: String] {
        var covers: [String: String] = [:]
        for title in titles {
            if let cover = title.customCover { covers[title.id] = cover }
        }
        return covers
    }

    func contains(_ source: ExtensionSource, _ entry: ExtensionEntry) -> Bool {
        title(source, entry.url) != nil
    }

    func toggle(_ source: ExtensionSource, _ entry: ExtensionEntry) {
        if contains(source, entry) {
            remove(source, entryURL: entry.url)
        } else {
            add(source, entry)
        }
    }

    func add(_ source: ExtensionSource, _ entry: ExtensionEntry, categories: [String] = []) {
        guard !contains(source, entry) else { return }
        var title = SavedTitle(source: source, entry: entry, dateAdded: Date())
        if !categories.isEmpty { title.categories = categories }
        if let items = ExtensionItemCache.load(source, entryURL: entry.url) {
            title.itemCount = items.count
            title.unreadCount = Self.unread(items, source, entry.url)
        }
        titles.insert(title, at: 0)
        LibrarySync.shared.noteAdded(title.id)
        if let cover = entry.thumbnailUrl { ExtensionCovers.keep([(source.id, cover)]) }
        save()
        if entry.thumbnailUrl?.isEmpty ?? true { Task { await repair(title) } }
    }

    /// Titles just removed from the Library, which Undo puts back. Removals close together (as when
    /// several are selected) go together.
    private(set) var recentlyRemoved: RemovedTitles?

    nonisolated struct RemovedTitles: Identifiable, Sendable {
        let id = UUID()
        let titles: [SavedTitle]
        let date: Date
    }

    /// Puts the titles removed last back, with their categories, notes and progress.
    func undoRemoval() {
        guard let removed = recentlyRemoved else { return }
        recentlyRemoved = nil
        for title in removed.titles { restore(title) }
    }

    func dismissUndo() { recentlyRemoved = nil }

    // MARK: - Merging

    /// Puts the titles with these ids together as one Library card, `mainID`'s. Titles already merged
    /// into one of them follow it.
    func merge(_ ids: [String], into mainID: String) {
        let joining = Set(ids).subtracting([mainID])
        guard index(id: mainID) != nil, !joining.isEmpty else { return }
        for index in titles.indices {
            let id = titles[index].id
            if id == mainID {
                titles[index].mergedInto = nil
            } else if joining.contains(id) || titles[index].mergedInto.map(joining.contains) == true {
                titles[index].mergedInto = mainID
            }
        }
        save()
    }

    /// Takes a title out of its merge. Unmerging the main title takes the whole merge apart.
    func unmerge(_ id: String) {
        for index in titles.indices where titles[index].id == id || titles[index].mergedInto == id {
            titles[index].mergedInto = nil
        }
        save()
    }

    /// The other titles in the same merge as `title`: its main title first, then the rest.
    func mergeGroup(of title: SavedTitle) -> [SavedTitle] {
        Self.group(of: title, in: titles)
    }

    nonisolated static func group(of title: SavedTitle, in titles: [SavedTitle]) -> [SavedTitle] {
        let mainID = title.mergedInto.flatMap { id in titles.contains { $0.id == id } ? id : nil } ?? title.id
        let main = titles.first { $0.id == mainID }
        let members = titles.filter { $0.mergedInto == mainID && $0.id != title.id }
        return ([main].compactMap { $0 } + members).filter { $0.id != title.id }
    }

    /// The Library's cards: merged titles leave theirs to their main title, which counts their
    /// unread chapters with its own.
    nonisolated static func cards(_ titles: [SavedTitle]) -> [SavedTitle] {
        let ids = Set(titles.map(\.id))
        var unread: [String: Int] = [:]
        for title in titles {
            guard let main = title.mergedInto, ids.contains(main) else { continue }
            unread[main, default: 0] += title.unreadCount ?? 0
        }
        return titles.compactMap { title in
            if let main = title.mergedInto, ids.contains(main) { return nil }
            guard let extra = unread[title.id] else { return title }
            var card = title
            card.unreadCount = (title.unreadCount ?? 0) + extra
            return card
        }
    }

    private func index(id: String) -> Int? { position(of: id) }

    /// Removes a title. `offersUndo` is false where the title lives on elsewhere, as after a move.
    func remove(_ source: ExtensionSource, entryURL: String, offersUndo: Bool = true) {
        if offersUndo, let removed = title(source, entryURL) {
            let earlier = recentlyRemoved.flatMap { Date().timeIntervalSince($0.date) < 2 ? $0.titles : nil } ?? []
            recentlyRemoved = RemovedTitles(titles: earlier + [removed], date: Date())
        }
        let removedID = Self.key(source, entryURL)
        if titles.contains(where: { $0.id == removedID }) { LibrarySync.shared.noteRemoved(removedID) }
        titles.removeAll { $0.id == removedID }
        // Titles merged into it get their own cards back.
        for index in titles.indices where titles[index].mergedInto == removedID { titles[index].mergedInto = nil }
        ExtensionUpdates.shared.remove(source, entryURL: entryURL)
        save()
    }

    /// A saved title with the same name from another source, or from another address of this one.
    func duplicate(of name: String, source: ExtensionSource) -> SavedTitle? {
        let wanted = ExtensionAvailabilityModel.normalized(name)
        guard !wanted.isEmpty else { return nil }
        return titles.first { $0.source.kind == source.kind && ExtensionAvailabilityModel.normalized($0.entry.title) == wanted }
    }

    func setNotes(_ notes: String, _ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        titles[index].notes = trimmed.isEmpty ? nil : trimmed
        save()
    }

    /// Saves the person's changes to a title's details, or with nil goes back to the source's. Going
    /// back shows the source's details the next time the title's page loads them.
    func setEdits(_ edits: EntryEdits?, _ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        let kept = edits?.isEmpty == false ? edits : nil
        titles[index].edits = kept
        titles[index].entry = titles[index].entry.applying(kept)
        save()
    }

    func isPinned(_ source: ExtensionSource, _ entryURL: String) -> Bool {
        title(source, entryURL)?.pinned == true
    }

    func setPinned(_ pinned: Bool, _ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        titles[index].pinned = pinned ? true : nil
        save()
    }

    /// Restores one title as it was (a backup, a migration).
    func restore(_ title: SavedTitle) {
        LibrarySync.shared.noteAdded(title.id)
        if let index = titles.firstIndex(where: { $0.id == title.id }) {
            var merged = title
            merged.entry = title.entry.filled(with: titles[index].entry).applying(merged.edits)
            titles[index] = merged
        } else {
            titles.append(title)
        }
        if let cover = title.entry.thumbnailUrl { ExtensionCovers.keep([(title.source.id, cover)]) }
        save()
    }

    /// Keeps the saved copy's title, cover and description current when the page loads them. What
    /// the source leaves out (often the cover) stays as it was.
    func update(_ source: ExtensionSource, entry: ExtensionEntry) {
        guard let index = index(source.id, entry.url) else { return }
        titles[index].entry = titles[index].entry.filled(with: entry).applying(titles[index].edits)
        titles[index].source = source
        if let cover = titles[index].entry.thumbnailUrl { ExtensionCovers.keep([(source.id, cover)]) }
        save()
    }

    func markOpened(_ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        titles[index].lastOpened = Date()
        save()
    }

    private func index(_ sourceID: String, _ entryURL: String) -> Int? {
        position(of: sourceID + "|" + entryURL)
    }

    // MARK: - Chapters and episodes

    /// Keeps a title's list for offline use and counts it. New chapters of a saved title go to
    /// Updates, and are downloaded if the person asked for that.
    func itemsLoaded(_ source: ExtensionSource, entry: ExtensionEntry, items: [ExtensionItem]) {
        guard !items.isEmpty else { return }
        let before = ExtensionItemCache.load(source, entryURL: entry.url)
        ExtensionItemCache.save(items, source, entryURL: entry.url)
        guard let index = index(source.id, entry.url) else { return }
        // Changed as one copy and put back once, so the Library redraws once.
        var title = titles[index]
        title.itemCount = items.count
        title.unreadCount = Self.unread(items, source, entry.url)
        title.lastChecked = Date()
        var newDownloads: [ExtensionItem] = []
        var added: [ExtensionItem] = []
        if let before, !before.isEmpty {
            let known = Set(before.map(\.url))
            let filter = ItemFilter.load(source: source, entryURL: entry.url)
            let found = items.filter { !known.contains($0.url) && filter.admitsGroup($0) }
            // A source that changed all its addresses isn't a page of new chapters.
            if !found.isEmpty, found.count < items.count || found.count <= 3 {
                title.lastUpdated = Date()
                added = found
                if title.downloadsNew ?? DownloadPreferences.shared.downloadsNew {
                    newDownloads = found.filter { !ExtensionReadState.isRead(source, entry.url, $0) }
                }
            }
        }
        titles[index] = title
        if !added.isEmpty { ExtensionUpdates.shared.add(title, items: added) }
        if !newDownloads.isEmpty {
            ExtensionDownloads.shared.enqueue(
                source, entry: title.entry,
                items: ItemOrder(field: .number, descending: false).sorted(newDownloads)
            )
        }
        save()
    }

    func recountUnread(_ source: ExtensionSource, entryURL: String) {
        recountUnread(sourceID: source.id, entryURL: entryURL)
    }

    func recountUnread(sourceID: String, entryURL: String) {
        guard let index = index(sourceID, entryURL) else { return }
        let source = titles[index].source
        guard let items = ExtensionItemCache.load(source, entryURL: entryURL) else { return }
        titles[index].unreadCount = Self.unread(items, source, entryURL)
        save()
    }

    /// Unread chapters, without those from groups the person hid.
    private static func unread(_ items: [ExtensionItem], _ source: ExtensionSource, _ entryURL: String) -> Int {
        let filter = ItemFilter.load(source: source, entryURL: entryURL)
        return items.filter { filter.admitsGroup($0) && !ExtensionReadState.isRead(source, entryURL, $0) }.count
    }

    // MARK: - Checking for new chapters

    /// Checks saved titles for new chapters and episodes, one at a time, least recently checked first
    /// when there is a time budget. Returns the titles that got new ones, with how many.
    @discardableResult
    func refresh(budget: TimeInterval? = nil, only category: String? = nil) async -> [(SavedTitle, Int)] {
        guard !isRefreshing else { return [] }
        let store = ExtensionStore.shared
        await store.bootstrap()
        guard store.status == .ready else { return [] }
        isRefreshing = true
        refreshedCount = 0
        refreshFailures = []
        defer {
            isRefreshing = false
            refreshQueue = []
        }

        let rules = LibraryUpdateRules.shared
        let skipsCompleted = ExtensionServices.settings?.skipCompleted ?? false
        var queue = titles.filter { !(skipsCompleted && $0.isCompleted) }
        if let category {
            // Asked for this category: its own rules don't matter.
            queue = queue.filter { $0.categories?.contains(category) == true }
        } else {
            queue = queue.filter { rules.admits($0) }
        }
        if budget != nil { queue.sort { ($0.lastChecked ?? .distantPast) < ($1.lastChecked ?? .distantPast) } }
        refreshTotal = queue.count
        refreshQueue = queue
        let deadline = budget.map { Date().addingTimeInterval($0) }
        let updated = await withTaskGroup(of: [(SavedTitle, Int)].self) { group in
            for _ in 0..<Self.parallelChecks {
                group.addTask { await self.checkQueue(until: deadline) }
            }
            var found: [(SavedTitle, Int)] = []
            for await part in group { found += part }
            return found
        }
        UserDefaults.standard.set(Date(), forKey: Self.lastRefreshKey)
        // A check can run while Kura is in the background, which may end soon after it.
        flushSaves()
        return updated
    }

    /// Checks titles from the queue until it is empty or time is up.
    private func checkQueue(until deadline: Date?) async -> [(SavedTitle, Int)] {
        let store = ExtensionStore.shared
        var updated: [(SavedTitle, Int)] = []
        while !refreshQueue.isEmpty, !Task.isCancelled {
            if let deadline, Date() > deadline { break }
            let title = refreshQueue.removeFirst()
            let source = store.sources.first { $0.id == title.source.id } ?? title.source
            do {
                let items = try await CloudflarePrompt.$isQuiet.withValue(true) {
                    try await store.items(source, entry: title.entry)
                }
                let before = ExtensionUpdates.shared.count(of: title)
                itemsLoaded(source, entry: title.entry, items: items)
                let found = ExtensionUpdates.shared.count(of: title) - before
                if found > 0, let current = self.title(source, title.entry.url) { updated.append((current, found)) }
            } catch is CancellationError {
                break
            } catch {
                refreshFailures.append(RefreshFailure(title: title, message: error.localizedDescription))
            }
            refreshedCount += 1
        }
        return updated
    }

    private static let lastRefreshKey = "nobu_library_last_refresh"

    /// Checks by itself when the app opens, if the person turned checks on and one is due.
    func refreshIfDue() async {
        guard let settings = ExtensionServices.settings, settings.backgroundUpdatesEnabled, !titles.isEmpty,
              ExtensionServices.allowsAutomaticChecks else { return }
        let last = UserDefaults.standard.object(forKey: Self.lastRefreshKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > TimeInterval(settings.updateInterval.rawValue * 3_600) else { return }
        await refresh()
    }

    // MARK: - Covers

    /// Finds covers for saved titles that have none, once per launch.
    func repairMissingCovers() async {
        guard !repairedThisSession else { return }
        let broken = titles.filter { $0.entry.thumbnailUrl?.isEmpty ?? true }
        guard !broken.isEmpty else { return }
        await ExtensionStore.shared.bootstrap()
        guard ExtensionStore.shared.status == .ready else { return }
        repairedThisSession = true
        for title in broken {
            if Task.isCancelled { return }
            await repair(title)
        }
    }

    /// Asks the source for the title's details, then looks for it in the source's search, which nearly
    /// always lists covers.
    private func repair(_ title: SavedTitle) async {
        let store = ExtensionStore.shared
        let source = store.sources.first { $0.id == title.source.id } ?? title.source
        let details = try? await CloudflarePrompt.$isQuiet.withValue(true) {
            try await store.details(source, entry: title.entry)
        }
        if let details {
            update(source, entry: details)
            if !(details.thumbnailUrl?.isEmpty ?? true) { return }
        }
        let name = title.entry.title
        guard !name.isEmpty, let page = try? await store.browse(source, mode: .search, query: name, page: 1) else { return }
        let match = page.entries.first { $0.url == title.entry.url }
            ?? page.entries.first { ExtensionAvailabilityModel.similarity($0.title, [name]) == 1 }
        guard let cover = match?.thumbnailUrl, !cover.isEmpty, let index = index(source.id, title.entry.url) else { return }
        titles[index].entry = titles[index].entry.withCover(cover)
        ExtensionCovers.keep([(source.id, cover)])
        save()
    }

    func setCustomCover(_ data: Data?, _ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        if let old = titles[index].customCover { ExtensionCovers.deleteCustom(old) }
        titles[index].customCover = data.flatMap { ExtensionCovers.saveCustom($0) }
        save()
    }

    // MARK: - Categories

    func addCategory(_ name: String) -> ExtensionCategory? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let existing = categories.first(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            return existing
        }
        let category = ExtensionCategory(id: UUID().uuidString, name: trimmed)
        categories.append(category)
        saveCategories()
        return category
    }

    func renameCategory(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = categories.firstIndex(where: { $0.id == id }) else { return }
        categories[index].name = trimmed
        saveCategories()
    }

    func setCategory(_ id: String, hidden: Bool) {
        guard let index = categories.firstIndex(where: { $0.id == id }) else { return }
        categories[index].hidden = hidden ? true : nil
        saveCategories()
    }

    /// Whether a title is only in hidden categories, so the Library leaves it out of all titles.
    func isHidden(_ title: SavedTitle) -> Bool {
        Self.isHidden(title, hiddenIDs: Set(categories.filter(\.isHidden).map(\.id)))
    }

    nonisolated static func isHidden(_ title: SavedTitle, hiddenIDs: Set<String>) -> Bool {
        guard let ids = title.categories, !ids.isEmpty, !hiddenIDs.isEmpty else { return false }
        return ids.allSatisfy { hiddenIDs.contains($0) }
    }

    func deleteCategory(_ id: String) {
        categories.removeAll { $0.id == id }
        for index in titles.indices { titles[index].categories?.removeAll { $0 == id } }
        saveCategories()
        save()
    }

    func moveCategories(_ offsets: IndexSet, to destination: Int) {
        var moved = categories
        let items = offsets.map { moved[$0] }
        let before = offsets.filter { $0 < destination }.count
        for offset in offsets.sorted(by: >) { moved.remove(at: offset) }
        moved.insert(contentsOf: items, at: destination - before)
        categories = moved
        saveCategories()
    }

    func restoreCategories(_ list: [ExtensionCategory]) {
        for category in list where !categories.contains(where: { $0.id == category.id }) {
            categories.append(category)
        }
        saveCategories()
    }

    func setCategories(_ ids: Set<String>, for titleIDs: Set<String>) {
        for index in titles.indices where titleIDs.contains(titles[index].id) {
            titles[index].categories = categories.map(\.id).filter { ids.contains($0) }
        }
        save()
    }

    func setDownloadsNew(_ value: Bool?, _ source: ExtensionSource, entryURL: String) {
        guard let index = index(source.id, entryURL) else { return }
        titles[index].downloadsNew = value
        save()
    }

    // MARK: - Saving

    private func save() {
        writer.save(titles)
    }

    /// Writes the Library now if a change is waiting, as when Kura goes to the background.
    func flushSaves() {
        writer.flush()
    }

    private func saveCategories() {
        ExtensionDataFile.save(categories, to: Self.categoriesFile)
    }

    /// Forgets everything, before a backup replaces it.
    func removeAll() {
        titles = []
        categories = []
        save()
        saveCategories()
    }
}

extension ExtensionEntry {
    /// This entry with what `details` adds. Sources often return only what changed: what they leave
    /// empty (the cover, the author) stays as it was, as in Mihon.
    nonisolated func filled(with details: ExtensionEntry) -> ExtensionEntry {
        func pick(_ new: String?, _ old: String?) -> String? {
            guard let new, !new.isEmpty else { return old }
            return new
        }
        return ExtensionEntry(
            url: url,
            title: details.title.isEmpty ? title : details.title,
            thumbnailUrl: pick(details.thumbnailUrl, thumbnailUrl),
            author: pick(details.author, author),
            artist: pick(details.artist, artist),
            description: pick(details.description, description),
            genres: details.genres.isEmpty ? genres : details.genres,
            status: details.status == 0 ? status : details.status,
            initialized: initialized || details.initialized,
            memo: details.memo ?? memo,
            hasSeasons: details.hasSeasons ?? hasSeasons,
            seasonNumber: details.seasonNumber ?? seasonNumber
        )
    }

    nonisolated func withCover(_ cover: String) -> ExtensionEntry {
        ExtensionEntry(
            url: url, title: title, thumbnailUrl: cover, author: author, artist: artist, description: description,
            genres: genres, status: status, initialized: initialized, memo: memo,
            hasSeasons: hasSeasons, seasonNumber: seasonNumber
        )
    }
}

// MARK: - Chapter lists

/// Each title's last chapter or episode list, so a saved title opens at once and offline.
nonisolated enum ExtensionItemCache {
    private static func name(_ source: ExtensionSource, _ entryURL: String) -> String {
        "items/" + ExtensionDataFile.hash(ExtensionLibrary.key(source, entryURL)) + ".json"
    }

    static func load(_ source: ExtensionSource, entryURL: String) -> [ExtensionItem]? {
        ExtensionDataFile.load([ExtensionItem].self, from: name(source, entryURL))
    }

    static func save(_ items: [ExtensionItem], _ source: ExtensionSource, entryURL: String) {
        let folder = ExtensionDataFile.directory.appendingPathComponent("items", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        ExtensionDataFile.save(items, to: name(source, entryURL))
    }

    /// Deletes lists of titles that aren't saved and weren't opened for a month.
    static func prune(keeping titles: [SavedTitle]) {
        let folder = ExtensionDataFile.directory.appendingPathComponent("items", isDirectory: true)
        let kept = Set(titles.map { ExtensionDataFile.hash($0.id) + ".json" })
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        for file in files where !kept.contains(file.lastPathComponent) {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            if Date().timeIntervalSince(modified) > 30 * 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }
}

// MARK: - Updates

/// A chapter or episode found after its title was saved.
nonisolated struct UpdateRecord: Codable, Sendable, Identifiable, Hashable {
    var id: String { ExtensionLibrary.key(source, entry.url) + "|" + item.url }
    var source: ExtensionSource
    var entry: ExtensionEntry
    var item: ExtensionItem
    var date: Date
}

/// Updates: new chapters and episodes of saved titles, newest first.
@Observable
final class ExtensionUpdates {
    static let shared = ExtensionUpdates()

    private(set) var records: [UpdateRecord]
    /// When Updates was last looked at; later records are new.
    private(set) var lastSeen: Date

    private static let file = "updates.json"
    private static let seenKey = "nobu_updates_last_seen"
    private static let limit = 600

    private init() {
        records = ExtensionDataFile.load([UpdateRecord].self, from: Self.file) ?? []
        lastSeen = UserDefaults.standard.object(forKey: Self.seenKey) as? Date ?? .distantPast
    }

    var newCount: Int { records.filter { $0.date > lastSeen }.count }

    func count(of title: SavedTitle) -> Int {
        records.filter { $0.source.id == title.source.id && $0.entry.url == title.entry.url }.count
    }

    func add(_ title: SavedTitle, items: [ExtensionItem]) {
        let now = Date()
        let known = Set(records.map(\.id))
        let added = items
            .map { UpdateRecord(source: title.source, entry: title.entry, item: $0, date: now) }
            .filter { !known.contains($0.id) }
        records.insert(contentsOf: added, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
        save()
    }

    func remove(_ source: ExtensionSource, entryURL: String) {
        records.removeAll { $0.source.id == source.id && $0.entry.url == entryURL }
        save()
    }

    func clear() {
        records = []
        save()
    }

    func restore(_ list: [UpdateRecord]) {
        let known = Set(records.map(\.id))
        records = (records + list.filter { !known.contains($0.id) }).sorted { $0.date > $1.date }
        save()
    }

    func markSeen() {
        lastSeen = Date()
        UserDefaults.standard.set(lastSeen, forKey: Self.seenKey)
    }

    private func save() {
        ExtensionDataFile.save(records, to: Self.file)
    }
}

// MARK: - Bookmarks

/// Bookmarked chapters and episodes, by title.
@Observable
final class ExtensionBookmarks {
    static let shared = ExtensionBookmarks()

    /// Chapter or episode addresses, by library key.
    private(set) var marks: [String: Set<String>]

    private static let file = "bookmarks.json"

    private init() {
        marks = ExtensionDataFile.load([String: Set<String>].self, from: Self.file) ?? [:]
    }

    func contains(_ source: ExtensionSource, _ entryURL: String, _ item: ExtensionItem) -> Bool {
        marks[ExtensionLibrary.key(source, entryURL)]?.contains(item.url) == true
    }

    func count(_ title: SavedTitle) -> Int { marks[title.id]?.count ?? 0 }

    func set(_ bookmarked: Bool, _ source: ExtensionSource, _ entryURL: String, _ items: [ExtensionItem]) {
        let key = ExtensionLibrary.key(source, entryURL)
        var set = marks[key] ?? []
        for item in items {
            if bookmarked { set.insert(item.url) } else { set.remove(item.url) }
        }
        marks[key] = set.isEmpty ? nil : set
        save()
    }

    func restore(_ restored: [String: Set<String>]) {
        marks.merge(restored) { $0.union($1) }
        save()
    }

    private func save() {
        ExtensionDataFile.save(marks, to: Self.file)
    }
}

// MARK: - History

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

    /// Records an opened chapter or episode, unless Incognito Mode is on, for everything or for its extension.
    func record(_ source: ExtensionSource, entry: ExtensionEntry, item: ExtensionItem) {
        let everywhere = ExtensionServices.settings?.incognitoMode == true
        guard !ExtensionIncognito.shared.hides(source.packageName, everywhere: everywhere) else { return }
        insert(HistoryRecord(source: source, entry: entry, item: item, date: Date()))
    }

    /// The reader went on to another chapter of a title it has open.
    func continued(sourceID: String, entryURL: String, itemURL: String) {
        guard ExtensionServices.settings?.incognitoMode != true,
              let current = records.first(where: { $0.source.id == sourceID && $0.entry.url == entryURL }),
              !ExtensionIncognito.shared.contains(current.source.packageName),
              current.item.url != itemURL,
              let item = ExtensionItemCache.load(current.source, entryURL: entryURL)?.first(where: { $0.url == itemURL }) else { return }
        insert(HistoryRecord(source: current.source, entry: current.entry, item: item, date: Date()))
    }

    private func insert(_ record: HistoryRecord) {
        records.removeAll { $0.id == record.id }
        records.insert(record, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
        save()
    }

    func restore(_ list: [HistoryRecord]) {
        for record in list where !records.contains(where: { $0.id == record.id && $0.date >= record.date }) {
            records.removeAll { $0.id == record.id }
            records.append(record)
        }
        records.sort { $0.date > $1.date }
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
