import Foundation

/// Covers of extension titles. Many sites refuse a plain request (hotlink checks, cookies), so a cover
/// is asked for with the extension's headers first, and through the extension when that fails. Covers
/// of saved titles stay on the device, so the Library shows them offline.
nonisolated enum ExtensionCovers {
    nonisolated private final class State: @unchecked Sendable {
        let lock = NSLock()
        /// Request headers by source id.
        var headers: [String: [String: String]] = [:]
        /// Keys of covers that stay on the device.
        var kept: Set<String> = []
    }

    private static let state = State()

    static var directory: URL {
        let directory = ExtensionDataFile.directory.appendingPathComponent("covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func setHeaders(_ headers: [String: [String: String]]) {
        state.lock.withLock { state.headers = headers }
    }

    /// Keeps these covers (source id and address) on the device once loaded.
    static func keep(_ covers: [(String, String)]) {
        state.lock.withLock {
            for cover in covers { state.kept.insert(cover.0 + "|" + cover.1) }
        }
    }

    private static func file(_ sourceID: String, _ url: String) -> URL {
        directory.appendingPathComponent(ExtensionDataFile.hash(sourceID + "|" + url) + ".img")
    }

    // MARK: - Loading

    /// The cover's data, from the device, the site, or the extension.
    static func load(sourceID: String, url: String) async throws -> Data {
        if sourceID.hasPrefix("local.") { return try LocalLibrary.cover(sourceID, path: url) }
        let saved = file(sourceID, url)
        if let data = try? Data(contentsOf: saved), !data.isEmpty { return data }
        let data = try await fetch(sourceID: sourceID, url: url)
        let isKept = state.lock.withLock { state.kept.contains(sourceID + "|" + url) }
        if isKept { try? data.write(to: saved, options: .atomic) }
        return data
    }

    private static func fetch(sourceID: String, url: String) async throws -> Data {
        let address = url.hasPrefix("//") ? "https:" + url : url
        if let target = URL(string: address), target.scheme?.hasPrefix("http") == true {
            var request = URLRequest(url: target, timeoutInterval: 20)
            let headers = state.lock.withLock { state.headers[sourceID] ?? [:] }
            for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200, isImage(data) {
                return data
            }
        }
        try Task.checkCancellation()
        let image: ExtensionImage = try await ExtensionRuntime.shared.call("cover", ["source": sourceID, "url": url])
        return try Data(contentsOf: URL(fileURLWithPath: image.path))
    }

    /// Whether the data starts like an image, rather than an error page.
    private static func isImage(_ data: Data) -> Bool {
        guard data.count > 64 else { return false }
        let start = data.prefix(16)
        let text = (String(bytes: start, encoding: .isoLatin1) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !text.hasPrefix("<!doctype") && !text.hasPrefix("<html") && !text.hasPrefix("{")
    }

    // MARK: - Chosen covers

    static func saveCustom(_ data: Data) -> String? {
        let name = "custom-" + UUID().uuidString + ".img"
        do {
            try data.write(to: directory.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    static func deleteCustom(_ name: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    static func customFile(_ name: String) -> URL? {
        let file = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// What covers take on the device.
    static var bytes: Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}
