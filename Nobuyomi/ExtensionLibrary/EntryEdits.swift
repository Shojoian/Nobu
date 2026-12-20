import Foundation

/// What the person changed about a saved title's details: each field left nil keeps what the
/// source says, so a later refresh still brings the source's own changes to the rest.
nonisolated struct EntryEdits: Codable, Sendable, Hashable {
    var title: String?
    var author: String?
    var artist: String?
    var description: String?
    var genres: [String]?
    /// One of Mihon's status codes (1 ongoing ... 6 on hiatus, 0 unknown).
    var status: Int?

    var isEmpty: Bool { self == EntryEdits() }

    /// The edits after the person saved `edited` over `start`, the details the sheet opened with:
    /// fields they changed are set, the rest stay as they were.
    func saving(_ edited: ExtensionEntry, over start: ExtensionEntry) -> EntryEdits {
        func clean(_ text: String?) -> String? {
            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        var next = self
        if clean(edited.title) != clean(start.title), let title = clean(edited.title) { next.title = title }
        if clean(edited.author) != clean(start.author) { next.author = clean(edited.author) ?? "" }
        if clean(edited.artist) != clean(start.artist) { next.artist = clean(edited.artist) ?? "" }
        if clean(edited.description) != clean(start.description) { next.description = clean(edited.description) ?? "" }
        if edited.genres != start.genres { next.genres = edited.genres }
        if edited.status != start.status { next.status = edited.status }
        return next
    }

    /// Tags typed as one line, split at commas.
    static func genres(from text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}

extension ExtensionEntry {
    /// These details with the person's edits on top. An edit to an empty text clears that field.
    nonisolated func applying(_ edits: EntryEdits?) -> ExtensionEntry {
        guard let edits, !edits.isEmpty else { return self }
        func pick(_ edit: String?, _ original: String?) -> String? {
            guard let edit else { return original }
            return edit.isEmpty ? nil : edit
        }
        return ExtensionEntry(
            url: url,
            title: edits.title ?? title,
            thumbnailUrl: thumbnailUrl,
            author: pick(edits.author, author),
            artist: pick(edits.artist, artist),
            description: pick(edits.description, description),
            genres: edits.genres ?? genres,
            status: edits.status ?? status,
            initialized: initialized,
            memo: memo,
            hasSeasons: hasSeasons,
            seasonNumber: seasonNumber
        )
    }
}

extension ExtensionEntryView {
    /// Mihon's SManga status codes.
    nonisolated static func statusLabel(_ status: Int) -> String? {
        switch status {
        case 1: String(localized: "Ongoing")
        case 2: String(localized: "Completed")
        case 3: String(localized: "Licensed")
        case 4: String(localized: "Publishing finished")
        case 5: String(localized: "Cancelled")
        case 6: String(localized: "On hiatus")
        default: nil
        }
    }
}
