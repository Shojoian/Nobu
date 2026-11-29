import Compression
import Foundation
import SourceKit

/// Reads Mihon's and Aniyomi's backups (.tachibk: gzipped protobuf) into Nobuyomi's: saved titles,
/// categories, read marks, bookmarks, history and tracker links. Titles keep their source's id, so
/// they work once the same extension is installed.
nonisolated enum MihonBackup {
    nonisolated struct Result {
        var backup: ExtensionBackup
        var notes: [String]
    }

    /// The backup in `data`, or nil when it isn't in this format.
    static func read(_ data: Data) throws -> Result? {
        guard let bytes = unzipped(data) else { return nil }
        guard let root = ProtoMessage(bytes), !root.fields.isEmpty else { return nil }

        var backup = ExtensionBackup()
        var skipped = 0
        // Aniyomi has kept anime under two sets of field numbers.
        let animeField = root.messages(501).isEmpty ? 3 : 501
        let animeCategoryField = root.messages(502).isEmpty ? 4 : 502
        let animeSourceField = root.messages(503).isEmpty ? 103 : 503

        let mangaCategories = categories(root.messages(2), into: &backup)
        let animeCategories = categories(root.messages(animeCategoryField), into: &backup)
        let mangaSources = sourceNames(root.messages(101))
        let animeSources = sourceNames(root.messages(animeSourceField))
        for message in root.messages(1) {
            if !add(message, kind: .manga, names: mangaSources, categories: mangaCategories, to: &backup) { skipped += 1 }
        }
        for message in root.messages(animeField) {
            if !add(message, kind: .anime, names: animeSources, categories: animeCategories, to: &backup) { skipped += 1 }
        }
        guard !backup.titles.isEmpty || !backup.categories.isEmpty || !backup.progress.isEmpty else { return nil }
        var notes: [String] = []
        if skipped > 0 { notes.append(String(localized: "\(skipped) entries had no source or address and were left out.")) }
        return Result(backup: backup, notes: notes)
    }

    // MARK: - Parts

    /// Categories by the order titles refer to them with.
    private static func categories(_ messages: [ProtoMessage], into backup: inout ExtensionBackup) -> [Int64: String] {
        var ids: [Int64: String] = [:]
        for message in messages {
            let name = message.text(1) ?? ""
            guard !name.isEmpty else { continue }
            if let existing = backup.categories.first(where: { $0.name == name }) {
                ids[message.int(2)] = existing.id
            } else {
                let category = ExtensionCategory(id: UUID().uuidString, name: name)
                backup.categories.append(category)
                ids[message.int(2)] = category.id
            }
        }
        return ids
    }

    private static func sourceNames(_ messages: [ProtoMessage]) -> [Int64: String] {
        var names: [Int64: String] = [:]
        for message in messages { names[message.int(2)] = message.text(1) }
        return names
    }

    private static func add(
        _ message: ProtoMessage, kind: ExtensionKind, names: [Int64: String], categories: [Int64: String],
        to backup: inout ExtensionBackup
    ) -> Bool {
        let sourceID = message.int(1)
        guard let url = message.text(2), !url.isEmpty, sourceID != 0 else { return false }
        let source = ExtensionSource(
            id: String(sourceID), name: names[sourceID] ?? String(sourceID), lang: "", kind: kind,
            packageName: "", supportsLatest: false, baseUrl: nil, headers: nil
        )
        let entry = ExtensionEntry(
            url: url, title: message.text(3) ?? url, thumbnailUrl: message.text(9), author: message.text(5),
            artist: message.text(4), description: message.text(6), genres: message.texts(7), status: Int(message.int(8)),
            initialized: true, memo: nil
        )
        let chapters = message.messages(16)
        if message.bool(100, default: true) {
            var title = SavedTitle(source: source, entry: entry, dateAdded: date(message.int(13)) ?? Date())
            title.itemCount = chapters.count
            title.unreadCount = chapters.filter { !$0.bool(4, default: false) }.count
            let ids = message.ints(17).compactMap { categories[$0] }
            if !ids.isEmpty { title.categories = ids }
            backup.titles.append(title)
        }
        addChapters(chapters, message.messages(104), source: source, entry: entry, to: &backup)
        addTracking(message.messages(18), source: source, entry: entry, to: &backup)
        return true
    }

    private static func addChapters(
        _ chapters: [ProtoMessage], _ history: [ProtoMessage], source: ExtensionSource, entry: ExtensionEntry,
        to backup: inout ExtensionBackup
    ) {
        var progress = ExportedReadProgress(
            pluginId: ExtensionPluginID.make(source), mediaId: entry.url, kind: source.kind == .anime ? .anime : .manga,
            keys: [], numbers: []
        )
        var marks = Set<String>()
        for chapter in chapters {
            guard let url = chapter.text(1) else { continue }
            if chapter.bool(4, default: false) {
                progress.keys.append(url)
            } else if chapter.int(6) > 0, progress.lastKey == nil {
                // Episodes count milliseconds, chapters pages.
                progress.lastKey = url
                progress.position = source.kind == .anime ? Double(chapter.int(6)) / 1000 : Double(chapter.int(6))
            }
            if chapter.bool(5, default: false) { marks.insert(url) }
        }
        if !progress.keys.isEmpty || progress.lastKey != nil { backup.progress.append(progress) }
        if !marks.isEmpty { backup.bookmarks[ExtensionLibrary.key(source, entry.url)] = marks }

        let latest = history.max { $0.int(2) < $1.int(2) }
        if let latest, let url = latest.text(1), let read = date(latest.int(2)),
           let chapter = chapters.first(where: { $0.text(1) == url }) {
            let item = ExtensionItem(
                url: url, name: chapter.text(2) ?? url, number: chapter.float(9), dateUpload: chapter.int(8),
                scanlator: chapter.text(3), summary: nil, previewUrl: nil, filler: false, memo: nil
            )
            backup.history.append(HistoryRecord(source: source, entry: entry, item: item, date: read))
        }
    }

    /// Mihon's tracker ids: 1 is MyAnimeList, 2 AniList.
    private static func addTracking(
        _ messages: [ProtoMessage], source: ExtensionSource, entry: ExtensionEntry, to backup: inout ExtensionBackup
    ) {
        for message in messages {
            let provider: String
            switch message.int(1) {
            case 1: provider = "myanimelist"
            case 2: provider = "anilist"
            default: continue
            }
            let remote = message.int(100) != 0 ? message.int(100) : message.int(3)
            guard remote > 0 else { continue }
            backup.trackerLinks.append(ExtensionBackup.TrackerLink(
                pluginId: ExtensionPluginID.make(source), mediaId: entry.url, kind: source.kind == .anime ? .anime : .manga,
                provider: provider, remoteId: String(remote)
            ))
        }
    }

    private static func date(_ milliseconds: Int64) -> Date? {
        milliseconds > 0 ? Date(timeIntervalSince1970: Double(milliseconds) / 1000) : nil
    }

    // MARK: - Gzip

    /// The gzip contents of `data`, or nil when it isn't gzip.
    static func unzipped(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count > 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 8 else { return nil }
        let flags = bytes[3]
        var offset = 10
        if flags & 4 != 0 {
            guard offset + 2 <= bytes.count else { return nil }
            offset += 2 + Int(bytes[offset]) + Int(bytes[offset + 1]) << 8
        }
        for flag in [UInt8(8), 16] where flags & flag != 0 {
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 2 != 0 { offset += 2 }
        guard offset < bytes.count - 8 else { return nil }

        let input = Data(bytes[offset..<(bytes.count - 8)])
        var output = Data()
        var position = 0
        guard let filter = try? InputFilter(.decompress, using: .zlib, bufferCapacity: 65_536, readingFrom: { (length: Int) -> Data? in
            guard position < input.count else { return nil }
            let end = min(position + length, input.count)
            defer { position = end }
            return input.subdata(in: position..<end)
        }) else { return nil }
        do {
            while let chunk = try filter.readData(ofLength: 65_536), !chunk.isEmpty { output.append(chunk) }
        } catch {
            return nil
        }
        return output
    }
}

/// A protobuf message, read without its schema.
nonisolated struct ProtoMessage {
    nonisolated enum Value {
        case varint(UInt64)
        case fixed64(UInt64)
        case fixed32(UInt32)
        case bytes(Data)
    }

    private(set) var fields: [Int: [Value]] = [:]

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        var offset = 0
        func varint() -> UInt64? {
            var value: UInt64 = 0
            var shift: UInt64 = 0
            while offset < bytes.count, shift < 64 {
                let byte = bytes[offset]
                offset += 1
                value |= UInt64(byte & 0x7f) << shift
                if byte & 0x80 == 0 { return value }
                shift += 7
            }
            return nil
        }
        func fixed(_ count: Int) -> UInt64? {
            guard offset + count <= bytes.count else { return nil }
            var value: UInt64 = 0
            for index in 0..<count { value |= UInt64(bytes[offset + index]) << (8 * UInt64(index)) }
            offset += count
            return value
        }
        while offset < bytes.count {
            guard let tag = varint() else { return nil }
            let field = Int(tag >> 3)
            guard field > 0 else { return nil }
            switch tag & 7 {
            case 0:
                guard let value = varint() else { return nil }
                fields[field, default: []].append(.varint(value))
            case 1:
                guard let value = fixed(8) else { return nil }
                fields[field, default: []].append(.fixed64(value))
            case 2:
                guard let length = varint(), length <= UInt64(bytes.count - offset) else { return nil }
                let end = offset + Int(length)
                fields[field, default: []].append(.bytes(Data(bytes[offset..<end])))
                offset = end
            case 5:
                guard let value = fixed(4) else { return nil }
                fields[field, default: []].append(.fixed32(UInt32(truncatingIfNeeded: value)))
            default:
                return nil
            }
        }
    }

    func messages(_ field: Int) -> [ProtoMessage] {
        (fields[field] ?? []).compactMap { value in
            guard case .bytes(let data) = value else { return nil }
            return ProtoMessage(data)
        }
    }

    func texts(_ field: Int) -> [String] {
        (fields[field] ?? []).compactMap { value in
            guard case .bytes(let data) = value else { return nil }
            return String(bytes: data, encoding: .utf8)
        }
    }

    func text(_ field: Int) -> String? { texts(field).last }

    func int(_ field: Int) -> Int64 {
        guard case .varint(let value)? = fields[field]?.last else { return 0 }
        return Int64(bitPattern: value)
    }

    /// A repeated number, packed or not.
    func ints(_ field: Int) -> [Int64] {
        (fields[field] ?? []).flatMap { value -> [Int64] in
            switch value {
            case .varint(let number):
                return [Int64(bitPattern: number)]
            case .bytes(let data):
                var result: [Int64] = []
                var current: UInt64 = 0
                var shift: UInt64 = 0
                for byte in data {
                    guard shift < 64 else { return result }
                    current |= UInt64(byte & 0x7f) << shift
                    shift += 7
                    if byte & 0x80 == 0 {
                        result.append(Int64(bitPattern: current))
                        current = 0
                        shift = 0
                    }
                }
                return result
            default:
                return []
            }
        }
    }

    func bool(_ field: Int, default value: Bool) -> Bool {
        guard case .varint(let number)? = fields[field]?.last else { return value }
        return number != 0
    }

    func float(_ field: Int) -> Float {
        guard case .fixed32(let bits)? = fields[field]?.last else { return -1 }
        return Float(bitPattern: bits)
    }
}
