import Foundation

/// A source's `filters.json` as the app's search filters, and the app's chosen values back as the
/// values the source reads. Both lists keep the order of `filters.json`.
nonisolated enum AidokuFilters {
    static func appFilters(_ definitions: [AidokuFilterDefinition]) -> [ExtensionFilter] {
        definitions.map(appFilter)
    }

    private static func appFilter(_ definition: AidokuFilterDefinition) -> ExtensionFilter {
        let name = definition.label
        let options = definition.options ?? []
        switch definition.type {
        case "text":
            return ExtensionFilter(type: "text", name: name, values: [], text: definition.defaultText ?? "", children: [])
        case "sort":
            return ExtensionFilter(
                type: "sort", name: name, values: options,
                index: definition.defaultSort?.index ?? 0, checked: definition.defaultSort?.ascending ?? false, children: []
            )
        case "check":
            if definition.canExclude == true {
                return ExtensionFilter(type: "tristate", name: name, values: [], index: definition.defaultBool == true ? 1 : 0, children: [])
            }
            return ExtensionFilter(type: "checkbox", name: name, values: [], checked: definition.defaultBool ?? false, children: [])
        case "select":
            let chosen = definition.defaultText.flatMap { value in
                (definition.ids ?? []).firstIndex(of: value) ?? options.firstIndex(of: value)
            } ?? 0
            return ExtensionFilter(type: "select", name: name, values: options, index: chosen, children: [])
        case "multi-select", "multiselect", "genre":
            let ids = definition.ids ?? options
            let included = Set(definition.defaultIncluded ?? [])
            let excluded = Set(definition.defaultExcluded ?? [])
            let children = options.enumerated().map { index, option -> ExtensionFilter in
                let id = index < ids.count ? ids[index] : option
                if definition.canExclude == true {
                    let state = included.contains(id) ? 1 : excluded.contains(id) ? 2 : 0
                    return ExtensionFilter(type: "tristate", name: option, values: [], index: state, children: [])
                }
                return ExtensionFilter(type: "checkbox", name: option, values: [], checked: included.contains(id), children: [])
            }
            return ExtensionFilter(type: "group", name: name, values: [], children: children)
        case "range":
            return ExtensionFilter(type: "group", name: name, values: [], children: [
                ExtensionFilter(type: "text", name: String(localized: "From"), values: [], text: "", children: []),
                ExtensionFilter(type: "text", name: String(localized: "To"), values: [], text: "", children: [])
            ])
        default:
            // A note, or a kind the app has no control for.
            return ExtensionFilter(type: "header", name: definition.text ?? name, values: [], children: [])
        }
    }

    /// The source's values for the filters chosen in the app (`chosen` follows `appFilters`).
    static func values(_ definitions: [AidokuFilterDefinition], chosen: [ExtensionFilter]) -> [AidokuFilterValue] {
        var values: [AidokuFilterValue] = []
        for (index, definition) in definitions.enumerated() {
            let filter = index < chosen.count ? chosen[index] : appFilter(definition)
            if let value = Self.value(definition, id: definition.identifier(at: index), filter: filter) { values.append(value) }
        }
        return values
    }

    private static func value(_ definition: AidokuFilterDefinition, id: String, filter: ExtensionFilter) -> AidokuFilterValue? {
        let options = definition.options ?? []
        switch definition.type {
        case "text":
            let text = (filter.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : .text(id: id, value: text)
        case "sort":
            return .sort(id: id, index: Int32(clamping: filter.index ?? 0), ascending: filter.checked ?? false)
        case "check":
            if filter.type == "tristate" {
                switch filter.index ?? 0 {
                case 1: return .check(id: id, value: 1)
                case 2: return .check(id: id, value: 0)
                default: return nil
                }
            }
            return filter.checked == true ? .check(id: id, value: 1) : nil
        case "select":
            let position = filter.index ?? 0
            guard options.indices.contains(position) else { return nil }
            let ids = definition.ids ?? options
            return .select(id: id, value: position < ids.count ? ids[position] : options[position])
        case "multi-select", "multiselect", "genre":
            let ids = definition.ids ?? options
            var included: [String] = []
            var excluded: [String] = []
            for (position, child) in filter.children.enumerated() where position < options.count {
                let value = position < ids.count ? ids[position] : options[position]
                if child.type == "tristate" {
                    if child.index == 1 { included.append(value) }
                    if child.index == 2 { excluded.append(value) }
                } else if child.checked == true {
                    included.append(value)
                }
            }
            return included.isEmpty && excluded.isEmpty ? nil : .multiSelect(id: id, included: included, excluded: excluded)
        case "range":
            let from = filter.children.first.flatMap { Float(($0.text ?? "").trimmingCharacters(in: .whitespaces)) }
            let to = filter.children.dropFirst().first.flatMap { Float(($0.text ?? "").trimmingCharacters(in: .whitespaces)) }
            return from == nil && to == nil ? nil : .range(id: id, from: from, to: to)
        default:
            return nil
        }
    }
}
