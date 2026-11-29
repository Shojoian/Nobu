import Foundation

/// What a source says about itself.
public struct PluginInfo: Hashable, Sendable {
    public var id: String
    public var name: String
    public var version: String
    public var minAppVersion: String
    public var type: MediaKind
    /// Every kind the source serves, when it serves more than `type`.
    public var kinds: [MediaKind]?
    public var abi: Int?
    /// The source's website.
    public var url: String?
    public var sourceUrl: String?
    public var language: String?
    public var languages: [String]?
    public var contentRating: ContentRating?
    public var nsfw: Int?
    public var author: String?
    public var description: String?
    public var tags: [String]?
    /// No longer maintained.
    public var archived: Bool?
    public var archivedReason: String?
    public var archivedDate: String?

    public var supportedKinds: [MediaKind] {
        if let kinds, !kinds.isEmpty { kinds } else { [type] }
    }

    public init(
        id: String,
        name: String,
        version: String,
        minAppVersion: String,
        type: MediaKind,
        kinds: [MediaKind]? = nil,
        abi: Int? = nil,
        url: String? = nil,
        sourceUrl: String? = nil,
        language: String? = nil,
        languages: [String]? = nil,
        contentRating: ContentRating? = nil,
        nsfw: Int? = nil,
        author: String? = nil,
        description: String? = nil,
        tags: [String]? = nil,
        archived: Bool? = nil,
        archivedReason: String? = nil,
        archivedDate: String? = nil
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.minAppVersion = minAppVersion
        self.type = type
        self.kinds = kinds
        self.abi = abi
        self.url = url
        self.sourceUrl = sourceUrl
        self.language = language
        self.languages = languages
        self.contentRating = contentRating
        self.nsfw = nsfw
        self.author = author
        self.description = description
        self.tags = tags
        self.archived = archived
        self.archivedReason = archivedReason
        self.archivedDate = archivedDate
    }
}

/// The description packaged with a source.
public struct PluginManifest: Hashable, Sendable {
    public var info: PluginInfo

    public init(info: PluginInfo) {
        self.info = info
    }
}

/// What a source's module asks of its host, read without running it.
public struct PluginBinaryInterface: Hashable, Sendable {
    public var abiVersion: Int
    /// The host functions it calls.
    public var imports: [String]
    public var kinds: [MediaKind]
    /// It would run code before any call into it, which no host allows.
    public var hasStartSection: Bool

    public init(abiVersion: Int, imports: [String], kinds: [MediaKind], hasStartSection: Bool = false) {
        self.abiVersion = abiVersion
        self.imports = imports
        self.kinds = kinds
        self.hasStartSection = hasStartSection
    }
}

/// Whether a host can run a module, and which side has to change when it can't.
public enum PluginBinaryCompatibility: Hashable, Sendable {
    case compatible
    case pluginTooOld
    case pluginTooNew
    case missingImports
    case invalid
}

/// How to fetch an image a source knows about.
public struct PluginImageRequest: Hashable, Sendable {
    public var url: String
    public var headers: [String: String]?

    public init(url: String, headers: [String: String]? = nil) {
        self.url = url
        self.headers = headers
    }
}
