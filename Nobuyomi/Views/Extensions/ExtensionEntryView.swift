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
    @State private var showingFeed = false
    /// The episode the feed handed to the full player, which opens once the feed has closed.
    @State private var feedHandoff: ExtensionItem?
    /// Where the feed opens instead of where watching stopped; and the episode it opens on once the
    /// player, which found the video vertical, has closed.
    @State private var feedStart: ExtensionItem?
    @State private var feedAfterPlayer: ExtensionItem?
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
    /// The seasons, for an anime that has those instead of episodes.
    @State private var seasons: [ExtensionEntry] = []
    /// The title's page as the extension gives it.
    @State private var siteURL: URL?
    @State private var browserPage: BrowserPage?
    @State private var commentsTarget: CommentsTarget?
    @State private var showingNotes = false
    @State private var showingEditInfo = false
    /// The cover, blurred, behind the whole page instead of only the header (Settings > Appearance).
    @AppStorage("nobu_title_cover_background") private var coverBackground = false
    @State private var duplicate: SavedTitle?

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
    private var shown: ExtensionEntry {
        (details.map { entry.filled(with: $0) } ?? entry).applying(library.title(source, entry.url)?.edits)
    }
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
            .sheet(item: $browserPage, onDismiss: { Task { await load() } }) { SourceBrowser(url: $0.url) }
            .sheet(item: $commentsTarget) { CommentsView(target: $0) }
            .sheet(isPresented: $showingNotes) {
                TitleNotesSheet(source: source, entry: shown)
            }
            .sheet(isPresented: $showingEditInfo) {
                EditTitleInfoSheet(source: source, entry: shown)
            }
            .alert("Already in Your Library", isPresented: Binding(
                get: { duplicate != nil },
                set: { if !$0 { duplicate = nil } }
            ), presenting: duplicate) { _ in
                Button("Add Anyway") { addToLibrary() }
                Button("Cancel", role: .cancel) {}
            } message: { saved in
                Text("\(saved.entry.title) is saved from \(saved.source.name). Move to Another Extension, in its menu, takes it here with its read marks.")
            }
            .task { await load(force: false) }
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
            .sheet(isPresented: $showingOtherSources) { OtherExtensionsSheet(title: shown.title, kind: source.kind, readerFactory: readerFactory) }
            .fullScreenCover(item: $readerDestination, onDismiss: readingEnded) { destination in
                readerFactory?.destination(for: destination)
                    .environment(\.readerComments, { [items, source, entry] key in
                        items.first { $0.url == key }.flatMap { CommentsTarget(source: source, entry: entry, item: $0) }
                    })
            }
            .fullScreenCover(item: $playingEpisode, onDismiss: playerEnded) { player(for: $0) }
            // The feed's cover hangs on a view of its own: several covers on one view can leave one
            // that won't close.
            .background {
                Color.clear.fullScreenCover(isPresented: $showingFeed, onDismiss: feedEnded) {
                    FeedPlayerView(
                        source: source, entry: shown, episodes: readingOrder, start: feedStart ?? (hasProgress ? nil : startItem),
                        onClose: { showingFeed = false }, onMinimize: minimize
                    ) { episode in
                        feedHandoff = episode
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
                queue: playerQueue(readerFactory),
                onNextEpisode: nextEpisode(after: episode).map { next -> () -> Void in { play(next) } },
                onPlayEpisode: { key in
                    if let item = items.first(where: { $0.url == key }) { play(item) }
                },
                // Once a title is known to be vertical, the player opened anyway stays the player.
                onVerticalVideo: VerticalTitles.contains(source, shown) ? nil : {
                    VerticalTitles.remember(source, shown)
                    feedAfterPlayer = episode
                    playingEpisode = nil
                }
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
                if !source.isLocal {
                    SimilarTitlesSection(title: shown.title, isAnime: isAnime, readerFactory: readerFactory)
                        .padding(.top, 18)
                }
                if hasSeasons {
                    SeasonsSection(source: source, seasons: seasons, isLoading: loading, readerFactory: readerFactory)
                        .padding(.top, 22)
                } else {
                    itemsHeader
                        .padding(.horizontal, 16)
                        .padding(.top, 22)
                        .padding(.bottom, 6)
                }
                itemsList
            }
            .padding(.bottom, 32)
        }
        .background { pageBackground }
        .navigationTitle(shown.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isSelecting {
                    Button("Done") { endSelecting() }
                } else {
                    if let url = webURL {
                        ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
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

    @ViewBuilder
    private var pageBackground: some View {
        if coverBackground {
            GeometryReader { geometry in
                CoverImage(url: shown.thumbnailUrl, source: source, entryURL: entry.url)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .blur(radius: 44)
                    .opacity(0.5)
                    .clipped()
            }
            .background(Color(.systemBackground))
            .overlay(Color(.systemBackground).opacity(0.45))
            .ignoresSafeArea()
        } else {
            Color(.systemBackground)
        }
    }

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            // The cover, blurred, behind the title (behind the whole page with that setting on).
            if coverBackground {
                Color.clear.frame(height: 260)
            } else {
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
            }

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
        VStack(spacing: 10) {
            if let first = startItem {
                Button {
                    open(first)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isAnime ? "play.fill" : "book.fill")
                        if hasProgress { Text("Continue \(first.name)") } else if isAnime { Text("Watch \(first.name)") } else { Text("Read \(first.name)") }
                    }
                    .font(.body.weight(.bold))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.nobuAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Color.nobuOnAccent)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                NobuActionTile(title: isSaved ? "In Library" : "Save", systemImage: isSaved ? "heart.fill" : "heart", tint: isSaved ? .red : .primary) {
                    toggleSaved()
                }
                .accessibilityLabel(Text(isSaved ? "Remove from Library" : "Add to Library"))
                NobuActionTile(title: "Tracking", systemImage: isTracked ? "checkmark.seal.fill" : "arrow.triangle.2.circlepath") {
                    showingTracker = true
                }
                if let target = CommentsTarget(source: source, entry: shown) {
                    NobuActionTile(title: "Comments", systemImage: "text.bubble") { commentsTarget = target }
                }
                if isAnime, !items.isEmpty {
                    NobuActionTile(title: "Feed", systemImage: "rectangle.stack.fill") { showingFeed = true }
                        .accessibilityLabel(Text("Watch as a Swipe Feed"))
                }
                if let url = webURL {
                    NobuActionTile(title: "Website", systemImage: "safari") { browserPage = BrowserPage(url: url) }
                }
            }
        }
    }

    /// Opens the full player for the episode the feed handed over, and refreshes the watched marks.
    private func feedEnded() {
        feedStart = nil
        if let episode = feedHandoff {
            feedHandoff = nil
            play(episode)
        }
        readingEnded()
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
        if isSaved {
            library.toggle(source, shown)
        } else if let saved = library.duplicate(of: shown.title, source: source) {
            duplicate = saved
        } else {
            addToLibrary()
        }
    }

    private func addToLibrary() {
        library.toggle(source, shown)
        // Settings > Library > Choose List on Save.
        if !library.categories.isEmpty, ExtensionServices.settings?.alwaysShowCategoryPicker == true {
            showingCategories = true
        }
    }

    private var hasSeasons: Bool { shown.hasSeasons == true }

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
                    showingNotes = true
                } label: {
                    Label("Notes", systemImage: "note.text")
                }
                Button {
                    showingEditInfo = true
                } label: {
                    Label("Edit Info", systemImage: "pencil")
                }
                Button {
                    library.setPinned(!library.isPinned(source, entry.url), source, entryURL: entry.url)
                } label: {
                    Label(
                        library.isPinned(source, entry.url) ? "Unpin" : "Pin to Top",
                        systemImage: library.isPinned(source, entry.url) ? "pin.slash" : "pin"
                    )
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
                Button {
                    browserPage = BrowserPage(url: url)
                } label: {
                    Label("Open Website or Sign In", systemImage: "safari")
                }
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

    /// The player closed: it may hand a vertical video on to the feed.
    private func playerEnded() {
        readingEnded()
        guard let episode = feedAfterPlayer else { return }
        feedAfterPlayer = nil
        feedStart = episode
        showingFeed = true
    }

    /// The feed's episode keeps playing in the small window over the app.
    private func minimize(_ episode: ExtensionItem) {
        guard let readerFactory else { return }
        let queue = playerQueue(readerFactory)
        if let viewModel = queue.make(episode.url) { MiniPlayer.shared.start(viewModel, queue: queue) }
    }

    private func readingEnded() {
        ReadingClock.shared.stop()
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
        if let target = CommentsTarget(source: source, entry: shown, item: item) {
            Button {
                commentsTarget = target
            } label: {
                Label("Comments", systemImage: "text.bubble")
            }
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
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .nobuGlass(in: Capsule(), interactive: false)
        .overlay(alignment: .top) {
            Text("\(selection.count) selected")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .nobuGlass(in: Capsule(), interactive: false)
                .offset(y: -12)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func selectionButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel(Text(label))
        .disabled(selection.isEmpty && systemImage != "checklist.checked")
    }

    /// The entry's page on the source's site.
    private var webURL: URL? {
        if let siteURL { return siteURL }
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
            if let notes = library.title(source, entry.url)?.notes, !notes.isEmpty {
                Button {
                    showingNotes = true
                } label: {
                    Label(notes, systemImage: "note.text")
                        .font(.callout)
                        .multilineTextAlignment(.leading)
                        .lineLimit(5)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if !shown.genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shown.genres, id: \.self) { genre in
                            NavigationLink {
                                ExtensionSourceView(source: source, readerFactory: readerFactory, initialQuery: genre)
                            } label: {
                                Text(genre)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(.secondarySystemFill), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Chapters and episodes

    private var itemsHeader: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(itemCountLabel)
                    .font(.title3.weight(.bold))
                if isOffline {
                    Text("Offline: showing downloads")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if missingCount > 0 {
                    Text("About \(missingCount) missing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            NobuButtonPill {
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
                        NobuPillIcon(systemImage: "arrow.down.circle")
                    }
                    .accessibilityLabel(Text("Download"))
                }
                Button {
                    showingOptions = true
                } label: {
                    NobuPillIcon(systemImage: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
                }
                .accessibilityLabel(Text("Sort & Filter"))
            }
        }
    }

    /// Whole numbers the list skips over, such as 4 and 5 between 3 and 6.
    private var missingCount: Int { ChapterGaps.missing(in: items.map(\.number)) }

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
                if missingExtension != nil {
                    MissingExtensionInstallButton(source: source) { Task { await load() } }
                } else if let challenge {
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

        let lastID = visibleItems.last?.id
        LazyVStack(spacing: 0) {
            ForEach(visibleItems) { item in
                HStack(spacing: 0) {
                    if isSelecting {
                        Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(selection.contains(item.id) ? Color.nobuAccent : Color.secondary)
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
                            source: source,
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
                if item.id != lastID { Divider().padding(.leading, 16) }
            }
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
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
        ReadingClock.shared.start(source.kind)
        ExtensionHistory.shared.record(source, entry: shown, item: item)
        library.markOpened(source, entryURL: entry.url)
        if source.kind == .manga {
            let chapters = ReaderChapterList.chapters(items, opening: item, filter: filter, isRead: isRead)
            readerDestination = .reading(
                item.asChapter(of: source),
                of: .manga(shown.asManga(chapters: chapters, source: source)),
                content: ReaderContentSource(
                    remote: nil,
                    extensionPages: ExtensionMangaPageLoader(source: source, chapters: items),
                    extensionText: ExtensionTextLoader(source: source, chapters: items)
                ),
                pluginID: ExtensionPluginID.make(source)
            )
        } else if VerticalTitles.contains(source, shown), PlaybackPreferences.shared.opensVerticalInFeed {
            feedStart = item
            showingFeed = true
        } else {
            playingEpisode = item
        }
    }

    /// The episodes in watching order, for the player once it's minimized and this page may be gone.
    private func playerQueue(_ factory: MediaDetailReaderViewFactory) -> PlayerQueue {
        let source = source, shown = shown, items = items
        var queue = PlayerQueue(order: readingOrder.map(\.url)) { key in
            guard let item = items.first(where: { $0.url == key }) else { return nil }
            ExtensionHistory.shared.record(source, entry: shown, item: item)
            return factory.makeVideoPlayerViewModel(
                streamLoader: ExtensionVideoStreamLoader(source: source, episodes: items),
                pluginID: ExtensionPluginID.make(source),
                anime: shown.asAnime(episodes: items),
                episode: item.asEpisode
            )
        }
        queue.comments = { key in
            items.first { $0.url == key }.flatMap { CommentsTarget(source: source, entry: shown, item: $0) }
        }
        return queue
    }

    /// Goes on to another episode without leaving the player.
    private func play(_ episode: ExtensionItem) {
        ExtensionHistory.shared.record(source, entry: shown, item: episode)
        playingEpisode = episode
    }

    /// The episode after `episode` in watching order, among those the filters show.
    private func nextEpisode(after episode: ExtensionItem) -> ExtensionItem? {
        let ordered = readingOrder
        guard let index = ordered.firstIndex(where: { $0.id == episode.id }), index + 1 < ordered.count else { return nil }
        return ordered[index + 1]
    }

    /// Asks the source for the title. Coming back to the page (`force` false) shows what this launch
    /// already loaded instead; pulling to refresh, trying again or signing in asks again.
    private func load(force: Bool = true) async {
        let cacheKey = ExtensionSessionCache.titleKey(source, entry.url)
        if !force, !source.isLocal, let cached = ExtensionSessionCache.titles[cacheKey] {
            details = cached.details
            items = cached.items
            seasons = cached.seasons
            error = nil
            challenge = nil
            loading = false
            if siteURL == nil {
                Task { siteURL = try? await store.webURL(source, entry: entry) }
            }
            resumeIfNeeded()
            return
        }
        loading = true
        defer { loading = false }
        // The last list shows at once, while the source is asked for the current one.
        if items.isEmpty, isSaved, let cached = ExtensionItemCache.load(source, entryURL: entry.url) { items = cached }
        // Details and the item list are separate requests; let them run side by side.
        let detailsTask = Task { try? await store.details(source, entry: entry) }
        if !source.isLocal, siteURL == nil {
            Task { siteURL = try? await store.webURL(source, entry: entry) }
        }
        do {
            if hasSeasons {
                seasons = try await store.seasons(source, entry: entry)
            } else {
                items = try await store.items(source, entry: entry)
            }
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
            // Only the details say that an anime has seasons instead of episodes.
            if fetched.hasSeasons == true, seasons.isEmpty {
                items = []
                error = nil
                do {
                    seasons = try await store.seasons(source, entry: entry)
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
        if !isOffline, error == nil, !items.isEmpty {
            library.itemsLoaded(source, entry: shown, items: items)
        }
        if !isOffline, error == nil, !source.isLocal, !items.isEmpty || !seasons.isEmpty {
            ExtensionSessionCache.titles[cacheKey] = .init(details: details, items: items, seasons: seasons)
        }
        resumeIfNeeded()
    }

    private func resumeIfNeeded() {
        if let resumeItemURL, !didResume, let item = items.first(where: { $0.url == resumeItemURL }) {
            didResume = true
            open(item)
        }
    }

    /// Says which extension a saved title needs, when it isn't installed (after a restore).
    private var missingExtension: String? {
        guard store.status == .ready, store.source(source.id) == nil else { return nil }
        return String(localized: "This title needs the \(source.name) extension, which isn't installed.")
    }

    /// Mihon's SManga status codes.
    nonisolated static func statusLabel(_ status: Int) -> String? {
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
