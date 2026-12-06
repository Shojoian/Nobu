import NukeUI
import SourceKit
import SwiftUI

/// Browses one extension source: popular, latest, or search, with more pages loaded on scroll.
struct ExtensionSourceView: View {
    let source: ExtensionSource
    /// The app's reader and player; nil falls back to the simple ones here.
    var readerFactory: MediaDetailReaderViewFactory?
    /// Searched for when the page opens.
    var initialQuery: String?
    /// Opens on the latest titles instead of the popular ones.
    var startsWithLatest = false
    @State private var store = ExtensionStore.shared
    @State private var library = ExtensionLibrary.shared
    @State private var mode: ExtensionStore.BrowseMode = .popular
    @State private var query = ""
    @State private var entries: [ExtensionEntry] = []
    @State private var page = 1
    @State private var hasNextPage = true
    @State private var loading = false
    @State private var error: String?
    @State private var challenge: URL?
    @State private var showingSettings = false
    @State private var showingFilters = false
    @State private var filters: [ExtensionFilter] = []
    @State private var pins = SourcePins.shared
    @State private var browserPage: BrowserPage?

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 12)]

    var body: some View {
        ScrollView {
            NobuSearchField(Text("Search \(source.name)"), text: $query) {
                if !source.isLocal && !source.isSearchOnly {
                    NobuSearchFieldButton(
                        label: "Filters",
                        systemImage: filters.isEmpty ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill"
                    ) {
                        showingFilters = true
                    }
                }
            } onSubmit: {
                mode = .search
                Task { await reload() }
            }
            .padding(.top, 8)
            if mode == .search, !filters.isEmpty {
                Button {
                    filters = []
                    if query.isEmpty { mode = .popular } else { Task { await reload() } }
                } label: {
                    Label("Clear Filters", systemImage: "xmark.circle.fill")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
            }
            if source.supportsLatest && mode != .search {
                Picker("Listing", selection: $mode) {
                    Text("Popular").tag(ExtensionStore.BrowseMode.popular)
                    Text("Latest").tag(ExtensionStore.BrowseMode.latest)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            }

            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(entries) { entry in
                    NavigationLink {
                        ExtensionEntryView(source: source, entry: entry, readerFactory: readerFactory)
                    } label: {
                        EntryCover(entry: entry, source: source)
                            .overlay(alignment: .topLeading) {
                                if library.contains(source, entry) {
                                    Image(systemName: "heart.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.red)
                                        .padding(5)
                                        .background(.black.opacity(0.45), in: Circle())
                                        .padding(5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        let saved = library.contains(source, entry)
                        Button {
                            library.toggle(source, entry)
                        } label: {
                            Label(saved ? "Remove from Library" : "Add to Library", systemImage: saved ? "heart.slash" : "heart")
                        }
                    }
                    .onAppear {
                        if entry.id == entries.last?.id { Task { await loadMore() } }
                    }
                }
            }
            .padding()

            if loading {
                ProgressView().padding()
            } else if let error {
                VStack(spacing: 8) {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                    if let challenge {
                        CloudflareChallengeButton(url: challenge) { Task { await reload() } }
                    } else {
                        Button("Try Again") { Task { await loadMore() } }
                    }
                }
                .padding()
            } else if entries.isEmpty {
                Text(source.isSearchOnly && mode != .search ? "Search to find titles." : "Nothing here.")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let base = source.baseUrl, let url = URL(string: base) {
                    Button {
                        browserPage = BrowserPage(url: url)
                    } label: {
                        Label("Open Website or Sign In", systemImage: "safari")
                    }
                }
                Menu {
                    Button {
                        pins.toggle(source)
                    } label: {
                        Label(pins.isPinned(source) ? "Unpin" : "Pin to Top", systemImage: pins.isPinned(source) ? "pin.slash" : "pin")
                    }
                    if !source.isLocal {
                        Button {
                            showingSettings = true
                        } label: {
                            Label("Source Settings", systemImage: "gearshape")
                        }
                    }
                    if let base = source.baseUrl, let url = URL(string: base) {
                        Button {
                            Task {
                                await store.clearCookies(for: url)
                                await reload()
                            }
                        } label: {
                            Label("Sign Out and Clear Cookies", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingFilters) {
            ExtensionFilterView(source: source, applied: $filters) {
                mode = .search
                Task { await reload() }
            }
        }
        .sheet(item: $browserPage, onDismiss: { Task { await reload() } }) { SourceBrowser(url: $0.url) }
        .sheet(isPresented: $showingSettings, onDismiss: { Task { await reload() } }) {
            ExtensionSettingsView(source: source)
        }
        .onChange(of: query) { _, newValue in
            if newValue.isEmpty && mode == .search && filters.isEmpty {
                mode = .popular
            }
        }
        .onChange(of: mode) { _, newMode in
            if source.isSearchOnly && newMode != .search {
                entries = []
                error = nil
                return
            }
            if restoreListing(newMode) { return }
            Task { await reload() }
        }
        .task {
            pins.markUsed(source)
            guard entries.isEmpty else { return }
            if let initialQuery, query.isEmpty {
                query = initialQuery
                // Changing the mode loads the list.
                mode = .search
            } else if source.isSearchOnly {
                // Nothing to list until a search.
            } else if startsWithLatest, source.supportsLatest, mode == .popular {
                // Changing the mode loads the list.
                mode = .latest
            } else if !restoreListing(mode) {
                await reload()
            }
        }
        .refreshable { await reload() }
    }

    /// Shows the list as it was earlier in this launch, if it was loaded. Searches always ask again.
    private func restoreListing(_ mode: ExtensionStore.BrowseMode) -> Bool {
        guard mode != .search,
              let listing = ExtensionSessionCache.listings[ExtensionSessionCache.listingKey(source, mode)],
              !listing.entries.isEmpty else { return false }
        entries = listing.entries
        page = listing.page
        hasNextPage = listing.hasNextPage
        error = nil
        challenge = nil
        return true
    }

    private func reload() async {
        entries = []
        page = 1
        hasNextPage = true
        error = nil
        await loadMore()
    }

    private func loadMore() async {
        guard hasNextPage, !loading else { return }
        loading = true
        defer { loading = false }
        let asked = mode
        do {
            let result = try await store.browse(source, mode: mode, query: query, page: page, filters: mode == .search ? filters : [])
            // Switched between popular and latest while this loaded: load the list now shown.
            guard mode == asked else {
                loading = false
                if entries.isEmpty { await loadMore() }
                return
            }
            let known = Set(entries.map(\.id))
            entries.append(contentsOf: result.entries.filter { !known.contains($0.id) })
            hasNextPage = result.hasNextPage && !result.entries.isEmpty
            page += 1
            error = nil
            challenge = nil
            if mode != .search {
                ExtensionSessionCache.listings[ExtensionSessionCache.listingKey(source, mode)] =
                    .init(entries: entries, page: page, hasNextPage: hasNextPage)
            }
        } catch {
            self.error = error.localizedDescription
            challenge = CloudflareChallengeButton.url(from: error)
        }
    }
}

/// A cover with its title drawn over its lower edge.
struct EntryCover: View {
    let entry: ExtensionEntry
    let source: ExtensionSource

    var body: some View {
        CoverImage(url: entry.thumbnailUrl, source: source, entryURL: entry.url)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                Text(entry.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 8)
                    .padding(.top, 18)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}

/// A title's cover: the one the person chose for it, or the source's.
struct CoverImage: View {
    let url: String?
    let source: ExtensionSource
    var entryURL: String?

    @State private var library = ExtensionLibrary.shared

    private var address: URL? {
        if let entryURL, let name = library.title(source, entryURL)?.customCover, let file = ExtensionCovers.customFile(name) {
            return ExtensionImageURL.local(file)
        }
        guard let url, !url.isEmpty else { return nil }
        return ExtensionImageURL.cover(sourceID: source.id, url: url)
    }

    var body: some View {
        Color.gray.opacity(0.25)
            .overlay {
                LazyImage(url: address) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else if state.error != nil || address == nil {
                        Image(systemName: source.kind == .anime ? "play.rectangle" : "book.closed")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipped()
    }
}
