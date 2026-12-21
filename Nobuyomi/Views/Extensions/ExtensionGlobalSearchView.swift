import Observation
import SwiftUI

/// The Search tab: one query across every installed source in an enabled language, each source's results
/// in a row, filled in as sources answer.
struct ExtensionGlobalSearchView: View {
    var readerFactory: MediaDetailReaderViewFactory?
    /// Shown as a sheet: a Done button closes it.
    var showsDone = false
    /// Searched for when the page opens.
    var initialQuery: String?
    @Environment(\.dismiss) private var dismiss

    @State private var model = GlobalSearchModel()
    @State private var store = ExtensionStore.shared
    @State private var query = ""
    @State private var kind: ExtensionKind?
    /// Sources that found nothing or failed are folded into one line until it is opened.
    @State private var showingEmptySources = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Picker("Kind", selection: $kind) {
                        Text("All").tag(ExtensionKind?.none)
                        Text("Anime").tag(ExtensionKind?.some(.anime))
                        Text("Manga").tag(ExtensionKind?.some(.manga))
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    if model.query.isEmpty {
                        if RecentSearches.shared.terms.isEmpty {
                            emptyState
                        } else {
                            RecentSearchesSection { term in
                                query = term
                                run(term)
                            }
                        }
                    } else {
                        if model.isSearching {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Searched \(model.finishedCount) of \(model.results.count) sources")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 16)
                        }
                        ForEach(model.orderedResults.filter { !$0.entries.isEmpty || $0.isLoading }) { result in
                            SourceResultsRow(result: result, readerFactory: readerFactory)
                        }
                        emptySources
                    }
                }
                .padding(.vertical, 12)
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(showsDone ? .inline : .automatic)
            .toolbar {
                if showsDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .searchable(text: $query, prompt: Text("Search all your extensions"))
            .onSubmit(of: .search) { run(query) }
            .onChange(of: kind) { newKind in
                if !model.query.isEmpty { model.search(model.query, kind: newKind) }
            }
            .task {
                await store.bootstrap()
                if let initialQuery, !initialQuery.isEmpty, model.query.isEmpty {
                    query = initialQuery
                    model.search(initialQuery, kind: kind)
                }
            }
        }
    }

    /// One line for the sources that answered with nothing or an error; tapping it lists them.
    @ViewBuilder
    private var emptySources: some View {
        let empty = model.orderedResults.filter { $0.entries.isEmpty && !$0.isLoading }
        if !empty.isEmpty {
            Button {
                withAnimation(.snappy) { showingEmptySources.toggle() }
            } label: {
                HStack(spacing: 6) {
                    if empty.count == 1 { Text("1 source found nothing") } else { Text("\(empty.count) sources found nothing") }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(showingEmptySources ? 180 : 0))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showingEmptySources {
                ForEach(empty) { result in
                    SourceResultsRow(result: result, readerFactory: readerFactory)
                }
            }
        }
    }

    /// Searches every source, and keeps the words for the Recent list.
    private func run(_ text: String) {
        RecentSearches.shared.add(text)
        model.search(text, kind: kind)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.nobuAccent)
            Text("Search every extension at once")
                .font(.headline)
            Text("Results come from the installed sources in your enabled languages. Change languages in Browse.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 60)
    }
}

/// One source's titles in a row: a search's results, or a Feed row.
struct SourceResultsRow: View {
    let result: GlobalSearchModel.SourceResult
    /// The row's heading; the source's name when nil.
    var title: String?
    var readerFactory: MediaDetailReaderViewFactory?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title ?? result.source.name)
                    .font(.headline)
                LanguageBadge(language: result.source.lang)
                Spacer()
                if result.isLoading {
                    ProgressView()
                } else if let error = result.error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if result.entries.isEmpty {
                    Text("No results")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)

            if !result.entries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(result.entries) { entry in
                            NavigationLink {
                                ExtensionEntryView(source: result.source, entry: entry, readerFactory: readerFactory)
                            } label: {
                                EntryCover(entry: entry, source: result.source)
                                    .frame(width: 112)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}

/// Runs one query across sources, one at a time (the extension host runs one call at a time).
@Observable
final class GlobalSearchModel {
    struct SourceResult: Identifiable {
        let source: ExtensionSource
        var entries: [ExtensionEntry] = []
        var error: String?
        var isLoading = true
        var id: String { source.id }
    }

    private(set) var query = ""
    private(set) var results: [SourceResult] = []
    private(set) var isSearching = false
    private var generation = 0
    private var task: Task<Void, Never>?

    var finishedCount: Int { results.filter { !$0.isLoading }.count }

    /// Sources with results first, then those still searching, then empty ones and failures.
    var orderedResults: [SourceResult] {
        results.enumerated().sorted { lhs, rhs in
            let left = rank(lhs.element), right = rank(rhs.element)
            return left != right ? left < right : lhs.offset < rhs.offset
        }.map(\.element)
    }

    private func rank(_ result: SourceResult) -> Int {
        if !result.entries.isEmpty { return 0 }
        if result.isLoading { return 1 }
        return result.error == nil ? 2 : 3
    }

    func search(_ text: String, kind: ExtensionKind?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        task?.cancel()
        generation += 1
        let current = generation
        query = trimmed

        let store = ExtensionStore.shared
        let languages = ContentLanguagePreferences.shared
        let searchable = store.sources
            .filter { (kind == nil || $0.kind == kind) && languages.isEnabled($0.lang) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        // A link to a title on a source's site opens that title from the sources for that site.
        let link = SourceLinks.link(trimmed)
        let linkedSources = link.map { link in store.sources.filter { SourceLinks.matches(link, base: $0.baseUrl) } } ?? []
        let sources = linkedSources.isEmpty ? searchable : linkedSources
        results = sources.map { SourceResult(source: $0) }
        isSearching = !sources.isEmpty

        task = Task {
            for (index, source) in sources.enumerated() {
                if Task.isCancelled || generation != current { return }
                var entries: [ExtensionEntry] = []
                var failure: String?
                do {
                    if let link, !linkedSources.isEmpty {
                        entries = try await store.linked(source, link: link).map { [$0] } ?? []
                    } else {
                        entries = try await store.browse(
                            source, mode: .search, query: trimmed, page: 1, passesChallenges: false
                        ).entries
                    }
                } catch is CancellationError {
                    return
                } catch {
                    failure = CloudflareChallengeButton.url(from: error) != nil
                        ? String(localized: "Needs verification")
                        : String(localized: "Failed")
                }
                guard generation == current, results.indices.contains(index) else { return }
                results[index].entries = entries
                results[index].error = failure
                results[index].isLoading = false
            }
            if generation == current { isSearching = false }
        }
    }
}
