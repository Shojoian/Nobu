import Nuke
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
    @State private var customization = CustomizationPreferences.shared
    @State private var savedSearches = SavedSearches.shared
    @State private var feed = SourceFeed.shared
    @State private var namingSearch = false
    @State private var searchName = ""

    /// How this source's titles show: picked in its More menu, or the default from Settings.
    private var layout: SourceLayout { customization.layout(for: source) }

    private var columns: [GridItem] {
        switch layout {
        case .comfortable: [GridItem(.adaptive(minimum: 108), spacing: 12)]
        case .compact: [GridItem(.adaptive(minimum: 80), spacing: 8)]
        case .list: [GridItem(.flexible())]
        }
    }

    var body: some View {
        ScrollView {
            NobuSearchField(Text("Search \(source.name)"), text: $query) {
                if !source.isLocal && !source.isSearchOnly && !source.isStremio {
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
            if !savedSearches.searches(for: source).isEmpty {
                savedSearchChips
            }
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

            LazyVGrid(columns: columns, spacing: layout == .list ? 10 : 16) {
                ForEach(entries) { entry in
                    NavigationLink {
                        ExtensionEntryView(source: source, entry: entry, readerFactory: readerFactory)
                    } label: {
                        if layout == .list {
                            EntryRow(entry: entry, source: source, isSaved: library.contains(source, entry))
                        } else {
                            EntryCover(entry: entry, source: source, compact: layout == .compact)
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
                if !source.isLocal {
                    Button {
                        showingSettings = true
                    } label: {
                        Label("Source Settings", systemImage: "gearshape")
                    }
                }
                Menu {
                    Picker(selection: Binding(
                        get: { layout },
                        set: { customization.setLayout($0, for: source) }
                    )) {
                        ForEach(SourceLayout.allCases) { option in
                            Label(option.title, systemImage: option.systemImage).tag(option)
                        }
                    } label: {
                        Label("Layout", systemImage: layout.systemImage)
                    }
                    .pickerStyle(.menu)
                    if mode == .search, !query.trimmingCharacters(in: .whitespaces).isEmpty || !filters.isEmpty {
                        Button {
                            searchName = query.trimmingCharacters(in: .whitespaces)
                            namingSearch = true
                        } label: {
                            Label("Save This Search", systemImage: "bookmark")
                        }
                    }
                    if !source.isSearchOnly {
                        Button {
                            if feed.contains(sourceID: source.id) {
                                feed.remove(sourceID: source.id)
                            } else {
                                feed.add(sourceID: source.id)
                            }
                        } label: {
                            if feed.contains(sourceID: source.id) {
                                Label("Remove from Feed", systemImage: "newspaper.fill")
                            } else {
                                Label("Add to Feed", systemImage: "newspaper")
                            }
                        }
                        .disabled(!feed.contains(sourceID: source.id) && feed.isFull)
                    }
                    Button {
                        pins.toggle(source)
                    } label: {
                        Label(pins.isPinned(source) ? "Unpin" : "Pin to Top", systemImage: pins.isPinned(source) ? "pin.slash" : "pin")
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
        .alert("Save This Search", isPresented: $namingSearch) {
            TextField("Name", text: $searchName)
            Button("Save") {
                savedSearches.save(name: searchName, query: query, filters: filters, for: source)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It shows under the search field, with its filters.")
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

    /// The searches saved for this source: a tap runs one again, holding one removes it.
    private var savedSearchChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(savedSearches.searches(for: source)) { search in
                    Button {
                        query = search.query
                        filters = search.filters
                        if mode == .search {
                            Task { await reload() }
                        } else {
                            // Changing the mode loads the list.
                            mode = .search
                        }
                    } label: {
                        Label(search.name, systemImage: "bookmark")
                            .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .contextMenu {
                        if !feed.contains(sourceID: source.id, savedSearchID: search.id) {
                            Button {
                                feed.add(sourceID: source.id, savedSearchID: search.id)
                            } label: {
                                Label("Add to Feed", systemImage: "newspaper")
                            }
                            .disabled(feed.isFull)
                        }
                        Button(role: .destructive) {
                            feed.remove(sourceID: source.id, savedSearchID: search.id)
                            savedSearches.remove(search, for: source)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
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
    /// Smaller covers with a smaller title, for the compact grid.
    var compact = false

    var body: some View {
        CoverImage(url: entry.thumbnailUrl, source: source, entryURL: entry.url)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                Text(entry.title)
                    .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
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

/// A title in the list layout: a small cover beside its name and description.
struct EntryRow: View {
    let entry: ExtensionEntry
    let source: ExtensionSource
    let isSaved: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CoverImage(url: entry.thumbnailUrl, source: source, entryURL: entry.url)
                .frame(width: 60, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if let description = entry.description, !description.isEmpty {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isSaved {
                Image(systemName: "heart.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.red)
                    .accessibilityLabel(Text("In Library"))
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A title's cover: the one the person chose for it, or the source's.
struct CoverImage: View {
    let url: String?
    let source: ExtensionSource
    var entryURL: String?
    /// Decodes the whole image, for looking at the cover up close. Elsewhere covers are decoded no larger than
    /// the biggest place they're shown, which takes a fraction of the memory and time of a large cover.
    var fullSize = false

    @State private var library = ExtensionLibrary.shared

    /// Covers in grids, lists and headers: up to 200 points wide on a 3x screen.
    private static let thumbnail = ImageRequest.ThumbnailOptions(
        size: CGSize(width: 600, height: 900), unit: .pixels, contentMode: .aspectFill
    )

    private var address: URL? {
        if let entryURL, let name = library.customCovers[ExtensionLibrary.key(source, entryURL)],
           let file = ExtensionCovers.customFile(name) {
            return ExtensionImageURL.local(file)
        }
        guard let url, !url.isEmpty else { return nil }
        return ExtensionImageURL.cover(sourceID: source.id, url: url)
    }

    private var request: ImageRequest? {
        guard let address else { return nil }
        return fullSize ? ImageRequest(url: address) : ImageRequest(url: address, userInfo: [.thumbnailKey: Self.thumbnail])
    }

    var body: some View {
        let coverRequest = request
        Color.gray.opacity(0.25)
            .overlay {
                LazyImage(request: coverRequest) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else if state.error != nil || coverRequest == nil {
                        Image(systemName: source.kind == .anime ? "play.rectangle" : "book.closed")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .clipped()
    }
}
}
