import SwiftUI

/// Moves a saved title to another extension: read marks and bookmarks by chapter number, categories
/// and trackers.
struct ExtensionMigrationView: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    let items: [ExtensionItem]

    @State private var model = ExtensionAvailabilityModel()
    @State private var chosen: ExtensionAvailabilityModel.Hit?
    @Environment(\.dismiss) private var dismiss

    /// Matches from the sources the person prefers for moving come first, then the closest names.
    private var hits: [ExtensionAvailabilityModel.Hit] {
        let ranks = Dictionary(
            MigrationSourcePreferences.ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return model.hits
            .filter { $0.id != ExtensionLibrary.key(source, entry.url) }
            .enumerated()
            .sorted { lhs, rhs in
                let left = ranks[lhs.element.source.id] ?? Int.max
                let right = ranks[rhs.element.source.id] ?? Int.max
                return left != right ? left < right : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        CoverImage(url: entry.thumbnailUrl, source: source, entryURL: entry.url)
                            .frame(width: 46, height: 66)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.title)
                                .font(.subheadline.weight(.semibold))
                            Text(source.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("From")
                }

                Section {
                    ForEach(hits) { hit in
                        Button {
                            chosen = hit
                        } label: {
                            HStack(spacing: 12) {
                                CoverImage(url: hit.entry.thumbnailUrl, source: hit.source)
                                    .frame(width: 46, height: 66)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(hit.entry.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    HStack(spacing: 6) {
                                        Text(hit.source.name)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        LanguageBadge(language: hit.source.lang)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(sumi: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    if model.isSearching {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Searched \(model.searchedCount) of \(model.totalCount) sources")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else if hits.isEmpty {
                        Text("None of your other extensions has this title.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("To")
                }
            }
            .sumiList()
            .navigationTitle("Move Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task { await model.search(titles: [entry.title], kind: source.kind) }
            .sheet(item: $chosen) { hit in
                MigrationConfirmation(source: source, entry: entry, items: items, hit: hit) { dismiss() }
                    .presentationDetents([.medium])
            }
        }
    }
}

private struct MigrationConfirmation: View {
    let source: ExtensionSource
    let entry: ExtensionEntry
    let items: [ExtensionItem]
    let hit: ExtensionAvailabilityModel.Hit
    let onDone: () -> Void

    @State private var movesMarks = true
    @State private var movesCategories = true
    @State private var movesTracking = true
    @State private var keepsOld = false
    @State private var isMoving = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Read Marks and Bookmarks", isOn: $movesMarks)
                    Toggle("Categories", isOn: $movesCategories)
                    Toggle("Trackers", isOn: $movesTracking)
                    Toggle("Keep the Old Title Too", isOn: $keepsOld)
                } footer: {
                    Text("Marks move to chapters with the same number. Downloads stay with the old title.")
                }
                if let failure {
                    Label(failure, sumi: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
            .sumiList()
            .navigationTitle("Move to \(hit.source.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isMoving {
                        ProgressView()
                    } else {
                        Button("Move") { Task { await move() } }
                    }
                }
            }
            .interactiveDismissDisabled(isMoving)
        }
    }

    private func move() async {
        isMoving = true
        defer { isMoving = false }
        do {
            try await ExtensionMigration.move(
                from: source, entry, items: items, to: hit.source, hit.entry,
                marks: movesMarks, categories: movesCategories, tracking: movesTracking, keepsOld: keepsOld
            )
            dismiss()
            onDone()
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// Moves a saved title to another extension.
enum ExtensionMigration {
    static func move(
        from source: ExtensionSource, _ entry: ExtensionEntry, items: [ExtensionItem],
        to target: ExtensionSource, _ targetEntry: ExtensionEntry,
        marks: Bool, categories: Bool, tracking: Bool, keepsOld: Bool
    ) async throws {
        let library = ExtensionLibrary.shared
        let newItems = try await ExtensionStore.shared.items(target, entry: targetEntry)
        let old = library.title(source, entry.url)

        if marks {
            let oldItems = items.isEmpty ? ExtensionItemCache.load(source, entryURL: entry.url) ?? [] : items
            let read = Set(oldItems.filter { $0.number >= 0 && ExtensionReadState.isRead(source, entry.url, $0) }.map(\.number))
            await ExtensionReadState.setRead(true, target, targetEntry.url, newItems.filter { read.contains($0.number) })
            let bookmarks = ExtensionBookmarks.shared
            let marked = Set(oldItems.filter { $0.number >= 0 && bookmarks.contains(source, entry.url, $0) }.map(\.number))
            let targets = newItems.filter { marked.contains($0.number) }
            if !targets.isEmpty { bookmarks.set(true, target, targetEntry.url, targets) }
        }
        ExtensionItemCache.save(newItems, target, entryURL: targetEntry.url)
        library.add(target, targetEntry, categories: categories ? old?.categories ?? [] : [])
        library.recountUnread(target, entryURL: targetEntry.url)
        if let downloadsNew = old?.downloadsNew { library.setDownloadsNew(downloadsNew, target, entryURL: targetEntry.url) }

        if tracking, let trackers = ExtensionServices.trackers {
            let from = ExtensionReadState.media(source, entry.url)
            let to = ExtensionReadState.media(target, targetEntry.url)
            for (provider, remoteID) in trackers.links(pluginPrefix: from.pluginId)[from] ?? [:] {
                try await trackers.link(media: to, providerId: provider, remoteMediaId: remoteID)
            }
        }
        if !keepsOld { library.remove(source, entryURL: entry.url) }
    }
}
