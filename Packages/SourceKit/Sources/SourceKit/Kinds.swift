// The capitalized cases are part of saved data and used across the app.
// swiftlint:disable identifier_name
import Foundation

/// What a title is. The raw values are stored in the database, in backups and in repository indexes.
public enum MediaKind: String, Codable, CaseIterable, Hashable, Sendable {
    case manga
    case anime
    case novel

    /// How a chapter reads when it doesn't say.
    public var defaultContentKind: ContentKind {
        self == .novel ? .text : .images
    }
}

/// What one chapter is made of. The raw values are part of saved chapters.
public enum ContentKind: String, Codable, Hashable, Sendable {
    case images
    case text
}

/// Where a series stands. The case names are shown and stored as text, the raw values are stored in payloads.
public enum PublicationStatus: Int32, Codable, Hashable, Sendable {
    case Unknown = 0
    case Ongoing = 1
    case Completed = 2
    case Cancelled = 3
    case Hiatus = 4
}

/// How mature a title's content is.
public enum ContentRating: Int32, Codable, Hashable, Sendable {
    case Safe = 0
    case Suggestive = 1
    case Explicit = 2
}

extension KeyedDecodingContainer {
    /// Reads a raw value that may be absent, or newer than this version. Saved data stays readable either way.
    func lenientValue<Value: RawRepresentable>(forKey key: Key, default fallback: Value) throws -> Value
    where Value.RawValue: Decodable {
        try decodeIfPresent(Value.RawValue.self, forKey: key).flatMap(Value.init(rawValue:)) ?? fallback
    }
}
