import SwiftUI

/// On a merged title's page: the same story's other sources, how many chapters each has, and how
/// many of those this one lacks. Tap one to read or watch from it.
struct MergedSourcesSection: View {
    let source: ExtensionSource
    let entryURL: String
    /// The chapters or episodes this page has, to count what the others add.
    let items: [ExtensionItem]
    var readerFactory: MediaDetailReaderViewFactory?

    @State private var library = ExtensionLibrary.shared

    private var group: [SavedTitle] {
        guard let title = library.title(source, entryURL) else { return [] }
        return library.mergeGroup(of: title)
    }

    var body: some View {
        if !group.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Also From")
                    .font(.headline)
                ForEach(group) { other in
                    NavigationLink {
                        ExtensionEntryView(source: other.source, entry: other.entry, readerFactory: readerFactory)
                    } label: {
                        row(other)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ other: SavedTitle) -> some View {
        let theirs = ExtensionItemCache.load(other.source, entryURL: other.entry.url) ?? []
        let extra = MergedSources.extraCount(theirs, beyond: items)
        let isAnime = other.source.kind == .anime
        return HStack(spacing: 10) {
            Image(systemName: "rectangle.stack")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(other.source.name)
                    .font(.subheadline.weight(.semibold))
                Group {
                    if theirs.isEmpty {
                        Text("Not loaded yet")
                    } else if extra > 0 {
                        Text(isAnime ? "\(theirs.count) episodes, \(extra) not here" : "\(theirs.count) chapters, \(extra) not here")
                    } else {
                        Text(isAnime ? "\(theirs.count) episodes" : "\(theirs.count) chapters")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if let unread = other.unreadCount, unread > 0 {
                Text("\(unread)")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.nobuAccent.opacity(0.2), in: Capsule())
            }
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

nonisolated enum MergedSources {
    /// How many of `theirs` have a chapter number that `ours` lacks. Unnumbered ones count by name.
    static func extraCount(_ theirs: [ExtensionItem], beyond ours: [ExtensionItem]) -> Int {
        let numbers = Set(ours.filter { $0.number >= 0 }.map(\.number))
        let names = Set(ours.map { $0.name.lowercased() })
        return theirs.filter { item in
            item.number >= 0 ? !numbers.contains(item.number) : !names.contains(item.name.lowercased())
        }.count
    }
}

/// Picks a Library title to merge with the one whose page is open, which stays the main title.
struct MergePickerSheet: View {
    let source: ExtensionSource
    let entry: ExtensionEntry

    @State private var library = ExtensionLibrary.shared
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var mainID: String { ExtensionLibrary.key(source, entry.url) }

    private var candidates: [SavedTitle] {
        let wanted = ExtensionAvailabilityModel.normalized(entry.title)
        return library.titles
            .filter { $0.id != mainID && $0.source.kind == source.kind && $0.mergedInto != mainID }
            .filter { query.isEmpty || $0.entry.title.localizedCaseInsensitiveContains(query) }
            .sorted { lhs, rhs in
                let left = ExtensionAvailabilityModel.normalized(lhs.entry.title) == wanted
                let right = ExtensionAvailabilityModel.normalized(rhs.entry.title) == wanted
                if left != right { return left }
                return lhs.entry.title.localizedCaseInsensitiveCompare(rhs.entry.title) == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(candidates) { title in
                        Button {
                            library.merge([title.id], into: mainID)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title.entry.title)
                                    .foregroundStyle(.primary)
                                Text(title.source.name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("The title you pick joins this one: the Library shows one card, and this page lists both sources.")
                }
            }
            .searchable(text: $query)
            .navigationTitle("Merge With")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// The title menu's Edit Info and merge actions: merge with another title, and take this one out
/// of its merge.
struct MergeMenuItems: View {
    let source: ExtensionSource
    let entryURL: String
    @Binding var showingEditInfo: Bool
    @Binding var showingPicker: Bool
    @State private var library = ExtensionLibrary.shared

    var body: some View {
        Button {
            showingEditInfo = true
        } label: {
            Label("Edit Info", systemImage: "pencil")
        }
        Button {
            showingPicker = true
        } label: {
            Label("Merge With Another Title", systemImage: "rectangle.stack.badge.plus")
        }
        if let saved = library.title(source, entryURL), !library.mergeGroup(of: saved).isEmpty {
            Button {
                library.unmerge(saved.id)
            } label: {
                Label("Unmerge", systemImage: "rectangle.stack.badge.minus")
            }
        }
    }
}

extension View {
    /// The sheets for editing a saved title's info and merging it with another title.
    func titleEditSheets(
        source: ExtensionSource, entry: ExtensionEntry, editingInfo: Binding<Bool>, merging: Binding<Bool>
    ) -> some View {
        sheet(isPresented: editingInfo) { EditTitleInfoSheet(source: source, entry: entry) }
            .sheet(isPresented: merging) { MergePickerSheet(source: source, entry: entry) }
    }
}
