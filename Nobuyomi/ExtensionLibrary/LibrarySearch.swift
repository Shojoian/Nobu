import Foundation

/// Library search with a few words that narrow it, as other readers have them:
/// `author:`, `artist:`, `src:` (or `source:`, and `src:local`), `tag:` (or `genre:`), `status:`,
/// `title:` and `notes:`; a leading `-` leaves out what matches; "quotes" keep words together.
/// Every part must match. Plain words match the title, author, artist, source, tags or notes.
nonisolated struct LibrarySearch: Sendable, Equatable {
    nonisolated enum Field: String, Sendable {
        case any, title, author, artist, source, tag, status, notes
    }

    nonisolated struct Term: Sendable, Equatable {
        var field: Field
        var text: String
        var excluded: Bool
    }

    let terms: [Term]

    init(_ query: String) {
        terms = Self.tokens(query).compactMap(Self.term)
    }

    var isEmpty: Bool { terms.isEmpty }

    func matches(_ title: SavedTitle) -> Bool {
        terms.allSatisfy { term in Self.matches(term, title) != term.excluded }
    }

    private static let fields: [String: Field] = [
        "title": .title, "author": .author, "artist": .artist, "src": .source, "source": .source,
        "tag": .tag, "genre": .tag, "status": .status, "notes": .notes, "note": .notes
    ]

    private static func term(_ token: String) -> Term? {
        var text = token
        var excluded = false
        if text.hasPrefix("-"), text.count > 1 {
            excluded = true
            text.removeFirst()
        }
        var field = Field.any
        if let colon = text.firstIndex(of: ":"), let known = fields[text[..<colon].lowercased()] {
            field = known
            text = String(text[text.index(after: colon)...])
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"")).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : Term(field: field, text: text, excluded: excluded)
    }

    /// Splits at spaces, keeping "quoted words" (also after a prefix, as in `tag:"slice of life"`) together.
    static func tokens(_ query: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quoted = false
        for character in query {
            if character == "\"" {
                quoted.toggle()
                current.append(character)
            } else if character.isWhitespace && !quoted {
                if !current.isEmpty { tokens.append(current) }
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func matches(_ term: Term, _ title: SavedTitle) -> Bool {
        let entry = title.entry
        func has(_ value: String?) -> Bool { value?.localizedCaseInsensitiveContains(term.text) == true }
        switch term.field {
        case .title: return has(entry.title)
        case .author: return has(entry.author)
        case .artist: return has(entry.artist)
        case .source:
            if term.text.caseInsensitiveCompare("local") == .orderedSame, title.source.isLocal { return true }
            return has(title.source.name)
        case .tag: return entry.genres.contains { $0.localizedCaseInsensitiveContains(term.text) }
        case .status: return has(ExtensionEntryView.statusLabel(entry.status) ?? String(localized: "Unknown"))
        case .notes: return has(title.notes)
        case .any:
            return has(entry.title) || has(entry.author) || has(entry.artist) || has(title.source.name)
                || entry.genres.contains { $0.localizedCaseInsensitiveContains(term.text) } || has(title.notes)
        }
    }
}
