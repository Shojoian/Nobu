import Foundation

/// One upload of a manga or novel chapter.
public struct Chapter: Codable, Hashable, Identifiable, Sendable {
    /// Identifies the upload within its series. Compared byte for byte by the app.
    public var key: String
    public var title: String?
    public var volume: Double?
    public var chapter: Double?
    /// Seconds since 1970.
    public var dateUpdated: Double?
    /// The group that made this upload, as shown.
    public var scanlator: String?
    /// The source's own identifier of that group.
    public var scanlatorID: String?
    public var url: String?
    public var lang: String?
    public var paywalled: Bool?
    /// Nil follows the kind of the series.
    public var kind: ContentKind?
    /// Shared by the uploads of one reading position.
    public var logicalUnitID: String?
    /// The source's own order, comparable only within one response.
    public var readingOrder: Int64?
    /// Changes when the source replaces the content.
    public var revision: String?

    public var id: String { key }

    public init(
        key: String,
        title: String? = nil,
        volume: Double? = nil,
        chapter: Double? = nil,
        dateUpdated: Double? = nil,
        scanlator: String? = nil,
        scanlatorID: String? = nil,
        url: String? = nil,
        lang: String? = nil,
        paywalled: Bool? = nil,
        kind: ContentKind? = nil,
        logicalUnitID: String? = nil,
        readingOrder: Int64? = nil,
        revision: String? = nil
    ) {
        self.key = key
        self.title = title
        self.volume = volume
        self.chapter = chapter
        self.dateUpdated = dateUpdated
        self.scanlator = scanlator
        self.scanlatorID = scanlatorID
        self.url = url
        self.lang = lang
        self.paywalled = paywalled
        self.kind = kind
        self.logicalUnitID = logicalUnitID
        self.readingOrder = readingOrder
        self.revision = revision
    }
}

// MARK: - Catalogs

/// Which uploads a chapter list covers.
public enum CatalogScope: String, Codable, Hashable, Sendable {
    case unknown
    /// What the source shows by default.
    case visible
    /// Everything the source could hand out.
    case allEligible
}

/// Whether a chapter list holds everything in its scope.
public enum CatalogCompleteness: String, Codable, Hashable, Sendable {
    case unknown
    case partial
    case complete
}

/// What a source says about the chapter list it returned.
public struct ChapterCatalog: Codable, Hashable, Sendable {
    public var scope: CatalogScope
    public var completeness: CatalogCompleteness

    public init(scope: CatalogScope, completeness: CatalogCompleteness) {
        self.scope = scope
        self.completeness = completeness
    }

    private enum CodingKeys: String, CodingKey {
        case scope, completeness
    }

    /// An unrecognised answer claims nothing.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        scope = try values.lenientValue(forKey: .scope, default: .unknown)
        completeness = try values.lenientValue(forKey: .completeness, default: .unknown)
    }
}

/// The largest chapter list the app takes from one response.
public enum CatalogLimits {
    public static let chapters = 10_000
    public static let responseBytes = 8 << 20
}

// MARK: - Editions

/// Every upload a source listed for one series.
public struct ChapterEditionsResult: Hashable, Sendable {
    /// Why the listing ended.
    public enum Termination: Hashable, Sendable {
        /// The source had no more pages.
        case exhausted
        /// A limit of the app's was reached first.
        case bounded(Bound)
    }

    public enum Bound: Hashable, Sendable {
        case rows
        case pages
        case bytes
    }

    public var editions: [Chapter]
    public var scope: CatalogScope
    public var completeness: CatalogCompleteness
    public var termination: Termination

    public init(
        editions: [Chapter],
        scope: CatalogScope,
        completeness: CatalogCompleteness,
        termination: Termination
    ) {
        self.editions = editions
        self.scope = scope
        self.completeness = completeness
        self.termination = termination
    }
}

/// How much of a series' uploads one listing reads.
public enum ChapterEditionsLimits {
    public static let maxPages = 50
    public static let maxRows = CatalogLimits.chapters
}
