import Foundation
import OSLog
import SourceKit

/// Everything a person has built up in Nobuyomi, in one JSON file: the Library and its categories,
/// History, Updates, bookmarks, read marks, tracker links, repositories and preferences. Downloads,
/// extensions and sign-ins aren't part of it.
nonisolated struct ExtensionBackup: Codable, Sendable {
    static let currentVersion = 1

    nonisolated struct TrackerLink: Codable, Sendable {
        let pluginId: String
        let mediaId: String
        let kind: MediaKind
        let provider: String
        let remoteId: String
    }

    nonisolated struct Extension: Codable, Sendable {
        let packageName: String
        let name: String
        let repoBaseUrl: String?
    }

    var version = Self.currentVersion
    var app = "Nobuyomi"
    var date = Date()
    var titles: [SavedTitle] = []
    var categories: [ExtensionCategory] = []
    var history: [HistoryRecord] = []
    var updates: [UpdateRecord] = []
    var bookmarks: [String: Set<String>] = [:]
    var progress: [ExportedReadProgress] = []
    var trackerLinks: [TrackerLink] = []
    var repositories: [String] = []
    /// Installed extensions, to say which are missing after a restore.
    var extensions: [Extension] = []
    /// The app's simple preferences (text, numbers, switches, lists).
    var preferences: [String: PreferenceValue] = [:]
    /// Time read and watched, by day.
    var readingTime: [ReadingClock.Day]?

    nonisolated enum PreferenceValue: Codable, Sendable {
        case bool(Bool)
        case number(Double)
        case text(String)
        case list([String])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Double.self) {
                self = .number(value)
            } else if let value = try? container.decode(String.self) {
                self = .text(value)
            } else {
                self = .list(try container.decode([String].self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .bool(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .text(let value): try container.encode(value)
            case .list(let value): try container.encode(value)
            }
        }
    }
}

/// What a restore did.
nonisolated struct BackupRestoreSummary: Sendable, Identifiable {
    let id = UUID()
    var titles = 0
    var categories = 0
    var history = 0
    var trackerLinks = 0
    /// Extensions (or sources) the restored titles need that aren't installed.
    var missing: [String] = []
    var notes: [String] = []
}

/// Makes, restores and keeps backups.
enum ExtensionBackups {
    enum BackupError: LocalizedError {
        case unreadable
        case newerVersion
        case notReady

        var errorDescription: String? {
            switch self {
            case .unreadable: String(localized: "This isn't a Kura backup, or the file is damaged.")
            case .newerVersion: String(localized: "This backup was made by a newer version of Kura.")
            case .notReady: String(localized: "The app is still starting. Try again in a moment.")
            }
        }
    }

    /// Preferences that belong to this device or this moment.
    private static let skippedPreferences: Set<String> = [
        "nobu_library_last_refresh", "nobu_updates_last_seen", "nobu_downloads_finished", "nobu_last_automatic_backup",
        "nobu_app_lock"
    ]

    // MARK: - Making

    static func make() async throws -> ExtensionBackup {
        guard let progress = ExtensionServices.progress else { throw BackupError.notReady }
        var backup = ExtensionBackup()
        backup.titles = ExtensionLibrary.shared.titles
        backup.categories = ExtensionLibrary.shared.categories
        backup.history = ExtensionHistory.shared.records
        backup.updates = ExtensionUpdates.shared.records
        backup.bookmarks = ExtensionBookmarks.shared.marks
        backup.progress = try await progress.export(pluginPrefix: ExtensionPluginID.prefix)
        backup.trackerLinks = (ExtensionServices.trackers?.links(pluginPrefix: ExtensionPluginID.prefix) ?? [:])
            .flatMap { media, links in
                links.map {
                    ExtensionBackup.TrackerLink(
                        pluginId: media.pluginId, mediaId: media.canonicalMediaId, kind: media.mediaKind,
                        provider: $0.key, remoteId: $0.value
                    )
                }
            }
        backup.repositories = ExtensionStore.shared.repoURLs
        backup.extensions = ExtensionStore.shared.installed.map {
            ExtensionBackup.Extension(packageName: $0.packageName, name: $0.name, repoBaseUrl: $0.repoBaseUrl)
        }
        backup.preferences = preferences()
        backup.readingTime = ReadingClock.shared.days
        return backup
    }

    private static func preferences() -> [String: ExtensionBackup.PreferenceValue] {
        var result: [String: ExtensionBackup.PreferenceValue] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation()
        where key.hasPrefix("nobu_") && !skippedPreferences.contains(key) {
            if let list = value as? [String] {
                result[key] = .list(list)
            } else if let text = value as? String {
                result[key] = .text(text)
            } else if let number = value as? NSNumber {
                result[key] = CFGetTypeID(number) == CFBooleanGetTypeID() ? .bool(number.boolValue) : .number(number.doubleValue)
            }
        }
        return result
    }

    static func data(_ backup: ExtensionBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    static func fileName(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return "Kura-" + formatter.string(from: date) + ".json"
    }

    // MARK: - Restoring

    /// Restores a Nobuyomi backup or a Mihon or Aniyomi one (.tachibk). What is already here stays,
    /// unless `replacing` clears the Library first.
    static func restore(_ data: Data, replacing: Bool) async throws -> BackupRestoreSummary {
        guard ExtensionServices.progress != nil else { throw BackupError.notReady }
        let backup: ExtensionBackup
        var notes: [String] = []
        if let mihon = try MihonBackup.read(data) {
            backup = mihon.backup
            notes = mihon.notes
        } else {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            guard let decoded = try? decoder.decode(ExtensionBackup.self, from: data), decoded.app == "Nobuyomi" else {
                throw BackupError.unreadable
            }
            guard decoded.version <= ExtensionBackup.currentVersion else { throw BackupError.newerVersion }
            backup = decoded
        }
        return try await restore(backup, replacing: replacing, notes: notes)
    }

    /// Merges another device's state in, for sync: only the titles `takes` lets through, and no
    /// settings, which stay each device's own.
    static func mergeForSync(_ backup: ExtensionBackup, takes: (SavedTitle) -> Bool) async throws {
        var filtered = backup
        filtered.titles = backup.titles.filter(takes)
        filtered.preferences = [:]
        _ = try await restore(filtered, replacing: false, notes: [])
    }

    private static func restore(_ backup: ExtensionBackup, replacing: Bool, notes: [String]) async throws -> BackupRestoreSummary {
        var summary = BackupRestoreSummary(notes: notes)
        // Read marks first: they are the only part that can fail.
        try await ExtensionServices.progress?.restore(backup.progress)
        if replacing {
            ExtensionLibrary.shared.removeAll()
            ExtensionHistory.shared.clear()
            ExtensionUpdates.shared.clear()
        }

        // The same category by name is the same category, whatever its id.
        var categoryIDs: [String: String] = [:]
        for category in backup.categories {
            if let existing = ExtensionLibrary.shared.categories.first(where: { $0.name == category.name }) {
                categoryIDs[category.id] = existing.id
            } else {
                ExtensionLibrary.shared.restoreCategories([category])
                categoryIDs[category.id] = category.id
                summary.categories += 1
            }
        }
        for title in backup.titles {
            var restored = title
            restored.categories = title.categories?.compactMap { categoryIDs[$0] }
            // Chosen covers are files of the device that made the backup.
            if let cover = restored.customCover, ExtensionCovers.customFile(cover) == nil { restored.customCover = nil }
            if let installed = ExtensionStore.shared.source(title.source.id) { restored.source = installed }
            ExtensionLibrary.shared.restore(restored)
            summary.titles += 1
        }
        ExtensionHistory.shared.restore(backup.history)
        summary.history = backup.history.count
        ExtensionUpdates.shared.restore(backup.updates)
        ExtensionBookmarks.shared.restore(backup.bookmarks)
        ReadingClock.shared.restore(backup.readingTime ?? [])
        for link in backup.trackerLinks {
            let media = MediaIdentity(pluginId: link.pluginId, canonicalMediaId: link.mediaId, mediaKind: link.kind)
            try? await ExtensionServices.trackers?.link(media: media, providerId: link.provider, remoteMediaId: link.remoteId)
            summary.trackerLinks += 1
        }
        for url in backup.repositories { ExtensionStore.shared.addRepo(url) }
        restorePreferences(backup.preferences)

        let installed = Set(ExtensionStore.shared.sources.map(\.id))
        let missing = Set(backup.titles.filter { !$0.source.isLocal && !installed.contains($0.source.id) }.map(\.source.name))
        summary.missing = missing.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        return summary
    }

    private static func restorePreferences(_ preferences: [String: ExtensionBackup.PreferenceValue]) {
        for (key, value) in preferences where key.hasPrefix("nobu_") && !skippedPreferences.contains(key) {
            switch value {
            case .bool(let value): UserDefaults.standard.set(value, forKey: key)
            case .number(let value): UserDefaults.standard.set(value, forKey: key)
            case .text(let value): UserDefaults.standard.set(value, forKey: key)
            case .list(let value): UserDefaults.standard.set(value, forKey: key)
            }
        }
    }

    // MARK: - Automatic backups

    private static let lastAutomaticKey = "nobu_last_automatic_backup"
    private static let keptAutomaticBackups = 5

    /// The app's Backups folder, in Files under Nobuyomi.
    static var folder: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = documents.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static var automaticBackups: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Saves a backup once a day, keeping the last few.
    static func makeAutomaticIfDue() async {
        guard UserDefaults.standard.object(forKey: "nobu_automatic_backups") as? Bool ?? true,
              !ExtensionLibrary.shared.titles.isEmpty else { return }
        let last = UserDefaults.standard.object(forKey: lastAutomaticKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 86_400 else { return }
        guard let backup = try? await make(), let data = try? data(backup) else { return }
        do {
            try data.write(to: folder.appendingPathComponent(fileName()), options: .atomic)
            UserDefaults.standard.set(Date(), forKey: lastAutomaticKey)
            for old in automaticBackups.dropFirst(keptAutomaticBackups) { try? FileManager.default.removeItem(at: old) }
        } catch {
            AppLogger.general.error("The automatic backup couldn't be saved: \(error)")
        }
    }
}
