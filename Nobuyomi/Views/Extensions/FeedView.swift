import Observation
import SwiftUI

/// The Feed: the latest titles of the sources you chose, and your saved searches, one row each,
/// filled in as the sources answer.
struct FeedView: View {
    var readerFactory: MediaDetailReaderViewFactory?
    @State private var feed = SourceFeed.shared
    @State private var model = FeedModel()
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if feed.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "newspaper")
                            .font(.system(size: 48))
                            .foregroundStyle(Color.nobuAccent)
                        Text("Your feed is empty")
                            .font(.headline)
                        Text("Add sources and saved searches, and their newest titles show here together.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Add to Feed") { editing = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 32)
                    .padding(.top, 60)
                }
                ForEach(model.rows) { row in
                    SourceResultsRow(result: row.result, title: row.title, readerFactory: readerFactory)
                }
            }
            .padding(.vertical, 12)
        }
        .navigationTitle("Feed")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editing = true
                } label: {
                    Label("Edit Feed", systemImage: "slider.horizontal.3")
                }
            }
        }
        .sheet(isPresented: $editing, onDismiss: { model.load(feed.items) }) {
            FeedEditorView()
        }
        .task {
            await ExtensionStore.shared.bootstrap()
            if model.rows.isEmpty { model.load(feed.items) }
        }
        .refreshable { model.load(feed.items) }
    }
}

/// Loads the Feed's rows one after another (the extension host takes few calls at once).
@Observable
final class FeedModel {
    struct Row: Identifiable {
        let item: FeedItem
        let title: String
        var result: GlobalSearchModel.SourceResult
        var id: String { item.id }
    }

    private(set) var rows: [Row] = []
    private var task: Task<Void, Never>?

    func load(_ items: [FeedItem]) {
        task?.cancel()
        let store = ExtensionStore.shared
        let searches = SavedSearches.shared
        rows = items.compactMap { item in
            guard let source = store.source(item.sourceID) else { return nil }
            let search = item.savedSearchID.flatMap { id in searches.searches(for: source).first { $0.id == id } }
            if item.savedSearchID != nil, search == nil { return nil }
            let title = search.map { "\(source.name) · \($0.name)" } ?? source.name
            return Row(item: item, title: title, result: GlobalSearchModel.SourceResult(source: source))
        }
        let planned = rows
        task = Task {
            for (index, row) in planned.enumerated() {
                if Task.isCancelled { return }
                let source = row.result.source
                let search = row.item.savedSearchID.flatMap { id in searches.searches(for: source).first { $0.id == id } }
                var entries: [ExtensionEntry] = []
                var failure: String?
                do {
                    if let search {
                        entries = try await store.browse(
                            source, mode: .search, query: search.query, page: 1, filters: search.filters, passesChallenges: false
                        ).entries
                    } else {
                        let mode: ExtensionStore.BrowseMode = source.supportsLatest ? .latest : .popular
                        entries = try await store.browse(source, mode: mode, query: "", page: 1, passesChallenges: false).entries
                    }
                } catch is CancellationError {
                    return
                } catch {
                    failure = CloudflareChallengeButton.url(from: error) != nil
                        ? String(localized: "Needs verification")
                        : String(localized: "Failed")
                }
                guard !Task.isCancelled, rows.indices.contains(index), rows[index].id == row.id else { return }
                rows[index].result.entries = entries
                rows[index].result.error = failure
                rows[index].result.isLoading = false
            }
        }
    }
}

/// Chooses the Feed's rows: sources, and their saved searches, in the order they show.
struct FeedEditorView: View {
    @State private var feed = SourceFeed.shared
    @State private var store = ExtensionStore.shared
    @State private var searches = SavedSearches.shared
    @State private var languages = ContentLanguagePreferences.shared
    @Environment(\.dismiss) private var dismiss

    private var sources: [ExtensionSource] {
        store.sources
            .filter { languages.isEnabled($0.lang) && !$0.isSearchOnly }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if feed.items.isEmpty {
                        Text("Nothing yet. Add sources below.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(feed.items) { item in
                        Text(name(of: item))
                    }
                    .onDelete { feed.remove(atOffsets: $0) }
                    .onMove { feed.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text("In Your Feed")
                } footer: {
                    Text("Up to \(SourceFeed.limit) rows. Each row asks its source when the Feed opens.")
                }
                Section("Add") {
                    ForEach(sources) { source in
                        addRow(source.name, sourceID: source.id, savedSearchID: nil)
                        ForEach(searches.searches(for: source)) { search in
                            addRow("\(source.name) · \(search.name)", sourceID: source.id, savedSearchID: search.id)
                                .padding(.leading, 16)
                        }
                    }
                }
            }
            .navigationTitle("Edit Feed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func addRow(_ title: String, sourceID: String, savedSearchID: String?) -> some View {
        let added = feed.contains(sourceID: sourceID, savedSearchID: savedSearchID)
        return Button {
            if added {
                feed.remove(sourceID: sourceID, savedSearchID: savedSearchID)
            } else {
                feed.add(sourceID: sourceID, savedSearchID: savedSearchID)
            }
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundStyle(added ? Color.nobuAccent : .secondary)
            }
        }
        .disabled(!added && feed.isFull)
    }

    private func name(of item: FeedItem) -> String {
        guard let source = store.source(item.sourceID) else { return item.sourceID }
        guard let id = item.savedSearchID else { return source.name }
        let search = searches.searches(for: source).first { $0.id == id }
        return "\(source.name) · \(search?.name ?? "")"
    }
}
