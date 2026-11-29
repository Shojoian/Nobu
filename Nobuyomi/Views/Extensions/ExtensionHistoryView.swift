import SwiftUI

/// The History tab: the last chapter or episode of each title, newest first, grouped by day. A row
/// resumes it; a long press opens the title instead.
struct ExtensionHistoryView: View {
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var history = ExtensionHistory.shared
    @State private var query = ""
    @State private var confirmingClear = false
    @State private var openedTitle: HistoryRecord?

    private struct Day: Identifiable {
        let id: Date
        let records: [HistoryRecord]
    }

    private var records: [HistoryRecord] {
        query.isEmpty
            ? history.records
            : history.records.filter { $0.entry.title.localizedCaseInsensitiveContains(query) }
    }

    /// Records by day, most recent day first.
    private var days: [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: records) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { Day(id: $0, records: grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                if history.records.isEmpty {
                    ContentUnavailableView(
                        "No history yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Chapters and episodes you open show up here, ready to pick up where you left off.")
                    )
                }
                ForEach(days) { group in
                    Section {
                        ForEach(group.records) { record in
                            NavigationLink {
                                ExtensionEntryView(
                                    source: record.source,
                                    entry: record.entry,
                                    readerFactory: readerFactory,
                                    resumeItemURL: record.item.url
                                )
                            } label: {
                                HistoryRow(record: record)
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
                        Text(Self.dayTitle(group.id))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("History")
            .navigationDestination(item: $openedTitle) { record in
                ExtensionEntryView(source: record.source, entry: record.entry, readerFactory: readerFactory)
            }
            .searchable(text: $query, prompt: Text("Search history"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) { confirmingClear = true }
                        .disabled(history.records.isEmpty)
                }
            }
            .confirmationDialog("Clear all history?", isPresented: $confirmingClear, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { history.clear() }
            } message: {
                Text("Read and watched marks stay.")
            }
        }
    }

    static func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .abbreviated, time: .omitted)
    }
}

private struct HistoryRow: View {
    let record: HistoryRecord

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: record.entry.thumbnailUrl)
                .frame(width: 46, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(record.entry.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(record.item.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(record.date, style: .time)
                    Text("·")
                    Text(record.source.name)
                        .lineLimit(1)
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            Image(systemName: record.source.kind == .anime ? "play.circle.fill" : "book.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
        }
        .padding(.vertical, 2)
    }
}
