import Observation
import SwiftUI

/// Moves many titles to other extensions: finds each one there, lets the person check, then moves them.
@Observable
final class MassMigrationModel {
    nonisolated enum State: Equatable, Sendable {
        case waiting
        case searching
        case found
        case notFound
        case moved
        case failed(String)
    }

    struct Row: Identifiable {
        var id: String { title.id }
        let title: SavedTitle
        var state: State = .waiting
        var hits: [ExtensionAvailabilityModel.Hit] = []
        var chosen: ExtensionAvailabilityModel.Hit?
        var isIncluded = true
    }

    private(set) var isWorking = false
    var rows: [Row]

    init(titles: [SavedTitle]) {
        rows = titles.map { Row(title: $0) }
    }

    /// Sources to look in: those picked, of the title's kind, best first.
    func search(in sources: [ExtensionSource]) async {
        isWorking = true
        defer { isWorking = false }
        for index in rows.indices {
            if Task.isCancelled { return }
            guard rows[index].state != .moved else { continue }
            rows[index].state = .searching
            rows[index].hits = []
            rows[index].chosen = nil
            let title = rows[index].title
            for source in sources where source.kind == title.source.kind && source.id != title.source.id && source.isNovel == title.source.isNovel {
                if Task.isCancelled { return }
                guard let hit = await Self.find(title, in: source) else { continue }
                rows[index].hits.append(hit)
                // The same name in the first choice of source is what was looked for.
                if hit.score >= 0.99 { break }
            }
            rows[index].hits.sort { $0.score > $1.score }
            rows[index].chosen = rows[index].hits.first
            rows[index].state = rows[index].chosen == nil ? .notFound : .found
        }
    }

    private static func find(_ title: SavedTitle, in source: ExtensionSource) async -> ExtensionAvailabilityModel.Hit? {
        guard let page = try? await ExtensionStore.shared.browse(
            source, mode: .search, query: title.entry.title, page: 1, passesChallenges: false
        ) else { return nil }
        let scored = page.entries.prefix(20).map { ($0, ExtensionAvailabilityModel.similarity($0.title, [title.entry.title])) }
        guard let best = scored.max(by: { $0.1 < $1.1 }), best.1 >= 0.62 else { return nil }
        return ExtensionAvailabilityModel.Hit(source: source, entry: best.0, score: best.1)
    }

    var ready: Int { rows.filter { $0.isIncluded && $0.state == .found }.count }

    func move(marks: Bool, categories: Bool, tracking: Bool, keepsOld: Bool) async {
        isWorking = true
        defer { isWorking = false }
        for index in rows.indices {
            if Task.isCancelled { return }
            guard rows[index].isIncluded, rows[index].state == .found, let hit = rows[index].chosen else { continue }
            let title = rows[index].title
            do {
                try await ExtensionMigration.move(
                    from: title.source, title.entry,
                    items: ExtensionItemCache.load(title.source, entryURL: title.entry.url) ?? [],
                    to: hit.source, hit.entry,
                    marks: marks, categories: categories, tracking: tracking, keepsOld: keepsOld
                )
                rows[index].state = .moved
            } catch {
                rows[index].state = .failed(error.localizedDescription)
            }
        }
    }
}

struct MassMigrationView: View {
    @State private var model: MassMigrationModel
    @State private var store = ExtensionStore.shared
    /// The sources to look in, in this order.
    @State private var chosen: [ExtensionSource] = []
    @State private var didSearch = false
    @State private var movesMarks = true
    @State private var movesCategories = true
    @State private var movesTracking = true
    @State private var keepsOld = false
    @State private var work: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    private let kinds: Set<ExtensionKind>

    init(titles: [SavedTitle]) {
        _model = State(initialValue: MassMigrationModel(titles: titles))
        kinds = Set(titles.map(\.source.kind))
    }

    private var available: [ExtensionSource] {
        store.sources.filter { source in
            kinds.contains(source.kind) && !source.isLocal && ContentLanguagePreferences.shared.isEnabled(source.lang)
                && !chosen.contains { $0.id == source.id }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if didSearch { results } else { sourcePicker }
            }
            .navigationTitle("Move \(model.rows.count) Titles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(didSearch && !model.isWorking ? "Done" : "Cancel") {
                        work?.cancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isWorking {
                        ProgressView()
                    } else if didSearch {
                        Button("Move \(model.ready)") {
                            work = Task {
                                await model.move(
                                    marks: movesMarks, categories: movesCategories, tracking: movesTracking, keepsOld: keepsOld
                                )
                            }
                        }
                        .disabled(model.ready == 0)
                    } else {
                        Button("Find") {
                            MigrationSourcePreferences.remember(chosen, kinds: kinds, all: store.sources)
                            didSearch = true
                            work = Task { await model.search(in: chosen) }
                        }
                        .disabled(chosen.isEmpty)
                    }
                }
            }
        }
        .interactiveDismissDisabled(model.isWorking)
        .onAppear {
            if chosen.isEmpty {
                chosen = MigrationSourcePreferences.sources(from: store.sources.filter { !$0.isLocal }, kinds: kinds)
            }
        }
    }

    @ViewBuilder
    private var sourcePicker: some View {
        Section {
            ForEach(chosen) { source in
                HStack {
                    Text(source.name)
                    LanguageBadge(language: source.lang)
                    Spacer()
                    Button {
                        chosen.removeAll { $0.id == source.id }
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Remove"))
                }
            }
            .onMove { chosen.move(fromOffsets: $0, toOffset: $1) }
            if chosen.isEmpty {
                Text("Pick where to look below.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Look In")
        } footer: {
            Text("The first one that has a title with the same name wins. Nobuyomi remembers this list, and lists matches from it first when you move one title.")
        }
        Section("Your Extensions") {
            ForEach(available) { source in
                Button {
                    chosen.append(source)
                } label: {
                    HStack {
                        Text(source.name)
                        LanguageBadge(language: source.lang)
                        Spacer()
                        Image(systemName: "plus.circle")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        Section {
            Toggle("Read Marks and Bookmarks", isOn: $movesMarks)
            Toggle("Categories", isOn: $movesCategories)
            Toggle("Trackers", isOn: $movesTracking)
            Toggle("Keep the Old Titles Too", isOn: $keepsOld)
        }
        Section {
            ForEach($model.rows) { $row in
                MassMigrationRow(row: $row)
            }
        } footer: {
            Text("Check the matches. A title that is off isn't moved.")
        }
    }
}

private struct MassMigrationRow: View {
    @Binding var row: MassMigrationModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                CoverImage(url: row.title.entry.thumbnailUrl, source: row.title.source, entryURL: row.title.entry.url)
                    .frame(width: 38, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title.entry.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Text(row.title.source.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                status
            }
            if row.state == .found, let chosen = row.chosen {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.turn.down.right")
                        .foregroundStyle(.secondary)
                    CoverImage(url: chosen.entry.thumbnailUrl, source: chosen.source)
                        .frame(width: 38, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(chosen.entry.title)
                            .font(.subheadline)
                            .lineLimit(2)
                        Text(chosen.source.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if row.hits.count > 1 {
                        Menu {
                            ForEach(row.hits) { hit in
                                Button("\(hit.entry.title) · \(hit.source.name)") { row.chosen = hit }
                            }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        .accessibilityLabel(Text("Pick Another"))
                    }
                }
                .opacity(row.isIncluded ? 1 : 0.4)
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch row.state {
        case .waiting:
            EmptyView()
        case .searching:
            ProgressView()
        case .found:
            Toggle("Move", isOn: $row.isIncluded).labelsHidden()
        case .notFound:
            Text("Not found")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .moved:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityLabel(Text("Moved"))
        case .failed(let reason):
            Text(reason)
                .font(.caption2)
                .foregroundStyle(.red)
                .lineLimit(3)
                .frame(maxWidth: 120, alignment: .trailing)
        }
    }
}
