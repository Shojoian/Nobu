import PhotosUI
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
    @State private var bookmarks = ExtensionBookmarks.shared
    @State private var isSelecting = false
    @State private var selection: Set<String> = []
    @State private var showingCategories = false
    @State private var showingTracker = false
    @State private var showingMigration = false
    @State private var pickedCover: PhotosPickerItem?
    @State private var showingCoverPicker = false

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

    /// The details over what the listing knew: sources often leave the cover or author out of them.
    private var shown: ExtensionEntry { details.map { entry.filled(with: $0) } ?? entry }
    private var isAnime: Bool { source.kind == .anime }
    private var groups: [String] { ItemFilter.groups(in: items) }
    private var visibleItems: [ExtensionItem] { order.sorted(items.filter { shows($0) }) }

    private func shows(_ item: ExtensionItem) -> Bool {
        filter.admits(
            item,
            isRead: isRead(item),
            isDownloaded: downloads.state(source, item) == .downloaded,
            isBookmarked: bookmarks.contains(source, entry.url, item)
        )
    }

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
        page
            .photosPicker(isPresented: $showingCoverPicker, selection: $pickedCover, matching: .images)
            .onChange(of: pickedCover) { newValue in
                guard let newValue else { return }
                Task {
                    if let data = try? await newValue.loadTransferable(type: Data.self) {
                        library.setCustomCover(data, source, entryURL: entry.url)
                    }
                    pickedCover = nil
                }
            }
            .sheet(isPresented: $showingCategories) {
                ExtensionCategoriesSheet(titleIDs: [ExtensionLibrary.key(source, entry.url)])
            }
            .sheet(isPresented: $showingTracker) {
                if let tracking = ExtensionServices.tracking {
                    tracking.makeTrackerSheet(
                        mediaIdentity: media,
                        title: shown.title,
                        isAnime: isAnime,
                        onTracked: { _, progress, _ in markReadFromTracker(progress) }
                    )
                }
            }
            .sheet(isPresented: $showingMigration) {
                ExtensionMigrationView(source: source, entry: shown, items: items)
            }
            .task { await load() }
            .refreshable { await load() }
            .onChange(of: order) { newValue in newValue.save(for: source.kind) }
            .onChange(of: filter) { newValue in
                newValue.save(source: source, entryURL: entry.url)
                library.recountUnread(source, entryURL: entry.url)
            }
            .sheet(isPresented: $showingOptions) {
                ItemOptionsSheet(order: $order, filter: $filter, groups: groups, isAnime: isAnime)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingOtherSources) { otherSources }
            .fullScreenCover(item: $readerDestination, onDismiss: readingEnded) { destination in
                readerFactory?.destination(for: destination)
            }
            .fullScreenCover(item: $playingEpisode, onDismiss: readingEnded) { player(for: $0) }
    }

    private var otherSources: some View {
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

    @ViewBuilder
    private func player(for episode: ExtensionItem) -> some View {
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

    private var page: some View {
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
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isSelecting {
                    Button("Done") { endSelecting() }
                } else {
                    Button {
                        toggleSaved()
                    } label: {
                        Label(
                            isSaved ? "Remove from Library" : "Add to Library",
                            systemImage: isSaved ? "heart.fill" : "heart"
                        )
                        .foregroundStyle(isSaved ? Color.red : Color.accentColor)
                    }
                    moreMenu
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if isSelecting { selectionBar }
        }
    }

    // MARK: - Header

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            // The cover, blurred, behind the title.
            CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entry.url)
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
                CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entry.url)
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
                toggleSaved()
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

            squareButton(isTracked ? "checkmark.seal.fill" : "arrow.triangle.2.circlepath", label: "Tracking") {
                showingTracker = true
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
        let ordered = readingOrder
        return ordered.first { !isRead($0) } ?? ordered.first
    }

    /// Chapters or episodes in reading order, without hidden groups and filler.
    private var readingOrder: [ExtensionItem] {
        ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admitsGroup($0) })
    }

    private var isTracked: Bool {
        _ = progressRevision
        return ExtensionServices.trackers?.hasAuthenticatedLink(for: media) ?? false
    }

    private var hasProgress: Bool { items.contains { isRead($0) } }

    private var isSaved: Bool { library.contains(source, entry) }

    /// Unread chapters or episodes in reading order, among those the filters show.
    private var unreadInOrder: [ExtensionItem] {
        readingOrder.filter { !isRead($0) }
    }

    // MARK: - Library

    private func toggleSaved() {
        let adding = !isSaved
        library.toggle(source, shown)
        // Settings > Library > Choose List on Save.
        if adding, !library.categories.isEmpty, ExtensionServices.settings?.alwaysShowCategoryPicker == true {
            showingCategories = true
        }
    }

    private var moreMenu: some View {
        Menu {
            if isSaved {
                Button {
                    showingCategories = true
                } label: {
                    Label("Categories", systemImage: "folder")
                }
                Toggle(isOn: Binding(
                    get: { library.title(source, entry.url)?.downloadsNew ?? DownloadPreferences.shared.downloadsNew },
                    set: { library.setDownloadsNew($0, source, entryURL: entry.url) }
                )) {
                    Label(isAnime ? "Download New Episodes" : "Download New Chapters", systemImage: "arrow.down.circle")
                }
                Button {
                    showingMigration = true
                } label: {
                    Label("Move to Another Extension", systemImage: "arrow.left.arrow.right")
                }
                Button {
                    showingCoverPicker = true
                } label: {
                    Label("Choose Cover", systemImage: "photo")
                }
                if library.title(source, entry.url)?.customCover != nil {
                    Button {
                        library.setCustomCover(nil, source, entryURL: entry.url)
                    } label: {
                        Label("Use the Original Cover", systemImage: "arrow.uturn.backward")
                    }
                }
                Divider()
            }
            Button {
                showingOtherSources = true
            } label: {
                Label("Other Extensions", systemImage: "square.stack.3d.up")
            }
            if let url = webURL {
                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Button {
                isSelecting = true
            } label: {
                Label("Select", systemImage: "checkmark.circle")
            }
            .disabled(items.isEmpty)
            Button {
                mark(items, read: true)
            } label: {
                Label(isAnime ? "Mark All as Watched" : "Mark All as Read", systemImage: "checkmark.circle.fill")
            }
            .disabled(items.isEmpty)
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    // MARK: - Read marks and bookmarks

    private func mark(_ marked: [ExtensionItem], read: Bool) {
        Task {
            await ExtensionReadState.setRead(read, source, entry.url, marked)
            progressRevision += 1
        }
    }

    /// Everything before `item` in reading order.
    private func itemsBefore(_ item: ExtensionItem) -> [ExtensionItem] {
        let ordered = readingOrder
        guard let index = ordered.firstIndex(where: { $0.id == item.id }) else { return [] }
        return Array(ordered.prefix(index))
    }

    /// Marks what a tracker says was read, when Settings > Trackers asks for that.
    private func markReadFromTracker(_ progress: Int?) {
        progressRevision += 1
        guard ExtensionServices.settings?.autoSyncTrackersToLocal == true, let progress else { return }
        mark(items.filter { $0.number >= 0 && $0.number <= Float(progress) }, read: true)
    }

    private func readingEnded() {
        progressRevision += 1
        library.recountUnread(source, entryURL: entry.url)
        downloads.deleteFinished()
    }

    @ViewBuilder
    private func itemMenu(_ item: ExtensionItem) -> some View {
        let read = isRead(item)
        let bookmarked = bookmarks.contains(source, entry.url, item)
        Button {
            mark([item], read: !read)
        } label: {
            if isAnime {
                Label(read ? "Mark as Unwatched" : "Mark as Watched", systemImage: read ? "circle" : "checkmark.circle")
            } else {
                Label(read ? "Mark as Unread" : "Mark as Read", systemImage: read ? "circle" : "checkmark.circle")
            }
        }
        Button {
            mark(itemsBefore(item), read: true)
        } label: {
            Label("Mark Earlier Ones", systemImage: "text.badge.checkmark")
        }
        Button {
            bookmarks.set(!bookmarked, source, entry.url, [item])
        } label: {
            Label(bookmarked ? "Remove Bookmark" : "Bookmark", systemImage: bookmarked ? "bookmark.slash" : "bookmark")
        }
        if !source.isLocal {
            if downloads.state(source, item) == .downloaded {
                Button(role: .destructive) {
                    downloads.delete(ExtensionDownloads.key(source, item.url))
                } label: {
                    Label("Delete Download", systemImage: "trash")
                }
            } else {
                Button {
                    downloads.enqueue(source, entry: shown, items: [item])
                } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }
            }
        }
        Button {
            isSelecting = true
            selection = [item.id]
        } label: {
            Label("Select", systemImage: "checkmark.circle")
        }
    }

    // MARK: - Selection

    private var selectedItems: [ExtensionItem] { items.filter { selection.contains($0.id) } }

    private func endSelecting() {
        isSelecting = false
        selection = []
    }

    private var selectionBar: some View {
        HStack(spacing: 0) {
            selectionButton("checklist.checked", label: "Select All") {
                let visible = Set(visibleItems.map(\.id))
                selection = selection == visible ? [] : visible
            }
            selectionButton("checkmark.circle", label: isAnime ? "Mark as Watched" : "Mark as Read") {
                mark(selectedItems, read: true)
                endSelecting()
            }
            selectionButton("circle", label: isAnime ? "Mark as Unwatched" : "Mark as Unread") {
                mark(selectedItems, read: false)
                endSelecting()
            }
            selectionButton("bookmark", label: "Bookmark") {
                let all = selectedItems.allSatisfy { bookmarks.contains(source, entry.url, $0) }
                bookmarks.set(!all, source, entry.url, selectedItems)
                endSelecting()
            }
            if !source.isLocal {
                selectionButton("arrow.down.circle", label: "Download") {
                    downloads.enqueue(source, entry: shown, items: ItemOrder(field: .number, descending: false).sorted(selectedItems))
                    endSelecting()
                }
                selectionButton("trash", label: "Delete Downloads") {
                    for item in selectedItems { downloads.delete(ExtensionDownloads.key(source, item.url)) }
                    endSelecting()
                }
            }
        }
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) {
            Text("\(selection.count) selected")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(.bar, in: Capsule())
                .offset(y: -12)
        }
    }

    private func selectionButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .accessibilityLabel(Text(label))
        .disabled(selection.isEmpty && systemImage != "checklist.checked")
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
            if !source.isLocal {
            Menu {
                Button {
                    downloads.enqueue(source, entry: shown, items: Array(unreadInOrder.prefix(1)))
                } label: {
                    Label("Next Unread", systemImage: "1.circle")
                }
                Button {
                    downloads.enqueue(source, entry: shown, items: Array(unreadInOrder.prefix(5)))
                } label: {
                    Label("Next 5 Unread", systemImage: "5.circle")
                }
                Button {
                    downloads.enqueue(source, entry: shown, items: Array(unreadInOrder.prefix(10)))
                } label: {
                    Label("Next 10 Unread", systemImage: "10.circle")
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
            }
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
                    if isSelecting {
                        Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(selection.contains(item.id) ? Color.accentColor : Color.secondary)
                            .padding(.leading, 16)
                    }
                    Button {
                        if isSelecting {
                            selection.formSymmetricDifference([item.id])
                        } else {
                            open(item)
                        }
                    } label: {
                        ItemRow(
                            item: item,
                            isAnime: isAnime,
                            isRead: isRead(item),
                            isBookmarked: bookmarks.contains(source, entry.url, item),
                            position: position(of: item)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { itemMenu(item) }

                    if !isSelecting, !source.isLocal {
                        DownloadButton(
                            state: downloads.state(source, item),
                            onDownload: { downloads.enqueue(source, entry: shown, items: [item]) },
                            onCancel: { downloads.cancel(ExtensionDownloads.key(source, item.url)) },
                            onDelete: { downloads.delete(ExtensionDownloads.key(source, item.url)) }
                        )
                        .padding(.trailing, 10)
                    }
                }
                Divider().padding(.leading, 16)
            }
        }
    }

    // MARK: - Opening

    /// Where reading stopped in an unfinished chapter or episode.
    private func position(of item: ExtensionItem) -> String? {
        guard !isRead(item), let value = ExtensionReadState.position(source, entry.url, item), value > 0 else { return nil }
        if isAnime {
            return String(format: "%d:%02d", value / 60, value % 60)
        }
        return String(localized: "Page \(value + 1)")
    }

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
        let ordered = readingOrder
        guard let index = ordered.firstIndex(where: { $0.id == episode.id }), index + 1 < ordered.count else { return nil }
        return ordered[index + 1]
    }

    private func load() async {
        loading = true
        defer { loading = false }
        // The last list shows at once, while the source is asked for the current one.
        if items.isEmpty, isSaved, let cached = ExtensionItemCache.load(source, entryURL: entry.url) { items = cached }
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
                self.error = missingExtension ?? error.localizedDescription
                challenge = CloudflareChallengeButton.url(from: error)
            }
        }
        if let fetched = await detailsTask.value {
            details = fetched
            library.update(source, entry: fetched)
        }
        if !isOffline, error == nil, !items.isEmpty {
            library.itemsLoaded(source, entry: shown, items: items)
        }
        if let resumeItemURL, !didResume, let item = items.first(where: { $0.url == resumeItemURL }) {
            didResume = true
            open(item)
        }
    }

    /// Says which extension a saved title needs, when it isn't installed (after a restore).
    private var missingExtension: String? {
        guard store.status == .ready, store.source(source.id) == nil else { return nil }
        return String(localized: "The extension for \(source.name) isn't installed. Install it in Browse to open this title.")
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
    let isBookmarked: Bool
    let position: String?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel(Text("Bookmarked"))
                    }
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isRead ? .secondary : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 6) {
                    if let position {
                        Text(position)
                            .foregroundStyle(Color.accentColor)
                    }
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
