import Foundation

/// Links to a title on a source's own site, pasted into Search (as Mihon and its forks open them).
nonisolated enum SourceLinks {
    /// The link, if the text is a web address and nothing more.
    static func link(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(" "), let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host() != nil else { return nil }
        return url
    }

    private static func site(_ host: String) -> String {
        let lowered = host.lowercased()
        return lowered.hasPrefix("www.") ? String(lowered.dropFirst(4)) : lowered
    }

    /// Whether the link is on the site at `base`, or a part of it (`m.`, `www.`).
    static func matches(_ link: URL, base: String?) -> Bool {
        guard let base, let baseHost = URL(string: base)?.host(), let host = link.host() else { return false }
        let left = site(host), right = site(baseHost)
        return left == right || left.hasSuffix("." + right) || right.hasSuffix("." + left)
    }

    /// The link's path and query, as a source keeps a title's address.
    static func path(_ link: URL) -> String? {
        guard var components = URLComponents(url: link, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = nil
        components.host = nil
        components.port = nil
        components.user = nil
        components.password = nil
        components.fragment = nil
        let path = components.string ?? ""
        return path.isEmpty || path == "/" ? nil : path
    }

    static func entry(_ entry: ExtensionEntry, url: String) -> ExtensionEntry {
        var copy = ExtensionEntry(
            url: url, title: entry.title, thumbnailUrl: entry.thumbnailUrl, author: entry.author, artist: entry.artist,
            description: entry.description, genres: entry.genres, status: entry.status, initialized: entry.initialized,
            memo: entry.memo
        )
        copy.hasSeasons = entry.hasSeasons
        copy.seasonNumber = entry.seasonNumber
        return copy
    }
}
