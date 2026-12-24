import SourceKit
import SwiftUI

/// How the Library looks and what it shows. Remembered.
@Observable
final class LibraryPreferences {
    static let shared = LibraryPreferences()

    enum Display: String, CaseIterable {
        case compact
        case comfortable
        case coverOnly
        case list

        var title: LocalizedStringKey {
            switch self {
            case .compact: "Compact Grid"
            case .comfortable: "Comfortable Grid"
            case .coverOnly: "Covers Only"
            case .list: "List"
            }
        }
    }

    /// What the Library is divided by.
    enum Grouping: String, CaseIterable {
        case nothing
        case source
        case status
        case language
        case series
        case tag
        case tracker

        var title: LocalizedStringKey {
            switch self {
            case .nothing: "Nothing"
            case .source: "Source"
            case .status: "Status"
            case .language: "Language"
            case .series: "Series"
            case .tag: "Tag"
            case .tracker: "Tracker"
            }
        }

        /// The section of titles in no series, last when grouping by series.
        static var noSeries: String { String(localized: "Not in a Series") }

        /// The section of titles without tags, last when grouping by tag.
        static var noTags: String { String(localized: "No Tags") }

        /// The section of titles no tracker follows, last when grouping by tracker.
        static var notTracked: String { String(localized: "Not Tracked") }

        /// The section that comes last, after the named ones, if this grouping has one.
        var leftover: String? {
            switch self {
            case .series: Self.noSeries
            case .tag: Self.noTags
            case .tracker: Self.notTracked
            default: nil
            }
        }

        /// Every section a title belongs in: one, except by tag or tracker, where a title is in each of its tags
        /// or each tracker that follows it.
        @MainActor
        func names(of title: SavedTitle) -> [String] {
            switch self {
            case .tag:
                let tags = Set(title.entry.genres.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
                return tags.isEmpty ? [Self.noTags] : Array(tags)
            case .tracker:
                guard let trackers = ExtensionServices.trackers else { return [Self.notTracked] }
                let media = ExtensionReadState.media(title.source, title.entry.url)
                let names = trackers.authenticatedProviders
                    .filter { trackers.trackerId(for: media, providerId: $0.identifier) != nil }
                    .map(\.name)
                // Once each: two trackers with one name would put the title in a section twice.
                var seen = Set<String>()
                let unique = names.filter { seen.insert($0).inserted }
                return unique.isEmpty ? [Self.notTracked] : unique
            default:
                return [name(of: title)]
            }
        }

        func name(of title: SavedTitle) -> String {
            switch self {
            case .nothing: ""
            case .source: title.source.name
            case .status: ExtensionEntryView.statusLabel(title.entry.status) ?? String(localized: "Unknown")
            case .language: ContentLanguagePreferences.displayName(title.source.lang)
            case .series: LibrarySeries.shared.series(of: title.id) ?? Self.noSeries
            case .tag: title.entry.genres.first ?? Self.noTags
            case .tracker: Self.notTracked
            }
        }
    }

    var grouping: Grouping { didSet { defaults.set(grouping.rawValue, forKey: "nobu_library_grouping") } }
    /// Only titles with all of these genres.
    var genres: Set<String> { didSet { defaults.set(Array(genres), forKey: "nobu_library_genres") } }
    var sort: LibrarySort { didSet { defaults.set(sort.rawValue, forKey: "nobu_library_sort") } }
    var ascending: Bool { didSet { defaults.set(ascending, forKey: "nobu_library_ascending") } }
    var display: Display { didSet { defaults.set(display.rawValue, forKey: "nobu_library_display") } }
    /// The narrowest a cover gets, in points.
    var coverWidth: Double { didSet { defaults.set(coverWidth, forKey: "nobu_library_cover_width") } }
    var showsUnread: Bool { didSet { defaults.set(showsUnread, forKey: "nobu_library_badge_unread") } }
    var showsDownloaded: Bool { didSet { defaults.set(showsDownloaded, forKey: "nobu_library_badge_downloaded") } }
    var showsLanguage: Bool { didSet { defaults.set(showsLanguage, forKey: "nobu_library_badge_language") } }
    var unread: ItemFilter.Match? { didSet { save(unread, "nobu_library_filter_unread") } }
    var downloaded: ItemFilter.Match? { didSet { save(downloaded, "nobu_library_filter_downloaded") } }
    var started: ItemFilter.Match? { didSet { save(started, "nobu_library_filter_started") } }
    var bookmarked: ItemFilter.Match? { didSet { save(bookmarked, "nobu_library_filter_bookmarked") } }
    var completed: ItemFilter.Match? { didSet { save(completed, "nobu_library_filter_completed") } }
    var tracked: ItemFilter.Match? { didSet { save(tracked, "nobu_library_filter_tracked") } }

    var isFiltering: Bool {
        [unread, downloaded, started, bookmarked, completed, tracked].contains { $0 != nil } || !genres.isEmpty
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func match(_ key: String) -> ItemFilter.Match? { defaults.string(forKey: key).flatMap(ItemFilter.Match.init(rawValue:)) }
        grouping = defaults.string(forKey: "nobu_library_grouping").flatMap(Grouping.init(rawValue:)) ?? .nothing
        genres = Set(defaults.stringArray(forKey: "nobu_library_genres") ?? [])
        sort = defaults.string(forKey: "nobu_library_sort").flatMap(LibrarySort.init(rawValue:)) ?? .recentlyRead
        ascending = defaults.bool(forKey: "nobu_library_ascending")
        display = defaults.string(forKey: "nobu_library_display").flatMap(Display.init(rawValue:)) ?? .compact
        coverWidth = defaults.object(forKey: "nobu_library_cover_width") as? Double ?? 108
        showsUnread = defaults.object(forKey: "nobu_library_badge_unread") as? Bool ?? true
        showsDownloaded = defaults.object(forKey: "nobu_library_badge_downloaded") as? Bool ?? true
        showsLanguage = defaults.bool(forKey: "nobu_library_badge_language")
        unread = match("nobu_library_filter_unread")
        downloaded = match("nobu_library_filter_downloaded")
        started = match("nobu_library_filter_started")
        bookmarked = match("nobu_library_filter_bookmarked")
        completed = match("nobu_library_filter_completed")
        tracked = match("nobu_library_filter_tracked")
    }

    private func save(_ match: ItemFilter.Match?, _ key: String) {
        defaults.set(match?.rawValue, forKey: key)
    }

    func clearFilters() {
        unread = nil
        downloaded = nil
        started = nil
        bookmarked = nil
        completed = nil
        tracked = nil
        genres = []
    }

    func admits(_ title: SavedTitle) -> Bool {
        let downloads = ExtensionDownloads.shared
        guard genres.isSubset(of: title.entry.genres) else { return false }
        return unread?.admits((title.unreadCount ?? 0) > 0) ?? true
            && downloaded?.admits(downloads.downloadCount(for: title.source, entryURL: title.entry.url) > 0) ?? true
            && started?.admits(title.isStarted) ?? true
            && bookmarked?.admits(ExtensionBookmarks.shared.count(title) > 0) ?? true
            && completed?.admits(title.isCompleted) ?? true
            && tracked?.admits(
                ExtensionServices.trackers?.hasAuthenticatedLink(for: ExtensionReadState.media(title.source, title.entry.url)) ?? false
            ) ?? true
    }
}

/// How the Library is ordered.
enum LibrarySort: String, CaseIterable {
    case recentlyRead
    case recentlyAdded
    case recentlyUpdated
    case title
    case unread
    case total

    var title: LocalizedStringKey {
        switch self {
        case .recentlyRead: "Last Read"
        case .recentlyAdded: "Date Added"
        case .recentlyUpdated: "Last Update"
        case .title: "Title"
        case .unread: "Unread"
        case .total: "Total Chapters"
        }
    }

    /// In the order's usual direction: newest, most, or A to Z first.
    func areInOrder(_ lhs: SavedTitle, _ rhs: SavedTitle) -> Bool {
        switch self {
        case .recentlyRead:
            return (lhs.lastOpened ?? lhs.dateAdded) > (rhs.lastOpened ?? rhs.dateAdded)
        case .recentlyAdded:
            return lhs.dateAdded > rhs.dateAdded
        case .recentlyUpdated:
            return (lhs.lastUpdated ?? .distantPast, lhs.dateAdded) > (rhs.lastUpdated ?? .distantPast, rhs.dateAdded)
        case .title:
            return lhs.entry.title.localizedStandardCompare(rhs.entry.title) == .orderedAscending
        case .unread:
            return (lhs.unreadCount ?? 0) > (rhs.unreadCount ?? 0)
        case .total:
            return (lhs.itemCount ?? 0) > (rhs.itemCount ?? 0)
        }
    }
}

/// The Library tab: manga and anime saved with the heart, by category, with unread counts, filters,
/// sorting, selection and downloads.
struct ExtensionLibraryView: View {
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var library = ExtensionLibrary.shared
    @State private var downloads = ExtensionDownloads.shared
    @State private var history = ExtensionHistory.shared
    @State private var preferences = LibraryPreferences.shared
    @State private var kind: LibraryKind = .all
    /// The category shown; nil is every title.
    @State private var category: String?
    @State private var query = ""
    @State private var showingDownloads = false
    @State private var showingOptions = false
    @State private var isSelecting = false
    @State private var selection: Set<String> = []
    @State private var showingCategories = false
    @State private var showingSeries = false
    @State private var confirmingRemoval = false
    /// Picking which of the selected titles the others merge into.
    @State private var choosingMergeMain = false
    @State private var showingManager = false
    @State private var randomTitle: SavedTitle?
    @State private var showingMigration = false
    @State private var showingUpcoming = false
    @State private var showingStatistics = false

    private enum LibraryKind: Hashable {
        case all
        case anime
        case manga
        case novels

        var title: String {
            switch self {
            case .all: String(localized: "All Kinds")
            case .anime: String(localized: "Anime")
            case .manga: String(localized: "Manga")
            case .novels: String(localized: "Novels")
            }
        }

        func admits(_ source: ExtensionSource) -> Bool {
            switch self {
            case .all: true
            case .anime: source.kind == .anime
            case .manga: source.kind == .manga && !source.isNovel
            case .novels: source.isNovel
            }
        }
    }

    private var titles: [SavedTitle] {
        let search = LibrarySearch(query)
        let hiddenIDs = Set(library.categories.filter(\.isHidden).map(\.id))
        let shown = ExtensionLibrary.cards(library.titles)
            .filter { kind.admits($0.source) }
            .filter { category == nil ? !ExtensionLibrary.isHidden($0, hiddenIDs: hiddenIDs) : inCategory($0, category ?? "") }
            .filter { search.isEmpty || search.matches($0) }
            .filter { preferences.admits($0) }
            .sorted(by: preferences.sort.areInOrder)
        let ordered = preferences.ascending ? shown.reversed() : shown
        return ordered.filter { $0.pinned == true } + ordered.filter { $0.pinned != true }
    }

    private var groups: [(name: String, titles: [SavedTitle])] {
        guard preferences.grouping != .nothing else { return [("", titles)] }
        let grouping = preferences.grouping
        // A title can be in more than one section (by tag or tracker); each keeps the Library's order.
        var sections: [String: [SavedTitle]] = [:]
        for title in titles {
            for name in grouping.names(of: title) { sections[name, default: []].append(title) }
        }
        let sorted = sections
            .map { (name: $0.key, titles: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard let loose = grouping.leftover else { return sorted }
        return sorted.filter { $0.name != loose } + sorted.filter { $0.name == loose }
    }

    /// How many Library cards each category holds, by its id, the default category included.
    private var categoryCounts: [String: Int] {
        var counts: [String: Int] = [:]
        for title in ExtensionLibrary.cards(library.titles) where kind.admits(title.source) {
            let ids = title.categories ?? []
            if ids.isEmpty { counts[Self.defaultCategory, default: 0] += 1 }
            for id in ids { counts[id, default: 0] += 1 }
        }
        return counts
    }

    /// The default category holds titles in none.
    private static let defaultCategory = "default"

    private func inCategory(_ title: SavedTitle, _ id: String) -> Bool {
        let ids = title.categories ?? []
        return id == Self.defaultCategory ? ids.isEmpty : ids.contains(id)
    }

    /// Library titles opened last, to pick up where reading or watching stopped.
    private var continuing: [HistoryRecord] {
        let shown = Set(library.titles.filter { kind.admits($0.source) }.map(\.id))
        return Array(history.records.filter { shown.contains($0.id) }.prefix(10))
    }

    private var showsContinuing: Bool {
        !isSelecting && query.isEmpty && category == nil && !continuing.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    NobuSearchField(Text("Search your library"), text: $query) {
                        NobuSearchFieldButton(
                            label: "Sort and Filter",
                            systemImage: preferences.isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
                        ) {
                            showingOptions = true
                        }
                    }
                    chipBar
                    if library.isRefreshing { LibraryRefreshStatus() }
                    if !library.isRefreshing, !library.refreshFailures.isEmpty {
                        NavigationLink {
                            RefreshFailuresView(readerFactory: readerFactory)
                        } label: {
                            Label("\(library.refreshFailures.count) titles couldn't be checked", systemImage: "exclamationmark.triangle")
                                .font(.footnote)
                        }
                        .padding(.horizontal, 16)
                    }

                    if library.titles.isEmpty {
                        emptyState
                    } else {
                        if showsContinuing { continueShelf }
                        // Filtered and sorted once for this drawing; the grid and the empty check share it.
                        let shown = groups
                        if shown.allSatisfy({ $0.titles.isEmpty }) {
                            nothingMatches
                        } else {
                            grid(shown)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.immediately)
            .nobuTabRoot(Text("Library"))
            .refreshable {
                await library.refresh(only: category == Self.defaultCategory ? nil : category)
                Haptics.success()
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting { selectionBar }
            }
            .sheet(isPresented: $showingDownloads) {
                ExtensionDownloadsView(readerFactory: readerFactory)
            }
            .opensDownloadsFromLiveActivity($showingDownloads)
            .sheet(isPresented: $showingOptions) {
                LibraryOptionsSheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingMigration, onDismiss: endSelecting) {
                MassMigrationView(titles: selectedTitles.filter { !$0.source.isLocal })
            }
            .sheet(isPresented: $showingCategories, onDismiss: endSelecting) {
                ExtensionCategoriesSheet(titleIDs: selection)
            }
            .sheet(isPresented: $showingSeries, onDismiss: endSelecting) {
                LibrarySeriesSheet(titleIDs: selection)
            }
            .confirmationDialog("Merge into Which Title?", isPresented: $choosingMergeMain, titleVisibility: .visible) {
                ForEach(selectedTitles) { title in
                    Button("\(title.entry.title) · \(title.source.name)") {
                        library.merge(Array(selection), into: title.id)
                        endSelecting()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The Library shows the title you pick, with the others' unread chapters counted in. Its page lists the other sources, so you can read from any of them.")
            }
            .confirmationDialog(
                "Remove \(selection.count) titles from the Library?",
                isPresented: $confirmingRemoval,
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    for title in selectedTitles { library.remove(title.source, entryURL: title.entry.url) }
                    Haptics.removal()
                    endSelecting()
                }
            }
            .navigationDestination(isPresented: $showingManager) { ExtensionCategoryManagerView() }
            .navigationDestination(isPresented: $showingUpcoming) { UpcomingView(readerFactory: readerFactory) }
            .navigationDestination(isPresented: $showingStatistics) { StatisticsView() }
            .navigationDestination(item: $randomTitle) { title in
                ExtensionEntryView(source: title.source, entry: title.entry, readerFactory: readerFactory)
            }
            .task {
                openFromSpotlight()
                LibrarySpotlight.shared.index(library.titles)
                await library.repairMissingCovers()
            }
            .onChange(of: library.titles.count) { _, _ in LibrarySpotlight.shared.index(library.titles) }
            .onChange(of: LibrarySpotlight.shared.pendingTitleID) { _, _ in openFromSpotlight() }
        }
    }

    /// Shows the title Spotlight opened Kura on.
    private func openFromSpotlight() {
        if let title = LibrarySpotlight.shared.takePending(from: library.titles) { randomTitle = title }
    }

    // MARK: - Parts

    /// The title, and Downloads and More in one pill; while selecting, Select All and Done.
    @ViewBuilder
    private var header: some View {
        if isSelecting {
            NobuTabHeader(Text("\(selection.count) Selected")) {
                Button {
                    selection = Set(titles.map(\.id))
                } label: {
                    NobuPillText(title: "Select All")
                }
                Button {
                    endSelecting()
                } label: {
                    NobuPillText(title: "Done")
                }
            }
        } else {
            NobuTabHeader(Text("Library")) {
                Button {
                    showingDownloads = true
                } label: {
                    NobuPillIcon(systemImage: downloads.queue.isEmpty ? "arrow.down.circle" : "arrow.down.circle.dotted")
                }
                .accessibilityLabel(Text("Downloads"))
                Menu {
                    moreMenu
                } label: {
                    NobuPillIcon(systemImage: "ellipsis")
                }
                .accessibilityLabel(Text("More"))
            }
        }
    }

    /// The kind, as a menu, then the categories. Tapping the category shown again shows them all.
    private var chipBar: some View {
        let counts = categoryCounts
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Kind", selection: $kind) {
                        Text("All Kinds").tag(LibraryKind.all)
                        Text("Anime").tag(LibraryKind.anime)
                        Text("Manga").tag(LibraryKind.manga)
                        if library.titles.contains(where: { $0.source.isNovel }) {
                            Text("Novels").tag(LibraryKind.novels)
                        }
                    }
                } label: {
                    NobuChip(title: kind.title, isOn: kind != .all, opensMenu: true)
                }
                .accessibilityLabel(Text("Kind"))
                .accessibilityValue(Text(kind.title))
                if !library.categories.isEmpty, library.titles.contains(where: { $0.categories?.isEmpty ?? true }) {
                    categoryChip(String(localized: "Default"), id: Self.defaultCategory, count: counts[Self.defaultCategory] ?? 0)
                }
                ForEach(library.categories.filter { !$0.isHidden }) { category in
                    categoryChip(category.name, id: category.id, count: counts[category.id] ?? 0)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func categoryChip(_ name: String, id: String, count: Int) -> some View {
        let isShown = category == id
        return Button {
            category = isShown ? nil : id
            Haptics.selection()
        } label: {
            NobuChip(title: name, isOn: isShown, count: count)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    /// What was read or watched last, as wide cards that resume it.
    private var continueShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            NobuSectionTitle(Text("Continue"))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(continuing) { record in
                        NavigationLink {
                            ExtensionEntryView(
                                source: record.source,
                                entry: record.entry,
                                readerFactory: readerFactory,
                                resumeItemURL: record.item.url
                            )
                        } label: {
                            ContinueCard(record: record)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                withAnimation { history.remove(record) }
                                Haptics.removal()
                            } label: {
                                Label("Remove from History", systemImage: "minus.circle")
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 4)
    }

    private var nothingMatches: some View {
        VStack(spacing: 10) {
            Text("Nothing matches.")
                .foregroundStyle(.secondary)
            if preferences.isFiltering {
                Button("Clear Filters") { preferences.clearFilters() }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    @ViewBuilder
    private func grid(_ groups: [(name: String, titles: [SavedTitle])]) -> some View {
        ForEach(groups, id: \.name) { group in
            NobuSectionTitle(group.name.isEmpty ? Text("All Titles") : Text(verbatim: group.name)) {
                Text(group.titles.count, format: .number)
                    .monospacedDigit()
            }
            .padding(.top, 6)
            grid(of: group.titles)
        }
    }

    @ViewBuilder
    private func grid(of shown: [SavedTitle]) -> some View {
        if preferences.display == .list {
            LazyVStack(spacing: 0) {
                ForEach(shown) { title in
                    item(title) { LibraryListRow(title: title, isSelected: isSelected(title)) }
                    Divider().padding(.leading, 78)
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: preferences.coverWidth), spacing: 12)], spacing: 16) {
                ForEach(shown) { title in
                    item(title) { LibraryCover(title: title, display: preferences.display, isSelected: isSelected(title)) }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func isSelected(_ title: SavedTitle) -> Bool? {
        isSelecting ? selection.contains(title.id) : nil
    }

    @ViewBuilder
    private func item(_ title: SavedTitle, @ViewBuilder label: () -> some View) -> some View {
        if isSelecting {
            Button {
                selection.formSymmetricDifference([title.id])
                Haptics.selection()
            } label: {
                label()
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink {
                ExtensionEntryView(source: title.source, entry: title.entry, readerFactory: readerFactory)
            } label: {
                label()
            }
            .buttonStyle(.plain)
            .contextMenu { menu(title) }
        }
    }

    @ViewBuilder
    private func menu(_ title: SavedTitle) -> some View {
        Button {
            isSelecting = true
            selection = [title.id]
        } label: {
            Label("Select", systemImage: "checkmark.circle")
        }
        Button {
            selection = [title.id]
            showingCategories = true
        } label: {
            Label("Categories", systemImage: "folder")
        }
        Button {
            selection = [title.id]
            showingSeries = true
        } label: {
            Label("Series", systemImage: "square.stack")
        }
        Button {
            library.setPinned(title.pinned != true, title.source, entryURL: title.entry.url)
        } label: {
            Label(title.pinned == true ? "Unpin" : "Pin to Top", systemImage: title.pinned == true ? "pin.slash" : "pin")
        }
        Button {
            UIPasteboard.general.string = title.entry.title
            Haptics.tap()
        } label: {
            Label("Copy Title", systemImage: "doc.on.doc")
        }
        Button {
            mark([title], read: true)
        } label: {
            Label("Mark All as Read", systemImage: "checkmark.circle.fill")
        }
        Button {
            downloadUnread([title], limit: 5)
        } label: {
            Label("Download Next 5 Unread", systemImage: "arrow.down.circle")
        }
        Button(role: .destructive) {
            library.remove(title.source, entryURL: title.entry.url)
            Haptics.removal()
        } label: {
            Label("Remove from Library", systemImage: "heart.slash")
        }
    }

    @ViewBuilder
    private var moreMenu: some View {
        Button {
            Task { await library.refresh() }
        } label: {
            Label("Check for New Chapters", systemImage: "arrow.clockwise")
        }
        Button {
            isSelecting = true
        } label: {
            Label("Select", systemImage: "checkmark.circle")
        }
        Button {
            showingManager = true
        } label: {
            Label("Edit Categories", systemImage: "folder")
        }
        Button {
            randomTitle = titles.randomElement()
        } label: {
            Label("Open a Random Title", systemImage: "dice")
        }
        .disabled(titles.isEmpty)
        Divider()
        Button {
            showingUpcoming = true
        } label: {
            Label("Upcoming", systemImage: "calendar")
        }
        Button {
            showingStatistics = true
        } label: {
            Label("Statistics", systemImage: "chart.bar")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.red.opacity(0.85))
            Text("Your library is empty")
                .font(.headline)
            Text("Tap the heart on a manga or anime to keep it here. Pull down to check your library for new chapters and episodes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 60)
    }

    // MARK: - Selection

    private var selectedTitles: [SavedTitle] { library.titles.filter { selection.contains($0.id) } }

    private func endSelecting() {
        isSelecting = false
        selection = []
    }

    private var selectionBar: some View {
        HStack(spacing: 0) {
            selectionButton("folder", label: "Categories") { showingCategories = true }
            selectionButton("square.stack", label: "Series") { showingSeries = true }
            selectionButton("checkmark.circle", label: "Mark as Read") {
                mark(selectedTitles, read: true)
                endSelecting()
            }
            selectionButton("circle", label: "Mark as Unread") {
                mark(selectedTitles, read: false)
                endSelecting()
            }
            selectionButton("arrow.down.circle", label: "Download Unread") {
                downloadUnread(selectedTitles, limit: nil)
                endSelecting()
            }
            selectionButton("arrow.left.arrow.right", label: "Move to Other Extensions") { showingMigration = true }
            selectionButton("rectangle.stack.badge.plus", label: "Merge") { choosingMergeMain = true }
                .disabled(selection.count < 2)
            selectionButton("trash", label: "Remove") { confirmingRemoval = true }
        }
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func selectionButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .accessibilityLabel(Text(label))
        .disabled(selection.isEmpty)
    }

    private func mark(_ marked: [SavedTitle], read: Bool) {
        read ? Haptics.success() : Haptics.removal()
        Task {
            for title in marked {
                let items = ExtensionItemCache.load(title.source, entryURL: title.entry.url) ?? []
                await ExtensionReadState.setRead(read, title.source, title.entry.url, items)
            }
        }
    }

    private func downloadUnread(_ chosen: [SavedTitle], limit: Int?) {
        Haptics.tap()
        for title in chosen {
            let items = ExtensionItemCache.load(title.source, entryURL: title.entry.url) ?? []
            let filter = ItemFilter.load(source: title.source, entryURL: title.entry.url)
            let unread = ItemOrder(field: .number, descending: false).sorted(items.filter { filter.admitsGroup($0) })
                .filter { !ExtensionReadState.isRead(title.source, title.entry.url, $0) }
            downloads.enqueue(title.source, entry: title.entry, items: limit.map { Array(unread.prefix($0)) } ?? unread)
        }
    }

}

/// How far a Library check has got. Its own view, so the count going up redraws only this line and not
/// the whole Library.
private struct LibraryRefreshStatus: View {
    @State private var library = ExtensionLibrary.shared

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Checking \(library.refreshedCount) of \(library.refreshTotal) for new chapters")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
    }
}

private struct LibraryCover: View {
    let title: SavedTitle
    let display: LibraryPreferences.Display
    let isSelected: Bool?

    @State private var preferences = LibraryPreferences.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            cover
                .overlay(alignment: .topLeading) { LibraryBadges(title: title, showsUnread: false).padding(6) }
                .overlay(alignment: .topTrailing) {
                    if preferences.showsUnread, let unread = title.unreadCount, unread > 0 {
                        NobuCountBadge(count: unread).padding(6)
                    }
                }
                .overlay {
                    if let isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.nobuAccent, lineWidth: isSelected ? 4 : 0)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if let isSelected { SelectionMark(isSelected: isSelected).padding(8) }
                }
            if display == .comfortable {
                Text(title.entry.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    @ViewBuilder
    private var cover: some View {
        if display == .compact {
            EntryCover(entry: title.entry, source: title.source)
        } else {
            CoverImage(url: title.entry.thumbnailUrl, source: title.source, entryURL: title.entry.url)
                .aspectRatio(2 / 3, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct LibraryListRow: View {
    let title: SavedTitle
    let isSelected: Bool?

    var body: some View {
        HStack(spacing: 12) {
            if let isSelected {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.nobuAccent : Color.secondary)
            }
            CoverImage(url: title.entry.thumbnailUrl, source: title.source, entryURL: title.entry.url)
                .frame(width: 46, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title.entry.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(title.source.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            LibraryBadges(title: title)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

/// Unread and downloaded counts, the language, and whether it is anime.
private struct LibraryBadges: View {
    let title: SavedTitle
    /// Off on covers, which show the unread count in their other corner.
    var showsUnread = true

    @State private var preferences = LibraryPreferences.shared
    @State private var downloads = ExtensionDownloads.shared

    var body: some View {
        HStack(spacing: 4) {
            if showsUnread, preferences.showsUnread, let unread = title.unreadCount, unread > 0 {
                badge(Text("\(unread)"), color: .nobuAccent)
            }
            if preferences.showsDownloaded {
                let count = downloads.downloadCount(for: title.source, entryURL: title.entry.url)
                if count > 0 { badge(Text("\(count)"), color: .green) }
            }
            if preferences.showsLanguage, !title.source.lang.isEmpty {
                badge(Text(title.source.lang.uppercased()), color: .black.opacity(0.55))
            }
            Image(systemName: title.source.kind == .anime ? "play.rectangle.fill" : "book.closed.fill")
                .font(.caption2)
                .foregroundStyle(.white)
                .padding(4)
                .background(.black.opacity(0.45), in: Circle())
        }
    }

    private func badge(_ text: Text, color: Color) -> some View {
        text
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color, in: Capsule())
    }
}

/// Filters, order and look of the Library.
private struct LibraryOptionsSheet: View {
    @State private var preferences = LibraryPreferences.shared
    @State private var library = ExtensionLibrary.shared
    @State private var page: Page = .filter
    @Environment(\.dismiss) private var dismiss

    private enum Page: Hashable {
        case filter
        case sort
        case display
    }

    private var knownGenres: [String] {
        Set(library.titles.flatMap(\.entry.genres)).union(preferences.genres).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Page", selection: $page) {
                        Text("Filter").tag(Page.filter)
                        Text("Sort").tag(Page.sort)
                        Text("Display").tag(Page.display)
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                switch page {
                case .filter: filterSections
                case .sort: sortSections
                case .display: displaySections
                }
            }
            .navigationTitle("Sort and Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var filterSections: some View {
        Section {
            MatchPicker(title: "Unread", match: $preferences.unread)
            MatchPicker(title: "Downloaded", match: $preferences.downloaded)
            MatchPicker(title: "Started", match: $preferences.started)
            MatchPicker(title: "Bookmarked", match: $preferences.bookmarked)
            MatchPicker(title: "Completed", match: $preferences.completed)
            MatchPicker(title: "Tracked", match: $preferences.tracked)
            NavigationLink {
                genreList
            } label: {
                LabeledContent("Genres", value: preferences.genres.sorted().joined(separator: ", "))
            }
            if preferences.isFiltering {
                Button("Clear Filters") { preferences.clearFilters() }
            }
        } header: {
            Text("Show")
        } footer: {
            Text(MatchPicker.explanation)
        }
    }

    @ViewBuilder
    private var sortSections: some View {
        Section {
            Picker("Group By", selection: $preferences.grouping) {
                ForEach(LibraryPreferences.Grouping.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        Section("Sort By") {
            Picker("Sort By", selection: $preferences.sort) {
                ForEach(LibrarySort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Toggle("Reverse", isOn: $preferences.ascending)
        }
    }

    @ViewBuilder
    private var displaySections: some View {
        Section("Layout") {
            Picker("Layout", selection: $preferences.display) {
                ForEach(LibraryPreferences.Display.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if preferences.display != .list {
                HStack {
                    Text("Cover Size")
                    Slider(value: $preferences.coverWidth, in: 80...200, step: 4)
                }
            }
        }
        Section("On Covers") {
            Toggle("Unread Count", isOn: $preferences.showsUnread)
            Toggle("Download Count", isOn: $preferences.showsDownloaded)
            Toggle("Language", isOn: $preferences.showsLanguage)
        }
    }

    private var genreList: some View {
        List(knownGenres, id: \.self) { genre in
            Button {
                preferences.genres.formSymmetricDifference([genre])
            } label: {
                HStack {
                    Text(genre).foregroundStyle(.primary)
                    Spacer()
                    if preferences.genres.contains(genre) {
                        Image(systemName: "checkmark").foregroundStyle(Color.nobuAccent)
                    }
                }
            }
        }
        .navigationTitle("Genres")
    }
}
