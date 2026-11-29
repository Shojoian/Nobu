import Foundation

// MARK: - Settings

/// The settings a source offers, in whichever of the two forms it describes them.
public enum SettingsSurface: Hashable, Sendable {
    /// A flat list. `formFailure` is why the source's richer form couldn't be read, when it has one.
    case legacy(SettingsSchema, formFailure: SourceError?)
    case form(SettingsForm)
}

/// A flat list of settings.
public struct SettingsSchema: Codable, Hashable, Sendable {
    public var settings: [Setting]

    public init(settings: [Setting]) {
        self.settings = settings
    }
}

public enum Setting: Codable, Hashable, Sendable {
    case toggle(id: String, name: String, summary: String?, defaultValue: Bool)
    case text(id: String, name: String, summary: String?, defaultValue: String)
    case picker(id: String, name: String, summary: String?, options: [String], defaultValue: String)
    case secret(id: String, name: String, summary: String?)
}

/// Settings as sections of controls.
public struct SettingsForm: Hashable, Sendable {
    public var sections: [ControlSection]

    public var controls: [Control] { sections.flatMap(\.controls) }

    public init(sections: [ControlSection]) {
        self.sections = sections
    }

    /// The controls to show, where `effectiveValue` is the value in force for a control.
    public func visibleControlIDs(effectiveValue: (Control) -> ControlValue?) -> Set<String> {
        controls.visibleIDs(value: effectiveValue)
    }
}

/// Something a source can do from its settings screen.
public struct SettingsAction: Hashable, Sendable {
    public var id: String
    public var title: String
    public var summary: String?

    public init(id: String, title: String, summary: String? = nil) {
        self.id = id
        self.title = title
        self.summary = summary
    }
}

/// What a source finds wrong with its settings. An empty key is about the settings as a whole.
public struct SettingIssue: Hashable, Sendable {
    public var key: String
    public var message: String

    public init(key: String, message: String) {
        self.key = key
        self.message = message
    }
}

// MARK: - Search

/// What a source's search can do.
public struct SearchCapabilities: Hashable, Sendable {
    public struct Flags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        /// Filters and sorting work without any text.
        public static let browse = Flags(rawValue: 1 << 0)
        public static let sortWithQuery = Flags(rawValue: 1 << 1)
        public static let filtersWithQuery = Flags(rawValue: 1 << 2)
        public static let suggestions = Flags(rawValue: 1 << 3)
    }

    public var flags: Flags
    public var sort: Control?
    public var sections: [ControlSection]

    /// Everything that can be set, the sort first.
    public var controls: [Control] {
        (sort.map { [$0] } ?? []) + sections.flatMap(\.controls)
    }

    public init(flags: Flags = [], sort: Control? = nil, sections: [ControlSection]) {
        self.flags = flags
        self.sort = sort
        self.sections = sections
    }

    /// The controls to show, where `values` are the user's choices and everything else has its default.
    public func visibleControlIDs(values: [String: ControlValue]) -> Set<String> {
        controls.visibleIDs { values[$0.id] ?? $0.kind.defaultValue }
    }
}

public struct SearchSuggestion: Hashable, Sendable {
    /// The text to search for.
    public var query: String
    public var subtitle: String?

    public init(query: String, subtitle: String? = nil) {
        self.query = query
        self.subtitle = subtitle
    }
}
