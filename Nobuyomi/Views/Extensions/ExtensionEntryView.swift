import SourceKit
import SwiftUI

/// One manga or anime from an extension source: details, and its chapters or episodes, sorted and filtered.
struct ExtensionEntryView: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var store = ExtensionStore.shared
    @State private var details: ExtensionEntry?
    @State private var items: [ExtensionItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var challenge: URL?
    @State private var expanded = false
    @State private var order: ItemOrder
    @State private var filter: ItemFilter
    @State private var showingOptions = false
    @State private var showingOtherSources = false
    @State private var readerDestination: MediaDetailReaderDestination?
    @State private var playingEpisode: ExtensionItem?
    /// Bumped when the reader or player closes, so read marks are read again.
    @State private var progressRevision = 0
    @State private var library = ExtensionLibrary.shared
    @State private var downloads = ExtensionDownloads.shared
    @State private var didResume = false
    @State private var isOffline = false

    @Environment(\.openURL) private var openURL

    /// Opens this chapter or episode once the list has loaded (resuming from History).
    private let resumeItemURL: String?

    init(
        source: ExtensionSource,
        entry: ExtensionEntry,
        readerFactory: MediaDetailReaderViewFactory? = nil,
        resumeItemURL: String? = nil
    ) {
        self.source = source
        self.entry = entry
        self.readerFactory = readerFactory
        self.resumeItemURL = resumeItemURL
        _order = State(initialValue: ItemOrder.load(for: source.kind))
        _filter = State(initialValue: ItemFilter.load(source: source, entryURL: entry.url))
    }

    private var shown: ExtensionEntry { details ?? entry }
    private var isAnime: Bool { source.kind == .anime }
    private var groups: [String] { ItemFilter.groups(in: items) }
    private var visibleItems: [ExtensionItem] { order.sorted(items.filter { filter.admits($0) }) }

    /// The identity the reader and player save progress under for this title.
    private var media: MediaIdentity {
        MediaIdentity(
            pluginId: ExtensionPluginID.make(source),
            canonicalMediaId: entry.url,
            mediaKind: isAnime ? .anime : .manga
        )
    }

    private func isRead(_ item: ExtensionItem) -> Bool {
        _ = progressRevision
        return readerFactory?.readProgress?.isRead(
            media: media,
            chapterId: item.url,
            chapterNum: item.number >= 0 ? item.number : nil
        ) ?? false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                actions
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                about
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                itemsHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 22)
                    .padding(.bottom, 6)
                itemsList
            }
            .padding(.bottom, 32)
        }
        .background(Color(.systemBackground))
        .navigationTitle(shown.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    library.toggle(source, shown)
                } label: {
                    Label(
                        isSaved ? "Remove from Library" : "Add to Library",
                        systemImage: isSaved ? "heart.fill" : "heart"
                    )
                    .foregroundStyle(isSaved ? Color.red : Color.accentColor)
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .onChange(of: order) { newValue in newValue.save(for: source.kind) }
        .onChange(of: filter) { newValue in newValue.save(source: source, entryURL: entry.url) }
        .sheet(isPresented: $showingOptions) {
            ItemOptionsSheet(order: $order, filter: $filter, groups: groups, isAnime: isAnime)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingOtherSources) {
            NavigationStack {
                ScrollView {
                    ExtensionAvailabilitySection(
                        titles: [shown.title],
                        kind: source.kind,
                        readerFactory: readerFactory
                    )
                    .padding(.vertical, 16)
                }
                .navigationTitle("Other Extensions")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingOtherSources = false }
                    }
                }
            }
        }
        .fullScreenCover(item: $readerDestination, onDismiss: { progressRevision += 1 }) { destination in
            readerFactory?.destination(for: destination)
        }
        .fullScreenCover(item: $playingEpisode, onDismiss: { progressRevision += 1 }) { episode in
            if let readerFactory {
                VideoPlayerView(
                    viewModel: readerFactory.makeVideoPlayerViewModel(
                        streamLoader: ExtensionVideoStreamLoader(source: source, episodes: items),
                        pluginID: ExtensionPluginID.make(source),
                        anime: shown.asAnime(episodes: items),
                        episode: episode.asEpisode
                    ),
                    onNextEpisode: nextEpisode(after: episode).map { next -> () -> Void in { playingEpisode = next } }
                )
                .id(episode.id)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            // The cover, blurred, behind the title.
            CoverImage(url: shown.thumbnailUrl ?? entry.thumbnailUrl)
                .frame(height: 260)
                .frame(maxWidth: .infinity)
                .blur(radius: 28)
                .opacity(0.55)
                .overlay(
                    LinearGradient(
                        colors: [Color(.systemBackground).opacity(0.1), Color(.systemBackground)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipped()

            HStack(alignment: .bottom, spacing: 16) {
                CoverImage(url: shown.thumbnailUrl ?? entry.thumbnailUrl)
                    .frame(width: 118, height: 177)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 6)

                VStack(alignment: .leading, spacing: 6) {
                    Text(shown.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(4)
                        .textSelection(.enabled)
                    if let author = shown.author, !author.isEmpty {
                        Label(author, systemImage: isAnime ? "film" : "person")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let status = Self.statusLabel(shown.status) {
                        Label(status, systemImage: "clock")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text(source.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LanguageBadge(language: source.lang)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(spacing: 10) {
            if let first = startItem {
                Button {
                    open(first)
                } label: {
                    HStack {
                        Image(systemName: isAnime ? "play.fill" : "book.fill")
                        VStack(alignment: .leading, spacing: 0) {
                            Text(hasProgress ? "Continue" : (isAnime ? "Watch" : "Read"))
                                .font(.subheadline.weight(.bold))
                            Text(first.name)
                                .font(.caption2)
                                .lineLimit(1)
                                .opacity(0.85)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Color.nobuOnAccent)
                }
                .buttonStyle(.plain)
            }

            Button {
                library.toggle(source, shown)
            } label: {
                Image(systemName: isSaved ? "heart.fill" : "heart")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(isSaved ? Color.red : Color.primary)
                    .frame(width: 50, height: 50)
                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(isSaved ? "Remove from Library" : "Add to Library"))

            squareButton("square.stack.3d.up", label: "Other Extensions") {
                showingOtherSources = true
            }

            if let url = webURL {
                squareButton("safari", label: "Open in Browser") {
                    openURL(url)
                }
            }
        }
    }

    private func squareButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 50, height: 50)
                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    /// The first unread chapter or episode in reading order, or the first one when all are read.
    private var startItem: ExtensionItem? {
        let ordered = ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admits($0) })
        return ordered.first { !isRead($0) } ?? ordered.first
    }

    private var hasProgress: Bool { items.contains { isRead($0) } }

    private var isSaved: Bool { library.contains(source, entry) }

    /// Unread chapters or episodes in reading order, among those the filters show.
    private var unreadInOrder: [ExtensionItem] {
        ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admits($0) }).filter { !isRead($0) }
    }

    /// The entry's page on the source's site.
    private var webURL: URL? {
        if let absolute = URL(string: shown.url), absolute.scheme?.hasPrefix("http") == true { return absolute }
        guard let base = source.baseUrl, let baseURL = URL(string: base) else { return nil }
        return URL(string: shown.url, relativeTo: baseURL)?.absoluteURL
    }

    // MARK: - About

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let description = shown.description, !description.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(description)
                        .font(.callout)
                        .lineLimit(expanded ? nil : 4)
                    Button(expanded ? "Less" : "More") {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .font(.caption.weight(.semibold))
                }
            }
            if !shown.genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shown.genres, id: \.self) { genre in
                            Text(genre)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(.secondarySystemFill), in: Capsule())
                        }
                    }
                }
            }
        }
    }

    // MARK: - Chapters and episodes

    private var itemsHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(itemCountLabel)
                    .font(.headline)
                if isOffline {
                    Text("Offline: showing downloads")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Menu {
                Button {
                    downloads.enqueue(source, entry: shown, items: Array(unreadInOrder.prefix(5)))
                } label: {
                    Label("Next 5 Unread", systemImage: "5.circle")
                }
                Button {
                    downloads.enqueue(source, entry: shown, items: unreadInOrder)
                } label: {
                    Label("All Unread", systemImage: "circle.dashed")
                }
                Button {
                    downloads.enqueue(source, entry: shown, items: ItemOrder(field: .number, descending: false).sorted(visibleItems))
                } label: {
                    Label("All", systemImage: "square.stack")
                }
                if !downloads.downloads(for: source, entryURL: entry.url).isEmpty {
                    Divider()
                    Button(role: .destructive) {
                        downloads.deleteAll(for: source, entryURL: entry.url)
                    } label: {
                        Label("Delete Downloads", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.title3)
            }
            .accessibilityLabel(Text("Download"))
            .padding(.trailing, 6)
            Button {
                showingOptions = true
            } label: {
                Label("Sort & Filter", systemImage: filter.isActive
                      ? "line.3.horizontal.decrease.circle.fill"
                      : "line.3.horizontal.decrease.circle")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var itemCountLabel: String {
        let count = visibleItems.count
        let total = items.count
        let noun = isAnime ? String(localized: "Episodes") : String(localized: "Chapters")
        return count == total ? "\(total) \(noun)" : "\(count) of \(total) \(noun)"
    }

    @ViewBuilder
    private var itemsList: some View {
        if loading && items.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
        } else if let error {
            VStack(alignment: .leading, spacing: 10) {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let challenge {
                    CloudflareChallengeButton(url: challenge) { Task { await load() } }
                } else {
                    Button("Try Again") { Task { await load() } }
                        .buttonStyle(.bordered)
                }
            }
            .padding(16)
        } else if visibleItems.isEmpty && !items.isEmpty {
            Text("Every \(isAnime ? "episode" : "chapter") is hidden by the filters.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(16)
        }

        LazyVStack(spacing: 0) {
            ForEach(visibleItems) { item in
                HStack(spacing: 0) {
                    Button {
                        open(item)
                    } label: {
                        ItemRow(item: item, isAnime: isAnime, isRead: isRead(item))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    DownloadButton(
                        state: downloads.state(source, item),
                        onDownload: { downloads.enqueue(source, entry: shown, items: [item]) },
                        onCancel: { downloads.cancel(ExtensionDownloads.key(source, item.url)) },
                        onDelete: { downloads.delete(ExtensionDownloads.key(source, item.url)) }
                    )
                    .padding(.trailing, 10)
                }
                Divider().padding(.leading, 16)
            }
        }
    }

    // MARK: - Opening

    /// Opens a chapter in the app's manga reader (modes, zoom, progress, next chapter) or an episode
    /// in its player (quality, subtitles, resume, picture in picture).
    private func open(_ item: ExtensionItem) {
        ExtensionHistory.shared.record(source, entry: shown, item: item)
        library.markOpened(source, entryURL: entry.url)
        if source.kind == .manga {
            readerDestination = .pages(
                id: UUID(),
                content: ReaderContentSource(
                    remote: nil,
                    extensionPages: ExtensionMangaPageLoader(source: source, chapters: items)
                ),
                pluginID: ExtensionPluginID.make(source),
                entry: .manga(shown.asManga(chapters: items)),
                chapter: item.asChapter
            )
        } else {
            playingEpisode = item
        }
    }

    /// The episode after `episode` in watching order, among those the filters show.
    private func nextEpisode(after episode: ExtensionItem) -> ExtensionItem? {
        let ordered = ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admits($0) })
        guard let index = ordered.firstIndex(where: { $0.id == episode.id }), index + 1 < ordered.count else { return nil }
        return ordered[index + 1]
    }

    private func load() async {
        loading = true
        defer { loading = false }
        // Details and the item list are separate requests; let them run side by side.
        let detailsTask = Task { try? await store.details(source, entry: entry) }
        do {
            items = try await store.items(source, entry: entry)
            error = nil
            challenge = nil
            isOffline = false
        } catch {
            // Without the source (offline, or the site is down), downloaded chapters still open.
            let saved = downloads.downloads(for: source, entryURL: entry.url).map(\.item)
            if !saved.isEmpty {
                items = saved
                isOffline = true
                self.error = nil
            } else {
                self.error = error.localizedDescription
                challenge = CloudflareChallengeButton.url(from: error)
            }
        }
        if let fetched = await detailsTask.value { details = fetched }
        if !isOffline, !items.isEmpty {
            library.update(source, entry: shown, items: items, unread: items.filter { !isRead($0) }.count)
        }
        if let resumeItemURL, !didResume, let item = items.first(where: { $0.url == resumeItemURL }) {
            didResume = true
            open(item)
        }
    }

    /// Mihon's SManga status codes.
    static func statusLabel(_ status: Int) -> String? {
        switch status {
        case 1: String(localized: "Ongoing")
        case 2: String(localized: "Completed")
        case 3: String(localized: "Licensed")
        case 4: String(localized: "Publishing finished")
        case 5: String(localized: "Cancelled")
        case 6: String(localized: "On hiatus")
        default: nil
        }
    }
}

// MARK: - Row

private struct ItemRow: View {
    let item: ExtensionItem
    let isAnime: Bool
    let isRead: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(isRead ? .secondary : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    if item.dateUpload > 0 {
                        Text(Date(timeIntervalSince1970: TimeInterval(item.dateUpload) / 1000), style: .date)
                    }
                    if let scanlator = item.scanlator, !scanlator.isEmpty {
                        if item.dateUpload > 0 { Text("·") }
                        Text(scanlator)
                            .lineLimit(1)
                    }
                    if item.filler {
                        Text("Filler")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isRead {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel(Text(isAnime ? "Watched" : "Read"))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 11)
    }
}

/// Downloads a chapter or episode, shows its progress, or offers to delete it once saved.
private struct DownloadButton: View {
    let state: ItemDownloadState
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Group {
            switch state {
            case .none:
                Button(action: onDownload) {
                    Image(systemName: "arrow.down.circle")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(Text("Download"))
            case .queued:
                Button(action: onCancel) {
                    Image(systemName: "clock")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(Text("Queued, tap to cancel"))
            case .downloading(let progress):
                Button(action: onCancel) {
                    ProgressRing(progress: progress)
                        .frame(width: 20, height: 20)
                }
                .accessibilityLabel(Text("Downloading, tap to cancel"))
            case .downloaded:
                Menu {
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete Download", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.green)
                }
                .accessibilityLabel(Text("Downloaded"))
            case .failed:
                Button(action: onDownload) {
                    Image(systemName: "exclamationmark.arrow.circlepath")
                        .foregroundStyle(.orange)
                }
                .accessibilityLabel(Text("Download failed, tap to retry"))
            }
        }
        .font(.title3)
        .buttonStyle(.plain)
        .frame(width: 40, height: 40)
        .contentShape(Rectangle())
    }
}

/// A circular progress indicator.
struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.25), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(0.02, progress))
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Sort and filter

/// How a chapter or episode list is ordered. Remembered separately for manga and anime.
nonisolated struct ItemOrder: Codable, Equatable, Sendable {
    nonisolated enum Field: String, Codable, CaseIterable, Sendable {
        case number
        case uploadDate
        case source
    }

    var field: Field = .number
    var descending = true

    func sorted(_ items: [ExtensionItem]) -> [ExtensionItem] {
        // Sources list newest first; their order is the list as it came, reversed for ascending.
        let indexed = Array(items.enumerated())
        let ascending: [ExtensionItem]
        switch field {
        case .source:
            ascending = Array(indexed.reversed()).map(\.element)
        case .number:
            ascending = indexed.sorted { lhs, rhs in
                let left = lhs.element.number, right = rhs.element.number
                // Unknown numbers (negative) after known ones, in source order.
                if (left < 0) != (right < 0) { return right < 0 }
                if left != right { return left < right }
                return lhs.offset > rhs.offset
            }.map(\.element)
        case .uploadDate:
            ascending = indexed.sorted { lhs, rhs in
                let left = lhs.element.dateUpload, right = rhs.element.dateUpload
                if left != right { return left < right }
                return lhs.offset > rhs.offset
            }.map(\.element)
        }
        return descending ? Array(ascending.reversed()) : ascending
    }

    private static func key(_ kind: ExtensionKind) -> String { "nobu_item_order_\(kind.rawValue.lowercased())" }

    static func load(for kind: ExtensionKind) -> ItemOrder {
        guard let data = UserDefaults.standard.data(forKey: key(kind)),
              let order = try? JSONDecoder().decode(ItemOrder.self, from: data) else { return ItemOrder() }
        return order
    }

    func save(for kind: ExtensionKind) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key(kind))
        }
    }
}

/// Which chapters or episodes are shown: by translation group (scanlator; on anime sources often
/// "Sub" or "Dub"), and whether filler episodes are. Remembered per series.
nonisolated struct ItemFilter: Codable, Equatable, Sendable {
    var hiddenGroups: Set<String> = []
    var hidesFiller = false

    var isActive: Bool { !hiddenGroups.isEmpty || hidesFiller }

    func admits(_ item: ExtensionItem) -> Bool {
        if hidesFiller && item.filler { return false }
        return !hiddenGroups.contains(Self.group(of: item))
    }

    static func group(of item: ExtensionItem) -> String {
        item.scanlator?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func groups(in items: [ExtensionItem]) -> [String] {
        Set(items.map(group(of:))).sorted { lhs, rhs in
            if lhs.isEmpty { return false }
            if rhs.isEmpty { return true }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
    }

    private static func key(_ source: ExtensionSource, _ url: String) -> String {
        "nobu_item_filter|\(source.id)|\(url)"
    }

    static func load(source: ExtensionSource, entryURL: String) -> ItemFilter {
        guard let data = UserDefaults.standard.data(forKey: key(source, entryURL)),
              let filter = try? JSONDecoder().decode(ItemFilter.self, from: data) else { return ItemFilter() }
        return filter
    }

    func save(source: ExtensionSource, entryURL: String) {
        let key = Self.key(source, entryURL)
        if !isActive {
            UserDefaults.standard.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

private struct ItemOptionsSheet: View {
    @Binding var order: ItemOrder
    @Binding var filter: ItemFilter
    let groups: [String]
    let isAnime: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort By") {
                    Picker("Sort By", selection: $order.field) {
                        Text(isAnime ? "Episode Number" : "Chapter Number").tag(ItemOrder.Field.number)
                        Text("Upload Date").tag(ItemOrder.Field.uploadDate)
                        Text("Source Order").tag(ItemOrder.Field.source)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    Picker("Direction", selection: $order.descending) {
                        Text("Newest First").tag(true)
                        Text("Oldest First").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                if isAnime {
                    Section {
                        Toggle("Hide Filler Episodes", isOn: $filter.hidesFiller)
                    }
                }

                if groups.count > 1 {
                    Section {
                        HStack {
                            Button("Show All") { filter.hiddenGroups = [] }
                                .disabled(filter.hiddenGroups.isEmpty)
                            Spacer()
                            Button("Hide All") { filter.hiddenGroups = Set(groups) }
                                .disabled(filter.hiddenGroups.count == groups.count)
                        }
                        .buttonStyle(.borderless)
                        ForEach(groups, id: \.self) { group in
                            Toggle(isOn: Binding(
                                get: { !filter.hiddenGroups.contains(group) },
                                set: { shown in
                                    if shown { filter.hiddenGroups.remove(group) } else { filter.hiddenGroups.insert(group) }
                                }
                            )) {
                                Text(group.isEmpty ? String(localized: "No group") : group)
                            }
                        }
                    } header: {
                        Text(isAnime ? "Groups and Versions" : "Translation Groups")
                    } footer: {
                        Text(isAnime
                             ? "Sources often list sub, dub and other versions as groups."
                             : "Hide groups or languages you don't read.")
                    }
                }
            }
            .navigationTitle("Sort & Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
