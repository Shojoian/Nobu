import Foundation

/// One field of a settings form or of a search's filters.
public struct Control: Hashable, Sendable {
    public var id: String
    public var title: String
    public var summary: String?
    public var flags: UInt32
    /// All of these must hold for the control to show.
    public var visibleWhen: [ControlCondition]
    public var kind: ControlKind

    public init(
        id: String,
        title: String,
        summary: String? = nil,
        flags: UInt32 = 0,
        visibleWhen: [ControlCondition] = [],
        kind: ControlKind
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.flags = flags
        self.visibleWhen = visibleWhen
        self.kind = kind
    }
}

/// Holds while another control has one of some values, each written as it is stored.
public struct ControlCondition: Hashable, Sendable {
    public var control: String
    public var anyOf: [String]

    public init(control: String, anyOf: [String]) {
        self.control = control
        self.anyOf = anyOf
    }
}

/// A titled group of controls.
public struct ControlSection: Hashable, Sendable {
    public struct Flags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        /// Shown on a page of its own.
        public static let page = Flags(rawValue: 1 << 0)
    }

    public var id: String
    public var title: String
    public var summary: String?
    public var flags: Flags
    public var controls: [Control]

    public init(
        id: String,
        title: String,
        summary: String? = nil,
        flags: Flags = [],
        controls: [Control]
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.flags = flags
        self.controls = controls
    }
}

// MARK: - Kinds

public enum ControlKind: Hashable, Sendable {
    case toggle(ToggleControl)
    case text(TextControl)
    case select(SelectControl)
    case multiSelect(MultiSelectControl)
    case integer(IntegerControl)
    case integerRange(IntegerRangeControl)
    case secret(SecretControl)
    /// A control from a newer version, kept as a placeholder.
    case unsupported(tag: UInt32)
}

public struct ToggleControl: Hashable, Sendable {
    public var defaultValue: Bool

    public init(defaultValue: Bool) {
        self.defaultValue = defaultValue
    }
}

public struct TextControl: Hashable, Sendable {
    public struct Flags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        public static let multiline = Flags(rawValue: 1 << 0)
        /// The text is a web address.
        public static let url = Flags(rawValue: 1 << 1)
    }

    public var defaultValue: String
    public var placeholder: String?
    public var flags: Flags

    public init(defaultValue: String, placeholder: String? = nil, flags: Flags = []) {
        self.defaultValue = defaultValue
        self.placeholder = placeholder
        self.flags = flags
    }
}

public struct SelectControl: Hashable, Sendable {
    public var options: OptionSource
    /// Nil lets the user choose nothing.
    public var defaultValue: String?

    public init(options: OptionSource, defaultValue: String? = nil) {
        self.options = options
        self.defaultValue = defaultValue
    }
}

public struct MultiSelectControl: Hashable, Sendable {
    public var options: OptionSource
    public var defaultValue: [String]
    public var maxSelected: UInt32?

    public init(options: OptionSource, defaultValue: [String] = [], maxSelected: UInt32? = nil) {
        self.options = options
        self.defaultValue = defaultValue
        self.maxSelected = maxSelected
    }
}

public struct IntegerControl: Hashable, Sendable {
    public var min: Int64
    public var max: Int64
    public var defaultValue: Int64?
    public var unit: String?

    public init(min: Int64, max: Int64, defaultValue: Int64? = nil, unit: String? = nil) {
        self.min = min
        self.max = max
        self.defaultValue = defaultValue
        self.unit = unit
    }
}

public struct IntegerRangeControl: Hashable, Sendable {
    public var min: Int64
    public var max: Int64
    public var defaultLower: Int64?
    public var defaultUpper: Int64?
    public var unit: String?

    public init(
        min: Int64,
        max: Int64,
        defaultLower: Int64? = nil,
        defaultUpper: Int64? = nil,
        unit: String? = nil
    ) {
        self.min = min
        self.max = max
        self.defaultLower = defaultLower
        self.defaultUpper = defaultUpper
        self.unit = unit
    }
}

/// A credential. Its value never passes through a form: the app keeps it in the Keychain.
public struct SecretControl: Hashable, Sendable {
    public var placeholder: String?

    public init(placeholder: String? = nil) {
        self.placeholder = placeholder
    }
}

// MARK: - Options

/// Where a selection's options come from.
public enum OptionSource: Hashable, Sendable {
    case inline([ChoiceOption])
    case catalog(OptionCatalog)
}

public struct ChoiceOption: Hashable, Sendable {
    public var value: String
    public var label: String
    /// The heading the option is listed under.
    public var group: String?

    /// The value's exact bytes. Values that only look alike are different options.
    public var identity: Data { Data(value.utf8) }

    public init(value: String, label: String, group: String? = nil) {
        self.value = value
        self.label = label
        self.group = group
    }
}

/// A list of options too long to send with its control: it is read page by page.
public struct OptionCatalog: Hashable, Sendable {
    public struct Flags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32

        public init(rawValue: UInt32) {
            self.rawValue = rawValue
        }

        public static let searchable = Flags(rawValue: 1 << 0)
    }

    public var id: String
    public var flags: Flags

    public init(id: String, flags: Flags = []) {
        self.id = id
        self.flags = flags
    }
}

/// A request for some of a catalog's options.
public struct OptionRequest: Hashable, Sendable {
    public enum Query: Hashable, Sendable {
        case search(text: String, offset: UInt32)
        /// The options with exactly these values.
        case values([String])
    }

    /// The catalog's identifier.
    public var catalog: String
    public var query: Query
    public var limit: UInt32

    public init(catalog: String, query: Query, limit: UInt32) {
        self.catalog = catalog
        self.query = query
        self.limit = limit
    }
}

public struct OptionPage: Hashable, Sendable {
    public var options: [ChoiceOption]
    /// Where the next page starts; nil after the last one.
    public var nextOffset: UInt32?
    public var total: UInt32?
    /// Changes with the catalog's contents, so pages of different revisions are never joined.
    public var revision: String?

    public init(options: [ChoiceOption], nextOffset: UInt32?, total: UInt32?, revision: String?) {
        self.options = options
        self.nextOffset = nextOffset
        self.total = total
        self.revision = revision
    }
}
