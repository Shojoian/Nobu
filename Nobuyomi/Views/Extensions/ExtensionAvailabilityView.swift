import Observation
import SwiftUI

/// Which installed extensions have a title. Every source of the title's kind, in an enabled language, is
/// searched for its name, and each source's closest match is listed as results come in.
struct ExtensionAvailabilitySection: View {
    /// The title's names, most likely first (English, romaji, native, synonyms).
    let titles: [String]
    let kind: ExtensionKind
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var model = ExtensionAvailabilityModel()
    @State private var store = ExtensionStore.shared
    @State private var showsMisses = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(kind == .anime ? "Watch on Your Extensions" : "Read on Your Extensions")
                    .font(.title3.weight(.bold))
                Spacer()
                if model.isSearching {
                    ProgressView()
                    Text("\(model.searchedCount)/\(model.totalCount)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else if model.totalCount > 0 {
                    Button {
                        Task { await model.search(titles: titles, kind: kind, force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel(Text("Search Again"))
                }
            }
            .padding(.horizontal, 16)

            content
        }
        .task(id: titles.first ?? "") {
            await model.search(titles: titles, kind: kind)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.status {
        case .notBundled:
            note("Extensions aren't available in this build.")
        case .failed(let message):
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        case .idle, .starting:
            HStack(spacing: 10) {
                ProgressView()
                Text("Starting the extension runtime…")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
        case .ready:
            if model.totalCount == 0 && !model.isSearching {
                note(kind == .anime
                     ? "Install anime extensions in Browse to find where to watch this."
                     : "Install manga extensions in Browse to find where to read this.")
            } else {
                results
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        if model.hits.isEmpty && !model.isSearching {
            note("None of your extensions has this title. It may be listed under another name: search a source in Browse.")
        }
        VStack(spacing: 10) {
            ForEach(model.hits) { hit in
                NavigationLink {
                    ExtensionEntryView(source: hit.source, entry: hit.entry, readerFactory: readerFactory)
                } label: {
                    AvailabilityRow(hit: hit)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)

        if !model.misses.isEmpty && !model.isSearching {
            DisclosureGroup(isExpanded: $showsMisses) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.misses, id: \.source.id) { miss in
                        HStack {
                            Text(miss.source.name)
                            Text(miss.source.lang.uppercased())
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(miss.reason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("Not found on \(model.misses.count) sources")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
    }
}

private struct AvailabilityRow: View {
    let hit: ExtensionAvailabilityModel.Hit

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: hit.entry.thumbnailUrl, source: hit.source)
                .frame(width: 46, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    ExtensionIcon(url: ExtensionStore.shared.iconURL(for: hit.source.packageName), kind: hit.source.kind)
                        .frame(width: 18, height: 18)
                    Text(hit.source.name)
                        .font(.subheadline.weight(.semibold))
                }
                Text(hit.entry.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    LanguageBadge(language: hit.source.lang)
                    if hit.score >= 0.99 {
                        Text("Exact match")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    } else {
                        Text("Close match")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A small capsule with a source language code ("EN", "ALL").
struct LanguageBadge: View {
    let language: String

    var body: some View {
        Text(language.uppercased())
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .foregroundStyle(Color.accentColor)
    }
}

/// Searches installed sources for a title, one source at a time (the extension host runs one call at a
/// time anyway), publishing each source's result as it arrives.
@Observable
final class ExtensionAvailabilityModel {
    struct Hit: Identifiable {
        let source: ExtensionSource
        let entry: ExtensionEntry
        let score: Double
        var id: String { source.id + "|" + entry.url }
    }

    struct Miss {
        let source: ExtensionSource
        let reason: String
    }

    private(set) var hits: [Hit] = []
    private(set) var misses: [Miss] = []
    private(set) var isSearching = false
    private(set) var searchedCount = 0
    private(set) var totalCount = 0

    /// A match at least this close counts.
    private static let threshold = 0.62

    /// Finished searches of this launch, by names and the sources searched. Coming back to a title
    /// shows its results again; installing an extension or changing languages searches anew.
    private static var finished: [String: (hits: [Hit], misses: [Miss])] = [:]

    /// Searches every source for the title. Unless `force` (the Search Again button), a search this
    /// launch already finished is shown instead.
    func search(titles: [String], kind: ExtensionKind, force: Bool = false) async {
        let store = ExtensionStore.shared
        await store.bootstrap()
        guard store.status == .ready else { return }
        let names = Self.distinctNames(titles)
        guard let primary = names.first else { return }
        let preferences = ContentLanguagePreferences.shared
        let sources = store.sources.filter { $0.kind == kind && !$0.isLocal && preferences.isEnabled($0.lang) }
        let cacheKey = (["\(kind)"] + names + sources.map(\.id)).joined(separator: "\u{1F}")
        if !force, let done = Self.finished[cacheKey] {
            hits = done.hits
            misses = done.misses
            totalCount = sources.count
            searchedCount = sources.count
            return
        }

        hits = []
        misses = []
        searchedCount = 0
        totalCount = sources.count
        isSearching = true
        defer { isSearching = false }

        for source in sources {
            if Task.isCancelled { return }
            var best: (entry: ExtensionEntry, score: Double)?
            var failure: String?
            // The main name first; another name only when the first finds nothing close.
            for name in names.prefix(2) where (best?.score ?? 0) < Self.threshold {
                do {
                    let page = try await store.browse(source, mode: .search, query: name, page: 1, passesChallenges: false)
                    for entry in page.entries.prefix(20) {
                        let score = Self.similarity(entry.title, names)
                        if score > (best?.score ?? 0) { best = (entry, score) }
                    }
                } catch is CancellationError {
                    return
                } catch {
                    failure = Self.shortReason(error)
                }
                if name == primary, failure != nil { break }
            }
            searchedCount += 1
            if let best, best.score >= Self.threshold {
                hits.append(Hit(source: source, entry: best.entry, score: best.score))
                hits.sort { $0.score > $1.score }
            } else {
                misses.append(Miss(source: source, reason: failure ?? String(localized: "No match")))
            }
        }
        // Only a search that reached every source is kept; one left halfway starts over.
        guard !Task.isCancelled else { return }
        Self.finished[cacheKey] = (hits, misses)
    }

    // MARK: - Matching

    private static func distinctNames(_ titles: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for title in titles {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = normalized(trimmed)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    /// 1 for the same title, less the more the words differ.
    static func similarity(_ candidate: String, _ names: [String]) -> Double {
        let lhs = normalized(candidate)
        guard !lhs.isEmpty else { return 0 }
        var best = 0.0
        for name in names {
            let rhs = normalized(name)
            guard !rhs.isEmpty else { continue }
            if lhs == rhs { return 1 }
            if lhs.hasPrefix(rhs) || rhs.hasPrefix(lhs) {
                let ratio = Double(min(lhs.count, rhs.count)) / Double(max(lhs.count, rhs.count))
                best = max(best, 0.7 + 0.25 * ratio)
                continue
            }
            let lhsWords = Set(lhs.split(separator: " "))
            let rhsWords = Set(rhs.split(separator: " "))
            let union = lhsWords.union(rhsWords).count
            if union > 0 {
                best = max(best, Double(lhsWords.intersection(rhsWords).count) / Double(union))
            }
        }
        return best
    }

    /// Lowercase letters and digits, words separated by single spaces; "season", "the" and punctuation dropped.
    static func normalized(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let cleaned = String(folded.map { character -> Character in
            character.isLetter || character.isNumber ? character : " "
        })
        let ignored: Set<String> = ["the", "a", "season", "tv"]
        let words = cleaned.split(separator: " ").map { String($0) }.filter { !ignored.contains($0) }
        return words.joined(separator: " ")
    }

    private static func shortReason(_ error: Error) -> String {
        if CloudflareChallengeButton.url(from: error) != nil {
            return String(localized: "Needs verification")
        }
        let message = error.localizedDescription
        return message.count > 40 ? String(message.prefix(40)) + "…" : message
    }
}
