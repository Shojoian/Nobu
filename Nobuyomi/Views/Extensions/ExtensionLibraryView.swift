import SourceKit
import SwiftUI

/// The Library tab: manga and anime saved with the heart, with unread counts, sorting and downloads.
struct ExtensionLibraryView: View {
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var library = ExtensionLibrary.shared
    @State private var downloads = ExtensionDownloads.shared
    @State private var kind: ExtensionKind?
    @State private var query = ""
    @State private var showingDownloads = false
    @AppStorage("nobu_library_sort") private var sortRaw = LibrarySort.recentlyRead.rawValue

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 12)]

    private var sort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .recentlyRead }

    private var titles: [SavedTitle] {
        library.titles
            .filter { kind == nil || $0.source.kind == kind }
            .filter { query.isEmpty || $0.entry.title.localizedCaseInsensitiveContains(query) }
            .sorted(by: sort.areInIncreasingOrder)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Kind", selection: $kind) {
                        Text("All").tag(ExtensionKind?.none)
                        Text("Anime").tag(ExtensionKind?.some(.anime))
                        Text("Manga").tag(ExtensionKind?.some(.manga))
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    if library.isRefreshing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Checking \(library.refreshedCount) of \(library.titles.count) for new chapters")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                    }

                    if library.titles.isEmpty {
                        emptyState
                    } else if titles.isEmpty {
                        Text("Nothing matches.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }

                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(titles) { title in
                            NavigationLink {
                                ExtensionEntryView(source: title.source, entry: title.entry, readerFactory: readerFactory)
                            } label: {
                                LibraryCover(title: title, downloadedCount: downloads.downloads(for: title.source, entryURL: title.entry.url).count)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    library.remove(title.source, entryURL: title.entry.url)
                                } label: {
                                    Label("Remove from Library", systemImage: "heart.slash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .navigationTitle("Library")
            .searchable(text: $query, prompt: Text("Search your library"))
            .refreshable { await refresh() }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort", selection: $sortRaw) {
                            ForEach(LibrarySort.allCases, id: \.rawValue) { option in
                                Label(option.title, systemImage: option.systemImage).tag(option.rawValue)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                    Button {
                        showingDownloads = true
                    } label: {
                        Label("Downloads", systemImage: downloads.queue.isEmpty ? "arrow.down.circle" : "arrow.down.circle.dotted")
                    }
                }
            }
            .sheet(isPresented: $showingDownloads) {
                ExtensionDownloadsView(readerFactory: readerFactory)
            }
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

    private func refresh() async {
        let progress = readerFactory?.readProgress
        await library.refresh { title, item in
            let media = MediaIdentity(
                pluginId: ExtensionPluginID.make(title.source),
                canonicalMediaId: title.entry.url,
                mediaKind: title.source.kind == .anime ? .anime : .manga
            )
            return progress?.isRead(media: media, chapterId: item.url, chapterNum: item.number >= 0 ? item.number : nil) ?? false
        }
    }
}

private struct LibraryCover: View {
    let title: SavedTitle
    let downloadedCount: Int

    var body: some View {
        EntryCover(entry: title.entry)
            .overlay(alignment: .topLeading) {
                HStack(spacing: 4) {
                    if let unread = title.unreadCount, unread > 0 {
                        Text("\(unread)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor, in: Capsule())
                    }
                    if downloadedCount > 0 {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white, .green)
                    }
                    Spacer()
                    Image(systemName: title.source.kind == .anime ? "play.rectangle.fill" : "book.closed.fill")
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .padding(6)
            }
    }
}

/// How the Library is ordered.
enum LibrarySort: String, CaseIterable {
    case recentlyRead
    case recentlyAdded
    case title
    case unread

    var title: LocalizedStringKey {
        switch self {
        case .recentlyRead: "Recently Read"
        case .recentlyAdded: "Recently Added"
        case .title: "Title"
        case .unread: "Unread"
        }
    }

    var systemImage: String {
        switch self {
        case .recentlyRead: "clock"
        case .recentlyAdded: "calendar.badge.plus"
        case .title: "textformat"
        case .unread: "circle.badge"
        }
    }

    func areInIncreasingOrder(_ lhs: SavedTitle, _ rhs: SavedTitle) -> Bool {
        switch self {
        case .recentlyRead:
            let left = lhs.lastOpened ?? lhs.dateAdded, right = rhs.lastOpened ?? rhs.dateAdded
            return left > right
        case .recentlyAdded:
            return lhs.dateAdded > rhs.dateAdded
        case .title:
            return lhs.entry.title.localizedCaseInsensitiveCompare(rhs.entry.title) == .orderedAscending
        case .unread:
            let left = lhs.unreadCount ?? 0, right = rhs.unreadCount ?? 0
            return left != right ? left > right : lhs.entry.title < rhs.entry.title
        }
    }
}
