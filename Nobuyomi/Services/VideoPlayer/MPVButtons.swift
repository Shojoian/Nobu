import Foundation

/// A button in the player that runs mpv commands, the way Aniyomi's custom buttons run Lua. iOS's
/// mpv is built without Lua and JavaScript, so a button holds mpv's own commands (as input.conf
/// writes them), and lines of Aniyomi-style Lua that are one plain call are read as those commands.
nonisolated struct MPVButton: Codable, Hashable, Identifiable, Sendable {
    /// Stands for `$id` in the button's lines.
    var id: Int
    var title: String
    /// Runs on a tap.
    var press: String
    /// Runs on a long press; empty for none.
    var longPress: String
    /// Runs once when a video opens in mpv.
    var startup: String
    /// Shown in the player itself; the others are in its Buttons menu.
    var isPrimary: Bool
    /// Read from input.conf, so edited there and not in Kura.
    var fromInputConf: Bool

    init(id: Int, title: String, press: String, longPress: String = "", startup: String = "", isPrimary: Bool = false, fromInputConf: Bool = false) {
        self.id = id
        self.title = title
        self.press = press
        self.longPress = longPress
        self.startup = startup
        self.isPrimary = isPrimary
        self.fromInputConf = fromInputConf
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, press, longPress, startup, isPrimary = "primary"
    }

    /// Only `title` and `press` are needed, so the file can be written by hand.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        press = try container.decodeIfPresent(String.self, forKey: .press) ?? ""
        longPress = try container.decodeIfPresent(String.self, forKey: .longPress) ?? ""
        startup = try container.decodeIfPresent(String.self, forKey: .startup) ?? ""
        isPrimary = try container.decodeIfPresent(Bool.self, forKey: .isPrimary) ?? false
        fromInputConf = false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(press, forKey: .press)
        if !longPress.isEmpty { try container.encode(longPress, forKey: .longPress) }
        if !startup.isEmpty { try container.encode(startup, forKey: .startup) }
        if isPrimary { try container.encode(true, forKey: .isPrimary) }
    }
}

/// One step of a button.
nonisolated enum MPVButtonAction: Equatable, Sendable {
    nonisolated enum Change: Equatable, Sendable { case hide, show, toggle }

    /// An mpv command line, such as `cycle deband`.
    case mpv(String)
    /// Text over the video. mpv's own messages are off in Kura, so Kura shows it; `${…}` is filled in.
    case showText(String)
    case controls(Change)
    case nextEpisode
    /// A new title for the button, or nil for its own again.
    case title(String?)
    case visibility(Change)
}

/// What a button's lines come to.
nonisolated struct MPVButtonProgram: Equatable, Sendable {
    var actions: [MPVButtonAction] = []
    /// Why the lines can't run here, naming the first line that can't; nil when all can.
    var problem: String?

    var isEmpty: Bool { actions.isEmpty && problem == nil }
}

nonisolated enum MPVButtons {
    static var file: URL { MPVUserConfig.folder.appendingPathComponent("buttons.json") }
    static var inputConfFile: URL { MPVUserConfig.folder.appendingPathComponent("input.conf") }
    static var scriptsFolder: URL { MPVUserConfig.folder.appendingPathComponent("scripts", isDirectory: true) }
    /// Ids from this one up are input.conf's lines.
    static let inputConfIDs = 1000

    // MARK: - Files

    static func loadCustom() -> [MPVButton] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return decode(data)
    }

    static func decode(_ data: Data) -> [MPVButton] {
        guard var buttons = try? JSONDecoder().decode([MPVButton].self, from: data) else { return [] }
        buttons.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        // Hand-written files may leave ids out or repeat them.
        var used = Set<Int>()
        for index in buttons.indices {
            if buttons[index].id <= 0 || buttons[index].id >= inputConfIDs || used.contains(buttons[index].id) {
                buttons[index].id = (1..<inputConfIDs).first { !used.contains($0) } ?? index + 1
            }
            used.insert(buttons[index].id)
        }
        // One primary button at most: the first.
        var seenPrimary = false
        for index in buttons.indices where buttons[index].isPrimary {
            if seenPrimary { buttons[index].isPrimary = false }
            seenPrimary = true
        }
        return buttons
    }

    static func encode(_ buttons: [MPVButton]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(buttons.filter { !$0.fromInputConf })
    }

    static func saveCustom(_ buttons: [MPVButton]) throws {
        MPVUserConfig.prepare()
        try encode(buttons).write(to: file, options: .atomic)
    }

    static func loadInputConf() -> String {
        (try? String(contentsOf: inputConfFile, encoding: .utf8)) ?? ""
    }

    static func saveInputConf(_ text: String) throws {
        MPVUserConfig.prepare()
        try text.write(to: inputConfFile, atomically: true, encoding: .utf8)
    }

    /// Lua and JavaScript files put in Player > scripts, which can't run here.
    static func scripts() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: scriptsFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { ["lua", "js"].contains($0.pathExtension.lowercased()) }
            .map(\.lastPathComponent)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Kura's own buttons, then input.conf's.
    static func all() -> [MPVButton] {
        loadCustom() + buttons(fromInputConf: loadInputConf())
    }

    static func nextID(after buttons: [MPVButton]) -> Int {
        let used = Set(buttons.map(\.id))
        return (1..<inputConfIDs).first { !used.contains($0) } ?? inputConfIDs - 1
    }

    // MARK: - input.conf

    /// Bindings that make a button: ones titled with `#!`, as menus for mpv do, and ones that change
    /// the shaders, as Anime4K's input.conf does (titled by their `show-text`). A line starting with
    /// `#` that still has a `#!` title is a button with no key.
    static func buttons(fromInputConf text: String) -> [MPVButton] {
        var found: [MPVButton] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            var keyless = false
            if line.hasPrefix("#") {
                guard line.contains("#!") else { continue }
                keyless = true
                line = String(line.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)
            }
            var title = ""
            if let marker = unquotedRange(of: "#!", in: line) {
                title = String(line[marker.upperBound...]).trimmingCharacters(in: .whitespaces)
                line = String(line[..<marker.lowerBound])
            }
            if let hash = unquotedRange(of: "#", in: line) { line = String(line[..<hash.lowerBound]) }
            line = line.trimmingCharacters(in: .whitespaces)
            var key = ""
            if !keyless {
                let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
                guard parts.count == 2 else { continue }
                key = String(parts[0])
                line = String(parts[1]).trimmingCharacters(in: .whitespaces)
            }
            guard !line.isEmpty, line.lowercased() != "ignore" else { continue }
            let changesShaders = line.lowercased().contains("glsl-shader")
            guard !title.isEmpty || changesShaders else { continue }
            if title.isEmpty { title = showTextArgument(in: line) ?? key }
            title = title.split(separator: ">").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }.joined(separator: " › ")
            guard !title.isEmpty else { continue }
            found.append(MPVButton(id: inputConfIDs + found.count, title: title, press: line, fromInputConf: true))
        }
        return found
    }

    private static func showTextArgument(in line: String) -> String? {
        for command in commands(in: line) {
            let words = arguments(in: withoutPrefixes(command))
            if words.first == "show-text", words.count > 1 {
                return words[1].contains("${") ? nil : words[1]
            }
        }
        return nil
    }

    // MARK: - Reading a button's lines

    /// Commands that would close or replace what Kura plays, or that talk to scripts, which can't run.
    static let stoppingCommands: Set<String> = [
        "quit", "quit-watch-later", "stop", "loadfile", "loadlist", "playlist-clear", "playlist-remove",
        "playlist-move", "playlist-shuffle", "playlist-unshuffle", "playlist-play-index", "playlist-prev",
        "run", "subprocess", "write-watch-later-config", "delete-watch-later-config", "load-config-file"
    ]
    static let scriptCommands: Set<String> = ["script-binding", "script-message", "script-message-to", "load-script"]
    private static let propertyCommands: Set<String> = ["set", "cycle", "add", "multiply", "cycle-values", "change-list"]
    private static let prefixes: Set<String> = [
        "no-osd", "osd-auto", "osd-bar", "osd-msg", "osd-msg-bar", "raw", "expand-properties", "repeatable",
        "nonrepeatable", "async", "sync", "nonscalable"
    ]

    /// Reads a button's lines. `id` and `isPrimary` fill in `$id` and `$isPrimary`. `folder` and
    /// `shaders` stand for mpv's `~~/` and `~~/shaders/`.
    static func program(
        _ text: String, id: Int, isPrimary: Bool,
        folder: URL = MPVUserConfig.folder, shaders: URL = MPVUserConfig.shadersFolder
    ) -> MPVButtonProgram {
        var program = MPVButtonProgram()
        let filled = text.replacingOccurrences(of: "$isPrimary", with: isPrimary ? "true" : "false")
            .replacingOccurrences(of: "$id", with: String(id))
        for (number, rawLine) in filled.components(separatedBy: .newlines).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix("--") else { continue }
            let read = isLua(line) ? luaActions(line) : commandActions(line)
            switch read {
            case .success(let actions):
                program.actions += actions.map { action in
                    if case .mpv(let command) = action { return .mpv(expandPaths(command, folder: folder, shaders: shaders)) }
                    return action
                }
            case .failure(let reason):
                program.actions = []
                program.problem = String(localized: "Line \(number + 1) \(reason.text)")
                return program
            }
        }
        return program
    }

    nonisolated enum Reason: Error, Equatable {
        case needsLua
        case needsScript
        case stopsPlayer
        case changesKurasOption(String)

        var text: String {
            switch self {
            case .needsLua: String(localized: "needs Lua, which mpv on iPhone and iPad doesn't have.")
            case .needsScript: String(localized: "talks to an mpv script, and scripts can't run on iPhone and iPad.")
            case .stopsPlayer: String(localized: "would close or replace the video Kura is playing.")
            case .changesKurasOption(let name): String(localized: "changes \(name), which Kura needs to show the video.")
            }
        }
    }

    /// Lines that start like Lua, as Aniyomi's buttons are written.
    static func isLua(_ line: String) -> Bool {
        let lua = ["mp.", "aniyomi.", "local ", "function", "if ", "end", "for ", "while ", "return", "print("]
        return lua.contains { line.hasPrefix($0) }
    }

    /// A Lua line that is one call with plain values, such as `mp.set_property("deband", "yes")`.
    static func luaActions(_ rawLine: String) -> Result<[MPVButtonAction], Reason> {
        var line = rawLine.trimmingCharacters(in: .whitespaces)
        if line.hasSuffix(";") { line.removeLast() }
        guard let open = line.firstIndex(of: "("), line.hasSuffix(")") else { return .failure(.needsLua) }
        let name = String(line[..<open])
        guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }),
              let values = luaValues(String(line[line.index(after: open)..<line.index(before: line.endIndex)])) else {
            return .failure(.needsLua)
        }
        func number(_ index: Int) -> String? {
            guard values.count > index, Double(values[index]) != nil else { return nil }
            return values[index]
        }
        switch (name, values.count) {
        case ("mp.command", 1):
            return commandActions(values[0])
        case ("mp.commandv", 1...):
            return commandActions(values.map(quoted).joined(separator: " "))
        case ("mp.set_property", 2), ("mp.set_property_number", 2), ("mp.set_property_bool", 2), ("mp.set_property_native", 2):
            let value = values[1] == "true" ? "yes" : values[1] == "false" ? "no" : values[1]
            return commandActions("set \(quoted(values[0])) \(quoted(value))")
        case ("mp.osd_message", 1...), ("aniyomi.show_text", 1):
            return .success([.showText(values[0])])
        case ("aniyomi.seek_by", 1), ("aniyomi.seek_to", 1), ("aniyomi.seek_by_with_text", 2), ("aniyomi.seek_to_with_text", 2):
            guard let seconds = number(0) else { return .failure(.needsLua) }
            var actions: [MPVButtonAction] = [.mpv("seek \(seconds) \(name.hasPrefix("aniyomi.seek_to") ? "absolute" : "relative")")]
            if values.count == 2 { actions.append(.showText(values[1])) }
            return .success(actions)
        case ("aniyomi.pause", 0): return .success([.mpv("set pause yes")])
        case ("aniyomi.unpause", 0): return .success([.mpv("set pause no")])
        case ("aniyomi.pauseunpause", 0): return .success([.mpv("cycle pause")])
        case ("aniyomi.hide_ui", 0): return .success([.controls(.hide)])
        case ("aniyomi.show_ui", 0): return .success([.controls(.show)])
        case ("aniyomi.toggle_ui", 0): return .success([.controls(.toggle)])
        case ("aniyomi.next_episode", 0): return .success([.nextEpisode])
        case ("aniyomi.set_button_title", 1): return .success([.title(values[0])])
        case ("aniyomi.reset_button_title", 0): return .success([.title(nil)])
        case ("aniyomi.hide_button", 0): return .success([.visibility(.hide)])
        case ("aniyomi.show_button", 0): return .success([.visibility(.show)])
        case ("aniyomi.toggle_button", 0): return .success([.visibility(.toggle)])
        default:
            return .failure(.needsLua)
        }
    }

    /// The values in a Lua call's brackets, when every one is a string, a number, true or false.
    static func luaValues(_ text: String) -> [String]? {
        var values: [String] = []
        var rest = Substring(text)
        while true {
            rest = rest.drop(while: \.isWhitespace)
            if rest.isEmpty { return values.isEmpty ? values : nil }
            if let quote = rest.first, quote == "\"" || quote == "'" {
                var value = ""
                var index = rest.index(after: rest.startIndex)
                var closed = false
                while index < rest.endIndex {
                    let character = rest[index]
                    if character == "\\" {
                        index = rest.index(after: index)
                        guard index < rest.endIndex else { return nil }
                        let escaped = rest[index]
                        value.append(escaped == "n" ? "\n" : escaped == "t" ? "\t" : escaped)
                    } else if character == quote {
                        closed = true
                        break
                    } else {
                        value.append(character)
                    }
                    index = rest.index(after: index)
                }
                guard closed else { return nil }
                values.append(value)
                rest = rest[rest.index(after: index)...]
            } else {
                let token = rest.prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)
                guard token == "true" || token == "false" || Double(token) != nil else { return nil }
                values.append(token)
                rest = rest.dropFirst(rest.prefix { $0 != "," }.count)
            }
            rest = rest.drop(while: \.isWhitespace)
            if rest.isEmpty { return values }
            guard rest.first == "," else { return nil }
            rest = rest.dropFirst()
        }
    }

    /// An mpv command line, split at `;` into commands, each checked.
    static func commandActions(_ line: String) -> Result<[MPVButtonAction], Reason> {
        var actions: [MPVButtonAction] = []
        for command in commands(in: line) {
            let bare = withoutPrefixes(command)
            let words = arguments(in: bare)
            guard let name = words.first?.lowercased() else { continue }
            if name == "ignore" { continue }
            if name == "show-text" {
                if words.count > 1 { actions.append(.showText(words[1])) }
                continue
            }
            if name == "playlist-next" {
                actions.append(.nextEpisode)
                continue
            }
            if scriptCommands.contains(name) { return .failure(.needsScript) }
            if stoppingCommands.contains(name) { return .failure(.stopsPlayer) }
            if propertyCommands.contains(name), words.count > 1, MPVUserConfig.protectedOptions.contains(words[1].lowercased()) {
                return .failure(.changesKurasOption(words[1]))
            }
            actions.append(.mpv(command))
        }
        return .success(actions)
    }

    /// `~~/shaders/` is Kura's Shaders folder and `~~/` its Player folder, as mpv's config folder.
    static func expandPaths(_ text: String, folder: URL, shaders: URL) -> String {
        var result = text.replacingOccurrences(of: "~~/shaders/", with: shaders.path + "/", options: .caseInsensitive)
        result = result.replacingOccurrences(of: "~~/", with: folder.path + "/")
        return result
    }

    // MARK: - mpv's command syntax

    /// The commands in a line, split at each `;` outside quotes.
    static func commands(in line: String) -> [String] {
        var commands: [String] = []
        var current = ""
        var quote: Character?
        var escaped = false
        for character in line {
            if escaped {
                current.append(character)
                escaped = false
                continue
            }
            if character == "\\", quote == "\"" {
                current.append(character)
                escaped = true
                continue
            }
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == ";" {
                commands.append(current)
                current = ""
                continue
            }
            current.append(character)
        }
        commands.append(current)
        return commands.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// A command's words, with quotes taken off.
    static func arguments(in command: String) -> [String] {
        var words: [String] = []
        var current = ""
        var inWord = false
        var quote: Character?
        var escaped = false
        for character in command {
            if escaped {
                current.append(character == "n" ? "\n" : character)
                escaped = false
                continue
            }
            if let open = quote {
                if character == "\\", open == "\"" {
                    escaped = true
                } else if character == open {
                    quote = nil
                } else {
                    current.append(character)
                }
                continue
            }
            if character == "\"" || character == "'" {
                quote = character
                inWord = true
            } else if character.isWhitespace {
                if inWord { words.append(current) }
                current = ""
                inWord = false
            } else {
                current.append(character)
                inWord = true
            }
        }
        if inWord { words.append(current) }
        return words
    }

    static func withoutPrefixes(_ command: String) -> String {
        var words = command.split(maxSplits: 1, whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first, prefixes.contains(first.lowercased()), words.count == 2 {
            words = words[1].split(maxSplits: 1, whereSeparator: \.isWhitespace).map(String.init)
        }
        return words.joined(separator: " ")
    }

    private static func quoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func unquotedRange(of marker: String, in line: String) -> Range<String.Index>? {
        var quote: Character?
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if line[index...].hasPrefix(marker) {
                return index..<line.index(index, offsetBy: marker.count)
            }
            index = line.index(after: index)
        }
        return nil
    }

    /// Buttons to start from.
    static func examples(startingAt id: Int) -> [MPVButton] {
        [
            MPVButton(
                id: id, title: String(localized: "Deband"),
                press: "cycle deband\nshow-text \"Deband: ${deband}\""
            ),
            MPVButton(
                id: id + 1, title: String(localized: "Anime4K"),
                press: """
                change-list glsl-shaders toggle "~~/shaders/Anime4K_Clamp_Highlights.glsl"
                change-list glsl-shaders toggle "~~/shaders/Anime4K_Restore_CNN_M.glsl"
                change-list glsl-shaders toggle "~~/shaders/Anime4K_Upscale_CNN_x2_M.glsl"
                show-text "Anime4K: ${glsl-shaders}"
                """,
                longPress: "change-list glsl-shaders clr \"\"\nshow-text \"Shaders off\""
            ),
            MPVButton(
                id: id + 2, title: "+85 s",
                press: "aniyomi.seek_by_with_text(85, \"+85 s\")",
                longPress: "aniyomi.seek_by_with_text(-85, \"-85 s\")"
            )
        ]
    }
}
