import Foundation
import SourceKit

/// Opening, ending and recap times from AniSkip (api.aniskip.com), a list its users keep, for
/// episodes whose extension gives none. AniSkip knows anime by their MyAnimeList ID, which comes
/// from AniList's search by the title.
nonisolated enum AniSkip {
    /// AniSkip's times for an episode whose video gives none of its own.
    static func segments(
        for episode: Anime.Episode, of anime: Anime, video: Anime.Video?, length: Double
    ) async -> [Anime.Video.Segment] {
        guard video?.segments?.isEmpty ?? true, let number = episode.episode else { return [] }
        return await segments(title: anime.title, episode: Double(number), length: length)
    }

    /// The episode's skippable parts, or none when AniSkip doesn't know it or can't be reached.
    /// `length` is the video's duration: AniSkip leaves out times taken from a cut of another length.
    static func segments(title: String, episode: Double, length: Double) async -> [Anime.Video.Segment] {
        guard episode > 0, length > 0, let malID = await MALIDs.shared.id(for: title) else { return [] }
        var components = URLComponents(string: "https://api.aniskip.com/v2/skip-times/\(malID)/\(Self.episodeText(episode))")
        components?.queryItems = ["op", "ed", "mixed-op", "mixed-ed", "recap"].map { URLQueryItem(name: "types[]", value: $0) }
            + [URLQueryItem(name: "episodeLength", value: String(Int(length.rounded())))]
        guard let url = components?.url else { return [] }
        guard let data = try? await fetch(URLRequest(url: url)),
              let response = try? JSONDecoder().decode(SkipTimes.self, from: data),
              response.found else { return [] }
        return response.results.compactMap { result in
            let kind: Anime.Video.Segment.Kind
            switch result.skipType {
            case "op", "mixed-op": kind = .opening
            case "ed", "mixed-ed": kind = .ending
            case "recap": kind = .recap
            default: return nil
            }
            let start = max(result.interval.startTime, 0)
            let end = min(result.interval.endTime, length)
            return end - start >= 5 ? Anime.Video.Segment(kind: kind, start: start, end: end) : nil
        }
        .sorted { $0.start < $1.start }
    }

    /// AniSkip takes whole episode numbers as integers ("12"), and others as they are ("12.5").
    private static func episodeText(_ episode: Double) -> String {
        episode.rounded() == episode ? String(Int(episode)) : String(episode)
    }

    fileprivate static func fetch(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private nonisolated struct SkipTimes: Decodable {
        nonisolated struct Result: Decodable {
            nonisolated struct Interval: Decodable {
                let startTime: Double
                let endTime: Double
            }

            let interval: Interval
            let skipType: String
        }

        let found: Bool
        let results: [Result]
    }
}

/// MyAnimeList IDs of titles, looked up once on AniList and remembered for the app's run.
private actor MALIDs {
    static let shared = MALIDs()

    private var known: [String: Int?] = [:]

    func id(for title: String) async -> Int? {
        let name = Self.searchName(title)
        guard !name.isEmpty else { return nil }
        if let id = known[name] { return id }
        let id = await Self.lookUp(name)
        known[name] = id
        return id
    }

    /// The title without what extensions add to it: "(Dub)", "[Uncensored]", "- Episode 3" and the like.
    static func searchName(_ title: String) -> String {
        var name = title
        for pattern in [#"\s*[\(\[][^\)\]]*[\)\]]"#, #"\s+-\s+Episode\s+\d+.*$"#] {
            name = name.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func lookUp(_ name: String) async -> Int? {
        guard let url = URL(string: "https://graphql.anilist.co") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let body: [String: Any] = [
            "query": "query ($search: String) { Media(search: $search, type: ANIME) { idMal } }",
            "variables": ["search": name]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let data = try? await AniSkip.fetch(request),
              let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return response.data.media?.idMal
    }

    private nonisolated struct Response: Decodable {
        nonisolated struct Payload: Decodable {
            nonisolated struct Media: Decodable {
                let idMal: Int?
            }

            let media: Media?

            enum CodingKeys: String, CodingKey {
                case media = "Media"
            }
        }

        let data: Payload
    }
}
