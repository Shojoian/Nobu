import Foundation

/// One part of a source's home page (aidoku-rs's HomeComponent), as far as Kura uses it: its title,
/// the titles in it, and the listing it opens to show more, if any.
nonisolated struct AidokuHomeSection: Sendable {
    let title: String?
    let entries: [AidokuTitle]
    let listing: AidokuListing?
}

/// Reads a source's home page (`get_home`, aidoku-rs's HomeLayout) from postcard. Banners, filter
/// shortcuts and links are read past; only titles and their listings are kept.
nonisolated enum AidokuHome {
    static let latestWords = ["latest", "update", "recent", "new"]
    static let popularWords = ["popular", "trending", "hot", "top", "rank"]

    /// The first section whose title has one of `words`.
    static func section(_ titles: [String]?, matching words: [String]) -> String? {
        titles?.first { title in words.contains { title.lowercased().contains($0) } }
    }

    static func decode(_ reader: inout PostcardReader) throws -> [AidokuHomeSection] {
        try reader.list { try section(&$0) }
    }

    private static func section(_ reader: inout PostcardReader) throws -> AidokuHomeSection {
        let title = try reader.optional { try $0.string() }
        _ = try reader.optional { try $0.string() } // subtitle
        func titles(_ links: [AidokuTitle?]) -> [AidokuTitle] { links.compactMap { $0 } }
        switch try reader.varint() {
        case 0: // ImageScroller
            let links = try reader.list { try link(&$0) }
            _ = try reader.optional { try $0.float() }
            _ = try reader.optional { try $0.int() }
            _ = try reader.optional { try $0.int() }
            return AidokuHomeSection(title: title, entries: titles(links), listing: nil)
        case 1: // BigScroller
            let entries = try reader.list { try AidokuTitle.decode(&$0) }
            _ = try reader.optional { try $0.float() }
            return AidokuHomeSection(title: title, entries: entries, listing: nil)
        case 2: // Scroller
            let links = try reader.list { try link(&$0) }
            return AidokuHomeSection(title: title, entries: titles(links), listing: try reader.optional { try listing(&$0) })
        case 3: // MangaList
            _ = try reader.bool()
            _ = try reader.optional { try $0.int() }
            let links = try reader.list { try link(&$0) }
            return AidokuHomeSection(title: title, entries: titles(links), listing: try reader.optional { try listing(&$0) })
        case 4: // MangaChapterList
            _ = try reader.optional { try $0.int() }
            let entries = try reader.list { reader -> AidokuTitle in
                let manga = try AidokuTitle.decode(&reader)
                _ = try AidokuChapter.decode(&reader)
                return manga
            }
            return AidokuHomeSection(title: title, entries: entries, listing: try reader.optional { try listing(&$0) })
        case 5: // Filters
            _ = try reader.list { reader -> Bool in
                _ = try reader.string()
                _ = try reader.optional { try $0.list { try filterValue(&$0) } }
                return true
            }
            return AidokuHomeSection(title: title, entries: [], listing: nil)
        case 6: // Links
            let links = try reader.list { try link(&$0) }
            return AidokuHomeSection(title: title, entries: titles(links), listing: nil)
        default:
            throw PostcardReader.Failure.invalid
        }
    }

    /// A link's title, when it opens one.
    private static func link(_ reader: inout PostcardReader) throws -> AidokuTitle? {
        _ = try reader.string()
        _ = try reader.optional { try $0.string() }
        _ = try reader.optional { try $0.string() }
        let opened = try reader.optional { reader -> AidokuTitle? in
            switch try reader.varint() {
            case 0:
                _ = try reader.string()
                return nil
            case 1:
                _ = try listing(&reader)
                return nil
            case 2:
                return try AidokuTitle.decode(&reader)
            default:
                throw PostcardReader.Failure.invalid
            }
        }
        return opened ?? nil
    }

    static func listing(_ reader: inout PostcardReader) throws -> AidokuListing {
        var listing = AidokuListing(id: try reader.string(), name: try reader.string())
        listing.kind = Int(try reader.varint())
        return listing
    }

    private static func filterValue(_ reader: inout PostcardReader) throws -> AidokuFilterValue {
        switch try reader.varint() {
        case 0: return .text(id: try reader.string(), value: try reader.string())
        case 1: return .sort(id: try reader.string(), index: try reader.int(), ascending: try reader.bool())
        case 2: return .check(id: try reader.string(), value: try reader.int())
        case 3: return .select(id: try reader.string(), value: try reader.string())
        case 4: return .multiSelect(id: try reader.string(), included: try reader.strings(), excluded: try reader.strings())
        case 5: return .range(id: try reader.string(), from: try reader.optional { try $0.float() }, to: try reader.optional { try $0.float() })
        default: throw PostcardReader.Failure.invalid
        }
    }
}
