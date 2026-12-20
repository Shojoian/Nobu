import Foundation

/// The person's own settings for the second video engine: an mpv.conf and GLSL shaders (such as
/// Anime4K), kept in Files under Player, so they can be added and edited there too.
nonisolated enum MPVUserConfig {
    /// Options the app sets to show the video inside itself; a line that changes one is skipped.
    static let protectedOptions: Set<String> = [
        "wid", "vo", "gpu-api", "gpu-context", "config", "config-dir", "terminal", "idle", "osc",
        "input-default-bindings", "input-vo-keyboard", "tls-ca-file"
    ]
    static let shaderExtensions: Set<String> = ["glsl", "hook"]
    static let selectedShadersKey = "kura.mpvShaders"

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Player", isDirectory: true)
    }
    static var configFile: URL { folder.appendingPathComponent("mpv.conf") }
    static var shadersFolder: URL { folder.appendingPathComponent("Shaders", isDirectory: true) }

    /// Makes the folders, so they show in Files before anything is put there.
    static func prepare() {
        try? FileManager.default.createDirectory(at: shadersFolder, withIntermediateDirectories: true)
    }

    static func loadConfig() -> String {
        (try? String(contentsOf: configFile, encoding: .utf8)) ?? ""
    }

    static func saveConfig(_ text: String) throws {
        prepare()
        try text.write(to: configFile, atomically: true, encoding: .utf8)
    }

    /// The mpv options in an mpv.conf: `name=value` lines, a bare `name` meaning yes, with `#`
    /// comments and blank lines skipped, and the app's own options left alone.
    static func options(fromConfig text: String) -> [(String, String)] {
        text.split(whereSeparator: \.isNewline).compactMap { rawLine in
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if let hash = line.firstIndex(of: "#") { line = String(line[..<hash]).trimmingCharacters(in: .whitespaces) }
            guard !line.isEmpty, !line.hasPrefix("[") else { return nil }
            if line.hasPrefix("--") { line.removeFirst(2) }
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let name = parts.first?.lowercased(), !name.isEmpty, !protectedOptions.contains(name) else { return nil }
            var value = parts.count > 1 ? parts[1] : "yes"
            if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") { value = String(value.dropFirst().dropLast()) }
            return (name, value)
        }
    }

    /// Shader files in the Shaders folder, by name.
    static func availableShaders() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: shadersFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { shaderExtensions.contains($0.pathExtension.lowercased()) }
            .map(\.lastPathComponent)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The shaders the person turned on, in the order they run.
    static func selectedShaders(in defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: selectedShadersKey) ?? []
    }

    static func setSelectedShaders(_ names: [String], in defaults: UserDefaults = .standard) {
        defaults.set(names, forKey: selectedShadersKey)
    }

    /// mpv's `glsl-shaders` value for the chosen shaders that are still in the folder.
    static func shaderOption(selected: [String], available: [String], folder: URL) -> (String, String)? {
        let present = selected.filter { available.contains($0) }
        guard !present.isEmpty else { return nil }
        return ("glsl-shaders", present.map { folder.appendingPathComponent($0).path }.joined(separator: ":"))
    }

    /// Everything the person added, to set after the app's own options.
    static func currentOptions() -> [(String, String)] {
        var options = Self.options(fromConfig: loadConfig())
        if let shaders = shaderOption(selected: selectedShaders(), available: availableShaders(), folder: shadersFolder) {
            options.removeAll { $0.0 == "glsl-shaders" }
            options.append(shaders)
        }
        return options
    }
}
