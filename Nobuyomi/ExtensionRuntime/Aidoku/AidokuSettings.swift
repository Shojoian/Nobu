import Foundation

/// A source's saved settings: the postcard values it (or the app, for its settings page) wrote,
/// over the defaults in its `settings.json`. Saved as JSON beside the source's files.
nonisolated final class AidokuDefaults: @unchecked Sendable {
    private let file: URL
    private let lock = NSLock()
    private var values: [String: [UInt8]]
    private let fallback: [String: [UInt8]]

    init(file: URL, fallback: [String: [UInt8]]) {
        self.file = file
        self.fallback = fallback
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: Data].self, from: $0) } ?? [:]
        values = saved.mapValues { [UInt8]($0) }
    }

    func value(_ key: String) -> [UInt8]? {
        lock.lock()
        defer { lock.unlock() }
        return values[key] ?? fallback[key]
    }

    /// Saves a value, or with nil goes back to the default.
    func set(_ key: String, _ value: [UInt8]?) {
        lock.lock()
        values[key] = value
        let snapshot = values.mapValues { Data($0) }
        lock.unlock()
        if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: file, options: .atomic) }
    }
}

/// The settings a source lists in `settings.json`, as the app's settings page shows them.
nonisolated struct AidokuSettings: Sendable {
    nonisolated struct Setting: Sendable {
        let key: String
        /// The app's kinds: "list", "multiSelect", "switch" or "text".
        let type: String
        let title: String
        let summary: String?
        let titles: [String]
        let values: [String]
        let defaultValue: [UInt8]?
    }

    let settings: [Setting]

    init(settings: [Setting]) {
        self.settings = settings
    }

    /// Reads `settings.json`; settings of a kind the app can't show are left out.
    init(data: Data?) {
        guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            settings = []
            return
        }
        var found: [Setting] = []
        Self.collect(root, into: &found)
        settings = found
    }

    private static func collect(_ items: [Any], into found: inout [Setting]) {
        for case let item as [String: Any] in items {
            if let children = item["items"] as? [Any] {
                collect(children, into: &found)
                continue
            }
            guard let key = item["key"] as? String, let kind = item["type"] as? String else { continue }
            let title = item["title"] as? String ?? key
            let summary = item["subtitle"] as? String ?? item["footer"] as? String
            let values = (item["values"] as? [Any])?.map { "\($0)" } ?? []
            let titles = (item["titles"] as? [String]) ?? values
            var writer = PostcardWriter()
            let type: String
            switch kind {
            case "select", "segment":
                type = "list"
                if let value = item["default"] { writer.string("\(value)") } else if let first = values.first { writer.string(first) }
            case "multi-select":
                type = "multiSelect"
                writer.strings((item["default"] as? [Any])?.map { "\($0)" } ?? [])
            case "switch", "toggle":
                type = "switch"
                writer.bool(item["default"] as? Bool ?? false)
            case "text":
                type = "text"
                writer.string(item["default"] as? String ?? "")
            case "stepper":
                // Not shown, but the source still reads its default.
                if let number = item["default"] as? Double, abs(number) < 2_000_000_000 {
                    if number.rounded() == number { writer.int(Int32(number)) } else { writer.float(Float(number)) }
                    found.append(Setting(key: key, type: "", title: title, summary: summary, titles: [], values: [], defaultValue: writer.bytes))
                }
                continue
            default:
                continue
            }
            found.append(Setting(key: key, type: type, title: title, summary: summary, titles: titles, values: values,
                                 defaultValue: writer.bytes.isEmpty ? nil : writer.bytes))
        }
    }

    /// The defaults, by key, for AidokuDefaults.
    var defaults: [String: [UInt8]] {
        var result: [String: [UInt8]] = [:]
        for setting in settings { result[setting.key] = setting.defaultValue }
        return result
    }

    /// The settings with their current values.
    func preferences(_ defaults: AidokuDefaults) -> [ExtensionPreference] {
        settings.filter { !$0.type.isEmpty }.map { setting in
            var reader = PostcardReader(defaults.value(setting.key) ?? [])
            var value: String?
            var checked: Bool?
            var chosen: [String] = []
            switch setting.type {
            case "switch": checked = (try? reader.bool()) ?? false
            case "multiSelect": chosen = (try? reader.strings()) ?? []
            default: value = try? reader.string()
            }
            return ExtensionPreference(
                key: setting.key,
                type: setting.type,
                title: setting.title,
                summary: setting.summary,
                enabled: true,
                entries: setting.titles,
                entryValues: setting.values,
                value: value,
                checked: checked,
                values: chosen
            )
        }
    }

    /// Saves a value from the app's settings page: text, "true"/"false", or a JSON array.
    func set(_ key: String, _ value: String, in defaults: AidokuDefaults) {
        guard let setting = settings.first(where: { $0.key == key }) else { return }
        var writer = PostcardWriter()
        switch setting.type {
        case "switch":
            writer.bool(value == "true")
        case "multiSelect":
            let list = value.data(using: .utf8).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
            writer.strings(list)
        default:
            writer.string(value)
        }
        defaults.set(key, writer.bytes)
    }
}
