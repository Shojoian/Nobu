import Foundation

/// What a control is set to. Nil stands for an empty choice or an open bound.
public enum ControlValue: Sendable {
    case toggle(Bool)
    case text(String)
    case select(String?)
    case multiSelect([String])
    case integer(Int64?)
    case integerRange(lower: Int64?, upper: Int64?)
}

/// Text is compared by its bytes, as options are: two spellings of one character are two values.
extension ControlValue: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.toggle(let left), .toggle(let right)): left == right
        case (.text(let left), .text(let right)): Bytes(left) == Bytes(right)
        case (.select(let left), .select(let right)): left.map(Bytes.init) == right.map(Bytes.init)
        case (.multiSelect(let left), .multiSelect(let right)): left.map(Bytes.init) == right.map(Bytes.init)
        case (.integer(let left), .integer(let right)): left == right
        case (.integerRange(let leftLower, let leftUpper), .integerRange(let rightLower, let rightUpper)):
            leftLower == rightLower && leftUpper == rightUpper
        default: false
        }
    }
}

/// How a stored value reads for its control.
public enum StoredValueState: Hashable, Sendable {
    /// Nothing is stored: the default applies.
    case unset
    case valid
    /// The stored value can't be used: the default applies.
    case invalid
}

/// The text a control's value is stored as.
///
/// Toggles are `true` or `false`, text and selections are stored as they are, numbers in decimal, and an empty choice
/// as nothing. Several selections, and the two ends of a range, are JSON arrays.
public enum ControlValueCodec {
    public static func canonical(_ value: ControlValue) -> String {
        switch value {
        case .toggle(let isOn): isOn ? "true" : "false"
        case .text(let text): text
        case .select(let option): option ?? ""
        case .multiSelect(let options): json(options)
        case .integer(let number): number.map { String($0) } ?? ""
        case .integerRange(let lower, let upper): json([lower, upper])
        }
    }

    /// Reads stored text as a value of `kind`, without checking it against the control's limits.
    static func value(of stored: String, as kind: ControlKind) -> ControlValue? {
        switch kind {
        case .toggle:
            switch stored {
            case "true": return .toggle(true)
            case "false": return .toggle(false)
            default: return nil
            }
        case .text:
            return .text(stored)
        case .select:
            return .select(stored.isEmpty ? nil : stored)
        case .multiSelect:
            return parsed([String].self, stored).map { .multiSelect($0) }
        case .integer:
            if stored.isEmpty { return .integer(nil) }
            return Int64(stored).map { .integer($0) }
        case .integerRange:
            guard let ends = parsed([Int64?].self, stored), ends.count == 2 else { return nil }
            return .integerRange(lower: ends[0], upper: ends[1])
        case .secret, .unsupported:
            return nil
        }
    }

    private static func json<Value: Encodable>(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        // Arrays of strings and integers always encode.
        return (try? encoder.encode(value)).map { String(bytes: $0, encoding: .utf8) ?? "" } ?? ""
    }

    private static func parsed<Value: Decodable>(_ type: Value.Type, _ text: String) -> Value? {
        try? JSONDecoder().decode(type, from: Data(text.utf8))
    }
}

// MARK: - Limits

extension ControlKind {
    private static let maxTextBytes = 4_096
    private static let maxOptionBytes = 256

    /// The value an untouched control has; nil for a control that holds none.
    public var defaultValue: ControlValue? {
        switch self {
        case .toggle(let spec): .toggle(spec.defaultValue)
        case .text(let spec): .text(spec.defaultValue)
        case .select(let spec): .select(spec.defaultValue)
        case .multiSelect(let spec): .multiSelect(spec.defaultValue)
        case .integer(let spec): .integer(spec.defaultValue)
        case .integerRange(let spec): .integerRange(lower: spec.defaultLower, upper: spec.defaultUpper)
        case .secret, .unsupported: nil
        }
    }

    /// Whether the control may be set to `value`. A selection isn't checked against its options, which can change
    /// after it was made.
    public func accepts(_ value: ControlValue) -> Bool {
        switch (self, value) {
        case (.toggle, .toggle):
            return true
        case (.text(let spec), .text(let text)):
            return text.utf8.count <= Self.maxTextBytes
                && !text.hasControlCharacters(allowingLineBreaks: spec.flags.contains(.multiline))
        case (.select(let spec), .select(let option)):
            guard let option else { return spec.defaultValue == nil }
            return Self.isOption(option)
        case (.multiSelect(let spec), .multiSelect(let options)):
            return options.allSatisfy(Self.isOption)
                && Set(options.map(Bytes.init)).count == options.count
                && spec.maxSelected.map { options.count <= Int($0) } ?? true
        case (.integer(let spec), .integer(let number)):
            return Self.isWithin(spec.min, spec.max, number)
        case (.integerRange(let spec), .integerRange(let lower, let upper)):
            guard Self.isWithin(spec.min, spec.max, lower), Self.isWithin(spec.min, spec.max, upper) else { return false }
            guard let lower, let upper else { return true }
            return lower <= upper
        default:
            return false
        }
    }

    private static func isOption(_ value: String) -> Bool {
        (1...maxOptionBytes).contains(value.utf8.count) && !value.hasControlCharacters(allowingLineBreaks: false)
    }

    private static func isWithin(_ min: Int64, _ max: Int64, _ number: Int64?) -> Bool {
        guard let number else { return true }
        return min <= number && number <= max
    }
}

extension Control {
    /// The value in force for what is stored, and whether that is the stored value or the default.
    public func effectiveValue(stored: String?) -> (value: ControlValue?, state: StoredValueState) {
        guard let stored else { return (kind.defaultValue, .unset) }
        // A control that holds no value has nothing to judge.
        guard let fallback = kind.defaultValue else { return (nil, .valid) }
        guard let value = ControlValueCodec.value(of: stored, as: kind), kind.accepts(value) else {
            return (fallback, .invalid)
        }
        return (value, .valid)
    }
}

// MARK: - Visibility

extension Collection where Element == Control {
    /// The controls to show. One whose condition names a hidden control is hidden with it; a condition on a control
    /// that is missing or holds no value is ignored, so nothing becomes unreachable.
    func visibleIDs(value: (Control) -> ControlValue?) -> Set<String> {
        let controls = Dictionary(map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let values = controls.compactMapValues(value)
        var verdicts: [String: Bool] = [:]

        func isVisible(_ control: Control) -> Bool {
            if let verdict = verdicts[control.id] { return verdict }
            // Ends a circle of conditions.
            verdicts[control.id] = true
            let verdict = control.visibleWhen.allSatisfy { condition in
                guard let target = controls[condition.control], let current = values[target.id] else { return true }
                return isVisible(target) && condition.holds(for: current)
            }
            verdicts[control.id] = verdict
            return verdict
        }

        return Set(filter { isVisible($0) }.map(\.id))
    }
}

extension ControlCondition {
    fileprivate func holds(for value: ControlValue) -> Bool {
        let current: [String] = if case .multiSelect(let options) = value {
            options
        } else {
            [ControlValueCodec.canonical(value)]
        }
        return !Set(current.map(Bytes.init)).isDisjoint(with: anyOf.map(Bytes.init))
    }
}

// MARK: - Text

/// Text as its UTF-8 bytes, which `String` equality ignores.
private struct Bytes: Hashable {
    private let bytes: Data

    init(_ text: String) {
        bytes = Data(text.utf8)
    }
}

private let lineBreaks: Set<Unicode.Scalar> = ["\n", "\r", "\t"]

extension String {
    fileprivate func hasControlCharacters(allowingLineBreaks: Bool) -> Bool {
        unicodeScalars.contains { scalar in
            scalar.properties.generalCategory == .control && !(allowingLineBreaks && lineBreaks.contains(scalar))
        }
    }
}
