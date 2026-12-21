import SwiftUI

/// The two pages of `ExtensionHistoryView`.
enum ExtensionHistoryPage: Hashable {
    /// What was read and watched last.
    case history
    /// New chapters and episodes of the titles in the Library.
    case updates
}

/// What was opened last (History), and what is new in the Library (Updates). Each has its own tab;
/// with no `fixedPage` the screen shows both, one at a time.
struct ExtensionHistoryView: View {
    var readerFactory: MediaDetailReaderViewFactory?
    /// The one page to show, with no picker between them.
    var fixedPage: ExtensionHistoryPage?

    private typealias Page = ExtensionHistoryPage

    @State private var chosenPage: Page = .history
    private var page: Page { fixedPage ?? chosenPage }
    @State private var updates = ExtensionUpdates.shared
    @State private var history = ExtensionHistory.shared
    @State private var library = ExtensionLibrary.shared
    @State private var query = ""
    @State private var confirmingClear = false
    @State private var openedTitle: HistoryRecord?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    top
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                switch page {
                case .history:
                    HistoryRows(history: history, query: query, readerFactory: readerFactory, openedTitle: $openedTitle)
                case .updates:
                    UpdateRows(updates: updates, query: query, readerFactory: readerFactory)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollDismissesKeyboard(.immediately)
            .nobuTabRoot(page == .history ? Text("History") : Text("Updates"))
            .navigationDestination(item: $openedTitle) { record in
                ExtensionEntryView(source: record.source, entry: record.entry, readerFactory: readerFactory)
            }
            .refreshable {
                if page == .updates { await library.refresh() }
            }
            .confirmationDialog(
                page == .history ? Text("Clear all history?") : Text("Clear all updates?"),
                isPresented: $confirmingClear,
                titleVisibility: .visible
            ) {
                Button("Clear", role: .destructive) {
                    if page == .history { history.clear() } else { updates.clear() }
                }
            } message: {
                Text("Read and watched marks stay.")
            }
            .onChange(of: chosenPage) { newPage in
                if newPage == .updates { updates.markSeen() }
            }
            .onDisappear {
                if page == .updates { updates.markSeen() }
            }
        }
    }

    /// The header with Clear, the search field, and History or Updates.
    private var top: some View {
        VStack(alignment: .leading, spacing: 14) {
            NobuTabHeader(page == .history ? Text("History") : Text("Updates")) {
                Button {
                    confirmingClear = true
                } label: {
                    NobuPillIcon(systemImage: "trash")
                }
                .accessibilityLabel(page == .history ? Text("Clear History") : Text("Clear Updates"))
                .disabled(page == .history ? history.records.isEmpty : updates.records.isEmpty)
            }
            NobuSearchField(page == .history ? Text("Search history") : Text("Search updates"), text: $query)
            if fixedPage == nil {
                Picker("Page", selection: $chosenPage) {
                    Text("History").tag(Page.history)
                    Text(updates.newCount > 0 ? "Updates · \(updates.newCount)" : "Updates").tag(Page.updates)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 4)
    }

    static func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .abbreviated, time: .omitted)
    }

    /// Values by day, most recent day first.
    static func days<Value>(_ values: [Value], date: (Value) -> Date) -> [(day: Date, values: [Value])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: values) { calendar.startOfDay(for: date($0)) }
        return grouped.keys.sorted(by: >).map { (day: $0, values: grouped[$0] ?? []) }
    }
}

// MARK: - History

/// The last chapter or episode of each title, newest first, grouped by day. A row resumes it; a long
/// press opens the title instead.
private struct HistoryRows: View {
    let history: ExtensionHistory
    let query: String
    var readerFactory: MediaDetailReaderViewFactory?
    @Binding var openedTitle: HistoryRecord?

    private var records: [HistoryRecord] {
        query.isEmpty
            ? history.records
            : history.records.filter { $0.entry.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        if history.records.isEmpty {
            ContentUnavailableView(
                "No history yet",
                systemImage: "clock.arrow.circlepath",
                description: Text("Chapters and episodes you open show up here, ready to pick up where you left off.")
            )
        }
        ForEach(ExtensionHistoryView.days(records) { $0.date }, id: \.day) { group in
            Section {
                ForEach(group.values) { record in
                    NavigationLink {
                        ExtensionEntryView(
                            source: record.source,
                            entry: record.entry,
                            readerFactory: readerFactory,
                            resumeItemURL: record.item.url
                        )
                    } label: {
                        ChapterRow(source: record.source, entry: record.entry, item: record.item, date: record.date)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            history.remove(record)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button {
                            openedTitle = record
                        } label: {
                            Label("Open Title", systemImage: "info.circle")
                        }
                        Button(role: .destructive) {
                            history.remove(record)
                        } label: {
                            Label("Remove from History", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text(ExtensionHistoryView.dayTitle(group.day))
            }
        }
    }
}

// MARK: - Updates

/// New chapters and episodes of saved titles, newest first, grouped by day.
private struct UpdateRows: View {
    let updates: ExtensionUpdates
    let query: String
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var library = ExtensionLibrary.shared
    @State private var downloads = ExtensionDownloads.shared
    /// Bumped when marks change, so rows read them again.
    @State private var revision = 0

    private var records: [UpdateRecord] {
        query.isEmpty
            ? updates.records
            : updates.records.filter { $0.entry.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        if library.isRefreshing {
            HStack(spacing: 8) {
                ProgressView()
                Text("Checking \(library.refreshedCount) of \(library.refreshTotal) for new chapters")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        if updates.records.isEmpty {
            ContentUnavailableView(
                "No updates yet",
                systemImage: "bell",
                description: Text("New chapters and episodes of titles in your library show up here. Pull down to check now.")
            )
        }
        ForEach(ExtensionHistoryView.days(records) { $0.date }, id: \.day) { group in
            Section {
                ForEach(group.values) { record in
                    row(record)
                }
            } header: {
                HStack {
                    Text(ExtensionHistoryView.dayTitle(group.day))
                    Spacer()
                    if group.values.contains(where: { !isRead($0) }) {
                        Button("Mark All as Read") { markRead(group.values) }
                            .font(.footnote.weight(.semibold))
                            .textCase(nil)
                    }
                }
            }
        }
    }

    private func row(_ record: UpdateRecord) -> some View {
        let isRead = isRead(record)
        let state = downloads.state(record.source, record.item)
        return NavigationLink {
            ExtensionEntryView(
                source: record.source,
                entry: record.entry,
                readerFactory: readerFactory,
                resumeItemURL: record.item.url
            )
        } label: {
            HStack {
                ChapterRow(source: record.source, entry: record.entry, item: record.item, date: nil)
                    .opacity(isRead ? 0.5 : 1)
                if state == .downloaded {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.green)
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                downloads.enqueue(record.source, entry: record.entry, items: [record.item])
                Haptics.tap()
            } label: {
                Label("Download", systemImage: "arrow.down.circle")
            }
            .tint(.nobuAccent)
        }
        .swipeActions(edge: .trailing) {
            Button {
                isRead ? Haptics.removal() : Haptics.success()
                Task {
                    await ExtensionReadState.setRead(!isRead, record.source, record.entry.url, [record.item])
                    revision += 1
                }
            } label: {
                Label(isRead ? "Mark as Unread" : "Mark as Read", systemImage: isRead ? "circle" : "checkmark.circle")
            }
            .tint(.blue)
        }
    }

    /// Marks a day's new chapters and episodes as read, title by title.
    private func markRead(_ records: [UpdateRecord]) {
        Haptics.success()
        let byTitle = Dictionary(grouping: records) { ExtensionLibrary.key($0.source, $0.entry.url) }
        Task {
            for group in byTitle.values {
                guard let first = group.first else { continue }
                await ExtensionReadState.setRead(true, first.source, first.entry.url, group.map(\.item))
            }
            revision += 1
        }
    }

    private func isRead(_ record: UpdateRecord) -> Bool {
        _ = revision
        return ExtensionReadState.isRead(record.source, record.entry.url, record.item)
    }
}

/// A chapter or episode with its title's cover.
private struct ChapterRow: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    let item: ExtensionItem
    let date: Date?

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: entry.thumbnailUrl, source: source, entryURL: entry.url)
                .frame(width: 46, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(item.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if let date {
                        Text(date, style: .time)
                        Text("·")
                    }
                    Text(source.name)
                        .lineLimit(1)
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            // The row resumes it; this shows how.
            Image(systemName: source.kind == .anime ? "play.fill" : "book.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.nobuOnAccent)
                .frame(width: 36, height: 36)
                .background(Color.nobuAccent, in: Circle())
                .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
    }
}
