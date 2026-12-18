import Foundation

/// AniList's forum threads about a title, read without an account.
nonisolated enum AniListDiscussions {
    nonisolated struct Media: Decodable, Identifiable, Hashable, Sendable {
        nonisolated struct Title: Decodable, Hashable, Sendable {
            let userPreferred: String?
            let romaji: String?
            let english: String?
        }
        nonisolated struct Cover: Decodable, Hashable, Sendable {
            let medium: String?
        }
        nonisolated struct StartDate: Decodable, Hashable, Sendable {
            let year: Int?
        }

        let id: Int
        let title: Title
        let coverImage: Cover?
        let format: String?
        let startDate: StartDate?

        var name: String { title.userPreferred ?? title.romaji ?? title.english ?? "" }
        var names: [String] { [title.userPreferred, title.romaji, title.english].compactMap { $0 } }
    }

    nonisolated struct User: Decodable, Hashable, Sendable {
        nonisolated struct Avatar: Decodable, Hashable, Sendable {
            let medium: String?
        }

        let name: String
        let avatar: Avatar?
    }

    nonisolated struct Thread: Decodable, Identifiable, Hashable, Sendable {
        let id: Int
        let title: String?
        let replyCount: Int?
        let likeCount: Int?
        let createdAt: Int?
        let siteUrl: String?
        let user: User?
    }

    nonisolated struct Comment: Identifiable, Hashable, Sendable {
        let id: Int
        let text: String
        let author: String
        let avatar: URL?
        let likes: Int
        let date: Date?
        /// How deep in a chain of replies; 0 answers the thread.
        let depth: Int

        var content: CommentContent {
            CommentContent(
                author: author,
                avatar: avatar,
                time: date.map { $0.formatted(.relative(presentation: .named)) } ?? "",
                likes: likes > 0 ? String(likes) : "",
                text: text,
                images: [],
                depth: depth
            )
        }
    }

    nonisolated struct Page<Value: Sendable>: Sendable {
        let values: [Value]
        let hasMore: Bool
    }

    nonisolated struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: - Queries

    static func search(_ title: String, anime: Bool = false) async throws -> [Media] {
        let query = """
        query($q:String,$t:MediaType){Page(perPage:10){media(search:$q,type:$t){id title{userPreferred romaji english} coverImage{medium} format startDate{year}}}}
        """
        let data = try await send(query, ["q": title, "t": anime ? "ANIME" : "MANGA"])
        return try JSONDecoder().decode(Response<MediaPage>.self, from: data).data.page.media
    }

    /// Threads about the title, the liveliest first. `about` narrows them, such as "Chapter 3" or "Episode 3".
    static func threads(mediaID: Int, page: Int, about: String? = nil) async throws -> Page<Thread> {
        let query = """
        query($id:Int,$p:Int,$s:String){Page(page:$p,perPage:25){pageInfo{hasNextPage} threads(mediaCategoryId:$id,search:$s,sort:REPLIED_AT_DESC){id title replyCount likeCount createdAt siteUrl user{name avatar{medium}}}}}
        """
        var variables: [String: Any] = ["id": mediaID, "p": page]
        if let about { variables["s"] = about }
        let data = try await send(query, variables)
        let result = try JSONDecoder().decode(Response<ThreadPage>.self, from: data).data.page
        return Page(values: result.threads, hasMore: result.pageInfo.hasNextPage)
    }

    static func comments(threadID: Int, page: Int) async throws -> Page<Comment> {
        let query = """
        query($id:Int,$p:Int){Page(page:$p,perPage:25){pageInfo{hasNextPage} threadComments(threadId:$id,sort:ID){id comment likeCount createdAt user{name avatar{medium}} childComments}}}
        """
        let data = try await send(query, ["id": threadID, "p": page])
        // Replies come as free-form JSON.
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = root["data"] as? [String: Any], let found = body["Page"] as? [String: Any] else {
            throw Failure(message: String(localized: "AniList returned something unexpected."))
        }
        let list = found["threadComments"] as? [[String: Any]] ?? []
        let hasMore = (found["pageInfo"] as? [String: Any])?["hasNextPage"] as? Bool ?? false
        return Page(values: list.flatMap { flatten($0, depth: 0) }, hasMore: hasMore)
    }

    /// The thread's own text.
    static func body(threadID: Int) async throws -> String {
        let data = try await send("query($id:Int){Thread(id:$id){body}}", ["id": threadID])
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let thread = (root?["data"] as? [String: Any])?["Thread"] as? [String: Any]
        return plain(thread?["body"] as? String ?? "")
    }

    private static func flatten(_ value: [String: Any], depth: Int) -> [Comment] {
        guard let id = value["id"] as? Int else { return [] }
        let user = value["user"] as? [String: Any]
        let avatar = (user?["avatar"] as? [String: Any])?["medium"] as? String
        let comment = Comment(
            id: id,
            text: plain(value["comment"] as? String ?? ""),
            author: user?["name"] as? String ?? "",
            avatar: avatar.flatMap { URL(string: $0) },
            likes: value["likeCount"] as? Int ?? 0,
            date: (value["createdAt"] as? Int).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            depth: depth
        )
        let replies = value["childComments"] as? [[String: Any]] ?? []
        return [comment] + replies.flatMap { flatten($0, depth: depth + 1) }
    }

    /// AniList's markup without images, videos and HTML. Spoilers stay marked as `~!…!~`.
    static func plain(_ text: String) -> String {
        var result = text
        let replacements: [(String, String)] = [
            (#"(?i)(img|webm|youtube)[0-9%]*\([^)]*\)"#, ""),
            (#"!\[[^\]]*\]\([^)]*\)"#, ""),
            (#"(?i)<br\s*/?>"#, "\n"),
            (#"<[^>]+>"#, ""),
            (#"~~~"#, ""),
            (#"(?m)^#{1,6}\s*"#, ""),
            (#"\n{3,}"#, "\n\n")
        ]
        for (pattern, replacement) in replacements {
            result = result.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        for (entity, character) in [("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&")] {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A text's parts, spoilers apart.
    static func parts(_ text: String) -> [(text: String, isSpoiler: Bool)] {
        var parts: [(String, Bool)] = []
        var rest = Substring(text)
        while let start = rest.range(of: "~!"), let end = rest.range(of: "!~", range: start.upperBound..<rest.endIndex) {
            parts.append((String(rest[..<start.lowerBound]), false))
            parts.append((String(rest[start.upperBound..<end.lowerBound]), true))
            rest = rest[end.upperBound...]
        }
        parts.append((String(rest), false))
        return parts
            .map { ($0.0.trimmingCharacters(in: .whitespacesAndNewlines), $0.1) }
            .filter { !$0.0.isEmpty }
    }

    // MARK: - Transport

    private nonisolated struct Response<Value: Decodable>: Decodable {
        let data: Value
    }

    private nonisolated struct MediaPage: Decodable {
        nonisolated struct Content: Decodable { let media: [Media] }
        let page: Content
        private enum CodingKeys: String, CodingKey { case page = "Page" }
    }

    private nonisolated struct PageInfo: Decodable { let hasNextPage: Bool }

    private nonisolated struct ThreadPage: Decodable {
        nonisolated struct Content: Decodable {
            let pageInfo: PageInfo
            let threads: [Thread]
        }
        let page: Content
        private enum CodingKeys: String, CodingKey { case page = "Page" }
    }

    private static func send(_ query: String, _ variables: [String: Any]) async throws -> Data {
        guard let url = URL(string: "https://graphql.anilist.co") else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 429 { throw Failure(message: String(localized: "AniList asks to wait a minute before loading more.")) }
            throw Failure(message: String(localized: "AniList answered with an error (\(status))."))
        }
        return data
    }
}
