import Nuke
import NukeUI
import SwiftUI

/// Titles like this one, from AniList's recommendations: tap one to search your extensions for it.
struct SimilarTitlesSection: View {
    let title: String
    let isAnime: Bool
    var readerFactory: MediaDetailReaderViewFactory?

    @AppStorage(SimilarTitles.settingKey) private var enabled = true
    @State private var similar: [DiscoverMedia] = []
    @State private var searching: SearchRequest?

    private struct SearchRequest: Identifiable {
        let query: String
        var id: String { query }
    }

    var body: some View {
        Group {
            if enabled && !similar.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Similar Titles")
                        .font(.headline)
                        .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(similar) { media in
                                Button {
                                    searching = SearchRequest(query: media.title)
                                } label: {
                                    card(media)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    Text("From AniList. Tap one to look for it in your extensions.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                }
            }
        }
        .task(id: title) {
            guard enabled else { return }
            similar = await SimilarTitles.find(title: title, isAnime: isAnime)
        }
        .sheet(item: $searching) { request in
            ExtensionGlobalSearchView(readerFactory: readerFactory, showsDone: true, initialQuery: request.query)
        }
    }

    private func card(_ media: DiscoverMedia) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LazyImage(url: media.coverImage.flatMap { URL(string: $0) }) { state in
                if let image = state.image {
                    image.resizable().scaledToFill()
                } else {
                    Color.secondary.opacity(0.15)
                }
            }
            .processors([.resize(width: 200)])
            .frame(width: 96, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(media.title)
                .font(.caption)
                .lineLimit(2)
                .frame(width: 96, alignment: .leading)
        }
    }
}

/// Finds a title on AniList and returns what its users recommend with it.
enum SimilarTitles {
    static let settingKey = "kura.similarTitles"
    private static var cache: [String: [DiscoverMedia]] = [:]

    static func find(title: String, isAnime: Bool) async -> [DiscoverMedia] {
        let key = (isAnime ? "a|" : "m|") + title.lowercased()
        if let cached = cache[key] { return cached }
        let manager = DiscoverManager.shared
        guard let match = try? await manager.search(query: title, type: isAnime ? .anime : .manga, perPage: 3).media
            .first(where: { SimilarTitles.isSameTitle($0, title) }),
              let details = try? await manager.fetchMediaDetails(id: match.id) else {
            cache[key] = []
            return []
        }
        let found = Array((details.recommendations ?? []).prefix(12))
        cache[key] = found
        return found
    }

    /// Whether an AniList result is the title itself, by any of its names, ignoring case and marks.
    nonisolated static func isSameTitle(_ media: DiscoverMedia, _ title: String) -> Bool {
        let wanted = normalized(title)
        guard !wanted.isEmpty else { return false }
        let names = [media.title, media.titleEnglish, media.titleRomaji, media.titleNative].compactMap { $0 } + media.synonyms
        return names.contains { normalized($0) == wanted }
    }

    nonisolated static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }
}
