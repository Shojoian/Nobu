import SourceKit
import SwiftUI

/// Searches OpenSubtitles from the player. OpenSubtitles answers apps with an API key, which the user
/// creates for free and enters under Settings > Trackers > Client IDs.
nonisolated enum OpenSubtitles {
    nonisolated struct Result: Identifiable, Sendable, Hashable {
        let fileID: Int
        let name: String
        let language: String
        let downloads: Int

        var id: Int { fileID }
    }

    nonisolated enum Failure: LocalizedError {
        case noKey
        case http(Int)

        var errorDescription: String? {
            switch self {
            case .noKey:
                String(localized: "Add an OpenSubtitles API key under Settings > Trackers > Client IDs to search subtitles.")
            case .http(let code):
                String(localized: "OpenSubtitles answered with error \(code).")
            }
        }
    }

    private static let api = "https://api.opensubtitles.com/api/v1"

    private static func request(_ path: String, query: [String: String] = [:], body: [String: Any]? = nil) throws -> URLRequest {
        let key = AppCredentials.openSubtitlesAPIKey
        guard !key.isEmpty else { throw Failure.noKey }
        var components = URLComponents(string: api + path)!
        if !query.isEmpty {
            // OpenSubtitles redirects requests whose parameters aren't sorted.
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value.lowercased()) }
        }
        var request = URLRequest(url: components.url!)
        request.setValue(key, forHTTPHeaderField: "Api-Key")
        request.setValue("Nobuyomi v1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    private static func load(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    static func search(title: String, episode: Int?, languages: String) async throws -> [Result] {
        var query = ["query": title, "languages": languages]
        if let episode { query["episode_number"] = String(episode) }
        let json = try await load(request("/subtitles", query: query))
        let items = json["data"] as? [[String: Any]] ?? []
        return items.flatMap { item -> [Result] in
            let attributes = item["attributes"] as? [String: Any] ?? [:]
            let files = attributes["files"] as? [[String: Any]] ?? []
            return files.compactMap { file in
                guard let id = (file["file_id"] as? NSNumber)?.intValue else { return nil }
                return Result(
                    fileID: id,
                    name: (attributes["release"] as? String) ?? (file["file_name"] as? String) ?? "",
                    language: (attributes["language"] as? String) ?? "",
                    downloads: (attributes["download_count"] as? NSNumber)?.intValue ?? 0
                )
            }
        }
    }

    /// The address to download a result's file from, which OpenSubtitles makes for each download.
    static func link(for result: Result) async throws -> URL {
        let json = try await load(request("/download", body: ["file_id": result.fileID, "sub_format": "srt"]))
        guard let link = (json["link"] as? String).flatMap(URL.init(string:)) else { throw Failure.http(0) }
        return link
    }
}

/// The player's subtitle search: results for the title and episode, one tap to use one.
struct OpenSubtitlesSheet: View {
    let title: String
    let episode: Int?
    let choose: (Anime.Subtitle) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var languages = Locale.current.language.languageCode?.identifier ?? "en"
    @State private var results: [OpenSubtitles.Result] = []
    @State private var error: String?
    @State private var loading = false
    @State private var downloading: Int?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Title", text: $query)
                        .onSubmit { Task { await search() } }
                    TextField("Languages, such as en,es", text: $languages)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await search() } }
                } footer: {
                    if let episode { Text("Episode \(episode)") }
                }
                if let error {
                    Text(error).foregroundStyle(.secondary)
                }
                ForEach(results) { result in
                    Button {
                        Task { await use(result) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name).lineLimit(2)
                                Text("\(result.language.uppercased()) · \(result.downloads) downloads")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if downloading == result.fileID { ProgressView() }
                        }
                    }
                    .disabled(downloading != nil)
                }
            }
            .overlay { if loading { ProgressView() } }
            .navigationTitle("Search Subtitles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Search") { Task { await search() } }
                        .disabled(query.isEmpty || loading)
                }
            }
            .task {
                query = title
                await search()
            }
        }
    }

    private func search() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            results = try await OpenSubtitles.search(title: query, episode: episode, languages: languages)
            if results.isEmpty { error = String(localized: "No subtitles found.") }
        } catch {
            results = []
            self.error = error.localizedDescription
        }
    }

    private func use(_ result: OpenSubtitles.Result) async {
        downloading = result.fileID
        defer { downloading = nil }
        do {
            let link = try await OpenSubtitles.link(for: result)
            choose(Anime.Subtitle(url: link.absoluteString, language: result.language, format: "srt"))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
