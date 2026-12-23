import Charts
import SwiftUI

// MARK: - Notes

/// What the person wrote about a saved title.
struct TitleNotesSheet: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(.horizontal, 12)
                .navigationTitle("Notes")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            ExtensionLibrary.shared.setNotes(text, source, entryURL: entry.url)
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .onAppear { text = ExtensionLibrary.shared.title(source, entry.url)?.notes ?? "" }
    }
}

// MARK: - Edit info

/// Changes a saved title's details: title, author, artist, description, tags and status. Only the
/// fields changed here are kept as edits; the rest follow the source.
struct EditTitleInfoSheet: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    @State private var title = ""
    @State private var author = ""
    @State private var artist = ""
    @State private var summary = ""
    @State private var tags = ""
    @State private var status = 0
    @Environment(\.dismiss) private var dismiss

    private var hasEdits: Bool { ExtensionLibrary.shared.title(source, entry.url)?.edits != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                    TextField("Author", text: $author)
                    TextField("Artist", text: $artist)
                    Picker("Status", selection: $status) {
                        Text("Unknown").tag(0)
                        ForEach(1...6, id: \.self) { code in
                            Text(ExtensionEntryView.statusLabel(code) ?? "").tag(code)
                        }
                    }
                }
                Section("Description") {
                    TextEditor(text: $summary)
                        .frame(minHeight: 120)
                }
                Section {
                    TextField("Tags", text: $tags, axis: .vertical)
                } header: {
                    Text("Tags")
                } footer: {
                    Text("Separate tags with commas.")
                }
                if hasEdits {
                    Section {
                        Button("Use the Source's Details", role: .destructive) {
                            ExtensionLibrary.shared.setEdits(nil, source, entryURL: entry.url)
                            dismiss()
                        }
                    } footer: {
                        Text("The source's details come back the next time this title's page loads.")
                    }
                }
            }
            .navigationTitle("Edit Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            title = entry.title
            author = entry.author ?? ""
            artist = entry.artist ?? ""
            summary = entry.description ?? ""
            tags = entry.genres.joined(separator: ", ")
            status = entry.status
        }
    }

    private func save() {
        let edited = ExtensionEntry(
            url: entry.url, title: title, thumbnailUrl: entry.thumbnailUrl, author: author, artist: artist,
            description: summary, genres: tags == entry.genres.joined(separator: ", ") ? entry.genres : EntryEdits.genres(from: tags),
            status: status,
            initialized: entry.initialized, memo: entry.memo, hasSeasons: entry.hasSeasons, seasonNumber: entry.seasonNumber
        )
        let library = ExtensionLibrary.shared
        let current = library.title(source, entry.url)?.edits ?? EntryEdits()
        library.setEdits(current.saving(edited, over: entry), source, entryURL: entry.url)
    }
}

// MARK: - Seasons

/// The seasons of an anime, each a title of its own.
struct SeasonsSection: View {
    let source: ExtensionSource
    let seasons: [ExtensionEntry]
    let isLoading: Bool
    var readerFactory: MediaDetailReaderViewFactory?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Seasons")
                .font(.headline)
                .padding(.horizontal, 16)
            if seasons.isEmpty, isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 12)], spacing: 16) {
                ForEach(seasons) { season in
                    NavigationLink {
                        ExtensionEntryView(source: source, entry: season, readerFactory: readerFactory)
                    } label: {
                        EntryCover(entry: season, source: source)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Failed checks

/// Titles the last check couldn't reach.
struct RefreshFailuresView: View {
    var readerFactory: MediaDetailReaderViewFactory?
    @State private var library = ExtensionLibrary.shared

    private var bySource: [(name: String, failures: [ExtensionLibrary.RefreshFailure])] {
        Dictionary(grouping: library.refreshFailures) { $0.title.source.name }
            .map { (name: $0.key, failures: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List {
            if library.refreshFailures.isEmpty {
                ContentUnavailableView(
                    "No problems",
                    systemImage: "checkmark.circle",
                    description: Text("Every title was checked the last time.")
                )
            }
            ForEach(bySource, id: \.name) { group in
                Section(group.name) {
                    ForEach(group.failures) { failure in
                        NavigationLink {
                            ExtensionEntryView(source: failure.title.source, entry: failure.title.entry, readerFactory: readerFactory)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(failure.title.entry.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(failure.message)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(4)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Update Problems")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Upcoming

/// When the next chapters and episodes are likely, by day.
struct UpcomingView: View {
    var readerFactory: MediaDetailReaderViewFactory?
    @State private var library = ExtensionLibrary.shared
    @State private var days: [(day: Date, values: [Forecast])] = []

    private struct Forecast: Identifiable {
        var id: String { title.id }
        let title: SavedTitle
        let date: Date
    }

    var body: some View {
        List {
            if days.isEmpty {
                ContentUnavailableView(
                    "Nothing to expect",
                    systemImage: "calendar",
                    description: Text("Titles whose chapters or episodes come regularly show up here, on the day the next one is likely.")
                )
            }
            ForEach(days, id: \.day) { group in
                Section {
                    ForEach(group.values) { forecast in
                        NavigationLink {
                            ExtensionEntryView(source: forecast.title.source, entry: forecast.title.entry, readerFactory: readerFactory)
                        } label: {
                            HStack(spacing: 12) {
                                CoverImage(
                                    url: forecast.title.entry.thumbnailUrl, source: forecast.title.source, entryURL: forecast.title.entry.url
                                )
                                .frame(width: 40, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(forecast.title.entry.title)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(2)
                                    Text(forecast.title.source.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text(Self.name(of: group.day))
                }
            }
        }
        .navigationTitle("Upcoming")
        .task { load() }
    }

    private func load() {
        let forecasts = library.titles.filter { !$0.isCompleted && !$0.source.isLocal }.compactMap { title -> Forecast? in
            guard let items = ExtensionItemCache.load(title.source, entryURL: title.entry.url),
                  let date = ReleaseForecast.next(items) else { return nil }
            return Forecast(title: title, date: date)
        }
        days = ExtensionHistoryView.days(forecasts) { $0.date }.reversed()
    }

    private static func name(of day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInTomorrow(day) { return String(localized: "Tomorrow") }
        return day.formatted(.dateTime.weekday(.wide).day().month())
    }
}

// MARK: - Statistics

/// How much is saved, read and watched.
struct StatisticsView: View {
    @State private var library = ExtensionLibrary.shared
    @State private var downloads = ExtensionDownloads.shared
    @State private var clock = ReadingClock.shared

    private func count(_ kind: ExtensionKind) -> Int { library.titles.filter { $0.source.kind == kind }.count }

    private func finished(_ kind: ExtensionKind) -> Int {
        library.titles.filter { $0.source.kind == kind }.reduce(0) { $0 + max(0, ($1.itemCount ?? 0) - ($1.unreadCount ?? 0)) }
    }

    private func left(_ kind: ExtensionKind) -> Int {
        library.titles.filter { $0.source.kind == kind }.reduce(0) { $0 + ($1.unreadCount ?? 0) }
    }

    private func top(_ values: [String]) -> [(name: String, count: Int)] {
        Dictionary(grouping: values) { $0 }
            .map { (name: $0.key, count: $0.value.count) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        List {
            Section("Library") {
                LabeledContent("Manga", value: count(.manga).formatted())
                LabeledContent("Anime", value: count(.anime).formatted())
                LabeledContent("Completed Series", value: library.titles.filter(\.isCompleted).count.formatted())
                LabeledContent("Sources", value: Set(library.titles.map(\.source.id)).count.formatted())
            }
            Section("Finished") {
                LabeledContent("Chapters Read", value: finished(.manga).formatted())
                LabeledContent("Episodes Watched", value: finished(.anime).formatted())
                LabeledContent("Chapters Left", value: left(.manga).formatted())
                LabeledContent("Episodes Left", value: left(.anime).formatted())
            }
            Section {
                LabeledContent("Reading", value: Self.duration(clock.totalManga))
                LabeledContent("Watching", value: Self.duration(clock.totalAnime))
                if !clock.days.isEmpty {
                    Chart(clock.recent(14)) { day in
                        BarMark(x: .value("Day", String(day.id.suffix(2))), y: .value("Minutes", day.manga / 60))
                            .foregroundStyle(by: .value("Kind", String(localized: "Reading")))
                        BarMark(x: .value("Day", String(day.id.suffix(2))), y: .value("Minutes", day.anime / 60))
                            .foregroundStyle(by: .value("Kind", String(localized: "Watching")))
                    }
                    .frame(height: 170)
                    .accessibilityLabel(Text("Minutes a day, last two weeks"))
                }
            } header: {
                Text("Time")
            } footer: {
                Text("Counted from version 0.6.0 on. The chart shows minutes a day over the last two weeks.")
            }
            ReadingGoalSection()
            Section("Downloads") {
                LabeledContent("Items", value: downloads.completed.count.formatted())
                LabeledContent("Space", value: ByteCountFormatter.string(fromByteCount: downloads.totalBytes, countStyle: .file))
            }
            Section("Genres") {
                ForEach(top(library.titles.flatMap(\.entry.genres)), id: \.name) { LabeledContent($0.name, value: $0.count.formatted()) }
            }
            Section("Top Sources") {
                ForEach(top(library.titles.map(\.source.name)), id: \.name) { LabeledContent($0.name, value: $0.count.formatted()) }
            }
        }
        .navigationTitle("Statistics")
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated))
    }
}

// MARK: - What is checked

/// Settings > Library: which titles are checked for new chapters.
struct LibraryUpdateRulesSection: View {
    @State private var rules = LibraryUpdateRules.shared
    @State private var library = ExtensionLibrary.shared

    var body: some View {
        Section {
            Toggle("Only Titles With Nothing Unread", isOn: $rules.skipsUnread)
            Toggle("Only Titles You Started", isOn: $rules.skipsNotStarted)
        } footer: {
            Text("Leaves titles out of checks for new chapters and episodes, which makes checks of a large library quicker.")
        }
        if !library.categories.isEmpty {
            Section {
                picker(String(localized: "Default"), LibraryUpdateRules.defaultCategory)
                ForEach(library.categories) { picker($0.name, $0.id) }
            } header: {
                Text("Categories to Check")
            } footer: {
                Text("With any category on Only, the others aren't checked. Never wins when a title is in both.")
            }
        }
    }

    private func picker(_ name: String, _ id: String) -> some View {
        Picker(name, selection: Binding(get: { rules.choice(id) }, set: { rules.set($0, id) })) {
            Text("Yes").tag(LibraryUpdateRules.Choice.normal)
            Text("Only").tag(LibraryUpdateRules.Choice.only)
            Text("Never").tag(LibraryUpdateRules.Choice.never)
        }
    }
}
